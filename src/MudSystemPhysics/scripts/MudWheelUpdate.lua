MudWheelUpdate = {}
local update = MudWheelUpdate

-- Only read shared samples inside our server hook. The aggregate can sample
-- other wheels before their own stock update refreshes their contact.
function update:getSample(wheel)
    if self.vehicle == nil or wheel == nil or wheel.physics == nil
        or wheel.physics.vehicle ~= self.vehicle then
        return nil
    end
    local sample = wheel.__mudServerSample
    if sample == nil then
        sample = {}
        wheel.__mudServerSample = sample
    end
    if sample.time ~= self.time then
        sample.time = self.time
        sample.hasShapeContact = nil
        sample.fieldContact = nil
        sample.fieldMud = nil
        sample.brushMud = nil
        sample.fieldWetness = nil
        sample.fieldProfile = nil
        sample.wetProfile = nil
    end
    return sample
end

function update.hasShapeContact(wheel, physics)
    if physics.__wrEmpty then return false end
    if getWheelShapeContactPoint == nil or wheel.node == nil
        or physics.wheelShapeCreated ~= true or physics.wheelShape == nil
        or physics.wheelShape == 0 then
        return true
    end
    local sample = update:getSample(wheel)
    if sample ~= nil and sample.hasShapeContact ~= nil
        and sample.shape == physics.wheelShape and sample.node == wheel.node then
        return sample.hasShapeContact
    end
    local found = getWheelShapeContactPoint(wheel.node, physics.wheelShape) ~= nil
    if sample ~= nil then
        sample.hasShapeContact, sample.shape, sample.node = found, physics.wheelShape, wheel.node
    end
    return found
end

function update.requestRadius(physics, epsilon)
    if update.radiusWheel == physics then
        update.radiusEpsilon = epsilon
    elseif _G.__MudRadiusCombiner ~= nil and _G.__MudRadiusCombiner.apply ~= nil then
        _G.__MudRadiusCombiner.apply(physics, epsilon)
    end
end

function update.flushRadius()
    local epsilon = update.radiusEpsilon
    if epsilon ~= nil then
        update.radiusEpsilon = nil
        _G.__MudRadiusCombiner.apply(update.radiusWheel, epsilon)
    end
end

function update.install()
    if WheelPhysics == nil or WheelPhysics.serverUpdate == nil
        or update.hookClass == WheelPhysics then return end
    update.hookClass = WheelPhysics
    WheelPhysics.serverUpdate = Utils.overwrittenFunction(WheelPhysics.serverUpdate,
        function(physics, superFunc, dt, currentUpdateIndex, groundWetness)
            superFunc(physics, dt, currentUpdateIndex, groundWetness)
            local vehicle, wheel = physics.vehicle, physics.wheel
            if vehicle == nil or wheel == nil then return end
            local peer = MudAliveTerrainBridge and MudAliveTerrainBridge.peer
            if peer and peer.active() and vehicle.rmdState and (vehicle.rmdState.recoveryTimer or 0) > 0 then
                return
            end
            local oldVehicle, oldTime = update.vehicle, update.time
            local oldWheel, oldEpsilon = update.radiusWheel, update.radiusEpsilon
            update.vehicle, update.time = vehicle, g_time or 0
            local sample = wheel.__mudServerSample
            if sample ~= nil then sample.time = nil end
            update.radiusWheel, update.radiusEpsilon = nil, nil
            local originalRadius = physics.radiusOriginal
            -- The field model can fall back to the current radius without a
            -- stock original. Keep immediate writes in that case.
            if update.brush ~= nil and update.field ~= nil and _G.__MudRadiusCombiner ~= nil
                and _G.__MudRadiusCombiner.apply ~= nil and type(originalRadius) == "number"
                and originalRadius > 0.05 and (physics.radius or 0) <= originalRadius
                and vehicle.isServer and vehicle.isAddedToPhysics
                and (MudPhysics.freezeRadiusEps or 0.0015)
                    == (FieldGroundMudPhysics.freezeRadiusEps or 0.0015) then
                update.radiusWheel = physics
            end
            if update.brush ~= nil then update.brush(physics, dt, groundWetness) end
            if update.field ~= nil then update.field(physics, dt, groundWetness) end
            update.flushRadius()
            update.vehicle, update.time = oldVehicle, oldTime
            update.radiusWheel, update.radiusEpsilon = oldWheel, oldEpsilon
        end)
end

function update.collect(vehicle, brush, field, collectWater)
    local wheels = vehicle.spec_wheels ~= nil and vehicle.spec_wheels.wheels or nil
    local brushMud, brushSlip, brushCount, water = 0, 0, 0, false
    local fieldMud, fieldSlip, fieldCount, groundedCount = 0, 0, 0, 0
    local bestMud, bestGT, bestProfile = 0, nil, nil
    if wheels ~= nil then
        for _, wheel in ipairs(wheels) do
            local physics = wheel.physics
            local slip = physics ~= nil and physics.netInfo ~= nil and physics.netInfo.slip or 0
            if brush ~= nil then
                local hasContact = brush.hasWheelGroundContact == nil or brush:hasWheelGroundContact(wheel)
                local x, _, z = brush:getWheelContactPos(wheel)
                local inWater = brush.waterActsAsMud and ((collectWater and not water)
                    or (hasContact and x ~= nil)) and brush:isWheelInWater(wheel) or false
                if collectWater and inWater then water = true end
                if hasContact and x ~= nil then
                    local mud = brush:getServerWheelMud(wheel, x, z)
                    if inWater then
                        mud = math.max(mud or 0, brush.waterMudFactor or 1)
                    end
                    brushMud, brushSlip, brushCount = brushMud + mud, brushSlip + slip, brushCount + 1
                end
            end
            if field ~= nil then
                local terrain, contact, mud, gt, profile = field:getWheelAggregateInput(wheel)
                if terrain then groundedCount = groundedCount + 1 end
                if contact and profile ~= nil then
                    fieldMud, fieldSlip, fieldCount = fieldMud + mud, fieldSlip + slip, fieldCount + 1
                    if mud > bestMud then bestMud, bestGT, bestProfile = mud, gt, profile end
                end
            end
        end
    end
    if brushCount > 0 then brushMud, brushSlip = brushMud / brushCount, brushSlip / brushCount end
    local share = 0
    if fieldCount > 0 then
        fieldMud, fieldSlip = fieldMud / fieldCount, fieldSlip / fieldCount
        share = fieldCount / math.max(fieldCount, groundedCount)
    end
    return brushMud, brushSlip, water, fieldMud, fieldSlip, bestGT, bestProfile, share
end
