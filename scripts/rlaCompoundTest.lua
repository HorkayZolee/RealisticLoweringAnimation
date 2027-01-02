-- RLA compound physics test
-- Farming Simulator 25
--
-- Experimental replacement for realisticLoweringAnimation.lua.
-- Creates a small horizontal collision plane at the first ground reference
-- and attempts to add it as a compound child of the main vehicle component.
-- This is a physics test only; it does not implement gradual lowering.

RealisticLoweringAnimation = {}
local RLA = RealisticLoweringAnimation

local TEST_COLLISION_NAME = "RLA_TestPlane"
local TEST_COLLISION_HALF_SIZE = 0.15

local function log(message)
    print(string.format("[RLA COMPOUND TEST] %s", tostring(message)))
end

local function logNodeState(label, node)
    if node == nil or node == 0 then
        log(label .. ": invalid node")
        return
    end

    local group, mask = getCollisionFilter(node)

    log(string.format(
        "%s: node=%s rigidBodyType=%s hasCollision=%s addedToPhysics=%s isCompound=%s isCompoundChild=%s group=%s mask=%s",
        label,
        tostring(node),
        tostring(getRigidBodyType(node)),
        tostring(getHasCollision(node)),
        tostring(getIsAddedToPhysics(node)),
        tostring(getIsCompound(node)),
        tostring(getIsCompoundChild(node)),
        tostring(group),
        tostring(mask)
    ))
end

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
    SpecializationUtil.registerEventListener(vehicleType, "onLoadFinished", RLA)
    SpecializationUtil.registerEventListener(vehicleType, "onDelete", RLA)
end

function RLA:onLoadFinished()
    print("RLA ENUM NONE: " .. tostring(RigidBodyType.NONE))
    print("RLA ENUM STATIC: " .. tostring(RigidBodyType.STATIC))
    print("RLA ENUM DYNAMIC: " .. tostring(RigidBodyType.DYNAMIC))
    print("RLA ENUM KINEMATIC: " .. tostring(RigidBodyType.KINEMATIC))
    if not self.isServer then
        return
    end

    log("onLoadFinished entered: " .. tostring(self.configFileName))

    -- Keep the same XML opt-in as the current RLA.
    local heightNode = self.xmlFile:getValue(
        "vehicle.gradualWorkingDepth#heightNode",
        nil,
        self.components,
        self.i3dMappings
    )

    if heightNode == nil or heightNode == 0 then
        log("Skipped: gradualWorkingDepth#heightNode is not configured")
        return
    end

    if self.components == nil
        or self.components[1] == nil
        or self.components[1].node == nil then
        log("ERROR: main component not found")
        return
    end

    local componentNode = self.components[1].node

    local groundSpec = self.spec_groundReference
    if groundSpec == nil
        or groundSpec.groundReferenceNodes == nil
        or groundSpec.groundReferenceNodes[1] == nil then
        log("ERROR: first ground reference not found")
        return
    end

    local groundReferenceNode = groundSpec.groundReferenceNodes[1].depthNode
    if groundReferenceNode == nil or groundReferenceNode == 0 then
        log("ERROR: first ground reference depthNode is invalid")
        return
    end

    local gx, gy, gz = getWorldTranslation(groundReferenceNode)
    log(string.format(
        "Ground reference: node=%s worldPosition=%.3f, %.3f, %.3f",
        tostring(groundReferenceNode), gx, gy, gz
    ))

    local wasCompound = getIsCompound(componentNode)
    local wasComponentAddedToPhysics = getIsAddedToPhysics(componentNode)

    logNodeState("MAIN before", componentNode)

    -- Build a small square contour around the ground reference.
    -- The API expects X/Z pairs in world coordinates.
    local s = TEST_COLLISION_HALF_SIZE
    local x1, _, z1 = localToWorld(groundReferenceNode, -s, 0, -s)
    local x2, _, z2 = localToWorld(groundReferenceNode,  s, 0, -s)
    local x3, _, z3 = localToWorld(groundReferenceNode,  s, 0,  s)
    local x4, _, z4 = localToWorld(groundReferenceNode, -s, 0,  s)

    local contour = {
        x1, z1,
        x2, z2,
        x3, z3,
        x4, z4
    }

    if createPlaneShapeFrom2DContour == nil then
        log("ERROR: createPlaneShapeFrom2DContour is unavailable")
        return
    end

    local collisionNode = createPlaneShapeFrom2DContour(
        TEST_COLLISION_NAME,
        contour,
        true
    )

    if collisionNode == nil or collisionNode == 0 then
        log("ERROR: createPlaneShapeFrom2DContour returned an invalid node")
        return
    end

    log("Created test Shape: " .. tostring(collisionNode))
    logNodeState("NEW SHAPE immediately after creation", collisionNode)

    -- Preserve the generated node's world transform when it is linked.
    local sx, sy, sz = getWorldTranslation(collisionNode)
    local srx, sry, srz = getWorldRotation(collisionNode)

    -- Copy the main component's collision filter to the test Shape.
    local group, mask = getCollisionFilter(componentNode)

    -- Both rigid bodies must be outside the physics simulation while their
    -- compound relationship is changed.
    if getIsAddedToPhysics(componentNode) then
        removeFromPhysics(componentNode)
    end

    if getIsAddedToPhysics(collisionNode) then
        removeFromPhysics(collisionNode)
    end

    logNodeState("MAIN after removeFromPhysics", componentNode)
    logNodeState("NEW SHAPE after removeFromPhysics", collisionNode)

    setCollisionFilter(collisionNode, group, mask)

    -- Follow the GIANTS hard-attach ordering:
    -- compound parent, compound child, then link.
    setIsCompound(componentNode, true)
    setRigidBodyType(collisionNode, RigidBodyType.NONE)
    setIsCompoundChild(collisionNode, true)
    link(componentNode, collisionNode)

    setWorldTranslation(collisionNode, sx, gy, sz)
    setWorldRotation(collisionNode, srx, sry, srz)

    logNodeState("MAIN before addToPhysics", componentNode)
    logNodeState("NEW SHAPE before addToPhysics", collisionNode)

    -- Re-add the main component only if it was already in physics.
    -- This avoids changing the vehicle's loading state if onLoadFinished
    -- happens before its normal physics registration.
    if wasComponentAddedToPhysics then
        addToPhysics(componentNode)
    else
        log("MAIN was not in physics before setup; skipped addToPhysics")
    end

    logNodeState("MAIN after physics step", componentNode)
    logNodeState("NEW SHAPE after physics step", collisionNode)

    self.spec_realisticLoweringAnimation = {
        componentNode = componentNode,
        collisionNode = collisionNode,
        wasCompound = wasCompound,
        wasComponentAddedToPhysics = wasComponentAddedToPhysics
    }

    log("Test setup finished")
end

function RLA:onDelete()
    local spec = self.spec_realisticLoweringAnimation
    if spec == nil then
        return
    end

    local componentNode = spec.componentNode
    local collisionNode = spec.collisionNode

    log("Cleaning up test collision")

    if componentNode ~= nil
        and componentNode ~= 0
        and getIsAddedToPhysics(componentNode) then
        removeFromPhysics(componentNode)
    end

    if collisionNode ~= nil and collisionNode ~= 0 then
        delete(collisionNode)
    end

    if componentNode ~= nil and componentNode ~= 0 then
        setIsCompound(componentNode, spec.wasCompound == true)

        if spec.wasComponentAddedToPhysics then
            addToPhysics(componentNode)
        end
    end

    self.spec_realisticLoweringAnimation = nil
    log("Cleanup finished")
end
