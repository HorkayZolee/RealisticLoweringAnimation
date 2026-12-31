-- ProSmoke EVO: small helpers
PSUtil = {}
PSUtil.MOD_NAME = g_currentModName or "FS25_ProSmokeEVO"
PSUtil.MOD_DIR = g_currentModDirectory or ""

function PSUtil.clamp(v, a, b)
    if v < a then
        return a
    elseif v > b then
        return b
    end
    return v
end

function PSUtil.lerp(a, b, t)
    return a + (b - a) * t
end

function PSUtil.isNumber(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function PSUtil.exists(node)
    return node ~= nil and node ~= 0 and entityExists(node)
end

function PSUtil.isDedicatedServer()
    return g_dedicatedServer ~= nil or g_dedicatedServerInfo ~= nil
end

function PSUtil.info(text, ...)
    local ok, line = pcall(string.format, text, ...)
    print("  ProSmoke EVO: " .. (ok and line or text))
end

function PSUtil.warning(text, ...)
    local ok, line = pcall(string.format, text, ...)
    print("  Warning: ProSmoke EVO: " .. (ok and line or text))
end

function PSUtil.getText(key, ...)
    local text = key
    if g_i18n ~= nil then
        text = g_i18n:getText(key, PSUtil.MOD_NAME) or key
    end
    if select("#", ...) > 0 then
        local ok, line = pcall(string.format, text, ...)
        if ok then
            return line
        end
    end
    return text
end

-- name of a vehicle model that stays the same on every computer (part of the path behind the mods / data folder)
function PSUtil.getModelKey(vehicle)
    local name = vehicle ~= nil and vehicle.configFileName or nil
    if type(name) ~= "string" then
        return nil
    end
    name = string.gsub(name, "\\", "/")
    return string.match(name, "/mods/(.+)$") or string.match(name, "/pdlc/(.+)$") or string.match(name, "(data/.+)$") or name
end

function PSUtil.getVehicleName(vehicle)
    if vehicle ~= nil and vehicle.getFullName ~= nil then
        return vehicle:getFullName() or ""
    end
    return ""
end
