-- Author: U_BMP
-- Smooth wheel contamination addon for the standard FS25 Washable/Wheels system.
-- Extends dirt pickup and field tint through the standard wheel callbacks.
-- Washable owns the shader updates and network stream.

WheelDirtAddon = {}

-- Internal calibration. These are deliberately not player settings: extreme values
-- can make Washable dirty flags noisy or bring back abrupt visual transitions.
WheelDirtAddon.sampleIntervalMs = 250
WheelDirtAddon.contactEnterSec = 0.70
WheelDirtAddon.contactExitSec = 1.45
WheelDirtAddon.tireBuildMinSec = 4.5
WheelDirtAddon.tireBuildMaxSec = 10.0
WheelDirtAddon.tireCleanMinSec = 12.0
WheelDirtAddon.tireCleanMaxSec = 26.0
WheelDirtAddon.waterCleanSec = 3.5
-- Mesh response is measured in wheel revolutions, not vehicle travel time.
-- These are game calibrations, not laboratory soil-water percentages.
WheelDirtAddon.meshBuildRevolutions = 6.0 -- one exponential time constant
WheelDirtAddon.meshWetFieldBuildRevolutions = 0.35
WheelDirtAddon.meshCleanRevolutions = 7.0 -- about 16 turns to remove 90%
WheelDirtAddon.meshDryFieldCleanRevolutions = 21.0
WheelDirtAddon.meshWetnessStart = 0.10
WheelDirtAddon.meshWetnessPeak = 0.50
WheelDirtAddon.meshSaturationLoss = 0.22
-- Below this moisture level normal field/soil contact is dry. In that case the
-- stock Wheels callbacks must remain authoritative so ordinary dust keeps
-- accumulating with play time just like it does without the mod.
WheelDirtAddon.customWetnessMin = 0.10
local function wdaClamp(value, minValue, maxValue)
    value = tonumber(value) or 0
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

local function wdaLerp(a, b, t)
    return a + (b - a) * wdaClamp(t, 0, 1)
end

local function wdaSmoothstep(edge0, edge1, value)
    if edge0 == edge1 then
        return value >= edge1 and 1 or 0
    end
    local t = wdaClamp((value - edge0) / (edge1 - edge0), 0, 1)
    return t * t * (3 - 2 * t)
end

local function wdaExpApproach(current, target, dtS, timeConstant)
    timeConstant = math.max(0.05, tonumber(timeConstant) or 1)
    local alpha = 1 - math.exp(-math.max(0, dtS or 0) / timeConstant)
    return current + (target - current) * alpha
end

local function wdaGetTimeMs()
    if g_currentMission ~= nil and g_currentMission.time ~= nil then
        return g_currentMission.time
    end
    return g_time or 0
end

local function wdaGetSpeedKph(vehicle)
    if vehicle == nil then return 0 end

    local speed = tonumber(vehicle.lastSpeed)
    if speed == nil and vehicle.getLastSpeed ~= nil then
        local ok, value = pcall(vehicle.getLastSpeed, vehicle)
        if ok then speed = tonumber(value) end
    end

    return math.abs(speed or 0) * 3600
end

local function wdaGetWheelPosition(wheel)
    if wheel == nil then return nil, nil, nil end

    if FieldGroundMudPhysics ~= nil and FieldGroundMudPhysics.getWheelContactPos ~= nil then
        local x, y, z = FieldGroundMudPhysics:getWheelContactPos(wheel)
        if x ~= nil then return x, y, z end
    end

    if MudPhysics ~= nil and MudPhysics.getWheelContactPos ~= nil then
        return MudPhysics:getWheelContactPos(wheel)
    end

    local node = wheel.repr or wheel.node or wheel.wheelNode or wheel.driveNode
    if node == nil or node == 0 or getWorldTranslation == nil then
        return nil, nil, nil
    end
    return getWorldTranslation(node)
end

local function wdaHasContact(wheel)
    local physics = wheel ~= nil and wheel.physics or nil
    if physics == nil then return false end

    if physics.hasWaterContact == true
        or (physics.netInfo ~= nil and physics.netInfo.hasWaterContact == true) then
        return true
    end

    local noneContact = WheelContactType ~= nil and WheelContactType.NONE or nil
    if noneContact ~= nil and physics.contact == noneContact then
        return false
    end
    -- Match the stock Wheels callback: a non-NONE contact is authoritative.
    if physics.contact ~= nil then return true end
    if physics.hasGroundContact ~= nil then return physics.hasGroundContact == true end
    if physics.netInfo ~= nil and physics.netInfo.hasGroundContact ~= nil then
        return physics.netInfo.hasGroundContact == true
    end
    return physics.contact ~= nil
end

local function wdaIsWaterContact(wheel)
    local physics = wheel ~= nil and wheel.physics or nil
    if physics == nil then return false end
    return physics.hasWaterContact == true
        or (physics.netInfo ~= nil and physics.netInfo.hasWaterContact == true)
end

local function wdaGetWeather()
    local environment = g_currentMission ~= nil and g_currentMission.environment or nil
    return environment ~= nil and environment.weather or nil
end

local function wdaGetWeatherValues(rainScale)
    local weather = wdaGetWeather()
    local wetness = 0
    local rain = wdaClamp(rainScale or 0, 0, 1)

    if weather ~= nil then
        if weather.getGroundWetness ~= nil then
            wetness = wdaClamp(weather:getGroundWetness() or 0, 0, 1)
        end
        if weather.getRainFallScale ~= nil then
            rain = math.max(rain, wdaClamp(weather:getRainFallScale() or 0, 0, 1))
        end
    end

    return wetness, rain
end

local function wdaIsDirtEnabled()
    if g_currentMission == nil or g_currentMission.missionInfo == nil then
        return true
    end
    -- FS25 dirtInterval == 1 is the standard "dirt off" setting.
    return g_currentMission.missionInfo.dirtInterval ~= 1
end

local function wdaIsShopVehicle(vehicle)
    if vehicle == nil then return false end
    if MudPhysics ~= nil and MudPhysics.isInShopPreview ~= nil then
        return MudPhysics:isInShopPreview(vehicle)
    end
    return false
end

local function wdaGetSlip(wheel)
    local physics = wheel ~= nil and wheel.physics or nil
    if physics == nil then return 0 end
    local slip = physics.netInfo ~= nil and physics.netInfo.slip or physics.slip
    return wdaClamp(math.abs(tonumber(slip) or 0), 0, 1)
end

local function wdaWheelTurnsPerSecond(vehicle, wheel)
    local physics = wheel.physics
    local driveSpeed = physics.netInfo ~= nil and tonumber(physics.netInfo.xDriveSpeed) or nil
    if driveSpeed ~= nil and math.abs(driveSpeed) >= 0.001 then
        return math.abs(driveSpeed) / (2 * math.pi)
    end
    -- WheelPhysics initializes angular speed to zero. When the vehicle is
    -- rolling but the wheel has no usable rotation sample, estimate its turns.
    local speedKph = wdaGetSpeedKph(vehicle)
    if speedKph < 0.1 then return 0 end
    local radius = math.max(0.15, tonumber(physics.radiusOriginal or physics.radius) or 0.7)
    return speedKph / 3.6 / (2 * math.pi * radius)
end

function WheelDirtAddon:getMeshAdhesion(wetness)
    local pickup = wdaSmoothstep(self.meshWetnessStart, self.meshWetnessPeak, wetness)
    -- Adhesion peaks in plastic soil and falls in very wet slurry. Standing
    -- water is handled separately as washing, rather than maximum adhesion.
    return pickup * (1 - self.meshSaturationLoss * wdaSmoothstep(0.78, 1.0, wetness))
end

function WheelDirtAddon:getState(wheel)
    local state = wheel.__mudSystemWheelDirtState
    if state == nil then
        state = {
            sampleTime = -1,
            sampleX = nil,
            sampleZ = nil,
            surfaceSignal = 0,
            meshSignal = 0,
            meshCap = 1,
            meshLoadFactor = 1,
            rawSignal = 0,
            tireTarget = 0,
            meshTarget = 0,
            speedKph = 0,
            rain = 0,
            wetness = 0,
            inWater = false,
            hasContact = false,
            useCustomDirt = false,
            surfaceKind = nil,
            densityType = nil
        }
        wheel.__mudSystemWheelDirtState = state
    end
    return state
end

function WheelDirtAddon:sampleWheel(vehicle, wheel, dt, rainScale)
    local state = self:getState(wheel)
    local now = wdaGetTimeMs()
    local elapsedMs = state.sampleTime >= 0 and now - state.sampleTime or self.sampleIntervalMs
    if state.sampleTime >= 0
        and elapsedMs < self.sampleIntervalMs then
        return state
    end

    local x, _, z = wdaGetWheelPosition(wheel)

    local dtS = wdaClamp(elapsedMs > 0 and elapsedMs * 0.001 or (dt or 0) * 0.001, 0.001, 0.75)
    local hasContact = wdaHasContact(wheel)
    local inWater = wdaIsWaterContact(wheel)
    local weatherWetness, rain = wdaGetWeatherValues(rainScale)
    local wetness = weatherWetness
    local fieldWetness = nil
    local rawSignal = 0
    local rawMeshSignal = 0
    local meshCap = 1
    local surfaceKind = nil
    local densityType = nil
    local profile = nil
    local onFieldSoil = false

    if hasContact and x ~= nil and z ~= nil then
        if FieldGroundMudPhysics ~= nil
            and FieldGroundMudPhysics.enabled ~= false
            and FieldGroundMudPhysics.getWheelGroundProfile ~= nil then
            local fieldMud
            fieldMud, densityType, profile = FieldGroundMudPhysics:getWheelGroundProfile(wheel)
            -- A terrain contact can have no usable cached density type yet.
            -- Sample the actual contact point, never the terrain under a bridge or pile.
            if profile == nil and FieldGroundType ~= nil and densityType == FieldGroundType.NONE
                and WheelContactType ~= nil
                and wheel.physics.contact == WheelContactType.GROUND
                and FieldGroundMudPhysics.getProfileAtWorldPos ~= nil then
                fieldMud, densityType, profile = FieldGroundMudPhysics:getProfileAtWorldPos(x, z)
            end
            fieldMud = wdaClamp(fieldMud or 0, 0, 1)

            if profile ~= nil and fieldMud > 0 then
                onFieldSoil = profile.localPuddleSoil == true or FieldGroundType == nil
                    or (densityType ~= FieldGroundType.GRASS and densityType ~= FieldGroundType.GRASS_CUT)
                if FieldLocalWetness ~= nil
                    and FieldLocalWetness.enabled == true
                    and FieldLocalWetness.getEffectiveWetnessAt ~= nil then
                    wetness = wdaClamp(
                        FieldLocalWetness:getEffectiveWetnessAt(x, z, wetness, dt, profile),
                        0,
                        1
                    )
                end

                -- Surface rain can make soil sticky before the local moisture
                -- grid catches up. Use the field system's rain calibration
                -- without advancing its shared physics smoothing from Washable.
                fieldWetness = wetness
                if onFieldSoil then
                    local rainStart = FieldGroundMudPhysics.rainScaleThreshold or 0.04
                    local rainSurface = wdaSmoothstep(rainStart, 1, rain)
                    local rainMin = FieldGroundMudPhysics.rainForcesWetnessMin or 0.55
                    fieldWetness = wdaClamp(math.max(wetness, rainMin * rainSurface ^ 0.85), 0, 1)
                end
                local moistureAdhesion = wdaSmoothstep(0.13, 0.78, fieldWetness)
                local profileDirt = wdaClamp(profile.dirtMul or 1, 0.35, 1.45)
                local fieldSignal = fieldMud * (0.07 + 0.93 * moistureAdhesion) * profileDirt
                rawSignal = math.max(rawSignal, fieldSignal)
                surfaceKind = "FIELD"
                -- Available loose soil and the profile's dirt tendency describe
                -- supply, not clay content (FS25 does not expose that here).
                local supply = wdaClamp(fieldMud / 0.55, 0, 1.15) * math.sqrt(profileDirt)
                rawMeshSignal = supply * self:getMeshAdhesion(fieldWetness)
                local stockCap = WheelEffects ~= nil and WheelEffects.MAX_MUD_AMOUNT ~= nil
                    and WheelEffects.MAX_MUD_AMOUNT[densityType] or 0
                -- Crop-stage caps must not hide mud on wet loose soil. Turf's
                -- small soil supply still keeps its mesh sparse.
                meshCap = wdaClamp(math.max(stockCap, 0.90 * supply), 0, 1)
            end
        end

        if MudPhysics ~= nil
            and MudPhysics.enabled ~= false
            and MudPhysics.getMudFactorCached ~= nil then
            local brushMud, _, brushKind = MudPhysics:getMudFactorCached(wheel, x, z)
            brushMud = wdaClamp(brushMud or 0, 0, 1)

            if brushKind == "WATER" then
                inWater = true
                surfaceKind = "WATER"
            elseif brushKind == "MUD" or brushKind == "DIRT" then
                local moistureAdhesion = wdaSmoothstep(0.10, 0.75, wetness)
                local dryBase = brushKind == "MUD" and 0.48 or 0.12
                local brushSignal = brushMud * (dryBase + (1 - dryBase) * moistureAdhesion)
                if brushSignal >= rawSignal then
                    rawSignal = brushSignal
                    surfaceKind = brushKind
                    local meshWetness = brushKind == "MUD" and math.max(wetness, 0.38) or wetness
                    rawMeshSignal = brushMud * self:getMeshAdhesion(meshWetness)
                    meshCap = 1
                end
            end
        end
    end

    onFieldSoil = onFieldSoil and surfaceKind == "FIELD"
    if surfaceKind == "FIELD" then
        wetness = fieldWetness
    end
    local hardFrozen = false
    if surfaceKind == "FIELD"
        and FieldGroundMudPhysics ~= nil
        and FieldGroundMudPhysics.isHardWinterFrozen ~= nil then
        hardFrozen = FieldGroundMudPhysics:isHardWinterFrozen()
    elseif (surfaceKind == "MUD" or surfaceKind == "DIRT")
        and MudPhysics ~= nil
        and MudPhysics.isHardWinterFrozen ~= nil then
        hardFrozen = MudPhysics:isHardWinterFrozen()
    end
    if hardFrozen or inWater then
        rawSignal = 0
        rawMeshSignal = 0
    end

    -- Own the tire dirt delta only when the wheel is actually in water, sticky mud,
    -- or sufficiently moist soil. Dry fields deliberately fall through to the
    -- original FS25 callback; replacing it with a small absolute target used to
    -- cap dry tire dirt at an almost invisible value forever.
    local useCustomDirt = inWater
        or (not hardFrozen
            and rawSignal > 0.001
            and (surfaceKind == "MUD"
                or wetness >= (self.customWetnessMin or 0.10)))
        or (not hasContact
            and state.useCustomDirt == true
            and state.surfaceSignal > 0.001)

    -- Preserve the last surface identity while its contact signal fades out.
    if surfaceKind == nil and rawSignal <= 0.001 and state.surfaceSignal > 0.001 then
        surfaceKind = state.surfaceKind
        densityType = state.densityType
        meshCap = state.meshCap
    end

    local speedKph = wdaGetSpeedKph(vehicle)
    local motion = wdaSmoothstep(0.35, 7.0, speedKph)
    local slip = wdaGetSlip(wheel)
    rawSignal = wdaClamp(rawSignal * (0.92 + 0.08 * motion) * (1 + 0.22 * slip), 0, 1)
    local meshLoadFactor = 1
    if rawMeshSignal > 0 and WheelLoadSystem ~= nil and WheelLoadSystem.enabled ~= false
        and WheelLoadSystem.getWheelLoadData ~= nil then
        local load = WheelLoadSystem:getWheelLoadData(vehicle, wheel)
        meshLoadFactor = wdaClamp(1 + 0.20 * ((load ~= nil and load.loadFactor or 1) - 1), 0.85, 1.15)
    end
    rawMeshSignal = wdaClamp(rawMeshSignal * meshLoadFactor * (1 + 0.18 * slip), 0, 1.5)

    local contactTime = rawSignal > state.surfaceSignal
        and self.contactEnterSec or self.contactExitSec
    if inWater then contactTime = 0.35 end
    state.surfaceSignal = wdaExpApproach(state.surfaceSignal, rawSignal, dtS, contactTime)
    if state.surfaceSignal < 0.001 then state.surfaceSignal = 0 end
    local meshContactTime = rawMeshSignal > state.meshSignal
        and self.contactEnterSec or self.contactExitSec
    state.meshSignal = wdaExpApproach(state.meshSignal, rawMeshSignal, dtS, meshContactTime)
    if state.meshSignal < 0.001 then state.meshSignal = 0 end

    -- Low dry-soil values stay subtle, while genuinely wet/loose soil reaches a
    -- heavy coating quickly. No binary visibility state is used.
    local signal = state.surfaceSignal
    local tireTarget = wdaClamp(signal * 1.18 + math.sqrt(signal) * 0.24, 0, 1)
    if signal <= 0.002 then tireTarget = 0 end

    -- Mesh has its own soil-pickup signal: the tire shader's dirt threshold
    -- previously erased all visible clods on moderately wet fields.
    local meshTarget = (1 - math.exp(-3.0 * state.meshSignal)) * meshCap
    -- Once off sticky soil, stop pickup immediately. Existing clods are still
    -- released progressively per revolution by getMeshChangeDirt.
    if rawMeshSignal <= 0.001 then meshTarget = 0 end

    state.sampleTime = now
    state.sampleX = x
    state.sampleZ = z
    state.rawSignal = rawSignal
    state.tireTarget = tireTarget
    state.meshTarget = meshTarget
    state.meshCap = meshCap
    state.meshLoadFactor = meshLoadFactor
    state.speedKph = speedKph
    state.rain = rain
    state.wetness = wetness
    state.inWater = inWater
    state.onFieldSoil = onFieldSoil and not hardFrozen
    state.hasContact = hasContact
    state.useCustomDirt = useCustomDirt
    state.surfaceKind = surfaceKind
    state.densityType = densityType

    return state
end

function WheelDirtAddon:getMeshChangeDirt(vehicle, nodeData, state, dt)
    local current = wdaClamp(nodeData.dirtAmount or 0, 0, 1)
    if state.hasContact ~= true then return 0 end

    local dtS = wdaClamp((dt or 0) * 0.001, 0, 0.75)
    if dtS <= 0 then return 0 end
    local target = state.meshTarget
    local rate
    if state.inWater then
        target = 0
        rate = 1 / self.waterCleanSec
    else
        -- Soil supply controls pickup. A weaker wet field is not a wash surface.
        if state.onFieldSoil and state.wetness >= self.customWetnessMin then
            target = math.max(target, current)
        end
        local turns = wdaWheelTurnsPerSecond(vehicle, nodeData.wheel)
        if target > current then
            local buildRevolutions = self.meshBuildRevolutions
            if state.onFieldSoil then
                -- Loose, wet field soil can coat the tread in its first turn.
                local wetField = wdaSmoothstep(0.55, 0.80, state.wetness)
                buildRevolutions = wdaLerp(buildRevolutions, self.meshWetFieldBuildRevolutions, wetField)
            end
            rate = turns / buildRevolutions
        else
            local cleanRevolutions = state.onFieldSoil
                and self.meshDryFieldCleanRevolutions or self.meshCleanRevolutions
            rate = turns / cleanRevolutions
            -- Rain can soften and wash clods even while parked.
            rate = rate + 0.025 * wdaSmoothstep(0.10, 1, state.rain)
        end
    end
    local nextAmount = wdaExpApproach(current, target, dtS * rate, 1)
    if target == 0 and nextAmount < 0.001 then
        nextAmount = 0
    end
    return nextAmount - current
end

function WheelDirtAddon:getChangeDirt(vehicle, nodeData, dt, rainScale, isMudMesh)
    local wheel = nodeData ~= nil and nodeData.wheel or nil
    if wheel == nil or wheel.physics == nil then return nil end
    if not wdaIsDirtEnabled() or wdaIsShopVehicle(vehicle) then return nil end

    local physics = wheel.physics
    if physics.hasSnowContact == true then
        return nil
    end

    local state = self:sampleWheel(vehicle, wheel, dt, rainScale)
    if isMudMesh then
        return self:getMeshChangeDirt(vehicle, nodeData, state, dt)
    end
    -- nil means "use the value returned by the stock Wheels callback". This is
    -- essential for normal dry dust accumulation and keeps every dry wheel on
    -- the same vanilla code path.
    if state.useCustomDirt ~= true then return nil end
    -- While the custom wet/mud mode is active, a momentary loss of contact must
    -- not fall back to the stock positive dirt delta for just that one wheel.
    if state.hasContact ~= true then return 0 end

    local current = wdaClamp(nodeData.dirtAmount or 0, 0, 1)
    local target = state.tireTarget
    if state.onFieldSoil and not state.inWater and state.wetness >= self.customWetnessMin then
        target = math.max(target, current)
    end
    local dtS = wdaClamp((dt or 0) * 0.001, 0, 0.75)
    if dtS <= 0 then return 0 end

    local speed01 = wdaSmoothstep(0.35, 18.0, state.speedKph or 0)
    local motion = wdaSmoothstep(0.25, 2.5, state.speedKph or 0)
    local building = target > current
    local timeConstant
    local activity

    if state.inWater then
        target = 0
        timeConstant = self.waterCleanSec
        activity = 1
    elseif building then
        timeConstant = wdaLerp(self.tireBuildMaxSec, self.tireBuildMinSec,
            wdaClamp(state.surfaceSignal * 0.75 + speed01 * 0.25, 0, 1))
        activity = 0.20 + 0.80 * motion
    else
        timeConstant = wdaLerp(self.tireCleanMaxSec, self.tireCleanMinSec, speed01)
        activity = motion
        if (state.rain or 0) > 0.10 then
            activity = math.max(activity, 0.18 + 0.42 * state.rain)
            timeConstant = timeConstant * wdaLerp(1.0, 0.72, state.rain)
        end
    end

    if activity <= 0 then return 0 end
    local nextAmount = wdaExpApproach(current, target, dtS * activity, timeConstant)
    local delta = nextAmount - current
    if math.abs(delta) < 0.000001 then return 0 end
    return delta
end

function WheelDirtAddon:updateWheelTint(vehicle, nodeData)
    if not vehicle.isServer or vehicle.setNodeDirtColor == nil or nodeData == nil
        or nodeData.color == nil or vehicle.__mudSystemDeleting or vehicle.isDeleted
        or vehicle.isDeleting then return end

    -- RDC installs an empty Washable color setter on its vehicle types.
    -- Yield the entire tint path, including terrain queries, when RDC is active.
    local mission = g_currentMission
    local specializations = vehicle.type ~= nil and vehicle.type.specializationsByName or nil
    if (g_modIsLoaded ~= nil and g_modIsLoaded.FS25_realDirtColor)
        or (mission ~= nil and mission.realDirtColor ~= nil)
        or vehicle.spec_realDirtColor ~= nil
        or (specializations ~= nil and specializations.realDirtColor ~= nil) then return end

    local wheel = nodeData.wheel
    local physics = wheel ~= nil and wheel.physics or nil
    if physics == nil or wdaIsShopVehicle(vehicle) then return end
    if (physics.snowScale or 0) > 0 then
        local tint = nodeData.__mudSystemWheelTint
        if tint ~= nil then tint.yieldedToSnow = true end
        return
    end

    local field = FieldGroundMudPhysics
    local enabled = field ~= nil and field.enabled ~= false and field.dirtColorEnable == true
        and field.dirtColorUseSprayLayers ~= false and wdaIsDirtEnabled()
    local tint = nodeData.__mudSystemWheelTint
    if not enabled and tint == nil then return end
    if tint ~= nil and tint.yieldedToSnow then
        tint.r, tint.g, tint.b = nodeData.color[1], nodeData.color[2], nodeData.color[3]
        tint.holdUntil, tint.yieldedToSnow = 0, nil
    end

    local state = wheel.__mudSystemWheelDirtState
    if state == nil then return end
    local now = wdaGetTimeMs()
    if state.tintSampleTime ~= nil and now >= state.tintSampleTime
        and now - state.tintSampleTime < self.sampleIntervalMs then return end
    local elapsed = state.tintSampleTime ~= nil and now - state.tintSampleTime or self.sampleIntervalMs
    state.tintSampleTime = now

    local target
    local rolling = wdaGetSpeedKph(vehicle) >= 0.35 or wdaWheelTurnsPerSecond(vehicle, wheel) >= 0.05
    local dirty = (nodeData.dirtAmount or 0) >= (field ~= nil and field.dirtColorMinEffMud or 0.03)
    local onGround = WheelContactType ~= nil and physics.contact == WheelContactType.GROUND
        and physics.hasGroundContact ~= false and physics.__mudMapIceContact == nil
    local inWater = wdaIsWaterContact(wheel)
    local onSnow = physics.hasSnowContact == true
    if enabled and dirty and rolling and onGround and not inWater and not onSnow then
        if state.sampleX ~= nil and state.sampleZ ~= nil and state.rawSignal > 0
            and state.surfaceKind == "FIELD" and state.densityType ~= nil
            and FieldGroundType ~= nil and state.densityType ~= FieldGroundType.NONE
            and field.getWheelSurfaceTint ~= nil then
            target = field:getWheelSurfaceTint(state.sampleX, state.sampleZ)
        end
    end

    if target ~= nil then
        if tint == nil then
            tint = {r = nodeData.color[1], g = nodeData.color[2], b = nodeData.color[3]}
            nodeData.__mudSystemWheelTint = tint
        end
        tint.holdUntil = now + (field.dirtColorWheelHoldSec or 2.6) * 1000
    elseif tint == nil then
        return
    elseif enabled and dirty and not inWater and not onSnow
        and (not onGround or not rolling or now < tint.holdUntil) then
        return
    end

    local r, g, b
    if target ~= nil then
        r, g, b = target.r, target.g, target.b
    else
        local environment = mission ~= nil and mission.environment or nil
        local base = environment ~= nil and environment.getDirtColors ~= nil and environment:getDirtColors() or nil
        if base == nil then return end
        r, g, b = base[1], base[2], base[3]
    end
    local seconds = wdaClamp(elapsed * 0.001, 0, 0.75)
    local timeConstant = target ~= nil and 1.5 or (inWater and 0.6 or 3.0)
    tint.r = wdaExpApproach(tint.r, r, seconds, timeConstant)
    tint.g = wdaExpApproach(tint.g, g, seconds, timeConstant)
    tint.b = wdaExpApproach(tint.b, b, seconds, timeConstant)

    local epsilon = Washable ~= nil and Washable.SEND_THRESHOLD or 0.016
    local settled = math.max(math.abs(tint.r - r), math.abs(tint.g - g), math.abs(tint.b - b)) <= epsilon
    if settled then tint.r, tint.g, tint.b = r, g, b end
    local color = nodeData.color
    local change = math.max(math.abs(color[1] - tint.r), math.abs(color[2] - tint.g), math.abs(color[3] - tint.b))
    if change > epsilon or (settled and target == nil and change > 0.0001) then
        vehicle:setNodeDirtColor(nodeData, tint.r, tint.g, tint.b, settled and target == nil)
    end
    if settled and target == nil then nodeData.__mudSystemWheelTint = nil end
end

-- Washable owns the material, drying, savegame and replication. Returning
-- the water delta here keeps native water physics and dirt pickup independent.
local function localWheelWetness(vehicle, nodeData, dt, base)
    local system = LocalPuddleSystem
    local wheel = nodeData and nodeData.wheel
    local p = wheel and wheel.physics
    local washable = vehicle.spec_washable
    if system == nil or system.wheelTouchesWater == nil or vehicle.isServer == false
        or p == nil or washable == nil or washable.wetDuration == nil or dt <= 0
        or p.contact ~= WheelContactType.GROUND or p.hasGroundContact == false
        or p.hasSnowContact or p.__mudMapIceContact or wdaIsWaterContact(wheel)
        or wdaIsShopVehicle(vehicle) then return base end
    local factor = nodeData.waterWetnessFactor or p.waterWetnessFactor or 20
    if factor <= 0 or washable.wetDuration <= 0 then return base end
    local x, y, z = p.lastContactX, p.lastContactY, p.lastContactZ
    if x == nil or y == nil or z == nil or not system:wheelTouchesWater(x, y, z) then return base end
    local speed = math.min(math.abs(vehicle.lastSpeed or 0) * 360, 1)
    return math.max(base or 0, dt * washable.wetDuration * factor * (1 + speed))
end

function WheelDirtAddon:installHooks()
    if _G.__MudSystemWheelDirtAddonHooked == true then return true end
    if Utils == nil or Utils.overwrittenFunction == nil or Wheels == nil then
        return false
    end
    if Wheels.updateWheelDirtAmount == nil or Wheels.updateWheelMudAmount == nil then
        return false
    end
    Wheels.updateWheelDirtAmount = Utils.overwrittenFunction(
        Wheels.updateWheelDirtAmount,
        function(vehicle, superFunc, nodeData, dt, allowsWashingByRain, rainScale, timeSinceLastRain, temperature)
            local baseDirt, baseWetness = superFunc(
                vehicle, nodeData, dt, allowsWashingByRain, rainScale, timeSinceLastRain, temperature
            )
            local addonDirt = WheelDirtAddon:getChangeDirt(vehicle, nodeData, dt, rainScale, false)
            WheelDirtAddon:updateWheelTint(vehicle, nodeData)
            baseWetness = localWheelWetness(vehicle, nodeData, dt, baseWetness)
            return addonDirt ~= nil and addonDirt or baseDirt, baseWetness
        end
    )

    Wheels.updateWheelMudAmount = Utils.overwrittenFunction(
        Wheels.updateWheelMudAmount,
        function(vehicle, superFunc, nodeData, dt, allowsWashingByRain, rainScale, timeSinceLastRain, temperature)
            local baseDirt, baseWetness = superFunc(
                vehicle, nodeData, dt, allowsWashingByRain, rainScale, timeSinceLastRain, temperature
            )
            local addonDirt = WheelDirtAddon:getChangeDirt(vehicle, nodeData, dt, rainScale, true)
            return addonDirt ~= nil and addonDirt or baseDirt, baseWetness
        end
    )

    _G.__MudSystemWheelDirtAddonHooked = true
    print("[MudSystemPhysics] Smooth standard wheel dirt addon installed")
    return true
end

function WheelDirtAddon:loadMap()
    self:installHooks()
end

WheelDirtAddon:installHooks()
addModEventListener(WheelDirtAddon)
