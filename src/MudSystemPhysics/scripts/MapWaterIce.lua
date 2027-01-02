-- Temperature-controlled ice on map water meshes, independent of local puddles.
MapWaterIce = {}
local modDirectory = g_currentModDirectory or ""
local iceGripMultiplier = 0.90
local iceSurfaceOffset = 0.03

local function isWaterVisual(node)
    return getHasShaderParameter(node, "underwaterFogColor")
        and getHasShaderParameter(node, "underwaterFogDepth")
end

function MapWaterIce:loadMaterial()
    local now = g_time or 0
    if self.materialHolder ~= nil or now < (self.materialRetryAt or 0) then return end
    self.materialRetryAt = now + 2000
    local holder = loadI3DFile(modDirectory .. "assets/mapWaterIce.i3d", false, false, false)
    if holder == nil or holder == 0 then return end
    local shape = getNumOfChildren(holder) > 0 and getChildAt(holder, 0) or nil
    local material = shape ~= nil and shape ~= 0 and getMaterial(shape, 0) or nil
    if material == nil or material == 0 then
        delete(holder)
        return
    end
    self.materialHolder, self.material = holder, material
    setVisibility(holder, false)
end

function MapWaterIce:onWaterMaskHit(node, _, y)
    if node ~= 0 and (self.solidNodes[node] or CollisionFlag.getHasGroupFlagSet(node, CollisionFlag.WATER)) then
        self.maskHeight = math.max(self.maskHeight or -math.huge, y)
    end
    return false
end

function MapWaterIce:getWaterMaskHeight(x, y, z)
    self.maskHeight = nil
    raycastAll(x, y + 100, z, 0, -1, 0, 200, "onWaterMaskHit", self,
        bit32.bor(CollisionFlag.WATER, CollisionFlag.STATIC_OBJECT))
    return self.maskHeight
end

function MapWaterIce:onIceSupportHit(node)
    if self.solidNodes[node] then self.supportNode = node end
end

-- Bounds are only a rejection test. Missing physics bounds must keep the ray.
function MapWaterIce:mayIntersectIce(x, z, margin)
    local sources = self.iceBounds
    if sources == nil then return true end
    local now = g_time or 0
    for node, bounds in pairs(sources) do
        if bounds.minX == nil and now >= (bounds.retryAt or 0) then
            bounds.retryAt = now + 250
            if getRigidBodyAABB ~= nil then
                local minX, maxX, _, _, minZ, maxZ = getRigidBodyAABB(node)
                if minX ~= nil and maxX ~= nil and minZ ~= nil and maxZ ~= nil
                    and minX < maxX and minZ < maxZ then
                    bounds.minX, bounds.maxX, bounds.minZ, bounds.maxZ = minX, maxX, minZ, maxZ
                end
            end
        end
        if bounds.minX == nil or (x >= bounds.minX - margin and x <= bounds.maxX + margin
            and z >= bounds.minZ - margin and z <= bounds.maxZ + margin) then return true end
    end
    return false
end

function MapWaterIce:findIceSupport(physics, x, y, z)
    if raycastClosest == nil then return nil end
    if x == nil then
        local info = physics.netInfo
        x, y, z = localToWorld(physics.wheel.node, info.x, info.y - physics.radius, info.z)
    end
    -- Authored supports can reach one cell beyond the source ice footprint.
    if not self:mayIntersectIce(x, z, 2) then return nil end
    self.supportNode = nil
    -- Probe around the wheel's current footprint, including small suspension
    -- movement above or below the surface. Terrain and bridges occlude ice.
    raycastClosest(x, y + 0.30, z, 0, -1, 0, 0.60, "onIceSupportHit", self,
        bit32.bor(CollisionFlag.STATIC_OBJECT, CollisionFlag.TERRAIN, CollisionFlag.TERRAIN_DELTA))
    return self.supportNode
end

local function setSnowContact(physics)
    physics.contact = WheelContactType.GROUND_HEIGHT
    physics.densityType = FieldGroundType.NONE
    physics.densityBits = 0
    physics.groundDepth = 1
    physics.hasSnowContact = true
    physics.hasWaterContact = false
    physics.lastContactObjectAllowsTireTracks = false
end

function MapWaterIce:updateWheelContact(physics)
    local node
    if self.solidNodes ~= nil and next(self.solidNodes) ~= nil and physics.wheelShape ~= 0 then
        if physics.hasGroundContact then
            local hit = getWheelShapeContactObject(physics.wheel.node, physics.wheelShape)
            if self.solidNodes[hit] then node = hit end
        end
        if node == nil then
            -- The reported contact can be on the riverbed. Always query at
            -- the current wheel position, independently of the previous type.
            node = self:findIceSupport(physics)
        end
    end
    physics.__mudMapIceContact = node
    if node == nil or not physics.hasGroundContact then return end

    setSnowContact(physics)
end

function MapWaterIce:updateClientWheelContact(physics)
    physics.__mudMapIceContact = nil
    if self.solidNodes == nil or next(self.solidNodes) == nil
        or physics.contact == WheelContactType.NONE then return end
    local node = self:findIceSupport(physics)
    if node ~= nil then
        physics.__mudMapIceContact = node
        setSnowContact(physics)
    end
end

local function isMovingOnIce(vehicle)
    local root = vehicle.rootNode
    if root == nil or root == 0 then return false end
    if vehicle.isServer and getLinearVelocity ~= nil then
        local x, _, z = getLinearVelocity(root)
        return vehicle:getLastSpeed() > 0.5 and x * x + z * z > (0.5 / 3.6) ^ 2
    end
    -- Remote bodies may have no local physics velocity. Compare horizontal
    -- motion of the interpolated root once per frame for all its wheels.
    local now = g_time or 0
    local sample = vehicle.__mudIceMotion
    if sample == nil then
        sample = {}
        vehicle.__mudIceMotion = sample
    end
    if sample.time == now then return sample.moving end
    local x, _, z = getWorldTranslation(root)
    if sample.time ~= nil then
        local dx, dz = x - sample.x, z - sample.z
        local minDistance = (now - sample.time) * (0.5 / 3600)
        sample.moving = vehicle:getLastSpeed() > 0.5 and dx * dx + dz * dz > minDistance * minDistance
    end
    sample.x, sample.z, sample.time = x, z, now
    return sample.moving
end

function MapWaterIce:updateWheelEffects(effects, superFunc, dt, wetness, distance)
    local physics = effects.wheel.physics
    if self.solidNodes == nil or next(self.solidNodes) == nil or physics == nil
        or distance > WheelEffects.MAX_UPDATE_DISTANCE then
        return superFunc(effects, dt, wetness, distance)
    end
    local onIce
    if physics.vehicle.isServer then
        local node = physics.__mudMapIceContact
        onIce = physics.hasGroundContact and node ~= nil and self.solidNodes[node]
    elseif physics.contact ~= WheelContactType.NONE then
        onIce = self:findIceSupport(physics) ~= nil
    end
    if not onIce then return superFunc(effects, dt, wetness, distance) end

    local snowContact, minSpeed = physics.hasSnowContact, effects.minSpeed
    physics.hasSnowContact = true
    effects.minSpeed = isMovingOnIce(physics.vehicle) and 0 or math.huge
    superFunc(effects, dt, wetness, distance)
    physics.hasSnowContact, effects.minSpeed = snowContact, minSpeed
end

function MapWaterIce:updateWheelFriction(physics, superFunc, dt, groundWetness)
    local node = physics.__mudMapIceContact
    if node == nil or self.solidNodes == nil or not self.solidNodes[node] then
        if physics.__mudPreIceFriction ~= nil then
            physics.tireGroundFrictionCoeff = physics.__mudPreIceFriction
            physics.__mudPreIceFriction = nil
            physics.isFrictionDirty = true
        end
        return superFunc(physics, dt, groundWetness)
    end
    if physics.__mudPreIceFriction == nil then physics.__mudPreIceFriction = physics.tireGroundFrictionCoeff end
    local friction = WheelsUtil.getTireFriction(physics.tireType, WheelsUtil.GROUND_ROAD, 0, 1)
        * iceGripMultiplier
    if physics.tireGroundFrictionCoeff ~= friction then
        physics.tireGroundFrictionCoeff = friction
        physics.isFrictionDirty = true
    end
end

function MapWaterIce:updateWheelSink(physics, superFunc, dt, wetness)
    local node = physics.__mudMapIceContact
    if node == nil or self.solidNodes == nil or not self.solidNodes[node] then
        return superFunc(physics, dt, wetness)
    end
    physics.sinkTarget = 0
    physics.sink = 0
    if physics.deltaYOriginal ~= nil and physics.deltaY ~= physics.deltaYOriginal then
        physics.deltaY = physics.deltaYOriginal
        physics.isPositionDirty = true
    end
end

function MapWaterIce:traceWheel(physics)
    if not self.debugEnabled then return end
    local mission = g_currentMission
    if mission == nil then return end
    local vehicle = g_localPlayer ~= nil and g_localPlayer.getCurrentVehicle ~= nil
        and g_localPlayer:getCurrentVehicle() or mission.controlledVehicle or mission.currentVehicle
    if vehicle ~= physics.vehicle then return end
    local now = g_time or 0
    local trace = physics.__mudIceTrace
    if trace == nil or trace.session ~= self.debugSession then
        trace = {session = self.debugSession, nextAt = now, samples = 0, dirty = 0, changes = 0}
        physics.__mudIceTrace = trace
    end
    local actor = 0
    if physics.wheelShape ~= nil and physics.wheelShape ~= 0 then
        actor = getWheelShapeContactObject(physics.wheel.node, physics.wheelShape)
    end
    trace.samples = trace.samples + 1
    if physics.isPositionDirty then trace.dirty = trace.dirty + 1 end
    if trace.actor ~= nil and (trace.actor ~= actor or trace.contact ~= physics.contact) then
        trace.changes = trace.changes + 1
    end
    trace.actor, trace.contact = actor, physics.contact
    local suspension = physics.netInfo ~= nil and physics.netInfo.suspensionLength or 0
    trace.minSuspension = math.min(trace.minSuspension or suspension, suspension)
    trace.maxSuspension = math.max(trace.maxSuspension or suspension, suspension)
    if now < trace.nextAt then return end
    trace.nextAt = now + 1000
    local name = actor ~= nil and actor ~= 0 and entityExists(actor) and getName(actor) or "-"
    local group, mask = 0, 0
    if actor ~= nil and actor ~= 0 and entityExists(actor) then
        group, mask = getCollisionFilterGroup(actor), getCollisionFilterMask(actor)
    end
    Logging.info("[MapWaterIce] wheel=%s contact=%s actor=%s(%s) filter=%s/%s ice=%s ground=%s snow=%s water=%s radius=%.4f delta=%.4f sink=%.4f target=%.4f suspension=%.4f..%.4f samples=%d shapeDirtyFrames=%d contactChanges=%d",
        tostring(physics.wheel.wheelIndex), tostring(physics.contact), tostring(actor),
        name, tostring(group), tostring(mask), tostring(physics.__mudMapIceContact), tostring(physics.hasGroundContact),
        tostring(physics.hasSnowContact), tostring(physics.hasWaterContact),
        physics.radius or 0, physics.deltaY or 0, physics.sink or 0, physics.sinkTarget or 0,
        trace.minSuspension, trace.maxSuspension, trace.samples, trace.dirty, trace.changes)
    trace.samples, trace.dirty, trace.changes = 0, 0, 0
    trace.minSuspension, trace.maxSuspension = nil, nil
end

function MapWaterIce:consoleDebug()
    self.debugEnabled = not self.debugEnabled
    self.debugSession = (self.debugSession or 0) + 1
    local message = string.format("[MapWaterIce] debug=%s frozen=%s planes=%d solidSupports=%d hooks(contact/sink/trace)=%s/%s/%s",
        self.debugEnabled and "ON" or "OFF", tostring(self.frozen), #(self.planes or {}),
        self.supportTileCount or 0,
        tostring(self.contactHook ~= nil and WheelPhysics.updateContact == self.contactHook),
        tostring(self.sinkHook ~= nil and WheelPhysics.updateSink == self.sinkHook),
        tostring(self.traceHook ~= nil and WheelPhysics.postUpdate == self.traceHook))
    Logging.info("%s", message)
    return message
end

function MapWaterIce:loadMap()
    if not self.debugCommandRegistered then
        addConsoleCommand("gsMudIceDebug", "Toggle wheel and suspension diagnostics for map ice", "consoleDebug", self)
        self.debugCommandRegistered = true
    end
    if WheelPhysics == nil or WheelPhysics.updateContact == nil
        or WheelPhysics.updateFriction == nil or getWheelShapeContactObject == nil then return end
    if self.contactHook == nil then
        self.originalContact = WheelPhysics.updateContact
        self.contactHook = Utils.appendedFunction(self.originalContact, function(physics)
            self:updateWheelContact(physics)
        end)
        WheelPhysics.updateContact = self.contactHook
    end
    if self.frictionHook == nil then
        self.originalFriction = WheelPhysics.updateFriction
        self.frictionHook = Utils.overwrittenFunction(self.originalFriction, function(physics, superFunc, dt, groundWetness)
            self:updateWheelFriction(physics, superFunc, dt, groundWetness)
        end)
        WheelPhysics.updateFriction = self.frictionHook
    end
    if self.sinkHook == nil and WheelPhysics.updateSink ~= nil then
        self.originalSink = WheelPhysics.updateSink
        self.sinkHook = Utils.overwrittenFunction(self.originalSink, function(physics, superFunc, ...)
            self:updateWheelSink(physics, superFunc, ...)
        end)
        WheelPhysics.updateSink = self.sinkHook
    end
    if self.traceHook == nil and WheelPhysics.postUpdate ~= nil then
        self.originalPostUpdate = WheelPhysics.postUpdate
        self.traceHook = Utils.prependedFunction(self.originalPostUpdate, function(physics)
            self:traceWheel(physics)
        end)
        WheelPhysics.postUpdate = self.traceHook
    end
    if self.clientContactHook == nil and WheelPhysics.updateContactClient ~= nil then
        self.originalClientContact = WheelPhysics.updateContactClient
        self.clientContactHook = Utils.appendedFunction(self.originalClientContact, function(physics)
            self:updateClientWheelContact(physics)
        end)
        WheelPhysics.updateContactClient = self.clientContactHook
    end
    if self.effectsHook == nil and WheelEffects ~= nil and WheelEffects.updateTick ~= nil then
        self.originalEffects = WheelEffects.updateTick
        self.effectsHook = Utils.overwrittenFunction(self.originalEffects, function(effects, superFunc, ...)
            self:updateWheelEffects(effects, superFunc, ...)
        end)
        WheelEffects.updateTick = self.effectsHook
    end
end

function MapWaterIce:scan(node, isClient)
    if getHasClassId(node, ClassIds.SHAPE) then
        local solid = CollisionFlag.getHasGroupFlagSet(node, CollisionFlag.WATER)
            and getRigidBodyType(node) == RigidBodyType.STATIC
        local visual = isClient and not getIsNonRenderable(node) and (solid or isWaterVisual(node))
        if solid or visual then
            self.planes[#self.planes + 1] = {node = node, solid = solid, visual = visual}
        end
    end
    for i = 0, getNumOfChildren(node) - 1 do
        self:scan(getChildAt(node, i), isClient)
    end
end

function MapWaterIce:freeze(plane, iceMaterial, simulation)
    local node = plane.node
    if not entityExists(node) or plane.iceNode ~= nil then return true end
    local ice = clone(node, false, false, false)
    if ice == nil or ice == 0 then
        if not plane.cloneFailed then Logging.warning("[MapWaterIce] Cannot create ice mesh for water node %d", node) end
        plane.cloneFailed = true
        return false
    end
    removeFromPhysics(ice)
    link(getParent(node), ice)
    local x, y, z = getWorldTranslation(node)
    setWorldTranslation(ice, x, y + iceSurfaceOffset, z)
    setRigidBodyType(ice, plane.solid and RigidBodyType.STATIC or RigidBodyType.NONE)
    -- Use the engine's full static-object acceptance mask, including DEFAULT
    -- query interactions, instead of a whitelist of dynamic body categories.
    setCollisionFilter(ice, plane.solid and CollisionFlag.STATIC_OBJECT or 0,
        plane.solid and CollisionPreset.STATIC_OBJECT.mask or 0)
    if plane.visual then
        for slot = 0, getNumOfMaterials(ice) - 1 do setMaterial(ice, iceMaterial, slot) end
    end
    plane.visibility = getVisibility(node)
    setVisibility(ice, plane.visibility)
    plane.iceNode = ice
    if plane.solid then
        self.solidNodes[ice] = true
        self.iceBounds = self.iceBounds or {}
        self.iceBounds[ice] = {}
        self.supportRefreshAt, self.supportOrigins = 0, nil
        addToPhysics(ice)
        plane.group, plane.mask = getCollisionFilterGroup(node), getCollisionFilterMask(node)
        removeFromPhysics(node)
        setCollisionFilter(node, 0, 0)
    end
    setVisibility(node, false)
    if simulation ~= nil then
        plane.wavePlane = simulation.waterPlanes ~= nil and simulation.waterPlanes[node] == true
        plane.waveArea = simulation.areaGeometries ~= nil and simulation.areaGeometries[node] == true
        if plane.waveArea then simulation:removeAreaGeometry(node) end
        if plane.wavePlane then simulation:removeWaterPlane(node) end
    end
    return true
end

function MapWaterIce:thaw(simulation)
    if self.clearSolidSupports ~= nil then self:clearSolidSupports() end
    for _, plane in ipairs(self.planes) do
        local node = plane.node
        local ice = plane.iceNode
        if ice ~= nil and entityExists(ice) then
            removeFromPhysics(ice)
            delete(ice)
        end
        if ice ~= nil and entityExists(node) then
            if plane.group ~= nil then
                setCollisionFilter(node, plane.group, plane.mask)
                addToPhysics(node)
            end
            setVisibility(node, plane.visibility)
            if simulation ~= nil then
                if plane.wavePlane then simulation:addWaterPlane(node) end
                if plane.waveArea then simulation:addAreaGeometry(node) end
            end
        end
        plane.group, plane.mask, plane.iceNode, plane.visibility = nil, nil, nil, nil
        plane.wavePlane, plane.waveArea = nil, nil
    end
    self.solidNodes = {}
    self.iceBounds = nil
    self.failedPlanes, self.freezeRetryAt = nil, nil
end

function MapWaterIce:freezePlane(plane, simulation)
    if self:freeze(plane, self.material, simulation) then return end
    self.failedPlanes = self.failedPlanes or {}
    self.failedPlanes[plane] = true
    self.freezeRetryAt = (g_time or 0) + 2000
end

function MapWaterIce:update()
    local mission = g_currentMission
    if mission == nil or mission.environment == nil or mission.isLoadingMap or mission.maps == nil then return end
    local freezingEnabled = LocalPuddleSystem == nil or LocalPuddleSystem.waterFreezingEnabled ~= false
    local temperature = 0
    if freezingEnabled then
        local weather = mission.environment.weather
        if weather == nil or weather.getCurrentTemperature == nil then return end
        temperature = weather:getCurrentTemperature()
        if type(temperature) ~= "number" or temperature ~= temperature or math.abs(temperature) == math.huge then return end
    end
    if temperature >= 0 then
        if self.frozen then self:thaw(mission.shallowWaterSimulation);self.frozen = false end
        return
    end

    self.planes = self.planes or {}
    self.solidNodes = self.solidNodes or {}
    local scanned = self.scannedRoots or 0
    if self.frozen and scanned == #mission.maps then
        if self.failedPlanes ~= nil and (g_time or 0) >= self.freezeRetryAt then
            local failed = self.failedPlanes
            self.failedPlanes, self.freezeRetryAt = nil, nil
            for plane in pairs(failed) do self:freezePlane(plane, mission.shallowWaterSimulation) end
        end
        if self.updateSolidSupports ~= nil then self:updateSolidSupports() end
        return
    end
    local isClient = g_dedicatedServer == nil and mission:getIsClient()
    if isClient then self:loadMaterial() end
    if isClient and self.material == nil then return end
    local first = self.frozen and #self.planes + 1 or 1
    for i = scanned + 1, #mission.maps do self:scan(mission.maps[i], isClient) end
    self.scannedRoots = #mission.maps
    for i = first, #self.planes do
        self:freezePlane(self.planes[i], mission.shallowWaterSimulation)
    end
    self.frozen = true
    if self.updateSolidSupports ~= nil then self:updateSolidSupports() end
end

function MapWaterIce:deleteMap()
    if self.debugCommandRegistered then removeConsoleCommand("gsMudIceDebug") end
    self.debugCommandRegistered, self.debugEnabled = nil, nil
    -- The mission has already deleted the wave simulation at this point.
    if self.frozen then self:thaw(nil) end
    if self.supportHolder ~= nil then
        if self.supportTemplate ~= nil then removeFromPhysics(self.supportTemplate) end
        delete(self.supportHolder)
    end
    self.supportHolder, self.supportTemplate, self.supportUnavailable = nil, nil, nil
    if self.materialHolder ~= nil then delete(self.materialHolder) end
    self.planes, self.scannedRoots, self.frozen, self.solidNodes = nil, nil, nil, nil
    self.iceBounds = nil
    self.materialHolder, self.material, self.maskHeight, self.materialRetryAt = nil, nil, nil, nil
    if self.contactHook ~= nil and WheelPhysics.updateContact == self.contactHook then
        WheelPhysics.updateContact = self.originalContact
        self.originalContact, self.contactHook = nil, nil
    end
    if self.frictionHook ~= nil and WheelPhysics.updateFriction == self.frictionHook then
        WheelPhysics.updateFriction = self.originalFriction
        self.originalFriction, self.frictionHook = nil, nil
    end
    if self.clientContactHook ~= nil and WheelPhysics.updateContactClient == self.clientContactHook then
        WheelPhysics.updateContactClient = self.originalClientContact
        self.originalClientContact, self.clientContactHook = nil, nil
    end
    if self.effectsHook ~= nil and WheelEffects.updateTick == self.effectsHook then
        WheelEffects.updateTick = self.originalEffects
        self.originalEffects, self.effectsHook = nil, nil
    end
    if self.sinkHook ~= nil and WheelPhysics.updateSink == self.sinkHook then
        WheelPhysics.updateSink = self.originalSink
        self.originalSink, self.sinkHook = nil, nil
    end
    if self.traceHook ~= nil and WheelPhysics.postUpdate == self.traceHook then
        WheelPhysics.postUpdate = self.originalPostUpdate
        self.originalPostUpdate, self.traceHook = nil, nil
    end
end

addModEventListener(MapWaterIce)
