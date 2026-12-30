-- RealisticLoweringAnimation
-- Component and Ground Reference Debug
-- Farming Simulator 25

RealisticLoweringAnimation = {}

local function log(message)
    print("[RLA DEBUG] " .. tostring(message))
end

local function safeCall(func, ...)
    if func == nil then
        return false, "Function unavailable"
    end

    return pcall(func, ...)
end

local function debugNode(label, node)
    log("----------------------------------------")
    log(label .. ": " .. tostring(node))

    if node == nil or node == 0 then
        log("Invalid node")
        return
    end

    local ok, value = safeCall(getName, node)
    log("Name: " .. tostring(ok and value or "ERROR"))

    ok, value = safeCall(getParent, node)
    log("Parent: " .. tostring(ok and value or "ERROR"))

    if ok and value ~= nil and value ~= 0 then
        local parentNameOk, parentName = safeCall(getName, value)
        log("Parent name: " ..
            tostring(parentNameOk and parentName or "ERROR"))
    end

    ok, value = safeCall(getNumOfChildren, node)
    log("Children: " .. tostring(ok and value or "ERROR"))

    ok, value = safeCall(getIsAddedToPhysics, node)
    log("Added to physics: " .. tostring(ok and value or "ERROR"))

    local x, y, z
    ok, x, y, z = safeCall(getTranslation, node)

    if ok then
        log(string.format(
            "Local position: %.4f, %.4f, %.4f", x, y, z
        ))
    else
        log("Local position: ERROR")
    end

    ok, x, y, z = safeCall(getWorldTranslation, node)

    if ok then
        log(string.format(
            "World position: %.4f, %.4f, %.4f", x, y, z
        ))
    else
        log("World position: ERROR")
    end

    ok, x, y, z = safeCall(getRotation, node)

    if ok then
        log(string.format(
            "Local rotation: %.4f, %.4f, %.4f", x, y, z
        ))
    else
        log("Local rotation: ERROR")
    end
end

local function debugChildren(node)
    if node == nil or node == 0 then
        return
    end

    local ok, count = safeCall(getNumOfChildren, node)

    if not ok or count == nil then
        return
    end

    log("Direct child count: " .. tostring(count))

    for i = 0, count - 1 do
        local childOk, child = safeCall(getChildAt, node, i)

        if childOk and child ~= nil and child ~= 0 then
            debugNode("Child " .. tostring(i), child)
        end
    end
end

local function searchGroundReference(data, path, visited, depth)
    if type(data) ~= "table" or visited[data] or depth > 6 then
        return
    end

    visited[data] = true

    for key, value in pairs(data) do
        local keyName = string.lower(tostring(key))
        local currentPath = path .. "." .. tostring(key)

        if string.find(keyName, "groundreferencenode", 1, true) then
            log("Ground reference field found: " .. currentPath)
            log("Value: " .. tostring(value))

            if type(value) == "number" and value ~= 0 then
                debugNode("Ground reference candidate", value)
            end
        end

        if type(value) == "table" then
            searchGroundReference(
                value,
                currentPath,
                visited,
                depth + 1
            )
        end
    end
end

local function debugComponents(self)
    log("========== VEHICLE DEBUG ==========")
    log("Vehicle: " .. tostring(self.configFileName))
    log("Type: " .. tostring(self.typeName))

    debugNode("Vehicle rootNode", self.rootNode)

    log("========== COMPONENTS ==========")

    if self.components == nil then
        log("self.components is NIL")
    else
        log("Component count: " .. tostring(#self.components))

        for index, component in ipairs(self.components) do
            log("========== COMPONENT " .. index .. " ==========")
            log("Mass: " .. tostring(component.mass))
            log("Center of mass: " .. tostring(component.centerOfMass))

            debugNode("Component node", component.node)

            if index == 1 then
                log("========== FIRST COMPONENT CHILDREN ==========")
                debugChildren(component.node)
            end
        end
    end

    log("========== GROUND REFERENCE SEARCH ==========")

end

function RealisticLoweringAnimation.prerequisitesPresent(specializations)
    return true
end

function RealisticLoweringAnimation.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(
        vehicleType,
        "onLoad",
        RealisticLoweringAnimation
    )
end

function RealisticLoweringAnimation:onLoad(savegame)
    log("RealisticLoweringAnimation loaded")
    debugComponents(self)
end
