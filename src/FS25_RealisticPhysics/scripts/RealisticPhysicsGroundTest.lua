-- Realistic Physics (FS25) - TALAJ-TESZT (diagnosztika): mit lat a mod a kerekek alatt?
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- Konzol: rsGround [on|off|dump]
--   rsGround        ki / be kapcsolja a kepernyo-kijelzot (a vezetett jarmu elso kerekeinek talaja, folyamatosan)
--   rsGround dump   a vezetett jarmu elso ket kerekenek talaj-jellegu mezoi a konzolra / logba (terrain, color, friction, density ... nevu mezok),
--                   plusz a TEREP-SZONDA: az erintkezesi pontban kozvetlenul lekerdezi a terepet (tobb motor-fuggvennyel), es a terep retegeinek nevet
-- A kijelzo soronkent egy kereket mutat:
--   grip=<osztaly>(<jatek-tipus>)  : a tapadas / ABS szerinti osztaly (road / hard / field / soft)  - az Ut / Kemeny / Szanto % ezt hasznalja
--   hop=<osztaly>                  : az ugralas szerinti osztaly (road / hard / field / soft / snow)
--   surlodas                       : a jatek kerek-talaj surlodasi erteke (a hop ebbol dont: road / hard / soft kuszob)
--   sur.tipus: a mezo tipusa (densityType), melyseg (groundDepth), erintkezes (contact), gumi
--   reteg                          : a kerek ALATTI FESTETT TALAJ-RETEG (pl. sand01, mud01, grass01) a legnagyobb suly(ok)kal: a motor getTerrainLayerAtWorldPos(terep, retegId, x, y, z)
--                                    hivasaval minden reteg sulyat lekerdezi az erintkezesi pontban. Ez kulonbozteti meg a homokot a sartol (a kerek sajat mezoi nem).
-- Barmelyik osztalyvaltasnal egy sor a logba is kerul (a plusz mezokkel), hogy visszakereshesd, melyik festett talaj mit adott.
---------------------------------------------------------------------
local GT = {on = false, last = {}, maxWheels = 4}
RealisticPhysics.groundTest = GT

local function fmt(v)
    if type(v) == "number" then
        if math.floor(v) == v then
            return tostring(v)
        end
        return ("%.3f"):format(v)
    elseif type(v) == "boolean" then
        return v and "igen" or "nem"
    elseif type(v) == "table" then
        local t = {}
        for i = 1, 4 do
            if type(v[i]) == "number" then
                t[#t + 1] = fmt(v[i])
            end
        end
        return #t > 0 and ("{" .. table.concat(t, ",") .. "}") or "{}"
    end
    return tostring(v)
end

local function tireName(p)
    if WheelsUtil ~= nil and WheelsUtil.getTireTypeName ~= nil and p.tireType ~= nil then
        local ok, n = pcall(WheelsUtil.getTireTypeName, p.tireType)
        if ok and n ~= nil then
            return string.upper(tostring(n))
        end
    end
    return "?"
end

-- A kerek talaj-adatai: grip osztaly, hop osztaly, surlodas ...
local function wheelInfo(p)
    local gc, gt
    if RealisticPhysics.gripGroundClass ~= nil then
        local ok, a, b = pcall(RealisticPhysics.gripGroundClass, p)
        if ok then
            gc, gt = a, b
        end
    end
    local hc
    if RealisticPhysics.getGroundClass ~= nil then
        local ok, a = pcall(RealisticPhysics.getGroundClass, p)
        if ok then
            hc = a
        end
    end
    return gc or "-", gt, hc or "-"
end

-- FESTETT TALAJ-RETEG a kerek alatt: a motor getTerrainLayerAtWorldPos(terrainRoot, retegId, x, y, z) az adott reteg SULYAT (0..1) adja a ponton.
-- Minden reteget vegigkerdezunk, a legnagyobb sulyuak kerulnek a listara (0.25 s-ig gyorsitotarazva, ugyanazon a ponton).
local layerCache = setmetatable({}, {__mode = "k"})

local function layerList(p, force)
    local m = g_currentMission
    local root = m ~= nil and m.terrainRootNode or nil
    local x, z = tonumber(p.lastContactX), tonumber(p.lastContactZ)
    if root == nil or x == nil or z == nil or getTerrainNumOfLayers == nil or getTerrainLayerName == nil or getTerrainLayerAtWorldPos == nil then
        return nil
    end
    local now = g_time or 0
    local c = layerCache[p]
    if not force and c ~= nil and c.x == x and c.z == z and now - c.t >= 0 and now - c.t < 250 then
        return c.list
    end
    local okN, n = pcall(getTerrainNumOfLayers, root)
    if not okN or type(n) ~= "number" then
        return nil
    end
    local list = {}
    for id = 0, math.min(n, 128) - 1 do
        local ok, w = pcall(getTerrainLayerAtWorldPos, root, id, x, 0, z)
        if ok and type(w) == "number" and w > 0.01 then
            local okName, name = pcall(getTerrainLayerName, root, id)
            list[#list + 1] = {id = id, name = okName and tostring(name) or "?", w = w}
        end
    end
    table.sort(list, function(a, b)
        if a.w ~= b.w then
            return a.w > b.w
        end
        return a.id < b.id
    end)
    layerCache[p] = {t = now, x = x, z = z, list = list}
    return list
end

local function layerText(list, maxN)
    if list == nil then
        return "?"
    end
    if #list == 0 then
        return "-"
    end
    local t = {}
    for i = 1, math.min(#list, maxN or 2) do
        t[#t + 1] = ("%s %.2f"):format(list[i].name, list[i].w)
    end
    return table.concat(t, ", ")
end

local function wheelLine(i, p)
    local gc, gt, hc = wheelInfo(p)
    return ("%d: grip=%s(%s) hop=%s | surlodas %s | mezo-tipus %s | melyseg %s | erintkezes %s | gumi %s | reteg %s"):format(
        i, gc, gt ~= nil and fmt(gt) or "?", hc, fmt(p.tireGroundFrictionCoeff), fmt(p.densityType), fmt(p.groundDepth), fmt(p.contact), tireName(p), layerText(layerList(p), 2))
end

-- a talaj-jellegu mezok (a kerek fizikai adataibol): nevuk szerint szurve
local PATTERNS = {"terrain", "color", "layer", "ground", "friction", "density", "attribute", "snow", "wet", "field", "road", "depth", "contact", "surface", "material"}

local function extraFields(p)
    local out = {}
    local ok = pcall(function()
        for k, v in pairs(p) do
            local name = tostring(k)
            local lower = string.lower(name)
            local match = false
            for _, pat in ipairs(PATTERNS) do
                if string.find(lower, pat, 1, true) ~= nil then
                    match = true
                    break
                end
            end
            local tv = type(v)
            if match and (tv == "number" or tv == "boolean" or tv == "string" or (tv == "table" and type(v[1]) == "number")) then
                out[#out + 1] = name .. "=" .. fmt(v)
            end
        end
    end)
    table.sort(out)
    return out
end

-- TEREP-SZONDA: a kerek erintkezesi pontjan (lastContactX/Y/Z) kozvetlenul a terepet kerdezi (nem a kerek mezoit), tobb lehetseges motor-fuggvennyel.
-- Cel: kulonbozik-e valami homokon / saron. Ami nem letezik vagy hibazik, azt kiirja (nincs ilyen fuggveny / hiba).
local function pack(...)
    return {n = select("#", ...), ...}
end

local function probe(label, fn, ...)
    if fn == nil then
        return label .. ": nincs ilyen fuggveny"
    end
    local res = pack(pcall(fn, ...))
    if not res[1] then
        return label .. ": hiba " .. string.sub(tostring(res[2]), 1, 70)
    end
    local t = {}
    for i = 2, res.n do
        t[#t + 1] = fmt(res[i])
    end
    return label .. ": " .. (#t > 0 and table.concat(t, ", ") or "(nincs ertek)")
end

local function terrainProbe(p)
    local x, y, z = tonumber(p.lastContactX), tonumber(p.lastContactY), tonumber(p.lastContactZ)
    if x == nil or y == nil or z == nil then
        return {"  terep-szonda: nincs erintkezesi pont"}
    end
    local m = g_currentMission
    local root = m ~= nil and m.terrainRootNode or nil
    local out = {("  terep-szonda (x %.2f, z %.2f; terrainRootNode: %s):"):format(x, z, root ~= nil and "van" or "NINCS")}
    out[#out + 1] = "    " .. probe("getTerrainAttributesAtWorldPos[mind]", getTerrainAttributesAtWorldPos, root, x, y, z, true, true, true, true, false)
    out[#out + 1] = "    " .. probe("getTerrainAttributesAtWorldPos[csak 1.]", getTerrainAttributesAtWorldPos, root, x, y, z, true, false, false, false, false)
    out[#out + 1] = "    " .. probe("getTerrainAttributesAtWorldPos[csak 2.]", getTerrainAttributesAtWorldPos, root, x, y, z, false, true, false, false, false)
    out[#out + 1] = "    " .. probe("getTerrainAttributesAtWorldPos[csak 3.]", getTerrainAttributesAtWorldPos, root, x, y, z, false, false, true, false, false)
    out[#out + 1] = "    " .. probe("getTerrainAttributesAtWorldPos[csak 4.]", getTerrainAttributesAtWorldPos, root, x, y, z, false, false, false, true, false)
    out[#out + 1] = "    " .. probe("getTerrainAttributesAtWorldPos[csak 5.]", getTerrainAttributesAtWorldPos, root, x, y, z, false, false, false, false, true)
    local list = layerList(p, true)
    out[#out + 1] = "    getTerrainLayerAtWorldPos[reteg-sulyok]: " .. (list == nil and "nincs fuggveny / nincs pont" or layerText(list, 8))
    if list ~= nil and list[1] ~= nil and getTerrainLayerXmlAttribute ~= nil then
        out[#out + 1] = "    legnagyobb reteg (" .. list[1].name .. "): " .. probe("viscosity", getTerrainLayerXmlAttribute, root, list[1].id, "viscosity")
            .. " | " .. probe("firmnessWet", getTerrainLayerXmlAttribute, root, list[1].id, "firmnessWet")
    end
    out[#out + 1] = "    " .. probe("getTerrainHeightAtWorldPos", getTerrainHeightAtWorldPos, root, x, y, z)
    local detail = m ~= nil and m.terrainDetailId or nil
    out[#out + 1] = "    " .. probe("getDensityAtWorldPos[terrainDetailId]", getDensityAtWorldPos, detail, x, y, z)
    return out
end

-- a terep retegeinek nevei (ha a motor ad ilyet): egyszer, az elso dump-nal
local layersPrinted = false
local function layerNames()
    local m = g_currentMission
    local root = m ~= nil and m.terrainRootNode or nil
    if getTerrainNumOfLayers == nil or getTerrainLayerName == nil then
        return "  retegek: getTerrainNumOfLayers / getTerrainLayerName nincs"
    end
    local ok, n = pcall(getTerrainNumOfLayers, root)
    if not ok or type(n) ~= "number" then
        return "  retegek: getTerrainNumOfLayers hiba"
    end
    local names = {}
    for i = 0, math.min(n, 80) - 1 do
        local ok2, name = pcall(getTerrainLayerName, root, i)
        names[#names + 1] = ("%d=%s"):format(i, ok2 and tostring(name) or "?")
    end
    return ("  retegek (%d): %s"):format(n, table.concat(names, ", "))
end

local function controlled()
    local v = RealisticPhysics.controlledVehicle ~= nil and RealisticPhysics.controlledVehicle() or nil
    if v ~= nil and v.spec_wheels ~= nil and v.spec_wheels.wheels ~= nil then
        return v
    end
    return nil
end

function RealisticPhysics:consoleGround(arg)
    arg = arg ~= nil and string.lower(arg) or nil
    if arg == "dump" then
        local v = controlled()
        if v == nil then
            return "nincs vezetett jarmu (ules be egy gepbe)"
        end
        local lines = {}
        for i, wheel in ipairs(v.spec_wheels.wheels) do
            if i > 2 then
                break
            end
            if wheel.physics ~= nil then
                lines[#lines + 1] = "kerek " .. wheelLine(i, wheel.physics)
                lines[#lines + 1] = "  mezok: " .. table.concat(extraFields(wheel.physics), " | ")
                for _, l in ipairs(terrainProbe(wheel.physics)) do
                    lines[#lines + 1] = l
                end
            end
        end
        if not layersPrinted then
            layersPrinted = true
            lines[#lines + 1] = layerNames()
        end
        local text = table.concat(lines, "\n")
        print("RealisticPhysics talaj-teszt:\n" .. text)
        return text
    end
    if arg == "on" then
        GT.on = true
    elseif arg == "off" then
        GT.on = false
    else
        GT.on = not GT.on
    end
    GT.last = {}
    return GT.on and "Talaj-teszt BE: vezess at homokon / saron / fuven, a kepernyo bal oldalan latod, minek veszi (rsGround dump: reszletes mezok)" or "Talaj-teszt KI"
end

-- Osztalyvaltas a logba (a plusz mezokkel)
local function logChange(i, p, key)
    if GT.last[i] == key then
        return
    end
    GT.last[i] = key
    print(("RealisticPhysics talaj-teszt: %s\n  mezok: %s"):format(wheelLine(i, p), table.concat(extraFields(p), " | ")))
end

local listener = {}
function listener:draw()
    if not GT.on or renderText == nil then
        return
    end
    local v = controlled()
    if v == nil then
        return
    end
    pcall(function()
        local size = 0.014
        local y = 0.80
        if setTextAlignment ~= nil and RenderText ~= nil then
            setTextAlignment(RenderText.ALIGN_LEFT)
        end
        if setTextBold ~= nil then
            setTextBold(false)
        end
        local n = 0
        for i, wheel in ipairs(v.spec_wheels.wheels) do
            local p = wheel.physics
            if p ~= nil then
                n = n + 1
                if n > GT.maxWheels then
                    break
                end
                local gc, gt, hc = wheelInfo(p)
                local top = layerList(p)
                local lk = (top ~= nil and top[1] ~= nil and top[1].w >= 0.5) and top[1].name or "?"
                logChange(i, p, gc .. "/" .. hc .. "/" .. lk)
                if setTextColor ~= nil then
                    setTextColor(0, 0, 0, 0.9)
                    renderText(0.0105, y - 0.0012, size, wheelLine(i, p))
                    setTextColor(1, 1, 0.4, 1)
                end
                renderText(0.01, y, size, wheelLine(i, p))
                y = y - size * 1.25
            end
        end
        if setTextColor ~= nil then
            setTextColor(1, 1, 1, 1)
        end
    end)
end

if addModEventListener ~= nil then
    addModEventListener(listener)
end

addConsoleCommand("rsGround", "Talaj-teszt: mit lat a mod a kerekek alatt: rsGround [on|off|dump]", "consoleGround", RealisticPhysics)
