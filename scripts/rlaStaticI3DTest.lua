-- RLA Static I3D physics test
-- Farming Simulator 25

RealisticLoweringAnimation = {}
local RLA = RealisticLoweringAnimation

local modDirectory = g_currentModDirectory or ""
local TEST_I3D = "i3d/rlaStaticCollision.i3d"

local function log(message)
    print(string.format("[RLA STATIC I3D TEST] %s", tostring(message)))
end

function RLA.prerequisitesPresent(specializations)
    return true
end

function RLA.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoadFinished", RLA)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdate", RLA)
    SpecializationUtil.registerEventListener(vehicleType, "onDelete", RLA)
end

function RLA:onLoadFinished()
    if not self.isServer then
        return
    end

    if self.spec_groundReference == nil
        or self.spec_groundReference.groundReferenceNodes == nil
        or self.spec_groundReference.groundReferenceNodes[1] == nil then
        log("ERROR: ground reference not found")
        return
    end

    local groundReferenceNode =
        self.spec_groundReference.groundReferenceNodes[1].depthNode

    if groundReferenceNode == nil or groundReferenceNode == 0 then
        log("ERROR: invalid ground reference depthNode")
        return
    end

    local holder = loadI3DFile(
        modDirectory .. TEST_I3D,
        false,
        false,
        false
    )

    if holder == nil or holder == 0 then
        log("ERROR: I3D loading failed: " .. TEST_I3D)
        return
    end

    local template = getChildAt(holder, 0)

    if template == nil or template == 0 then
        delete(holder)
        log("ERROR: collision Shape not found in I3D")
        return
    end

    link(getRootNode(), holder)
    setVisibility(holder, false)

    -- Disable the template's collision filter while measuring its bounds.
    setCollisionFilter(template, 0, 0)

    self.spec_realisticLoweringAnimation = {
        holder = holder,
        template = template,
        groundReferenceNode = groundReferenceNode,
        created = false
    }

    addToPhysics(template)

    log("I3D template loaded; waiting for physics bounds")
end

function RLA:onUpdate(dt)
    local spec = self.spec_realisticLoweringAnimation

    if spec == nil or spec.created then
        return
    end

    local minX, maxX, minY, maxY, minZ, maxZ =
        getRigidBodyAABB(spec.template)

    if minX == nil then
        return
    end

    removeFromPhysics(spec.template)

    if maxX <= minX or maxY <= minY or maxZ <= minZ then
        log("ERROR: invalid collision dimensions")
        spec.created = true
        return
    end

    log(string.format(
        "Template dimensions: X=%.3f Y=%.3f Z=%.3f",
        maxX - minX,
        maxY - minY,
        maxZ - minZ
    ))

    local node = clone(spec.template, false, false, false)

    if node == nil or node == 0 then
        log("ERROR: collision clone failed")
        spec.created = true
        return
    end

    removeFromPhysics(node)
    link(getRootNode(), node)

    local gx, gy, gz = getWorldTranslation(spec.groundReferenceNode)

    local centerX = (minX + maxX) * 0.5
    local centerZ = (minZ + maxZ) * 0.5

    -- Place the bottom of the collision at the ground reference height.
    setWorldTranslation(
        node,
        gx - centerX,
        gy - maxY,
        gz - centerZ
    )

    -- setCollisionFilter(
    --     node,
    --     CollisionFlag.STATIC_OBJECT,
    --     CollisionPreset.STATIC_OBJECT.mask
    -- )

    setVisibility(node, true)
    setIsNonRenderable(node, false)
    addToPhysics(node)

    spec.collisionNode = node
    spec.created = true

    log("Static collision created and added to physics")
    log("Ground reference position: "
        .. string.format("%.3f, %.3f, %.3f", gx, gy, gz))
end

function RLA:onDelete()
    local spec = self.spec_realisticLoweringAnimation

    if spec == nil then
        return
    end

    log("Cleaning up")

    if spec.collisionNode ~= nil and spec.collisionNode ~= 0 then
        if getIsAddedToPhysics(spec.collisionNode) then
            removeFromPhysics(spec.collisionNode)
        end

        delete(spec.collisionNode)
    end

    if spec.template ~= nil and spec.template ~= 0 then
        if getIsAddedToPhysics(spec.template) then
            removeFromPhysics(spec.template)
        end
    end

    if spec.holder ~= nil and spec.holder ~= 0 then
        delete(spec.holder)
    end

    self.spec_realisticLoweringAnimation = nil

    log("Cleanup finished")
end
