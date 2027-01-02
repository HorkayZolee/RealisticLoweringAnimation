-- Runtime adapter for the unmodified Alive Terrain 1.10 wheel hooks.
-- GIANTS captures callback references at registration. Wrap the installed
-- chain, then run the isolated terrain pass once, after both BMP models.
MudAliveTerrainBridge = {}
local bridge = MudAliveTerrainBridge

function bridge.readSink(physics)
    local extra = math.max(physics.__mpMudCurExtra or 0, physics.__fgMudCurExtra or 0)
    local r = physics.rmd
    if r and r.rescueSeed and physics.vehicle.isServer then
        -- Use the same radius combiner as normal mud. The job releases its
        -- simulated hole progressively when winched or driven onto firm ground.
        local depth = math.max(0, r.digDepth or 0)
        if depth == 0 then r.rescueSeed = nil end
        extra = math.max(extra, math.min(depth, (physics.radiusOriginal or 0.6) * 0.45))
        MudWheelUpdate.requestRadius(physics, MudPhysics.freezeRadiusEps or 0.0015)
    elseif not physics.vehicle.isServer and physics.netInfo and physics.netInfo.wheelRadius then
        extra = math.max(extra, (physics.radiusOriginal or 0) - physics.netInfo.wheelRadius)
    end
    return math.max(0, physics.sink or 0) + math.max(0, extra)
end

function bridge.recover(vehicle)
    if not vehicle.isServer or not vehicle.spec_wheels or not vehicle.spec_wheels.wheels then return end
    for _, wheel in pairs(vehicle.spec_wheels.wheels) do
        local p = wheel.physics
        if p then
            if p.rmd then p.rmd.rescueSeed = nil end
            p.__mpPermaStuck, p.__mpPermaStuckCounted = false, false
            p.__fgSoftGroundDamping = nil
            p.isFrictionDirty = true
        end
    end
    MudPhysics:resetVehicleRuntime(vehicle, "AliveTerrain")
    FieldGroundMudPhysics:resetVehicleRuntime(vehicle, "AliveTerrain")
end

local function findPeer()
    local meta = getmetatable and getmetatable(_G)
    local root = type(meta) == "table" and type(meta.__index) == "table" and meta.__index or _G
    local found
    local candidates = {}
    for name, loaded in pairs(g_modIsLoaded or {}) do candidates[name] = loaded end
    local info = g_currentMission and g_currentMission.missionDynamicInfo
    for _, mod in pairs(info and info.mods or {}) do
        if mod.modName then candidates[mod.modName] = true end
    end
    for name, loaded in pairs(candidates) do
        if loaded then
            local env = rawget(root, name) or rawget(_G, name)
            if type(env) ~= "table" and g_modManager and g_modManager.getModByName then
                local mod = g_modManager:getModByName(name)
                env = mod and (mod.env or mod.environment)
            end
            local core = type(env) == "table" and rawget(env, "RealisticMudDeformation")
            local api = type(env) == "table" and rawget(env, "MudWheelPhysics")
            if name == "FS25_AliveTerrain" or name == "FS25_RealisticMudDeformation"
                or (type(core) == "table" and type(api) == "table") then
                -- Unverified or duplicate copies keep the existing conflict notice.
                if found or type(core) ~= "table" or core.VERSION ~= "1.10.0.0"
                    or core.MOD_NAME ~= name or type(api) ~= "table"
                    or type(api.onWheelPhysicsServerUpdate) ~= "function"
                    or type(api.onWheelPhysicsUpdateTireFriction) ~= "function"
                    or type(api.getCtisGripBonus) ~= "function"
                    or type(core.getPreset) ~= "function" or type(env.MudTires) ~= "table"
                    or type(env.MudTires.getGripFactor) ~= "function"
                    or type(env.MudTires.isBurst) ~= "function" then return nil end
                found = {core=core, api=api, tires=env.MudTires, jobs=env.MudRescueJobs, hooks={}}
                function found.active() return core.enabled and (core.isInitialized or found.inBase) end
            end
        end
    end
    return found
end

local function pressureOwner()
    local tp = WheelPhysics.wheelReplacementTirePressure
    if tp and tp.enabled and tp.getVehicleWheelPressureAverage then return tp end
end

-- A later mod may wrap us. In that case leave an inert pass-through on unload.
local function hook(peer, class, key, callback)
    if not class or type(class[key]) ~= "function" then return end
    local previous = class[key]
    local function wrapped(...)
        if bridge.peer ~= peer then return previous(...) end
        return callback(peer, previous, ...)
    end
    table.insert(peer.hooks, {class=class, key=key, previous=previous, wrapped=wrapped})
    class[key] = wrapped
end

-- Only mute the competing callback for this synchronous invocation. Restore
-- before propagating errors, including errors thrown by another mod.
local function passThrough(peer, previous, ...)
    local core = peer.core
    if not core.enabled then return previous(...) end
    core.enabled = false
    local ok, a, b = pcall(previous, ...)
    core.enabled = true
    if not ok then error(a) end
    return a, b
end

local function tireFriction(peer, previous, p)
    if not peer.active() or not p.rmd or not p.vehicle or not p.vehicle.isServer then
        return passThrough(peer, previous, p)
    end
    local scale = p.frictionScale
    p.frictionScale = (scale or 1) * (p.__bmpAliveGrip or 1)
    local ok, err = pcall(passThrough, peer, previous, p)
    p.frictionScale = scale
    if not ok then error(err) end
end

local function accessoryGrip(peer, p, r)
    local state = p.vehicle.rmdState
    if not state or not p.hasGroundContact or (state.recoveryTimer or 0) > 0 then return 1 end
    local soft = (r.mudFactor or 0) > 0.04
    local factor = 1
    if soft then
        local crawl = state.diffLock and math.max(0, 1 - math.abs(p.vehicle:getLastSpeed() or 0) / 12) or 0
        local pressure = pressureOwner() and 0 or peer.api.getCtisGripBonus(state.tirePressureBar, r.isTrackedWheel)
        local rocking = peer.core.rutPullAndRocking and state.rockingBoost or 0
        factor = 1 + math.min(0.35, pressure + (r.sawingBonus or 0) + 0.16 * (rocking + crawl))
    else
        factor = 1 - math.min(0.24, r.roadMud or 0)
    end
    if not r.isTrackedWheel then
        factor = factor * peer.tires.getGripFactor(state.tireHealth, soft)
        if peer.tires.isBurst(p) then factor = factor * peer.tires.BURST_GRIP end
    end
    return factor
end

local function serverUpdate(peer, previous, p, dt, index, wet)
    local core = peer.core
    if not core.isInitialized then return previous(p, dt, index, wet) end
    -- The original appended callback exits immediately while uninitialized.
    peer.inBase = true
    core.isInitialized = false
    local ok, err = pcall(previous, p, dt, index, wet)
    core.isInitialized = true
    peer.inBase = nil
    if not ok then error(err) end

    local v = p.vehicle
    if not v or not v.isServer or not v.isActive or not v.isAddedToPhysics then return end
    local preset = core:getPreset()
    local drag = preset.dragMultiplier
    local sink, target, y, width = p.sink, p.sinkTarget, p.deltaY, p.wheelShapeWidth
    local dirty, friction = p.isPositionDirty, p.isFrictionDirty
    local tp = pressureOwner()
    local state = tp and v.rmdState
    local bar = state and state.tirePressureBar
    if state then state.tirePressureBar = tp:getVehicleWheelPressureAverage(v) or bar end
    -- Zero only the soil drag term. The separate vehicle tick still gets the
    -- original implement draft. Vertical bumps and burst-tire forces remain.
    preset.dragMultiplier = 0
    ok, err = pcall(peer.api.onWheelPhysicsServerUpdate, p, dt, index, wet)
    preset.dragMultiplier = drag
    if state then state.tirePressureBar = bar end
    p.sink, p.sinkTarget, p.deltaY, p.wheelShapeWidth = sink, target, y, width
    p.isPositionDirty, p.isFrictionDirty = dirty, friction
    if not ok then error(err) end
    local r = p.rmd
    if not r then return end
    r.extraRotDamping, r.ctisPhysDrop = 0, 0
    r.lastAppliedGripMult, r.lastAppliedRoadFilm = r.mudGripMult, r.roadFilm
    if core.enabled then r.mudSink = bridge.readSink(p) end
    local grip = core.enabled and accessoryGrip(peer, p, r) or 1
    if math.abs((p.__bmpAliveGrip or 1) - grip) > 0.005 or grip == 1 and p.__bmpAliveGrip ~= 1 then
        p.__bmpAliveGrip = grip
        p.isFrictionDirty = true
    end
end

local function clientUpdate(peer, previous, p, ...)
    previous(p, ...)
    if peer.active() and p.rmd and p.vehicle and not p.vehicle.isServer then
        local depth = bridge.readSink(p)
        if depth > 0 then p.rmd.mudSink = depth end
        p.rmd.ctisPhysDrop = 0
    end
end

local function recover(peer, previous, vehicle, instant)
    if not vehicle or not vehicle.spec_wheels then return previous(vehicle, instant) end
    -- Non-instant path avoids Alive Terrain writing deltaY directly.
    local result = previous(vehicle, false)
    if result then
        if instant then vehicle.rmdState.recoveryTimer = 1.2 end
        bridge.recover(vehicle)
    end
    return result
end

function bridge:loadMap()
    if self.peer or not WheelPhysics or not WheelPhysics.serverUpdate or not WheelPhysics.updateSink
        or not WheelPhysics.updatePhysics or not WheelPhysics.updateTireFriction then return end
    local peer = findPeer()
    if not peer then return end
    self.peer = peer
    hook(peer, WheelPhysics, "serverUpdate", serverUpdate)
    hook(peer, WheelPhysics, "clientUpdate", clientUpdate)
    hook(peer, WheelPhysics, "updateSink", passThrough)
    hook(peer, WheelPhysics, "updateTireFriction", tireFriction)
    -- The original brake release during towing is retained. Its additional
    -- damping is zeroed after the terrain pass, so the hook calls superFunc.
    hook(peer, WheelEffects, "updateTick", passThrough)
    hook(peer, WheelEffects, "getDriveGroundParticleSystemsScale", passThrough)
    hook(peer, Wheels, "updateWheelMudAmount", passThrough)
    hook(peer, Wheels, "updateWheelDirtAmount", passThrough)
    hook(peer, peer.api, "triggerEmergencyRecovery", recover)
    hook(peer, peer.jobs, "sinkVehicle", function(_, previous, vehicle, amount)
        previous(vehicle, amount)
        if vehicle.isServer and vehicle.spec_wheels then
            for _, wheel in pairs(vehicle.spec_wheels.wheels or {}) do
                if wheel.physics and wheel.physics.rmd then wheel.physics.rmd.rescueSeed = true end
            end
        end
    end)
    hook(peer, peer.api, "hasInflatableTires", function(_, previous, vehicle)
        if pressureOwner() then return false end
        return previous(vehicle)
    end)
    hook(peer, peer.api, "setTirePressureMode", function(_, previous, ...)
        if not pressureOwner() then return previous(...) end
    end)
    hook(peer, WheelVisual, "update", function(link, previous, ...)
        if pressureOwner() then return passThrough(link, previous, ...) end
        return previous(...)
    end)
    Logging.info("[MudSystemPhysics] Alive Terrain bridge active (%s)", peer.core.MOD_NAME)
end

function bridge:deleteMap()
    if not self.peer then return end
    for _, h in ipairs(self.peer.hooks) do
        if h.class[h.key] == h.wrapped then h.class[h.key] = h.previous end
    end
    self.peer = nil
end

addModEventListener(bridge)
