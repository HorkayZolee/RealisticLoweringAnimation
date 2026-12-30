-- RealisticLoweringAnimation type registration
-- Author: zolee
-- Game version: Farming Simulator 25
-- Version: 1.0 - 29.12.2026

local function registerForVehicles()
    local types = g_vehicleTypeManager:getTypes()

    for typeName, typeEntry in pairs(types) do
        local specializations = typeEntry.specializations

        local isTargetType =
            SpecializationUtil.hasSpecialization(Cultivator, specializations)
            or SpecializationUtil.hasSpecialization(Plow, specializations)

        if isTargetType
            and not SpecializationUtil.hasSpecialization(RealisticLoweringAnimation, specializations) then
            g_vehicleTypeManager:addSpecialization(typeName, "RealisticLoweringAnimation")
        end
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
