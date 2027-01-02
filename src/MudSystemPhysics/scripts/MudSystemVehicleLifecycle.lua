MudSystemVehicleLifecycle = MudSystemVehicleLifecycle or {}

function MudSystemVehicleLifecycle:installWheelReadGuards()
    if self._wheelReadGuardsInstalled then return end
    -- WheelPhysics initializes/removes wheelShape with 0. Reload callbacks
    -- (including other mods) may still read that wheel before its replacement
    -- has been created. Do not pass this invalid index into native physics.
    local guardedReads = {
        getWheelShapeContactPoint = function() return nil, nil, nil, nil end,
        getWheelShapeSlip = function() return 0, 0 end,
        getWheelShapeAxleSpeed = function() return 0 end
    }
    for name, noShapeResult in pairs(guardedReads) do
        local original = rawget(_G, name)
        if type(original) == "function" then
            _G[name] = function(node, wheelShape, ...)
                if node == nil or node == 0 or wheelShape == nil or wheelShape == 0
                    or (entityExists ~= nil and not entityExists(node)) then
                    return noShapeResult()
                end
                return original(node, wheelShape, ...)
            end
        end
    end
    self._wheelReadGuardsInstalled = true
end

local function lifecycleCall(name, callback)
    local ok, err = pcall(callback)
    if not ok then
        Logging.warning(
            "[MudSystemPhysics] Vehicle delete cleanup '%s' failed: %s",
            tostring(name),
            tostring(err)
        )
    end
end

function MudSystemVehicleLifecycle:prepareVehicleDelete(vehicle)
    if vehicle == nil or vehicle.__mudSystemDeleting == true then
        return
    end

    -- This must be the first Mud System flag set during Vehicle.delete. Several
    -- engine lists retain the Lua vehicle for the remainder of the frame even
    -- though its native wheel/component entities are already being destroyed.
    vehicle.__mudSystemDeleting = true

    lifecycleCall("mud particles", function()
        if MudPhysics ~= nil and MudPhysics.cleanupVehicleState ~= nil then
            MudPhysics:cleanupVehicleState(vehicle, "Vehicle.delete")
        end
    end)

    lifecycleCall("field mud particles", function()
        if FieldGroundMudPhysics ~= nil
            and FieldGroundMudPhysics.cleanupVehicleState ~= nil then
            FieldGroundMudPhysics:cleanupVehicleState(vehicle, "Vehicle.delete")
        end
    end)

    lifecycleCall("wheel load", function()
        if WheelLoadSystem ~= nil and WheelLoadSystem.clearVehicle ~= nil then
            WheelLoadSystem:clearVehicle(vehicle)
        end
    end)

    lifecycleCall("drive coordinator", function()
        local coordinator = _G.__MudDriveCoordinator
        if coordinator ~= nil and coordinator.forgetVehicle ~= nil then
            coordinator:forgetVehicle(vehicle)
        end
    end)

end

function MudSystemVehicleLifecycle:installDeleteHook()
    if Vehicle == nil or Vehicle.delete == nil
        or Utils == nil or Utils.prependedFunction == nil then
        return
    end

    if Vehicle.delete == self._deleteWrapper then
        return
    end

    local lifecycle = self
    self._deleteWrapper = Utils.prependedFunction(
        Vehicle.delete,
        function(vehicle)
            lifecycle:prepareVehicleDelete(vehicle)
        end
    )
    Vehicle.delete = self._deleteWrapper
    print("[MudSystemPhysics] vehicle deletion lifecycle guard installed")
end

function MudSystemVehicleLifecycle:loadMap()
    -- Loaded last so this wrapper stays outside the MudPhysics,
    -- FieldGroundMudPhysics delete wrappers.
    self:installDeleteHook()
    self:installWheelReadGuards()
    if WheelPhysics ~= nil then
        WheelPhysics.mudSystemPhysics = MudPhysics
        WheelPhysics.mudSystemRadiusCombiner = _G.__MudRadiusCombiner
        WheelPhysics.mudSystemDriveCoordinator = MudDriveCoordinator
        WheelPhysics.mudSystemWheelLoad = WheelLoadSystem
    end
end

function MudSystemVehicleLifecycle:deleteMap()
    if WheelPhysics == nil or WheelPhysics.mudSystemPhysics ~= MudPhysics then return end
    WheelPhysics.mudSystemPhysics = nil
    WheelPhysics.mudSystemRadiusCombiner = nil
    WheelPhysics.mudSystemDriveCoordinator = nil
    WheelPhysics.mudSystemWheelLoad = nil
end

addModEventListener(MudSystemVehicleLifecycle)

-- Vehicle types copy Vehicle.delete while types are validated. Install once
-- during script loading as well as at loadMap, otherwise a late wrapper only
-- changes the class function and never runs for already registered types.
MudSystemVehicleLifecycle:installDeleteHook()
MudSystemVehicleLifecycle:installWheelReadGuards()
