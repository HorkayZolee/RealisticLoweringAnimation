-- RealisticLoweringAnimation type registration
-- Author: zolee
-- Game version: Farming Simulator 25
-- Version: 1.0 - 24.12.2026

local function registerForVehicles()
    local types = g_vehicleTypeManager:getTypes()

    for typeName, _ in pairs(types) do
        g_vehicleTypeManager:addSpecialization(typeName, "RealisticLoweringAnimation")
    end
end

TypeManager.validateTypes = Utils.appendedFunction(
    TypeManager.validateTypes,
    function(self)
        if self.typeName == "vehicle" then
            registerForVehicles()
        end
    end
)
