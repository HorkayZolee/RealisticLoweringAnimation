-- Runs after the field and terrain WheelEffects.updateTick hooks. The
-- washable mud mesh supplies the dirt level; both ground systems retain
-- ownership of their own contact particles.
WheelMudShedding = {}

function WheelMudShedding:loadMap()
    if self.installed or WheelEffects == nil or WheelEffects.updateTick == nil
        or Utils == nil or Utils.appendedFunction == nil then return end
    WheelEffects.updateTick = Utils.appendedFunction(WheelEffects.updateTick,
        function(effects, dt)
            if MudPhysics ~= nil and MudPhysics.updateWheelMudShedding ~= nil then
                MudPhysics:updateWheelMudShedding(effects, dt)
            end
        end)
    self.installed = true
end

addModEventListener(WheelMudShedding)
