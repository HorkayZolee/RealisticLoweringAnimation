--
-- ProSmoke EVO - exhaust smoke from a fluid simulation, by RacheT13
--   PSUtil      helpers                        PSSettings  values, presets, settings file
--   PSEngine    fuel, air and boost            PSPlume     particle systems of a pipe
--   PSDraw      drawing kit of the menu        PSMenu      settings menu with live opacity meter
-- Purely visual, every player has his own settings (works in multiplayer, nothing runs on a dedicated server).
--
ProSmokeEVO = {}
local C = ProSmokeEVO
C.MOD_NAME = g_currentModName or "FS25_ProSmokeEVO"
C.MOD_DIR = g_currentModDirectory or ""

for _, file in ipairs({"PSUtil", "PSSettings", "PSEngine", "PSPlume", "PSDraw", "PSMenu"}) do
    source(C.MOD_DIR .. "scripts/" .. file .. ".lua")
end

local clamp, exists = PSUtil.clamp, PSUtil.exists

C.FUELS = {"DIESEL", "METHANE"}
C.BIKES = {"MOTORBIKE", "MOTORCYCLE", "MOTOCICLETA", "MOPED", "SCOOTER"}
C.CARS = {"CARS", "PICKUP", "QUAD", "ATV", "UTV", "BUGGY"}
C.CAR_TYPES = {"PICKUP", "QUAD", "ATV", "BUGGY"}
C.WIND_INTERVAL = 1000      -- ms
C.SLEEP_TIME = 400          -- ms without an update of the vehicle until its smoke stops
C.CABIN_CLIP = 1.1          -- m, inside a cab the smoke starts this far from the eyes
C.MENU_RANGE = 40           -- m, on foot the menu shows the next running vehicle in this range
C.ERROR_PAUSE = 2000        -- ms, a vehicle with an error tries it again after this time ...
C.ERROR_LIMIT = 3           -- ... this often, then it keeps the exhaust effect of the game

C.vehicles = {}
C.values = {revision = -1}
C.wind = {x = 0, z = 0, speed = 0}
C.windTimer = 0
C.camera = {x = 0, y = 0, z = 0, clip = 0}
C.isLoaded = false
C.errors = {}               -- [vehicle] = {count, time of the next try}
C.messages = {}

---------------------------------------------------------------------------------------------------
-- vehicles
---------------------------------------------------------------------------------------------------
local function hasWord(text, words)
    for _, word in ipairs(words) do
        if text ~= nil and string.find(text, word, 1, true) ~= nil then
            return true
        end
    end
    return false
end

local function getKind(vehicle)
    local category = nil
    if g_storeManager ~= nil and g_storeManager.getItemByXMLFilename ~= nil and vehicle.configFileName ~= nil then
        local item = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
        category = item ~= nil and type(item.categoryName) == "string" and string.upper(item.categoryName) or nil
    end
    local stats = vehicle.spec_motorized.statsType
    -- (without the name of the mod in front; a Quadtrac is no quad)
    local typeName = type(vehicle.typeName) == "string" and string.upper(string.match(vehicle.typeName, "([^%.]+)$") or "") or nil
    typeName = typeName ~= nil and string.gsub(typeName, "QUADTRAC", "") or nil
    if hasWord(typeName, C.BIKES) or hasWord(category, C.BIKES) then
        return "bike"
    elseif stats == "car" or hasWord(category, C.CARS) or hasWord(typeName, C.CAR_TYPES) then
        return "car"
    elseif vehicle.spec_combine ~= nil or (category ~= nil and string.find(category, "HARVEST") ~= nil) then
        return "harvester"
    elseif stats == "truck" or category == "TRUCKS" then
        return "truck"
    end
    return "tractor"
end

local function burnsFuel(spec)
    local consumers = spec.consumersByFillTypeName
    if type(consumers) ~= "table" or next(consumers) == nil then
        return true
    end
    for _, name in ipairs(C.FUELS) do
        if consumers[name] ~= nil then
            return true
        end
    end
    return false
end

-- pipes of a vehicle: the exhaust effects of the game, or the particle systems older mods still use
local function getExhausts(spec)
    local list = {}
    if type(spec.exhaustEffects) == "table" then
        for _, effect in pairs(spec.exhaustEffects) do
            if exists(effect.node) then
                table.insert(list, effect)
            end
        end
    end
    if #list == 0 and type(spec.exhaustParticleSystems) == "table" then
        for _, ps in pairs(spec.exhaustParticleSystems) do
            if type(ps) == "table" and exists(ps.emitterShape) then
                table.insert(list, {shape = ps.emitterShape, maxRpmScale = 0.5})
            end
        end
    end
    return list
end

-- name of a single vehicle, the same in every session. The game keeps its own id in the savegame but does not send it to
-- players who join a multiplayer game: there the model and the licence plate stand for the vehicle
function C.getVehicleId(vehicle)
    if g_server ~= nil and vehicle.getUniqueId ~= nil then
        local id = vehicle:getUniqueId()
        if type(id) == "string" and id ~= "" then
            return id
        end
    end
    local key = PSUtil.getModelKey(vehicle)
    local spec = vehicle.spec_licensePlates
    local plate = spec ~= nil and spec.licensePlateData or nil
    if key ~= nil and plate ~= nil and type(plate.characters) == "table" then
        key = key .. "#"
        for _, character in ipairs(plate.characters) do
            key = key .. tostring(character)
        end
    end
    return key
end

-- all vehicles with an engine in the savegame
function C.getVehicleIds()
    local ids = {}
    local system = g_currentMission ~= nil and g_currentMission.vehicleSystem or nil
    if system ~= nil and type(system.vehicles) == "table" then
        for _, vehicle in pairs(system.vehicles) do
            if vehicle.spec_motorized ~= nil then
                table.insert(ids, C.getVehicleId(vehicle))
            end
        end
    end
    return ids
end

local function createData(vehicle)
    local spec = vehicle.spec_motorized
    local data = {engine = PSEngine.new(), pipes = {}, nodes = {}, id = C.getVehicleId(vehicle), key = PSUtil.getModelKey(vehicle), kind = getKind(vehicle), built = false, active = false, time = 0}
    data.hasFilter = spec.consumersByFillTypeName ~= nil and spec.consumersByFillTypeName.DEF ~= nil
    data.usable = burnsFuel(spec) and #getExhausts(spec) > 0
    C.vehicles[vehicle] = data
    return data
end

local function build(vehicle, data)
    data.built = true
    local effects = getExhausts(vehicle.spec_motorized)
    for _, effect in ipairs(effects) do
        if effect.node == nil then
            -- the emitter plane is scaled, the smoke gets a node of its own at the same place
            effect.node = createTransformGroup("psPipe")
            link(getParent(effect.shape), effect.node)
            setTranslation(effect.node, getTranslation(effect.shape))
            setRotation(effect.node, getRotation(effect.shape))
            table.insert(data.nodes, effect.node)
        end
        local pipe = PSPlume.new(vehicle, effect, #effects > 1 and 0.65 or 1, data.kind)
        if pipe ~= nil then
            table.insert(data.pipes, pipe)
        end
    end
    data.usable = #data.pipes > 0
end

local function stopData(vehicle, data)
    if data.active then
        data.active = false
        for _, pipe in ipairs(data.pipes) do
            PSPlume.stop(pipe)
        end
    end
end

local function deleteData(vehicle)
    local data = C.vehicles[vehicle]
    if data ~= nil then
        for _, pipe in ipairs(data.pipes) do
            PSPlume.delete(pipe)
        end
        for _, node in ipairs(data.nodes) do
            if exists(node) then
                delete(node)
            end
        end
        C.vehicles[vehicle] = nil
    end
end

local function isRunning(vehicle)
    local state = vehicle:getMotorState()
    return state == MotorState.ON or state == MotorState.STARTING
end

-- exhaust effect of the game: never visible while the mod is on, whatever the vehicle smokes
local function showGame(vehicle, data, show)
    if not show then
        data.gameHidden = true
    elseif not data.gameHidden then
        return
    else
        data.gameHidden = false
        show = isRunning(vehicle)
    end
    local spec = vehicle.spec_motorized
    if type(spec.exhaustEffects) == "table" then
        for _, effect in pairs(spec.exhaustEffects) do
            if exists(effect.effectNode) and getVisibility(effect.effectNode) ~= show then
                setVisibility(effect.effectNode, show)
            end
        end
    end
    if type(spec.exhaustParticleSystems) == "table" and ParticleUtil ~= nil then
        for _, ps in pairs(spec.exhaustParticleSystems) do
            if type(ps) == "table" and ps.isEmitting ~= show then
                ParticleUtil.setEmittingState(ps, show)
            end
        end
    end
end

-- how strong this vehicle smokes, 0 = no smoke
function C.getStrength(data)
    local v = data.values
    if not PSSettings.enabled or PSSettings.get("model", data.id, data.key) == false then
        return 0
    end
    local s = PSSettings.get("modelAmount", data.id, data.key)
    if data.kind == "car" then
        s = s * v.cars
    elseif data.kind == "bike" then
        s = s * v.cars * 0.7
    elseif data.kind == "truck" then
        s = v.trucks and s or 0
    elseif data.kind == "harvester" then
        s = v.harvesters and s or 0
    else
        s = v.tractors and s or 0
    end
    if data.hasFilter then
        s = s * v.modern
    end
    return s
end

-- values of this vehicle: its own ones, or the ones of all vehicles
local function readVehicleValues(data)
    data.revision = C.values.revision
    if data.id ~= nil and PSSettings.vehicles[data.id] ~= nil then
        data.own = data.own or {}
        for name, value in pairs(C.values) do
            data.own[name] = value
        end
        for name in pairs(PSSettings.values) do
            data.own[name] = PSSettings.get(name, data.id, data.key)
        end
        data.values = data.own
    else
        data.values = C.values
    end
    data.strength = C.getStrength(data)
end

local function updateVehicle(vehicle, dt)
    local spec = vehicle.spec_motorized
    if spec == nil or spec.motor == nil then
        return
    end
    local data = C.vehicles[vehicle] or createData(vehicle)
    showGame(vehicle, data, not PSSettings.enabled or PSPlume.loadFailed)
    if not data.usable then
        return
    end
    data.time = g_time
    if data.revision ~= C.values.revision then
        readVehicleValues(data)
    end
    local v = data.values
    if not isRunning(vehicle) then
        if data.engine.running then
            PSEngine.stop(data.engine)
        end
        stopData(vehicle, data)
        if not data.built and data.strength > 0.01 and vehicle == C.getCurrentVehicle() then
            -- ready before the engine is started
            build(vehicle, data)
        end
        return
    end
    local dtS = clamp(dt, 1, 100) * 0.001
    PSEngine.update(data.engine, vehicle, spec, v, math.max(data.strength, 0.01), dtS)
    if data.strength <= 0.01 then
        stopData(vehicle, data)
        return
    end

    local camera = C.camera
    local x, y, z = getWorldTranslation(vehicle.rootNode)
    local distance = MathUtil.vector3Length(x - camera.x, y - camera.y, z - camera.z)
    if distance > v.distance * (data.active and 1.05 or 1) then
        stopData(vehicle, data)
        return
    end
    if not data.built then
        build(vehicle, data)
        if not data.usable then
            return
        end
    end
    data.active = true
    camera.count = distance > 120 and 0.5 or (distance > 60 and 0.7 or 1)
    local speed = math.abs(vehicle.lastSpeedReal or 0) * 1000
    for _, pipe in ipairs(data.pipes) do
        PSPlume.update(vehicle, pipe, data.engine, v, math.min(data.strength, 1), dtS, speed, C.wind, camera)
    end
    C.addSoot(vehicle, data.engine.soot, speed, dtS)
end

-- an error of the smoke must never disturb the update of the vehicle, nor the smoke of the others
local function onVehicleUpdate(vehicle, dt)
    if not C.isLoaded or not vehicle.isClient then
        return
    end
    local err = C.errors[vehicle]
    if err ~= nil and (err.count >= C.ERROR_LIMIT or g_time < err.time) then
        return
    end
    local ok, message = pcall(updateVehicle, vehicle, dt)
    if not ok then
        err = err or {count = 0}
        err.count, err.time = err.count + 1, g_time + C.ERROR_PAUSE
        C.errors[vehicle] = err
        message = tostring(message)
        if not C.messages[message] then
            C.messages[message] = true
            PSUtil.warning("%s", message)
            PSUtil.warning("vehicle: %s, please report these two lines", tostring(PSUtil.getModelKey(vehicle)))
        end
        local data = C.vehicles[vehicle]
        if data ~= nil then
            pcall(stopData, vehicle, data)
            pcall(showGame, vehicle, data, true)
            data.built = data.built and #data.pipes > 0
        end
    end
end

local function installHooks()
    if Motorized == nil or Motorized.proSmokeEvoHooks then
        return
    end
    Motorized.proSmokeEvoHooks = true
    local oldUpdate = Motorized.onUpdate
    Motorized.onUpdate = function(vehicle, dt, ...)
        if oldUpdate ~= nil then
            oldUpdate(vehicle, dt, ...)
        end
        onVehicleUpdate(vehicle, dt)
    end
    local oldDelete = Motorized.onDelete
    Motorized.onDelete = function(vehicle, ...)
        pcall(deleteData, vehicle)
        C.errors[vehicle] = nil
        if oldDelete ~= nil then
            oldDelete(vehicle, ...)
        end
    end
end

---------------------------------------------------------------------------------------------------
-- ProDrive EVO has its own exhaust smoke: it pauses while this mod is on (its soot on the paintwork goes on)
---------------------------------------------------------------------------------------------------
function C.takeOverProDrive()
    local other = Motorized ~= nil and Motorized.proDriveSmokeInstance or nil
    if other == nil or other == C.proDrive or type(other.onVehicleUpdate) ~= "function" then
        return
    end
    C.proDrive = other
    C.proDriveUpdate = other.onVehicleUpdate
    if type(other.deleteVehicleData) == "function" and type(other.vehicles) == "table" then
        local list = {}
        for vehicle in pairs(other.vehicles) do
            table.insert(list, vehicle)
        end
        for _, vehicle in ipairs(list) do
            other.deleteVehicleData(vehicle)
        end
    end
    other.onVehicleUpdate = function() end
    PSUtil.info("the exhaust smoke of ProDrive EVO is replaced")
end

function C.releaseProDrive()
    if C.proDrive ~= nil then
        C.proDrive.onVehicleUpdate = C.proDriveUpdate
        C.proDrive, C.proDriveUpdate = nil, nil
    end
end

function C.addSoot(vehicle, soot, speed, dt)
    if C.proDrive ~= nil and soot > 0.05 then
        local spec = vehicle["spec_FS25_ProDriveEVO.proSmokeSoot"]
        if spec ~= nil and type(spec.amount) == "number" then
            spec.amount = math.min(spec.amount + dt * math.min(soot, 1) ^ 1.5 / 180 / (1 + speed / 4), 1)
        end
    end
end

---------------------------------------------------------------------------------------------------
-- world: wind, air temperature, camera
---------------------------------------------------------------------------------------------------
local function updateWind()
    local wind = C.wind
    wind.x, wind.z, wind.speed = 0, 0, 0
    local environment = g_currentMission ~= nil and g_currentMission.environment or nil
    local updater = environment ~= nil and environment.weather ~= nil and environment.weather.windUpdater or nil
    if updater == nil or updater.getCurrentValues == nil then
        return
    end
    local x, z, speed = updater:getCurrentValues()
    if PSUtil.isNumber(x) and PSUtil.isNumber(z) and PSUtil.isNumber(speed) then
        local l = math.sqrt(x * x + z * z)
        if l > 0.001 then
            wind.x, wind.z, wind.speed = x / l, z / l, clamp(speed, 0, 30)
        end
    end
end

-- white smoke of a cold engine: full below 6 deg C, a hint of it on a summer day
local function updateAir()
    local environment = g_currentMission ~= nil and g_currentMission.environment or nil
    local weather = environment ~= nil and environment.weather or nil
    local temperature = weather ~= nil and weather.getCurrentTemperature ~= nil and weather:getCurrentTemperature() or nil
    PSEngine.air = PSUtil.isNumber(temperature) and clamp((24 - temperature) / 18, 0.3, 1) or 0.7
end

function C.getCurrentVehicle()
    local vehicle = nil
    if g_localPlayer ~= nil and g_localPlayer.getCurrentVehicle ~= nil then
        vehicle = g_localPlayer:getCurrentVehicle()
    end
    return vehicle or (g_currentMission ~= nil and g_currentMission.controlledVehicle or nil)
end

local function updateCamera()
    local camera = C.camera
    local node = getCamera()
    if exists(node) then
        camera.x, camera.y, camera.z = getWorldTranslation(node)
    end
    local inside = false
    local vehicle = C.getCurrentVehicle()
    if vehicle ~= nil and vehicle.spec_enterable ~= nil then
        local active = vehicle.spec_enterable.activeCamera
        inside = active ~= nil and active.isInside == true
    end
    camera.clip = inside and C.values.cabin and C.CABIN_CLIP or 0
end

-- vehicle the menu shows: the one the player sits in, on foot the nearest one with a running engine. An open menu keeps
-- its vehicle (shown) when another one drives past
function C.getMenuVehicle(shown)
    local vehicle = C.getCurrentVehicle()
    if vehicle ~= nil and vehicle.spec_motorized ~= nil then
        return vehicle, C.vehicles[vehicle]
    end
    local data = shown ~= nil and C.vehicles[shown] or nil
    if data ~= nil and data.engine.running and exists(shown.rootNode) then
        return shown, data
    end
    local best, bestData, bestDistance = nil, nil, C.MENU_RANGE
    for other, data in pairs(C.vehicles) do
        if data.usable and data.engine.running and exists(other.rootNode) then
            local x, y, z = getWorldTranslation(other.rootNode)
            local d = MathUtil.vector3Length(x - C.camera.x, y - C.camera.y, z - C.camera.z)
            if d < bestDistance then
                best, bestData, bestDistance = other, data, d
            end
        end
    end
    return best, bestData
end

local function copyValues()
    for name, value in pairs(PSSettings.values) do
        C.values[name] = value
    end
end

local function readValues()
    if C.values.revision ~= PSSettings.revision then
        copyValues()
        C.values.revision = PSSettings.revision
        if PSSettings.enabled then
            C.takeOverProDrive()
        else
            C.releaseProDrive()
        end
    end
end

---------------------------------------------------------------------------------------------------
-- events of the game
---------------------------------------------------------------------------------------------------
function C:loadMap()
    if PSUtil.isDedicatedServer() or g_client == nil then
        return
    end
    C.vehicles, C.errors, C.messages = {}, {}, {}
    PSPlume.loadFailed = false
    PSSettings.load()
    -- the vehicles are updated before the mods: they need the values in the very first frame
    copyValues()
    PSMenu.load()
    installHooks()
    -- the file stays in memory for the whole session (no stutter with the first smoke)
    local node, requestId = g_i3DManager:loadSharedI3DFile(Utils.getFilename(PSPlume.FILE, C.MOD_DIR), false, false)
    if node ~= nil and node ~= 0 then
        delete(node)
    end
    C.fileRequest = requestId
    C.isLoaded = true
    if addConsoleCommand ~= nil then
        addConsoleCommand("psInfo", "ProSmoke EVO: smoke of all running vehicles", "consoleInfo", C)
    end
end

function C:deleteMap()
    if not C.isLoaded then
        return
    end
    C.isLoaded = false
    PSMenu.unload()
    PSSettings.saveIfDirty()
    local list = {}
    for vehicle in pairs(C.vehicles) do
        table.insert(list, vehicle)
    end
    for _, vehicle in ipairs(list) do
        pcall(deleteData, vehicle)
    end
    C.vehicles, C.errors = {}, {}
    C.releaseProDrive()
    C.values.revision = -1
    if C.fileRequest ~= nil then
        g_i3DManager:releaseSharedI3DFile(C.fileRequest)
        C.fileRequest = nil
    end
    if removeConsoleCommand ~= nil then
        removeConsoleCommand("psInfo")
    end
end

function C:update(dt)
    if not C.isLoaded then
        return
    end
    readValues()
    updateCamera()
    C.windTimer = C.windTimer - dt
    if C.windTimer <= 0 then
        C.windTimer = C.WIND_INTERVAL
        updateWind()
        updateAir()
        -- (a savegame can load ProDrive EVO after this mod)
        if PSSettings.enabled and C.proDrive == nil then
            C.takeOverProDrive()
        end
    end
    for vehicle, data in pairs(C.vehicles) do
        if data.active and g_time - data.time > C.SLEEP_TIME then
            PSEngine.stop(data.engine)
            stopData(vehicle, data)
        end
    end
    PSMenu.update(dt)
end

function C:draw()
    if C.isLoaded then
        PSMenu.draw()
    end
end

function C:mouseEvent(posX, posY, isDown, isUp, button)
    if C.isLoaded then
        PSMenu.mouseEvent(posX, posY, isDown, isUp, button)
    end
end

function C:keyEvent(unicode, sym, modifier, isDown)
    if C.isLoaded then
        PSMenu.keyEvent(unicode, sym, modifier, isDown)
    end
end

function C:consoleInfo()
    local lines = {string.format("ProSmoke EVO: enabled=%s wind=%.1f m/s", tostring(PSSettings.enabled), C.wind.speed)}
    for vehicle, err in pairs(C.errors) do
        table.insert(lines, string.format("  %s: %d errors", PSUtil.getVehicleName(vehicle), err.count))
    end
    for vehicle, data in pairs(C.vehicles) do
        if data.engine.running then
            local e = data.engine
            table.insert(lines, string.format("  %s: own=%s id=%s kind=%s filter=%s pipes=%d strength=%.2f active=%s soot=%.2f load=%.2f boost=%.2f flow=%.2f cold=%.2f",
                PSUtil.getVehicleName(vehicle), tostring(data.values ~= nil and data.values == data.own), tostring(data.id), data.kind, tostring(data.hasFilter), #data.pipes, data.strength or 0, tostring(data.active), e.soot, e.load, e.boost, e.flow, e.cold))
        end
    end
    return table.concat(lines, "\n")
end

addModEventListener(ProSmokeEVO)

if not PSUtil.isDedicatedServer() then
    installHooks()
end
