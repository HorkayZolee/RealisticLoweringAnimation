-- Realistic Lowering Animation
-- Farming Simulator 25

RealisticLoweringAnimation = {}
local RLA = RealisticLoweringAnimation

local MOD_DIR = g_currentModDirectory or ""

local COLLISION_FILE = "i3d/supportCol.i3d"
local COLLISION_NAME = "supportCol"

function RLA.prerequisitesPresent(specializations)
    return true
end

function RLA.initSpecialization()
    local schema = Vehicle.xmlSchema

    schema:setXMLSpecializationType("RealisticLoweringAnimation")

    schema:register(
        XMLValueType.NODE_INDEX,
        "vehicle.gradualWorkingDepth#heightNode",
        "Height node"
    )

    schema:register(
        XMLValueType.FLOAT,
        "vehicle.gradualWorkingDepth#duration",
        "Lowering distance factor"
    )

    schema:setXMLSpecializationType()
end

function RLA.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(
        vehicleType,
        "onLoadFinished",
        RLA
    )

    SpecializationUtil.registerEventListener(
        vehicleType,
        "onDelete",
        RLA
    )
end

function RLA:onLoadFinished(savegame)
    -- Physics setup is performed on the server
    if not self.isServer then
        return
    end

    -- Only configured implements use this feature
    local heightNode = self.xmlFile:getValue(
        "vehicle.gradualWorkingDepth#heightNode",
        nil,
        self.components,
        self.i3dMappings
    )

    if heightNode == nil or heightNode == 0 then
        return
    end

    -- Get the main physical component
    if self.components == nil
        or self.components[1] == nil
        or self.components[1].node == nil then
        Logging.xmlWarning(
            self.xmlFile,
            "[RLA] Main component not found"
        )
        return
    end

    local componentNode = self.components[1].node

    -- Get the first ground reference node
    local groundSpec = self.spec_groundReference

    if groundSpec == nil
        or groundSpec.groundReferenceNodes == nil
        or groundSpec.groundReferenceNodes[1] == nil then
        Logging.xmlWarning(
            self.xmlFile,
            "[RLA] Ground reference not found"
        )
        return
    end

    local groundReferenceNode =
        groundSpec.groundReferenceNodes[1].depthNode

    if groundReferenceNode == nil or groundReferenceNode == 0 then
        Logging.xmlWarning(
            self.xmlFile,
            "[RLA] Invalid ground reference node"
        )
        return
    end

    -- Convert ground reference position to component-local coordinates
    local x, y, z = localToLocal(
        groundReferenceNode,
        componentNode,
        0, 0, 0
    )

    if x == nil or y == nil or z == nil then
        Logging.xmlWarning(
            self.xmlFile,
            "[RLA] Ground reference coordinate conversion failed"
        )
        return
    end

    -- Load the collision I3D
    local filename = Utils.getFilename(
        COLLISION_FILE,
        MOD_DIR
    )

    local rootNode, requestId =
        g_i3DManager:loadSharedI3DFile(
            filename,
            false,
            false
        )

    if rootNode == nil or rootNode == 0 then
        Logging.xmlWarning(
            self.xmlFile,
            "[RLA] Collision I3D could not be loaded"
        )
        return
    end

    -- Find the collision shape
    local collisionNode = getChild(
        rootNode,
        COLLISION_NAME
    )

    if collisionNode == nil or collisionNode == 0 then
        delete(rootNode)
        g_i3DManager:releaseSharedI3DFile(requestId)

        Logging.xmlWarning(
            self.xmlFile,
            "[RLA] Collision node '%s' not found",
            COLLISION_NAME
        )
        return
    end

    -- Remove the component from physics before changing its compound structure
    removeFromPhysics(componentNode)

    -- Attach and position the collision
    link(componentNode, collisionNode)

    setTranslation(
        collisionNode,
        x,
        y,
        z
    )

    -- Configure the compound collision
    setIsCompound(componentNode, true)
    setIsCompoundChild(collisionNode, true)

    -- The collision is now detached from the loaded I3D root
    delete(rootNode)

    -- Keep references for cleanup
    self.spec_realisticLoweringAnimation = {
        componentNode = componentNode,
        collisionNode = collisionNode,
        requestId = requestId
    }

    -- Add the modified component back to physics
    addToPhysics(componentNode)
end

function RLA:onDelete()
    local spec = self.spec_realisticLoweringAnimation

    if spec == nil then
        return
    end

    -- Remove the component from physics before deleting its child collision
    if spec.componentNode ~= nil
        and spec.componentNode ~= 0
        and getIsAddedToPhysics(spec.componentNode) then
        removeFromPhysics(spec.componentNode)
    end

    if spec.collisionNode ~= nil
        and spec.collisionNode ~= 0 then
        delete(spec.collisionNode)
    end

    if spec.requestId ~= nil then
        g_i3DManager:releaseSharedI3DFile(spec.requestId)
    end

    self.spec_realisticLoweringAnimation = nil
end
