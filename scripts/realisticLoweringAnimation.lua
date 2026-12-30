-- RealisticLoweringAnimation
-- Debug version
-- Farming Simulator 25

RealisticLoweringAnimation = {}

local function log(message)
    print("[RLA DEBUG] " .. tostring(message))
end

local function logNode(label, node)
    log("----------------------------------------")
    log(label .. ": " .. tostring(node))

    if node == nil or node == 0 then
        log("Invalid or missing node")
        return
    end

    local success, name = pcall(getName, node)
    log("Name: " .. tostring(success and name or "ERROR"))

    success, name = pcall(getParent, node)
    local parent = success and name or nil
    log("Parent: " .. tostring(parent))

    if parent ~= nil and parent ~= 0 then
        success, name = pcall(getName, parent)
        log("Parent name: " .. tostring(success and name or "ERROR"))
    end

    success, name = pcall(getNumOfChildren, node)
    log("Children: " .. tostring(success and name or "ERROR"))

    success, name = pcall(getIsAddedToPhysics, node)
    log("Added to physics: " .. tostring(success and name or "ERROR"))

    local x, y, z
    success, x, y, z = pcall(getTranslation, node)

    if success then
        log(string.format(
            "Local position: %.4f, %.4f, %.4f",
            x, y, z
        ))
    else
        log("Local position: ERROR")
    end

    success, x, y, z = pcall(getWorldTranslation, node)

    if success then
        log(string.format(
            "World position: %.4f, %.4f, %.4f",
            x, y, z
        ))
    else
        log("World position: ERROR")
    end

    success, x, y, z = pcall(getRotation, node)

    if success then
        log(string.format(
            "Local rotation: %.4f, %.4f, %.4f",
            x, y, z
        ))
    else
        log("Local rotation: ERROR")
    end
end

local function debugComponents(self)
    log("========== COMPONENT DEBUG ==========")

    log("Vehicle rootNode: " .. tostring(self.rootNode))
    log("Component table: " .. tostring(self.components))
    log("Component count: " .. tostring(
        self.components ~= nil and #self.components or 0
    ))

    if self.rootNode ~= nil then
        logNode("Vehicle rootNode", self.rootNode)
    end

    if self.components ~= nil then
        for index, component in ipairs(self.components) do
            log("========== COMPONENT " .. index .. " ==========")
            log("Mass: " .. tostring(component.mass))
            logNode("Component node", component.node)
        end
    end

    log("========== GROUND REFERENCE SEARCH ==========")

    -- Search likely ground reference fields
    -- without changing the vehicle.

    for specName, spec in pairs(self) do
        if type(specName) == "string"
            and string.find(string.lower(specName), "wheel") then
            log("Found vehicle field: " .. specName)

            if type(spec) == "table" then
                for key, value in pairs(spec) do
                    if type(key) == "string"
                        and string.find(string.lower(key), "ground") then
                        log("Ground-related field: " .. key)
                        log("Value: " .. tostring(value))

                        if type(value) == "table" then
                            for subKey, subValue in pairs(value) do
                                log("  [" .. tostring(subKey) .. "] = "
                                    .. tostring(subValue))

                                if type(subValue) == "number"
                                    and subValue ~= 0 then
                                    logNode(
                                        "Ground reference candidate",
                                        subValue
                                    )
                                end
                            end
                        elseif type(value) == "number" and value ~= 0 then
                            logNode("Ground reference candidate", value)
                        end
                    end
                end
            end
        end
    end

    log("========== COMPONENT DEBUG END ==========")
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
    log("========================================")
    log("Realistic Lowering Animation loaded")
    log("Vehicle: " .. tostring(self.configFileName))
    log("Type: " .. tostring(self.typeName))

    debugComponents(self)

    log("========================================")
end
