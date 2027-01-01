-- Realistic Physics (FS25) - beallitasok betoltese es elo hangolas (rsGet / rsSet)
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- BEALLITASOK. Az EGYETLEN fajl, amit szerkesztened kell: scripts/RealisticPhysicsSettings.lua. Abban van minden hangolhato ertek
-- (temakonkent, megjegyzesekkel). A Settings fajl a modulokban levo alapertekeket FELULIRJA: a tablak kulcsait kulcsonkent egyesiti
-- (applySettings); a listakat (pl. categories = {"A", "B"}) egyben cserelodik. Ez a fajl a gepezet; ide nem kell nyulni.
-- ELO HANGOLAS (jatek kozben, ujrainditasig tart; csak a szerveren / egyjatekos modban hat):
--   rsGet                      szakaszok listaja (es hogy a Settings fajl betoltodott-e)
--   rsGet hop                  egy szakasz osszes erteke        rsGet hop.ground    egy alszakasz
--   rsSet hop.kick 15          ertek atirasa azonnal            rsSet trailerSusp.spring 45
--   rsSet damper.groups.TRAILERS.value 6        (kis-nagybetu nem szamit; igaz / hamis: on / off)
-- A megtalalt erteket utana a Settings fajlba kell beirni, hogy ujrainditas utan is megmaradjon.
-- rsSettings: a Settings fajl allapota (hany ertek ter el az alaptol, van-e elgepeles).
---------------------------------------------------------------------
RealisticPhysics.settingsInfo = {loaded = false, changed = 0, unknown = {}, sections = {}}

-- A hangolhato szakaszok (a nev = a RealisticPhysics.<nev> tabla = a Settings fajl U.<nev> tablaja)
local SECTIONS = {"core", "groups", "filter", "damper", "trailerSusp", "shop", "trailer", "trailerBalance", "cog", "hop", "grip", "abs", "tyrePressure", "machines",
                  "hydro", "truck", "airTrailer", "axleVisual"}
RealisticPhysics.settingsSections = SECTIONS

-- NYITOTT tablak: ide uj kulcs is felvehet (pl. uj kategoria, uj csoport); mashol az ismeretlen kulcs elgepelesnek szamit
local OPEN = {
    ["groups"] = true, ["filter.excludeCategories"] = true,
    ["damper.categories"] = true, ["damper.groups"] = true, ["damper.keepCategories"] = true, ["damper.keepTypes"] = true,
    ["trailer.categories"] = true, ["trailer.types"] = true, ["trailer.hitchShare"] = true,
    ["machines"] = true, ["axleVisual.categories"] = true, ["truck.categories"] = true,
    ["hydro.brandFallback.categories"] = true,
    ["trailerSusp.profiles"] = true, ["airTrailer.groups"] = true,
}
-- Olyan kulcsok, amelyek alapbol nincsenek beallitva (nil), de megadhatok
local OPTIONAL = {
    ["hydro.kneel.maxDropOfTravel"] = true,
}

local function isArray(t)
    return type(t) == "table" and t[1] ~= nil
end

local function deepEqual(a, b)
    if type(a) ~= type(b) then
        return false
    end
    if type(a) ~= "table" then
        return a == b
    end
    for k, v in pairs(a) do
        if not deepEqual(v, b[k]) then
            return false
        end
    end
    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end
    return true
end

-- A forras (src) ertekeit beirja a celba (dst): a nem lista tablak kulcsonkent egyesulnek, minden mas (szam, szoveg, lista) csereli az erteket
local function merge(dst, src, path, info)
    for k, v in pairs(src) do
        local dv = dst[k]
        local p = path .. "." .. tostring(k)
        local emptyClear = type(v) == "table" and next(v) == nil and isArray(dv)    -- ures lista: kiuriti a regit
        if type(v) == "table" and type(dv) == "table" and not isArray(v) and not isArray(dv) and not emptyClear then
            merge(dv, v, p, info)
        else
            if dv == nil and not OPEN[path] and not OPTIONAL[p] then
                info.unknown[#info.unknown + 1] = p
            end
            if not deepEqual(dv, v) then
                info.changed = info.changed + 1
                info.sections[info.current] = (info.sections[info.current] or 0) + 1
            end
            dst[k] = v
        end
    end
end

function RealisticPhysics.applySettings(U)
    local info = RealisticPhysics.settingsInfo
    info.changed, info.unknown, info.sections = 0, {}, {}
    local known = {}
    for _, name in ipairs(SECTIONS) do
        known[name] = true
        local src = U[name]
        if src ~= nil then
            local dst = RealisticPhysics[name]
            if type(dst) ~= "table" then
                info.unknown[#info.unknown + 1] = name .. " (a modul nincs betoltve)"
            else
                info.current = name
                merge(dst, src, name, info)
            end
        end
    end
    for name in pairs(U) do
        if not known[name] then
            info.unknown[#info.unknown + 1] = tostring(name) .. " (ismeretlen szakasz)"
        end
    end
    RealisticPhysics.groupIndex = nil          -- a kategoria-csoportok gyorsitotara ujraepul
    RealisticPhysics.damperParamsCache = nil
    info.loaded = true
    print(("RealisticPhysics: beallitasok betoltve (Settings fajl): %d ertek ter el az alapertektol"):format(info.changed))
    if #info.unknown > 0 then
        print("RealisticPhysics: FIGYELEM: a Settings fajlban ismeretlen kulcs (elgepeles?): "
            .. table.concat(info.unknown, ", ", 1, math.min(#info.unknown, 15)))
    end
end

---------------------------------------------------------------------
-- Elo hangolas: rsGet / rsSet
---------------------------------------------------------------------
local function findKey(t, name)
    if t[name] ~= nil then
        return name
    end
    local num = tonumber(name)
    if num ~= nil and t[num] ~= nil then
        return num
    end
    local ln = string.lower(name)
    for k in pairs(t) do
        if string.lower(tostring(k)) == ln then
            return k
        end
    end
    return nil
end

local function resolve(path)
    local parts = {}
    for seg in string.gmatch(path, "[^%.]+") do
        parts[#parts + 1] = seg
    end
    if #parts == 0 then
        return nil, "ures utvonal"
    end
    local section = nil
    for _, s in ipairs(SECTIONS) do
        if string.lower(s) == string.lower(parts[1]) then
            section = s
        end
    end
    if section == nil then
        return nil, "ismeretlen szakasz: " .. parts[1] .. " (rsGet: a szakaszok listaja)"
    end
    local node = RealisticPhysics[section]
    local r = {section = section, node = node, path = section}
    for i = 2, #parts do
        if type(node) ~= "table" then
            return nil, r.path .. " nem tabla, nincs alkulcsa"
        end
        local k = findKey(node, parts[i])
        if k == nil and i == #parts and OPTIONAL[r.path .. "." .. parts[i]] then
            -- alapbol nem beallitott (nil) kulcs, amit meg lehet adni
            r.container, r.key, r.node = node, parts[i], nil
            r.path = r.path .. "." .. parts[i]
            return r
        end
        if k == nil then
            return nil, "nincs ilyen kulcs: " .. r.path .. "." .. parts[i] .. " (rsGet " .. r.path .. ")"
        end
        r.container, r.key = node, k
        node = node[k]
        r.node = node
        r.path = r.path .. "." .. tostring(k)
    end
    return r
end

local function fmt(v)
    local t = type(v)
    if t == "number" then
        return (("%.6g"):format(v))
    elseif t == "string" then
        return '"' .. v .. '"'
    elseif t == "table" then
        local n = 0
        for _ in pairs(v) do
            n = n + 1
        end
        return ("{...} (%d elem)"):format(n)
    end
    return tostring(v)
end

local function listTable(t, indent)
    local keys = {}
    for k in pairs(t) do
        keys[#keys + 1] = k
    end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then
            return a < b
        end
        return tostring(a) < tostring(b)
    end)
    local lines = {}
    for _, k in ipairs(keys) do
        local v = t[k]
        local extra = ""
        if type(v) == "table" and type(v.name) == "string" then
            extra = "  [" .. v.name .. "]"
        end
        lines[#lines + 1] = ("%s%s = %s%s"):format(indent, tostring(k), fmt(v), extra)
    end
    return lines
end

function RealisticPhysics:consoleGet(path)
    if path == nil or path == "" then
        local info = RealisticPhysics.settingsInfo
        local lines = {("Beallitasok | Settings fajl: %s%s | rsGet <szakasz[.kulcs]>, rsSet <szakasz.kulcs> <ertek>, rsSettings"):format(
            info.loaded and ("BETOLTVE (" .. info.changed .. " ertek ter el az alaptol)") or "NEM toltodott be",
            #info.unknown > 0 and (", " .. #info.unknown .. " ismeretlen kulcs") or "")}
        for _, s in ipairs(SECTIONS) do
            local t = RealisticPhysics[s]
            local n = 0
            if type(t) == "table" then
                for _ in pairs(t) do
                    n = n + 1
                end
            end
            lines[#lines + 1] = ("  %s (%d kulcs%s)"):format(s, n, (info.sections[s] or 0) > 0 and (", " .. info.sections[s] .. " ter el az alaptol") or "")
        end
        return table.concat(lines, "\n")
    end
    local r, err = resolve(path)
    if r == nil then
        return err
    end
    if type(r.node) == "table" then
        return r.path .. ":\n" .. table.concat(listTable(r.node, "  "), "\n")
    end
    return ("%s = %s"):format(r.path, fmt(r.node))
end

-- A szakaszok, amelyeknel az atirt ertek a futo jatekban azonnal hat (a tobbinel a jarmu / mentes ujratoltese kellhet)
local LIVE = {hop = true, damper = true, groups = true, trailerSusp = true, cog = true, grip = true}

local function refresh(section)
    local note = nil
    if section == "damper" or section == "groups" then
        RealisticPhysics.groupIndex = nil
        RealisticPhysics.damperParamsCache = nil
        local n = 0
        for _, v in pairs(RealisticPhysics.getVehicles()) do
            if type(v) == "table" and v.isServer and v.spec_wheels ~= nil and v.rsDamperValue ~= nil then
                v.rsDamperDone, v.rsDamperValue, v.rsDamperTimer, v.rsDamperTries = nil, nil, nil, nil
                n = n + 1
            end
        end
        note = n .. " jarmu csillapitasa ujraszamolva"
    elseif section == "trailerSusp" then
        local n = 0
        for _, v in pairs(RealisticPhysics.getVehicles()) do
            if type(v) == "table" and v.rsTS ~= nil and v.isServer then
                if RealisticPhysics.trailerSusp.enabled then
                    v.rsTS.applied = nil
                end
                RealisticPhysics.trailerSuspTick(v, 0)
                n = n + 1
            end
        end
        note = n .. " potkocsi futomuve ujraalkalmazva"
    elseif section == "trailerBalance" then
        local n = 0
        for _, v in pairs(RealisticPhysics.getVehicles()) do
            if type(v) == "table" and v.rsBal ~= nil and v.isServer then
                RealisticPhysics.balanceSync(v)
                n = n + 1
            end
        end
        note = n .. " potkocsi sulyeloszlasa frissitve"
    end
    return note
end

function RealisticPhysics:consoleSet(path, ...)
    if path == nil then
        return "Hasznalat: rsSet <szakasz.kulcs> <ertek>   pl. rsSet hop.kick 15   (rsGet: a szakaszok listaja)"
    end
    local raw = table.concat({...}, " ")
    if raw == "" then
        return "Hianyzik az ertek. Hasznalat: rsSet <szakasz.kulcs> <ertek>"
    end
    local r, err = resolve(path)
    if r == nil then
        return err
    end
    if r.container == nil or type(r.node) == "table" then
        return r.path .. (type(r.node) == "table" and " egy tabla (az egyes ertekeit allitsd: rsGet " .. r.path .. ")" or " nem allithato")
    end
    local old = r.node
    local lraw = string.lower(raw)
    local new
    if lraw == "nil" and OPTIONAL[r.path] then
        new = nil
    elseif old == nil then
        -- alapbol nem beallitott kulcs: szam, vagy "nil" (= torles)
        if lraw == "nil" or lraw == "off" then
            new = nil
        else
            new = tonumber(raw)
            if new == nil then
                return r.path .. " szam (vagy nil): " .. raw .. " nem ertelmezheto"
            end
        end
    elseif type(old) == "boolean" then
        if lraw == "on" or lraw == "true" or lraw == "igen" or lraw == "1" then
            new = true
        elseif lraw == "off" or lraw == "false" or lraw == "nem" or lraw == "0" then
            new = false
        else
            return r.path .. " igaz / hamis ertek: on vagy off"
        end
    elseif type(old) == "number" then
        new = tonumber(raw)
        if new == nil then
            return r.path .. " szam: " .. raw .. " nem ertelmezheto"
        end
    else
        new = raw
    end
    r.container[r.key] = new
    if r.section == "damper" or r.section == "groups" then
        RealisticPhysics.damperParamsCache = nil
    end
    local note = refresh(r.section)
    local lines = {("%s: %s -> %s"):format(r.path, fmt(old), fmt(new))}
    if note ~= nil then
        lines[#lines + 1] = "  " .. note
    elseif r.section == "machines" then
        lines[#lines + 1] = "  (a kerekekre: rsMachines apply - ez a jatekban levo gepeket azonnal atallitja)"
    elseif not LIVE[r.section] then
        lines[#lines + 1] = "  (ennel a szakasznal lehet, hogy csak a jarmu / a mentes ujratoltese utan latszik a hatasa)"
    end
    if g_server == nil then
        lines[#lines + 1] = "  (KLIENS: a fizika a szerveren / hoston szamolodik, itt nincs hatasa)"
    end
    -- hova kell beirni: a Settings fajlban az U.<utvonal> blokkba (pl. U.damper.groups.TRAILERS: value = 6)
    local where = string.sub(r.path, 1, #r.path - #tostring(r.key) - 1)
    lines[#lines + 1] = ("  Allando beirni: Settings fajl, U.%s blokk: %s = %s"):format(where, tostring(r.key), fmt(new))
    return table.concat(lines, "\n")
end

function RealisticPhysics:consoleSettings()
    local info = RealisticPhysics.settingsInfo
    local lines = {("Settings fajl (scripts/RealisticPhysicsSettings.lua): %s | alaptol eltero ertekek: %d"):format(
        info.loaded and "BETOLTVE" or "NEM toltodott be", info.changed)}
    for _, s in ipairs(SECTIONS) do
        if (info.sections[s] or 0) > 0 then
            lines[#lines + 1] = ("  %s: %d ertek ter el az alaptol"):format(s, info.sections[s])
        end
    end
    if #info.unknown > 0 then
        lines[#lines + 1] = "  ISMERETLEN kulcsok (elgepeles?): " .. table.concat(info.unknown, ", ", 1, math.min(#info.unknown, 15))
    elseif info.loaded then
        lines[#lines + 1] = "  nincs ismeretlen kulcs"
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsGet", "Beallitasok kiirasa: rsGet [szakasz[.kulcs]]", "consoleGet", RealisticPhysics)
addConsoleCommand("rsSet", "Beallitas elo atirasa: rsSet <szakasz.kulcs> <ertek>", "consoleSet", RealisticPhysics)
addConsoleCommand("rsSettings", "A Settings fajl allapota", "consoleSettings", RealisticPhysics)
