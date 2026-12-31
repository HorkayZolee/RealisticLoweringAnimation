-- ProSmoke EVO: values of the settings menu, presets, file modSettings/FS25_ProSmokeEVO.xml (every player has his own)
PSSettings = {}
local S = PSSettings
local clamp = PSUtil.clamp

S.FILE = "modSettings/FS25_ProSmokeEVO.xml"
S.ROOT = "proSmokeEVO"

-- kind: slider (min, max, step), switch, choice (options = text keys); unit: percent, meter
S.DEFS = {
    {name = "black",      tab = "smoke",   kind = "slider", min = 0,    max = 2.5, step = 0.05, default = 1},
    {name = "density",    tab = "smoke",   kind = "slider", min = 0.25, max = 2,   step = 0.05, default = 1},
    {name = "size",       tab = "smoke",   kind = "slider", min = 0.5,  max = 2,   step = 0.05, default = 1},
    {name = "duration",   tab = "smoke",   kind = "slider", min = 0.5,  max = 2.5, step = 0.05, default = 1},
    {name = "idle",       tab = "smoke",   kind = "slider", min = 0,    max = 2,   step = 0.05, default = 1},
    {name = "tone",       tab = "smoke",   kind = "slider", min = 0,    max = 1,   step = 0.05, default = 0.4},

    {name = "speed",      tab = "air",     kind = "slider", min = 0.5,  max = 1.75, step = 0.05, default = 1},
    {name = "turbulence", tab = "air",     kind = "slider", min = 0,    max = 2,   step = 0.05, default = 1},
    {name = "wind",       tab = "air",     kind = "slider", min = 0,    max = 1.5, step = 0.05, default = 1},
    {name = "rise",       tab = "air",     kind = "slider", min = 0,    max = 2,   step = 0.05, default = 1},

    {name = "throttle",   tab = "engine",  kind = "slider", min = 0,    max = 2,   step = 0.05, default = 1},
    {name = "load",       tab = "engine",  kind = "slider", min = 0,    max = 2,   step = 0.05, default = 1},
    {name = "cold",       tab = "engine",  kind = "slider", min = 0,    max = 2,   step = 0.05, default = 1},
    {name = "wear",       tab = "engine",  kind = "slider", min = 0,    max = 2,   step = 0.05, default = 1},
    {name = "modern",     tab = "engine",  kind = "slider", min = 0,    max = 1,   step = 0.05, default = 0.8},

    {name = "model",      tab = "vehicle", kind = "switch", default = true, perModel = true},
    {name = "modelAmount", tab = "vehicle", kind = "slider", min = 0.1, max = 3,   step = 0.05, default = 1, perModel = true},
    {name = "tractors",   tab = "vehicle", kind = "switch", default = true},
    {name = "harvesters", tab = "vehicle", kind = "switch", default = true},
    {name = "trucks",     tab = "vehicle", kind = "switch", default = true},
    {name = "cars",       tab = "vehicle", kind = "slider", min = 0,    max = 1,   step = 0.05, default = 0.2},

    {name = "quality",    tab = "video",   kind = "choice", options = {"ps_quality_1", "ps_quality_2", "ps_quality_3", "ps_quality_4"}, default = 3},
    {name = "distance",   tab = "video",   kind = "slider", min = 50,   max = 400, step = 10, default = 200, unit = "meter"},
    {name = "cabin",      tab = "video",   kind = "switch", default = true}
}
-- own = every vehicle can have its own value
S.OWN_TABS = {smoke = true, air = true, engine = true}
S.BY_NAME = {}
for _, d in ipairs(S.DEFS) do
    d.own = d.perModel == true or S.OWN_TABS[d.tab] == true
    S.BY_NAME[d.name] = d
end

S.TABS = {"smoke", "air", "engine", "vehicle", "video"}

-- the values a preset sets (everything else stays as it is)
S.PRESETS = {
    {name = "modern",  values = {black = 0.35, density = 0.60, size = 0.85, duration = 0.80, idle = 0.50, tone = 0.30, speed = 1.00, throttle = 0.60, load = 0.35, cold = 0.60, wear = 0.60, modern = 0.30}},
    {name = "working", values = {black = 0.70, density = 0.80, size = 0.95, duration = 0.90, idle = 0.80, tone = 0.40, speed = 1.00, throttle = 0.90, load = 0.75, cold = 1.00, wear = 1.00, modern = 0.55}},
    {name = "classic", values = {black = 1.00, density = 1.00, size = 1.00, duration = 1.00, idle = 1.00, tone = 0.40, speed = 1.00, throttle = 1.00, load = 1.00, cold = 1.00, wear = 1.00, modern = 0.80}},
    {name = "pulling", values = {black = 2.00, density = 1.50, size = 1.45, duration = 1.35, idle = 1.40, tone = 0.25, speed = 1.40, throttle = 1.40, load = 2.00, cold = 1.20, wear = 1.00, modern = 1.00}}
}
S.DEFAULT_PRESET = "classic"

S.values = {}          -- the values of all vehicles without values of their own
S.vehicles = {}        -- [id of a vehicle] = {file = model key, [name] = value of all settings with own = true}
S.models = {}          -- [model key] = {model = bool, modelAmount = number}, from files of the first version
S.enabled = true
S.revision = 0         -- changes with every value (the emitters read their values again)
S.isDirty = false

local function sanitize(def, value)
    if def.kind == "switch" then
        return value == true
    end
    if not PSUtil.isNumber(value) then
        return def.default
    end
    if def.kind == "choice" then
        return clamp(math.floor(value + 0.5), 1, #def.options)
    end
    value = def.min + math.floor((value - def.min) / def.step + 0.5) * def.step
    return clamp(math.floor(value * 1000 + 0.5) / 1000, def.min, def.max)
end

function S.reset()
    for _, def in ipairs(S.DEFS) do
        if not def.perModel then
            S.values[def.name] = def.default
        end
    end
end
S.reset()

local function changed()
    S.revision = S.revision + 1
    S.isDirty = true
end

-- value of a vehicle, without id the value for all vehicles
function S.get(name, id, modelKey)
    local def = S.BY_NAME[name]
    local own = id ~= nil and def.own and S.vehicles[id] or nil
    if own ~= nil and own[name] ~= nil then
        return own[name]
    end
    if def.perModel then
        local m = modelKey ~= nil and S.models[modelKey] or nil
        if m ~= nil and m[name] ~= nil then
            return m[name]
        end
        return def.default
    end
    return S.values[name]
end

-- the first change gives a vehicle a full set of values, from then on it does not follow the others any more
local function getOwn(id, modelKey)
    local own = S.vehicles[id]
    if own == nil then
        own = {file = modelKey}
        for _, def in ipairs(S.DEFS) do
            if def.own then
                own[def.name] = S.get(def.name, nil, modelKey)
            end
        end
        S.vehicles[id] = own
    end
    return own
end

-- with id: only this vehicle. Without: all vehicles, ids = vehicles of the savegame (those with own values change as well)
function S.set(name, value, id, modelKey, ids)
    local def = S.BY_NAME[name]
    if def == nil then
        return false
    end
    value = sanitize(def, value)
    local isNew = false
    if id ~= nil and def.own then
        isNew = S.get(name, id, modelKey) ~= value
        if isNew then
            getOwn(id, modelKey)[name] = value
        end
    elseif not def.perModel then
        isNew = S.values[name] ~= value
        S.values[name] = value
        if def.own and ids ~= nil then
            for _, other in ipairs(ids) do
                local own = S.vehicles[other]
                if own ~= nil and own[name] ~= value then
                    own[name] = value
                    isNew = true
                end
            end
        end
    end
    if isNew then
        changed()
    end
    return isNew
end

function S.setEnabled(state)
    if S.enabled ~= state then
        S.enabled = state
        changed()
    end
end

function S.applyPreset(name, id, modelKey, ids)
    for _, p in ipairs(S.PRESETS) do
        if p.name == name then
            for k, v in pairs(p.values) do
                S.set(k, v, id, modelKey, ids)
            end
            return true
        end
    end
    return false
end

-- preset the current values belong to, nil = own values
function S.getPreset(id, modelKey)
    for _, p in ipairs(S.PRESETS) do
        local same = true
        for k, v in pairs(p.values) do
            if math.abs(S.get(k, id, modelKey) - v) > 0.001 then
                same = false
                break
            end
        end
        if same then
            return p.name
        end
    end
    return nil
end

function S.hasOwn(ids)
    for _, id in ipairs(ids) do
        if S.vehicles[id] ~= nil then
            return true
        end
    end
    return false
end

-- one vehicle: back to the values of all vehicles
function S.restoreVehicle(id, modelKey)
    S.vehicles[id] = nil
    if modelKey ~= nil then
        S.models[modelKey] = nil
    end
    changed()
end

-- all vehicles of the savegame back to the original state
function S.restoreDefaults(ids)
    S.reset()
    for _, id in ipairs(ids or {}) do
        S.vehicles[id] = nil
    end
    S.models = {}
    changed()
end

---------------------------------------------------------------------------------------------------
-- file
---------------------------------------------------------------------------------------------------
function S.getFilename()
    if getUserProfileAppPath == nil then
        return nil
    end
    return getUserProfileAppPath() .. S.FILE
end

function S.load()
    local filename = S.getFilename()
    if filename == nil or not fileExists(filename) then
        return false
    end
    local xml = loadXMLFile("proSmokeEVOSettings", filename)
    if xml == nil or xml == 0 then
        return false
    end
    local enabled = getXMLBool(xml, S.ROOT .. "#enabled")
    if enabled ~= nil then
        S.enabled = enabled
    end
    for _, def in ipairs(S.DEFS) do
        if not def.perModel then
            local key = string.format("%s.settings.%s#value", S.ROOT, def.name)
            local value
            if def.kind == "switch" then
                value = getXMLBool(xml, key)
            else
                value = getXMLFloat(xml, key)
            end
            if value ~= nil then
                S.values[def.name] = sanitize(def, value)
            end
        end
    end
    S.models = {}
    local i = 0
    while true do
        local key = string.format("%s.models.model(%d)", S.ROOT, i)
        local file = getXMLString(xml, key .. "#file")
        if file == nil then
            break
        end
        S.models[file] = {
            model = getXMLBool(xml, key .. "#enabled"),
            modelAmount = sanitize(S.BY_NAME.modelAmount, getXMLFloat(xml, key .. "#amount"))
        }
        i = i + 1
    end
    S.vehicles = {}
    i = 0
    while true do
        local key = string.format("%s.vehicles.vehicle(%d)", S.ROOT, i)
        local id = getXMLString(xml, key .. "#id")
        if id == nil then
            break
        end
        local file = getXMLString(xml, key .. "#file")
        local own = {file = file}
        for _, def in ipairs(S.DEFS) do
            if def.own then
                local value
                if def.kind == "switch" then
                    value = getXMLBool(xml, key .. "#" .. def.name)
                else
                    value = getXMLFloat(xml, key .. "#" .. def.name)
                end
                if value == nil then
                    value = S.get(def.name, nil, file)
                end
                own[def.name] = sanitize(def, value)
            end
        end
        S.vehicles[id] = own
        i = i + 1
    end
    delete(xml)
    S.revision = S.revision + 1
    S.isDirty = false
    return true
end

function S.save()
    local filename = S.getFilename()
    if filename == nil then
        return false
    end
    createFolder(getUserProfileAppPath() .. "modSettings/")
    local xml = createXMLFile("proSmokeEVOSettings", filename, S.ROOT)
    if xml == nil or xml == 0 then
        return false
    end
    setXMLBool(xml, S.ROOT .. "#enabled", S.enabled)
    for _, def in ipairs(S.DEFS) do
        if not def.perModel then
            local key = string.format("%s.settings.%s#value", S.ROOT, def.name)
            if def.kind == "switch" then
                setXMLBool(xml, key, S.values[def.name])
            else
                setXMLFloat(xml, key, S.values[def.name])
            end
        end
    end
    local i = 0
    for file, m in pairs(S.models) do
        local key = string.format("%s.models.model(%d)", S.ROOT, i)
        setXMLString(xml, key .. "#file", file)
        setXMLBool(xml, key .. "#enabled", m.model ~= false)
        setXMLFloat(xml, key .. "#amount", m.modelAmount or S.BY_NAME.modelAmount.default)
        i = i + 1
    end
    i = 0
    for id, own in pairs(S.vehicles) do
        local key = string.format("%s.vehicles.vehicle(%d)", S.ROOT, i)
        setXMLString(xml, key .. "#id", id)
        if own.file ~= nil then
            setXMLString(xml, key .. "#file", own.file)
        end
        for _, def in ipairs(S.DEFS) do
            if def.own then
                if def.kind == "switch" then
                    setXMLBool(xml, key .. "#" .. def.name, own[def.name])
                else
                    setXMLFloat(xml, key .. "#" .. def.name, own[def.name])
                end
            end
        end
        i = i + 1
    end
    saveXMLFile(xml)
    delete(xml)
    S.isDirty = false
    return true
end

function S.saveIfDirty()
    if S.isDirty then
        S.save()
    end
end
