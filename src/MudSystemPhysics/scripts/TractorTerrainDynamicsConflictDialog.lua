-- Standalone startup notice. Both mods share the mission flag when installed together.
local warning = {}
local queue = MudSystemDialogQueue

local function isLoaded(mission, name)
    if g_modIsLoaded ~= nil and g_modIsLoaded[name] then return true end
    local info = mission.missionDynamicInfo or (g_mpLoadingScreen ~= nil and g_mpLoadingScreen.missionDynamicInfo)
    for _, mod in pairs(info and info.mods or {}) do
        if mod.modName == name then return true end
    end
    return false
end

local function loadedEnvironmentMatches(matches)
    local meta = getmetatable(_G)
    local root = type(meta) == "table" and type(meta.__index) == "table" and meta.__index or _G
    for name, active in pairs(g_modIsLoaded or {}) do
        if active then
            local env = rawget(root, name)
            if type(env) ~= "table" and g_modManager ~= nil and g_modManager.getModByName ~= nil then
                local mod = g_modManager:getModByName(name)
                env = mod and (mod.env or mod.environment)
            end
            if type(env) == "table" and matches(env, name) then return true end
        end
    end
    return false
end

local function hasTerrainDynamics(env)
    local spec = rawget(env, "TractorTerrainDynamics")
    local sink = rawget(env, "TTD_WheelSinkSystem")
    return type(spec) == "table" and type(rawget(spec, "getTTDDataForHUD")) == "function"
        and type(sink) == "table" and type(sink.calculateWheelSink) == "function"
end

local function enqueueNotice(id, priority, key, fallback, informational)
    return queue:enqueue(id, priority, function(onComplete)
        local message = g_i18n ~= nil and g_i18n:hasText(key) and g_i18n:getText(key) or fallback
        return queue:showNotice(id, message, onComplete, informational)
    end)
end

local function hasRealMud(env)
    local physics = rawget(env, "realmudSystem_physics")
    return type(physics) == "table" and type(rawget(physics, "updateWheelSink")) == "function"
        and type(rawget(physics, "updateWheelFriction")) == "function"
end

local function hasDeepMudRuts(env)
    local ruts = rawget(env, "DeepMudRuts")
    return type(ruts) == "table" and type(rawget(ruts, "applyToWheelPhysics")) == "function"
        and type(rawget(ruts, "onWheelPhysicsFinalize")) == "function"
end

local function hasAliveTerrain(env)
    local physics = rawget(env, "MudWheelPhysics")
    return type(rawget(env, "RealisticMudDeformation")) == "table"
        and type(physics) == "table"
        and type(rawget(physics, "onWheelPhysicsUpdateTireFriction")) == "function"
        and type(rawget(physics, "onWheelPhysicsServerUpdate")) == "function"
end

local mudConflicts = {
    {
        name = "FS25_AliveTerrain", legacyName = "FS25_RealisticMudDeformation",
        id = "bmpAliveTerrainConflict", matches = hasAliveTerrain,
        key = "bmp_alive_terrain_conflict",
        single = "Alive Terrain (Realistic Mud Deformation) conflicts with Mud System Physics. Both mods change wheel sink and traction. Disable one of the mods and reload the savegame.",
        both = "Alive Terrain (Realistic Mud Deformation) conflicts with Mud System Physics and may also affect tire pressure in Wheel Replacement. Disable Alive Terrain and reload the savegame."
    },
    {
        name = "FS25_Realmud", id = "bmpRealMudConflict", matches = hasRealMud,
        key = "bmp_realmud_conflict",
        single = "Real Mud is incompatible with Mud System Physics. The mods change the same wheel radius and traction values. Disable one of the mods and reload the savegame.",
        both = "Real Mud is incompatible with Mud System Physics and Wheel Replacement. The mods change the same wheel radius and traction values. Disable Real Mud or disable both of the other mods, then reload the savegame."
    },
    {
        name = "FS25_DeepMudRuts", id = "bmpDeepMudRutsConflict", matches = hasDeepMudRuts,
        key = "bmp_deep_mud_ruts_conflict",
        single = "Deep Mud Ruts is incompatible with Mud System Physics. Deep Mud Ruts changes terrain deformation used by the mud and water-filled rut simulation. Disable one of the mods and reload the savegame.",
        both = "Deep Mud Ruts is incompatible with Mud System Physics and Wheel Replacement. The mods can affect rut depth and how water fills the ruts. Disable Deep Mud Ruts or disable both of the other mods, then reload the savegame."
    }
}

local function enqueueMudConflicts(mission)
    local together = isLoaded(mission, "FS25_wheel_replacement")
    for _, conflict in ipairs(mudConflicts) do
        local linked = conflict.id == "bmpAliveTerrainConflict" and MudAliveTerrainBridge
            and MudAliveTerrainBridge.peer
        if not linked and not mission[conflict.id]
            and (isLoaded(mission, conflict.name)
                or (conflict.legacyName and isLoaded(mission, conflict.legacyName))
                or loadedEnvironmentMatches(conflict.matches)) then
            local key = conflict.key .. (together and "_both" or "_single")
            local message = together and conflict.both or conflict.single
            if enqueueNotice(conflict.id, 96, key, message) then
                mission[conflict.id] = true
            end
        end
    end
end

function warning:loadMap()
    local mission = g_currentMission
    if g_dedicatedServer ~= nil or g_gui == nil or mission == nil or not mission:getIsClient() then return end

    if not mission.__bmpTerrainDynamicsConflictQueued
        and (isLoaded(mission, "FS25_TractorTerrainDynamics") or loadedEnvironmentMatches(hasTerrainDynamics)) then
        local together = isLoaded(mission, "FS25_wheel_replacement")
        local key = together and "bmp_ttd_conflict_both" or "bmp_ttd_conflict_single"
        local message = together and "Tractor Terrain Dynamics is incompatible with Mud System Physics and Wheel Replacement. The mods overlap in wheel radius and traction. Disable Tractor Terrain Dynamics or disable both of the other mods, then reload the savegame." or "Tractor Terrain Dynamics is incompatible with Mud System Physics. Both mods change wheel sink and traction. Disable one of the mods and reload the savegame."
        if enqueueNotice("bmpTractorTerrainDynamicsConflict", 96, key, message) then
            mission.__bmpTerrainDynamicsConflictQueued = true
        end
    end
    if MudAliveTerrainBridge and MudAliveTerrainBridge.peer and not mission.bmpAliveTerrainBridgeNotice then
        mission.bmpAliveTerrainBridgeNotice = enqueueNotice("bmpAliveTerrainBridgeNotice", 96,
            "bmp_alive_terrain_bridge",
            "The Alive Terrain compatibility bridge is active. Mud System Physics controls wheel sink and traction. Alive Terrain handles terrain deformation, towing and recovery.", true)
    end
    enqueueMudConflicts(mission)
end

addModEventListener(warning)
