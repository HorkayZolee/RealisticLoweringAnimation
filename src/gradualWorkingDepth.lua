-- GradualWorkingDepth for implements
-- Author: zolee
-- Game version: Farming Simulator 25
-- Version: 1.0 - 24.12.2026

gradualWorkingDepth = {}

function gradualWorkingDepth.prerequisitesPresent(specializations)
    return true
end

function gradualWorkingDepth.initSpecialization()
    local schema = Vehicle.xmlSchema

    schema:setXMLSpecializationType("GradualWorkingDepth")

    schema:register(
        XMLValueType.NODE_INDEX,
        "vehicle.gradualWorkingDepth#heightNode",
        "Height node"
    )

    schema:register(
        XMLValueType.FLOAT,
        "vehicle.gradualWorkingDepth#duration",
        "Distance factor"
    )

    schema:setXMLSpecializationType()
end

function gradualWorkingDepth.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", gradualWorkingDepth)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdate", gradualWorkingDepth)
end

function gradualWorkingDepth:onLoad(savegame)
    local xmlFile = self.xmlFile

    self.heightNode = xmlFile:getValue(
        "vehicle.gradualWorkingDepth#heightNode",
        nil,
        self.components,
        self.i3dMappings
    )

    self.duration = xmlFile:getValue(
        "vehicle.gradualWorkingDepth#duration",
        10
    )

    self.startTrans = nil
    self.endTrans = nil

    self.depthDistance = 0
    self.lastWorldPosition = nil
    self.depthLowered = false
    self.depthRaising = false
    self.raiseProgress = 0
    self.raiseStartTrans = nil

    -- Find the animation part belonging to heightNode

    for _, animationKey in xmlFile:iterator("vehicle.animations.animation") do
        for _, partKey in xmlFile:iterator(animationKey .. ".part") do
            local node = xmlFile:getValue(
                partKey .. "#node",
                nil,
                self.components,
                self.i3dMappings
            )

            if node == self.heightNode then
                local sx, sy, sz = xmlFile:getValue(partKey .. "#startTrans")
                local ex, ey, ez = xmlFile:getValue(partKey .. "#endTrans")

                if sy ~= nil and ey ~= nil then
                    self.startTrans = { sx, sy, sz }
                    self.endTrans = { ex, ey, ez }
                end

                break
            end
        end

        if self.startTrans ~= nil then
            break
        end
    end

    if self.heightNode ~= nil and self.endTrans ~= nil then
        setTranslation(
            self.heightNode,
            self.endTrans[1],
            self.endTrans[2],
            self.endTrans[3]
        )
    end
end

function gradualWorkingDepth:onUpdate(dt)
    if not self.isClient or self.heightNode == nil or self.startTrans == nil then
        return
    end

    if not self:getIsActive() then
        self.lastWorldPosition = nil
        return
    end

    local x, y, z = getWorldTranslation(self.rootNode)

    if self:getIsLowered() then
        -- Initialize when lowered

        if not self.depthLowered or self.depthRaising then
            self.depthRaising = false
            self.raiseStartTrans = nil
            self.depthLowered = true

            self.depthDistance = 0
            self.lastWorldPosition = { x, z }

            setTranslation(
                self.heightNode,
                self.endTrans[1],
                self.endTrans[2],
                self.endTrans[3]
            )
            return
        end

        -- Accumulate travelled distance

        if self.lastWorldPosition ~= nil then
            local distance = MathUtil.vector2Length(
                self.lastWorldPosition[1] - x,
                self.lastWorldPosition[2] - z
            )

            self.depthDistance = self.depthDistance + distance
        end

        self.lastWorldPosition = { x, z }

        -- Calculate progress between animation positions

        local depthRange = math.abs(
            self.startTrans[2] - self.endTrans[2]
        )

        local progress = math.min(
            self.depthDistance / math.max(self.duration * depthRange, 0.001),
            1
        )

        local tx = self.endTrans[1] +
            (self.startTrans[1] - self.endTrans[1]) * progress

        local ty = self.endTrans[2] +
            (self.startTrans[2] - self.endTrans[2]) * progress

        local tz = self.endTrans[3] +
            (self.startTrans[3] - self.endTrans[3]) * progress

        setTranslation(self.heightNode, tx, ty, tz)
    else
        -- Start raising

        if self.depthLowered and not self.depthRaising then
            local tx, ty, tz = getTranslation(self.heightNode)

            self.raiseStartTrans = { tx, ty, tz }
            self.raiseProgress = 0
            self.depthRaising = true
        end

        -- Smooth raising

        if self.depthRaising then
            self.raiseProgress = math.min(
                self.raiseProgress + dt / 1000,
                1
            )

            local p = self.raiseProgress

            local tx = self.raiseStartTrans[1] +
                (self.endTrans[1] - self.raiseStartTrans[1]) * p

            local ty = self.raiseStartTrans[2] +
                (self.endTrans[2] - self.raiseStartTrans[2]) * p

            local tz = self.raiseStartTrans[3] +
                (self.endTrans[3] - self.raiseStartTrans[3]) * p

            setTranslation(self.heightNode, tx, ty, tz)

            if p >= 1 then
                self.depthRaising = false
                self.depthLowered = false
                self.depthDistance = 0
                self.lastWorldPosition = nil
            end
        end
    end
end
