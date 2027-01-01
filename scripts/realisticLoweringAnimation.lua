-- RealisticLoweringAnimation
-- Dynamic support collision test
-- Farming Simulator 25

RealisticLoweringAnimation = {}

local RLA = RealisticLoweringAnimation

RLA.MOD_DIR = g_currentModDirectory or ""

local COLLISION_FILE = "i3d/supportCol.i3d"
local COLLISION_NAME = "supportCol"

-- Test only on AGD 2.5
local TEST_VEHICLE = "AGD2_5"

-- Collision height: 10 cm
-- Move center 5 cm below ground reference
local COLLISION_OFFSET_Y = 0


local function log(message)
    print("[RLA TEST] " .. tostring(message))
end


function RLA.prerequisitesPresent(specializations)
    return true
end

function RLA.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(
        vehicleType,
        "onLoad",
        RLA
    )

    SpecializationUtil.registerEventListener(
        vehicleType,
        "onLoadFinished",
        RLA
    )

    SpecializationUtil.registerEventListener(
        vehicleType,
        "onUpdate",
        RLA
    )

    SpecializationUtil.registerEventListener(
        vehicleType,
        "onDelete",
        RLA
    )
end

function RLA:onLoadFinished(savegame)
    local configName = tostring(self.configFileName or "")

    if not string.find(
            string.upper(configName),
            TEST_VEHICLE,
            1,
            true
        ) then
        return
    end

    log("----------------------------------------")
    log("Vehicle: " .. configName)

    -- Get first physical component (0>)
    if self.components == nil
        or self.components[1] == nil
        or self.components[1].node == nil then
        log("ERROR: First component not available")
        return
    end

    local componentNode = self.components[1].node

    log("Main component: " .. tostring(componentNode))

    -- Get ground reference specialization data
    local groundSpec = self.spec_groundReference

    if groundSpec == nil
        or groundSpec.groundReferenceNodes == nil
        or groundSpec.groundReferenceNodes[1] == nil then
        log("ERROR: Ground reference not found")
        return
    end

    local groundReferenceNode =
        groundSpec.groundReferenceNodes[1].depthNode

    if groundReferenceNode == nil
        or groundReferenceNode == 0 then
        log("ERROR: Invalid ground reference node")
        return
    end

    log("Ground reference: " .. tostring(groundReferenceNode))

    -- Convert ground reference position
    -- into the first component's local coordinates
    local x, y, z = localToLocal(
        groundReferenceNode,
        componentNode,
        0, 0, 0
    )

    if x == nil or y == nil or z == nil then
        log("ERROR: Coordinate conversion failed")
        return
    end

    y = y + COLLISION_OFFSET_Y

    log(string.format(
        "Collision position: %.4f, %.4f, %.4f",
        x, y, z
    ))

    -- Load collision I3D
    local filename = Utils.getFilename(
        COLLISION_FILE,
        RLA.MOD_DIR
    )

    local rootNode, requestId =
        g_i3DManager:loadSharedI3DFile(
            filename,
            false,
            false
        )

    if rootNode == nil or rootNode == 0 then
        log("ERROR: Collision I3D loading failed")
        return
    end

    -- Find collision shape
    local collisionNode = getChild(
        rootNode,
        COLLISION_NAME
    )

    if collisionNode == nil or collisionNode == 0 then
        log("ERROR: supportCol not found in I3D")

        delete(rootNode)
        g_i3DManager:releaseSharedI3DFile(requestId)
        return
    end

    -- Attach collision directly to main component
    link(componentNode, collisionNode)
    print("RLA parent:", getParent(collisionNode))
    print("RLA component:", componentNode)
    print("RLA compoundChild:", getIsCompoundChild(collisionNode))

    -- Set position relative to main component
    setTranslation(
        collisionNode,
        x,
        y,
        z
    )

    -- Store references for cleanup
    self.spec_realisticLoweringAnimation = {
        componentNode = componentNode,
        collisionNode = collisionNode,
        requestId = requestId
    }

    -- The collision is now detached from the loaded I3D root
    log("Added before root delete: " ..
        tostring(getIsAddedToPhysics(collisionNode)))

    delete(rootNode)

    log("Added after root delete: " ..
        tostring(getIsAddedToPhysics(collisionNode)))

    log("supportCol attached to main component")
    log("Collision node: " .. tostring(collisionNode))

    removeFromPhysics(componentNode)

    setIsCompound(componentNode, true)
    setIsCompoundChild(collisionNode, true)

    addToPhysics(componentNode)

    log("Component isCompound: " ..
        tostring(getIsCompound(componentNode)))

    log("supportCol isCompoundChild: " ..
        tostring(getIsCompoundChild(collisionNode)))

    -- Main component collision state
    log("Component hasCollision: " ..
        tostring(getHasCollision(componentNode)))

    -- Support collision state
    log("supportCol hasCollision: " ..
        tostring(getHasCollision(collisionNode)))

    -- Collision filters
    local componentGroup, componentMask = getCollisionFilter(componentNode)
    local collisionGroup, collisionMask = getCollisionFilter(collisionNode)

    log("Component filter: group=" ..
        tostring(componentGroup) .. " mask=" .. tostring(componentMask))

    log("supportCol filter: group=" ..
        tostring(collisionGroup) .. " mask=" .. tostring(collisionMask))

    log("supportCol filter: group=" ..
        tostring(collisionGroup) .. " mask=" .. tostring(collisionMask))

    log("[RLA TEST] Added after addToPhysics: " ..
        tostring(getIsAddedToPhysics(collisionNode)))

    local physicsOk, isAdded = pcall(
        getIsAddedToPhysics,
        collisionNode
    )

    if physicsOk then
        log("Added to physics: " .. tostring(isAdded))
    else
        log("Added to physics: CHECK FAILED")
    end

    log("Collision test setup finished")
    log("----------------------------------------")
end

function RLA:onUpdate(dt)
    local spec = self.spec_realisticLoweringAnimation

    if spec == nil
        or spec.componentNode == nil
        or spec.collisionNode == nil then
        return
    end

    if not spec.physicsChecked then
        local componentAdded =
            getIsAddedToPhysics(spec.componentNode)

        local collisionAdded =
            getIsAddedToPhysics(spec.collisionNode)

        if componentAdded and collisionAdded then
            log("Component added to physics: true")
            log("supportCol added to physics: true")
            log("Component rigidBodyType: " ..
                tostring(getRigidBodyType(spec.componentNode)))

            log("supportCol rigidBodyType: " ..
                tostring(getRigidBodyType(spec.collisionNode)))

            spec.physicsChecked = true
        end
    end
end

function RLA:onDelete()
    local spec = self.spec_realisticLoweringAnimation

    if spec == nil then
        return
    end

    log("Removing supportCol")

    if spec.collisionNode ~= nil
        and spec.collisionNode ~= 0 then
        delete(spec.collisionNode)
    end

    if spec.requestId ~= nil then
        g_i3DManager:releaseSharedI3DFile(
            spec.requestId
        )
    end

    self.spec_realisticLoweringAnimation = nil

    log("supportCol removed")
end
