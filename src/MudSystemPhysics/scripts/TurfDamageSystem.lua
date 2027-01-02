-- Terrain grass only. Runtime handles stay here, never in savegames/events.
TurfDamageSystem = {
    enabled = true,
    sampleIntervalMs = 150,
    spinSlipMin = 0.45,
    spinSeconds = 2.5,
    turnAngleMin = math.rad(28),
    turnSpeedMinKph = 8,
    turnSeconds = 0.65,
    burstDurationMs = 200
}

function TurfDamageSystem:resetState()
    self.wheels = setmetatable({}, {__mode = "k"})
    self.bursts = setmetatable({}, {__mode = "k"})
    self.maps = nil
end

function TurfDamageSystem:getMaps()
    if self.maps ~= nil then return self.maps end
    local mission = g_currentMission
    if mission == nil or mission.fieldGroundSystem == nil
        or g_fruitTypeManager == nil or FruitType == nil then return nil end
    local id, first, count = mission.fieldGroundSystem:getDensityMapData(FieldDensityMap.GROUND_TYPE)
    local maps = {
        ground = DensityMapModifier.new(id, first, count, g_terrainNode),
        none = DensityMapFilter.new(id, first, count),
        cultivated = DensityMapFilter.new(id, first, count),
        grass = {},
        soilValue = FieldGroundType.getValueByType(FieldGroundType.CULTIVATED)
    }
    maps.none:setValueCompareParams(DensityValueCompareType.EQUAL, FieldGroundType.getValueByType(FieldGroundType.NONE))
    maps.cultivated:setValueCompareParams(DensityValueCompareType.EQUAL, maps.soilValue)
    local seen = {}
    for _, name in ipairs({"GRASS", "MEADOW"}) do
        local index = FruitType[name]
        local desc = index ~= nil and g_fruitTypeManager:getFruitTypeByIndex(index) or nil
        if desc ~= nil and desc.terrainDataPlaneId ~= nil and desc.terrainDataPlaneId ~= 0
            and not seen[desc.terrainDataPlaneId] then
            seen[desc.terrainDataPlaneId] = true
            local modifier = DensityMapModifier.new(desc.terrainDataPlaneId, desc.startStateChannel, desc.numStateChannels, g_terrainNode)
            modifier:setNewTypeIndexMode(DensityIndexCompareMode.ZERO)
            local filter = DensityMapFilter.new(desc.terrainDataPlaneId, desc.startStateChannel, desc.numStateChannels)
            filter:setValueCompareParams(DensityValueCompareType.GREATER, 0)
            maps.grass[#maps.grass + 1] = {modifier = modifier, filter = filter}
        end
    end
    self.maps = maps
    return maps
end

-- Reject the whole footprint at a field edge, including single density pixels.
function TurfDamageSystem:prepareArea(x0, z0, x1, z1, x2, z2)
    local maps = self:getMaps()
    if maps == nil then return nil end
    maps.ground:setParallelogramWorldCoords(x0, z0, x1, z1, x2, z2, DensityCoordType.POINT_POINT_POINT)
    local _, nonePixels, total = maps.ground:executeGet(maps.none)
    if total == nil or total <= 0 or nonePixels ~= total then return nil end
    local hasGrass = false
    for _, grass in ipairs(maps.grass) do
        grass.modifier:setParallelogramWorldCoords(x0, z0, x1, z1, x2, z2, DensityCoordType.POINT_POINT_POINT)
        local _, pixels = grass.modifier:executeGet(grass.filter)
        hasGrass = hasGrass or (pixels ~= nil and pixels > 0)
    end
    return hasGrass and maps or nil
end

function TurfDamageSystem:applyArea(x0, z0, x1, z1, x2, z2)
    local maps = self:prepareArea(x0, z0, x1, z1, x2, z2)
    if maps == nil then return false end
    local growth = g_currentMission.growthSystem
    if growth ~= nil then growth:setIgnoreDensityChanges(true) end
    -- Only pixels with actual grass become soil. The preflight excludes fields,
    -- so the cultivated filter below cannot remove grass from an existing field.
    for _, grass in ipairs(maps.grass) do
        maps.ground:executeSet(maps.soilValue, maps.none, grass.filter)
        grass.modifier:executeSet(0, maps.cultivated, grass.filter)
    end
    if growth ~= nil then growth:setIgnoreDensityChanges(false) end
    return true
end

function TurfDamageSystem:canAccessArea(vehicle, x0, z0, x1, z1, x2, z2)
    if g_farmlandManager == nil or vehicle.getActiveFarm == nil then return false end
    local farm = vehicle:getActiveFarm()
    return g_farmlandManager:getCanAccessLandAtWorldPosition(farm, x0, z0)
        and g_farmlandManager:getCanAccessLandAtWorldPosition(farm, x1, z1)
        and g_farmlandManager:getCanAccessLandAtWorldPosition(farm, x2, z2)
        and g_farmlandManager:getCanAccessLandAtWorldPosition(farm, x1 + x2 - x0, z1 + z2 - z0)
end

function TurfDamageSystem:showBurst(vehicle, wheelIndex)
    if g_dedicatedServer ~= nil or g_client == nil or vehicle == nil
        or vehicle.__mudSystemDeleting or vehicle.spec_wheels == nil then return end
    local wheel = vehicle.spec_wheels.wheels ~= nil and vehicle.spec_wheels.wheels[wheelIndex or 0] or nil
    local wp = wheel ~= nil and wheel.physics or nil
    if wp == nil then return end
    local field = FieldGroundMudPhysics
    if field == nil or not field.enabled or not field.extraParticlesEnable then return end
    local x, y, z = field:getWheelContactPos(wheel)
    if x == nil then return end
    field:applyNetworkExtraParticles(vehicle, wheelIndex, true, x, y, z, true)
    local untilMs = (g_time or 0) + self.burstDurationMs
    wp.__fgExtraPSNetUntil = untilMs
    self.bursts[wp] = {vehicle = vehicle, index = wheelIndex, untilMs = untilMs}
end

function TurfDamageSystem:update(dt)
    for wp, burst in pairs(self.bursts) do
        if (g_time or 0) >= burst.untilMs or not self.enabled or burst.vehicle.__mudSystemDeleting then
            self.bursts[wp] = nil
            -- A newer mud event owns the emitter if it changed this deadline.
            if not burst.vehicle.__mudSystemDeleting and wp.__fgExtraPSNetUntil == burst.untilMs then
                FieldGroundMudPhysics:applyNetworkExtraParticles(burst.vehicle, burst.index, false, 0, 0, 0, false)
                wp.__fgExtraPSNetUntil = nil
            end
        end
    end
end

function TurfDamageSystem:updateWheel(wp, dt)
    if g_server == nil then return end
    local field = FieldGroundMudPhysics
    local vehicle = wp.vehicle
    if not self.enabled or field == nil or not field.enabled or vehicle == nil
        or vehicle.__mudSystemDeleting or not vehicle.isActive or wp.wheel == nil
        or wp.wheelShape == nil or wp.wheelShape == 0
        or wp.contact ~= WheelContactType.GROUND or wp.hasSnowContact then
        self.wheels[wp] = nil
        return
    end
    local slip = math.abs(wp.netInfo ~= nil and wp.netInfo.slip or 0)
    local speed = math.abs(vehicle.lastSpeedReal or vehicle.lastSpeed or 0) * 3600
    local spinning = slip >= self.spinSlipMin
        and math.abs(wp.netInfo ~= nil and wp.netInfo.lastSpeedSmoothed or 0) * 3600 >= 1
    local turning = math.abs(wp.steeringAngle or 0) >= self.turnAngleMin and speed >= self.turnSpeedMinKph
    if not spinning and not turning then
        local state = self.wheels[wp]
        if state ~= nil then state.spin, state.turn, state.elapsed = 0, 0, 0 end
        return
    end
    if field:isInShopPreview(vehicle) or field:isVehicleResetting(vehicle)
        or field:isHardWinterFrozen() then
        self.wheels[wp] = nil
        return
    end
    local state = self.wheels[wp]
    if state == nil then
        state = {elapsed = 0, spin = 0, turn = 0}
        self.wheels[wp] = state
    end
    -- Cap a delayed tick; pauses/lag must not tear a fresh patch instantly.
    local seconds = math.min(math.max(dt or 0, 0), 100) * 0.001
    state.elapsed = state.elapsed + seconds * 1000
    state.spin = spinning and state.spin + seconds or 0
    state.turn = turning and state.turn + seconds or 0
    if state.elapsed < self.sampleIntervalMs then return end
    state.elapsed = 0
    local x, _, z = field:getWheelContactPos(wp.wheel)
    if x == nil then state.spin, state.turn = 0, 0; return end
    if state.x ~= nil and (x - state.x)^2 + (z - state.z)^2 > 2.25 then
        state.spin = 0
    end
    state.x, state.z = x, z
    local x0, z0, x1, z1, x2, z2 = field:getWheelDestructionParallelogram(wp.wheel)
    if x0 == nil or not self:canAccessArea(vehicle, x0, z0, x1, z1, x2, z2)
        or self:prepareArea(x0, z0, x1, z1, x2, z2) == nil then
        state.spin, state.turn = 0, 0
        return
    end
    if state.spin < self.spinSeconds and state.turn < self.turnSeconds then return end
    state.spin, state.turn = 0, 0
    if not self:applyArea(x0, z0, x1, z1, x2, z2) then return end
    local wheelIndex = nil
    for i, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if wheel == wp.wheel then wheelIndex = i; break end
    end
    self:showBurst(vehicle, wheelIndex)
    g_server:broadcastEvent(TurfDamageEvent.new(x0, z0, x1, z1, x2, z2, vehicle, wheelIndex))
end

function TurfDamageSystem:loadMap()
    self:resetState()
    if self.wrapper ~= nil or WheelPhysics == nil or WheelPhysics.serverUpdate == nil then return end
    self.original = WheelPhysics.serverUpdate
    self.wrapper = Utils.appendedFunction(self.original, function(wp, dt)
        TurfDamageSystem:updateWheel(wp, dt)
    end)
    WheelPhysics.serverUpdate = self.wrapper
end

function TurfDamageSystem:deleteMap()
    if WheelPhysics ~= nil and WheelPhysics.serverUpdate == self.wrapper then
        WheelPhysics.serverUpdate = self.original
        self.wrapper, self.original = nil, nil
    end
    self:resetState()
end

TurfDamageSystem:resetState()
addModEventListener(TurfDamageSystem)
