-- RealisticLoweringAnimation
-- Debug version
-- Farming Simulator 25

RealisticLoweringAnimation = {}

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
    print("[RLA DEBUG] RealisticLoweringAnimation loaded")
end
