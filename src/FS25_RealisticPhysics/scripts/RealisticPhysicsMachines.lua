-- Realistic Physics (FS25) - onjaro gepek (traktor, kombajn, rakodo, erdeszeti gep): tengelyenkenti kerek-beallitasok, tomeg szerinti rugo
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- GEPEK. A motoros gepek (traktor, kombajn / betakarito, rakodo, erdeszeti gep) ELSO es HATSO kerekeit kulon-kulon, kategoriankent allithatod,
-- a kerek XML-jeben szokasos ertekekkel:
--   spring             : rugo (a gyari XML egysegeben, a jatek 10-zel szorozza; pl. 25 = 250 kN/m)
--   damper             : csillapitas (a gyari XML egysege)
--   travel             : suspTravel, a lenges hossza (m)
--   initialCompression : %: a kerek nyugalmi osszenyomodasa a lenges hanyadresze (deltaY = (1 - ic) * lenges)
--   restLoad           : a kerek nyugalmi terhelese (t); a gumi oldalvezeto merevseget (maxLatStiffness) aranyosan igazitja
--   frictionScale      : a gumi tapadasanak szorzoja (1 = gyari; nagyobb = jobb tapadas minden talajon)
-- 0 = a gyari ertek marad (nem nyul hozza). Ha egy tengelyen BARMIT megadsz, azt a tengelyt ez a modul kezeli.
-- TOMEG SZERINTI SKALAZAS: a megadott ertekek a kategoria refT tomegu (kiindulo) gepere vonatkoznak. Minden mas gep (ures tomeg, minT..maxT
-- koze szoritva) az ertekeket (tomeg / refT) ^ kitevo szorzoval kapja; a kitevok az exponents tablaban vannak: 1 = egyenesen aranyos
-- (ketszer nehezebb gep = ketszeres rugo, igy minden tomegnel ugyanannyira ul be), 0 = nem skalazodik. Alapbol a rugo es a restLoad
-- aranyos, a csillapitas (damper) allando. FIGYELEM: ha csak a rugo aranyos, a csillapitasi tenyezo forditva aranyos a tomeggel
-- (a ketszer nehezebb gep fele annyira csillapitott); ha a nehez gepek lotyognek, a damper kitevojet emeld (pl. 0.5).
-- KEREK A TENGELYEN: a jatek a gumi deformaciojat a rugo mozgasabol szamolja (a gumi benyomodik, a maradek mozgatja a kerekagyat), ezert a
-- kerekagy akkor all fixen, ha a lenges a gumi deformacios savjan belul van (deltaY <= max - kezdeti, travel - deltaY <= kezdeti). fitToTire = true:
-- a travel es az initialCompression a gumi sajat adataibol szamolodik (travel = max deformacio, initialCompression = kezdeti / max).
-- A fitToTire csoportonkent is megadhato (pl. LOADERS.fitToTire = true): csak azon a csoporton (osztalyon) belul hat; a globalis fitToTire mindenre.
-- CSUKLO: az elso tengelyt kulon alkatreszkent csukloval tarto gepeknel (pl. MTZ) a csuklo gyari "meghajtasa" (rugo + csillapitas + nyomatek)
-- stabilizatorkent a kozepallas fele huzza es fekezi a tengelyt. A joint szorzoi (1 = gyari, 0 = nincs) ezt lazitjak; a csuklos
-- kormanyzashoz es a kabinrugozashoz nem nyul.
-- A kategoriak a Settings fajl groups szakasza szerinti CSOPORTOK (TRACTORS, HARVESTERS, LOADERS, FORESTRY); uj csoportot a groups-ban vegy fel,
-- es ide egy ugyanolyan nevu blokkot.
-- TOMEGOSZTALYOK (classes): egy csoportot az ures tomeg szerint tobb osztalyra lehet osztani. A classes tabla a csoport felso hatarait adja
-- (t, novekvo sorrendben): classes.TRACTORS = {6.0, 11.0} -> 1. osztaly: legfeljebb 6.0 t, 2.: 6.0 felett 11.0 t-ig, 3.: 11.0 t felett.
-- Az osztalyok blokkjai TRACTORS_1, TRACTORS_2, TRACTORS_3 (csoportnev_sorszam); mindegyiknek sajat refT-je, minT / maxT hatara (a skalazas
-- ezek koze szoritja a tomeget), sajat exponents tablaja es sajat elso / hatso ertekei vannak. Ha az ures tomeg ismeretlen, a kozepso osztaly
-- szamit. Ahol a csoportnak nincs classes bejegyzese (kombajn, rakodo, erdeszeti gep), a csoport sajat blokkja (pl. HARVESTERS, LOADERS) ervenyes.
-- GUMI-KORREKCIO (tire): a rugo tomeg szerinti erteket kerekenkent megszorozza a gumi merete szerint. A meret mutatoja a jatek sajat gumi-
-- deformacios sava (maxDeformation; a szelesseggel / sugarral 0.9 koruli korrelacio): szorzo = (referencia sav / a gumi sava) ^ kitevo, a
-- 1 - limit .. 1 + limit koze vagva. Szelesebb (nagyobb savu) gumi = puhabb rugo, keskenyebb = kemenyebb. A referencia tengelyenkent a
-- katalogus traktorgumijainak mediansava, igy a tipikus gumi valtozatlan. NEM nyul hozza: a teljesen gyari gephez, a gyari elso tengelyhez (MB-trac),
-- a hidraulikus elso futomuhoz, a merev (gyari lenges < minFactoryTravel) kerekhez, es ahol a rugo nincs megadva (0 = gyari rugo);
-- hianyzo / nem deformalhato / nem hiheto gumi-adatnal a szorzo 1. Alapbol BE (tire.enabled), elo kapcsolas: rsMachines tire on|off.
-- Erinti: motoros jarmuveket. A hidraulikus elso futomu (Hydro fajl) a beallitott ertekekbol indul ki.
-- Konzol: rsMachines [apply|on|off|tire on|tire off] - a vezetett jarmu kerekei es csukloi; ertek atiras (rsSet) utan: rsMachines apply
---------------------------------------------------------------------
local function axleBlock()
    return {spring = 0, damper = 0, travel = 0, initialCompression = 0, restLoad = 0, frictionScale = 0}
end

-- minT / maxT megadva: tomegosztaly-blokk (sajat hatarok es sajat kitevok); nelkuluk a blokk a globalis minT / maxT / exponents ertekeket hasznalja
local function categoryBlock(refT, minT, maxT)
    local b = {refT = refT, fitToTire = false, front = axleBlock(), rear = axleBlock(), joint = {spring = 1, damping = 1, force = 1}}
    if minT ~= nil then
        b.minT, b.maxT = minT, maxT
        b.exponents = {spring = 1, damper = 0, travel = 0, initialCompression = 0, restLoad = 1, frictionScale = 0}
    end
    return b
end

RealisticPhysics.machines = {
    enabled = true,
    minFactoryTravel = 0.03,    -- m: ennel rovidebb gyari lengesu (merev) kerekhez nem nyul (0 = azokhoz is)
    fitToTire = false,          -- true: a lenges (travel) es a nyugalmi osszenyomodas a gumi deformacios savjabol szamolodik (a kerek fixen all, csak a gumi nyomodik be)
    minT = 1.0,                 -- t: ennel konnyebb gep ugy szamit, mintha minT lenne (also hatar a skalazashoz)
    maxT = 30.0,                -- t: ennel nehezebb gep ugy szamit, mintha maxT lenne (felso hatar a skalazashoz)
    exponents = {spring = 1, damper = 0, travel = 0, initialCompression = 0, restLoad = 1, frictionScale = 0},
    factoryNames = {"unimog"},          -- teljesen gyari rugozas: ezeknek a nevreszleteknek az egyiket tartalmazo gepet sem a Gepek, sem a csillapitas modul nem erinti
    factoryFrontNames = {"mbtrac"},     -- az ELSO tengely gyari (lenges, rugo, nyugalmi helyzet, csuklo): a Gepek szakasz csak a hatso kerekekhez nyul
    fixRigidWheels = true,              -- true: a gyari MEREV tengelyes kerekeknel (lenges < minFactoryTravel) a kerekagy a gumi deformacios savjaba kerul: fixen all a tengelyen (csak a gumi nyomodik be)
    hydroFrontFactory = true,           -- true: a hidraulikus elso futomuves (Hydro) traktor elso kerekeihez a Gepek szakasz nem nyul (csak a hatsohoz)
    tire = {                            -- GUMI-KORREKCIO (lasd a fajl elejen)
        enabled = true,
        exponent = 0.5,                 -- szorzo = (ref / sav) ^ exponent (1 = a sav forditottan aranyos a rugoval, 0 = nincs hatas)
        limit = 0.2,                    -- a szorzo legfeljebb ennyivel ter el 1-tol (0.2 = 0.8 .. 1.2)
        minBand = 0.01,                 -- m: ennel kisebb gumi-sav (nem deformalhato gumi) nem szamit: szorzo 1
        maxBand = 0.2,                  -- m: ennel nagyobb gumi-sav nem hiheto (hibas mod-adat): szorzo 1
        ref = {front = 0.057, rear = 0.083},   -- m: referencia gumi-sav az elso / hatso tengelyen (a katalogus traktorgumijainak mediansava)
    },
    classes = {TRACTORS = {6.0, 11.0}},   -- tomegosztaly-hatarok csoportonkent (t, novekvo): lasd a fajl elejen
    TRACTORS_1 = categoryBlock(4.5, 1.0, 6.0),     -- traktor, ures tomeg legfeljebb 6.0 t
    TRACTORS_2 = categoryBlock(8.5, 6.0, 11.0),    -- traktor, 6.0 t felett 11.0 t-ig
    TRACTORS_3 = categoryBlock(13.0, 11.0, 15.0),  -- traktor, 11.0 t felett
    HARVESTERS = categoryBlock(12.0),
    LOADERS = categoryBlock(8.0),       -- rakodogepek: homlokrakodo, kerekes rakodo, teleszkopos, kistraktor (skid steer), villas targonca
    -- (a LOADERS blokk fitToTire = true erteket a Settings fajl adja: a rakodo kereke a tengelyen marad)
    FORESTRY = categoryBlock(12.0),
}

local MAX_LOG = 12
local KEYS = {"spring", "damper", "travel", "initialCompression", "restLoad", "frictionScale"}
local NOT_CATEGORY = {enabled = true, minFactoryTravel = true, minT = true, maxT = true, exponents = true, logged = true, logCount = true,
                      factoryNames = true, factoryFrontNames = true, hydroFrontFactory = true, fitToTire = true, fixRigidWheels = true,
                      tire = true, fixLogged = true, classes = true}

---------------------------------------------------------------------
-- GYARI GEPEK: nev szerint (a jarmu neve / gyartoja / fajlneve, kisbetuvel, csak betuk es szamok)
---------------------------------------------------------------------
local function nameNorm(s)
    if s == nil then
        return ""
    end
    return (string.lower(tostring(s)):gsub("[^%w]", ""))
end

-- A jarmu nevei (kisbetu, csak betuk / szamok): teljes nev, bolti gyarto + nev, fajlnev. Nem tarol semmit (a betolteskor hivhato)
local function vehicleNameKeys(vehicle)
    local keys = {}
    local function add(s)
        local k = nameNorm(s)
        if k ~= "" then
            keys[#keys + 1] = k
        end
    end
    local brandTitle, brandName, itemName
    pcall(function()
        local item = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
        if item ~= nil then
            itemName = item.name
            if item.brandIndex ~= nil and g_brandManager ~= nil then
                local b = g_brandManager:getBrandByIndex(item.brandIndex)
                if b ~= nil then
                    brandName, brandTitle = b.name, b.title
                end
            end
        end
    end)
    pcall(function()
        if vehicle.getFullName ~= nil then
            add(vehicle:getFullName())
        end
    end)
    add(tostring(brandTitle or "") .. " " .. tostring(itemName or ""))
    add(tostring(brandName or "") .. " " .. tostring(itemName or ""))
    add(vehicle.configFileName)
    return keys
end

local function namesContain(keys, list)
    for _, frag in ipairs(list or {}) do
        local n = nameNorm(frag)
        if n ~= "" then
            for _, k in ipairs(keys) do
                if string.find(k, n, 1, true) ~= nil then
                    return frag
                end
            end
        end
    end
    return nil
end

-- Gyari-e a jarmu: whole = teljesen (nincs rugozas-valtoztatas, csillapitas sem); front = az elso tengely gyari. Mindkettohoz a talalat nevreszlete.
function RealisticPhysics.machineFactory(vehicle)
    if vehicle == nil then
        return false, false
    end
    local c = vehicle.rsMachFactory
    if c == nil then
        local M = RealisticPhysics.machines
        local keys = vehicleNameKeys(vehicle)
        local whole = namesContain(keys, M.factoryNames)
        local front = namesContain(keys, M.factoryFrontNames)
        c = {whole = whole or false, front = front or false}
        vehicle.rsMachFactory = c
    end
    return c.whole, c.front
end

-- A tomegosztaly sorszama: a hatarok (novekvo lista) kozul hanyat halad meg a tomeg + 1; ismeretlen tomegnel a kozepso osztaly
function RealisticPhysics.machineClassIndex(limits, mass)
    local n = #limits + 1
    if mass == nil then
        return math.ceil(n / 2)
    end
    local idx = 1
    for i, lim in ipairs(limits) do
        if mass > lim then
            idx = i + 1
        end
    end
    return idx
end

-- A jarmu csoportjahoz (es tomegosztalyahoz) tartozo blokk (nil, ha nincs; ilyenkor a jarmuvet a modul nem kezeli).
-- Visszaad: blokk, a blokk neve (pl. TRACTORS_2), az osztaly tomeghatara szovegesen (vagy nil, ha nincs osztalyozas)
local function categoryOf(vehicle)
    local M = RealisticPhysics.machines
    local grp = RealisticPhysics.getGroup(vehicle)
    if grp == nil or NOT_CATEGORY[grp] then
        return nil, nil
    end
    local name, range = grp, nil
    local limits = type(M.classes) == "table" and M.classes[grp] or nil
    if type(limits) == "table" and #limits > 0 then
        local idx = RealisticPhysics.machineClassIndex(limits, (RealisticPhysics.getEmptyMass(vehicle)))
        name = grp .. "_" .. idx
        local lo, hi = limits[idx - 1], limits[idx]
        range = hi ~= nil and ("%s-%.1f t"):format(lo ~= nil and ("%.1f"):format(lo) or "0", hi) or (">%.1f t"):format(lo)
    end
    local cfg = M[name]
    if type(cfg) ~= "table" or tonumber(cfg.refT) == nil or cfg.refT <= 0 then
        return nil, nil
    end
    return cfg, name, range
end

-- true, ha a kerek a jarmu elso fele; false: hatso; nil: nem allapithato meg
local function wheelIsFront(vehicle, p)
    local wheel = p.wheel
    if wheel == nil or vehicle.rootNode == nil then
        return nil
    end
    local node = wheel.driveNode or wheel.repr or wheel.node
    if node == nil then
        return nil
    end
    local ok, _, _, z = pcall(localToLocal, node, vehicle.rootNode, 0, 0, 0)
    if not ok or z == nil then
        return nil
    end
    local center = 0
    if vehicle.size ~= nil and vehicle.size.lengthOffset ~= nil then
        center = vehicle.size.lengthOffset
    end
    return z > center
end

-- Egy ertek az adott tomegnel: alap * (tomeg / refT) ^ kitevo, a tomeg minT..maxT koze szoritva. Nincs megadva (0): nil.
function RealisticPhysics.machineValue(cfg, axle, key, mass)
    local M = RealisticPhysics.machines
    local base = tonumber(axle[key])
    if base == nil or base == 0 then
        return nil
    end
    -- a tomegosztaly-blokk sajat kitevot / hatarokat hasznal, a tobbi blokk a globalisakat
    local own = type(cfg.exponents) == "table" and tonumber(cfg.exponents[key]) or nil
    local e = own or tonumber(M.exponents[key]) or 0
    if e == 0 then
        return base
    end
    local ref = tonumber(cfg.refT) or 1
    local lo, hi = tonumber(cfg.minT) or M.minT, tonumber(cfg.maxT) or M.maxT
    local m = mass ~= nil and math.max(lo, math.min(hi, mass)) or ref
    return base * (m / ref) ^ e
end

-- Egy tengely ertekei egy adott tomegnel (tablaban); nil, ha a tengelyen nincs semmi megadva
function RealisticPhysics.machineSettings(cfg, axle, mass)
    local out, any = {}, false
    for _, k in ipairs(KEYS) do
        out[k] = RealisticPhysics.machineValue(cfg, axle, k, mass)
        any = any or out[k] ~= nil
    end
    return any and out or nil
end

-- A kerek gumijanak vizualis deformacios adatai (a jatek WheelVisualPartTire reszebol): init = kezdeti, max = legnagyobb benyomodas (m),
-- nodes = a deformalhato (morphPos shaderes) halok szama. nil, ha a kereken nincs gumi-resz.
function RealisticPhysics.tireBand(wheel)
    local list = wheel ~= nil and wheel.visualWheels or nil
    if type(list) ~= "table" or #list == 0 then
        return nil
    end
    local vw = list[#list]                  -- a jatek az utolso vizualis kerek eredmenyet hasznalja a kerek helyzetehez
    if type(vw) ~= "table" or type(vw.visualParts) ~= "table" then
        return nil
    end
    for _, part in ipairs(vw.visualParts) do
        if type(part) == "table" and tonumber(part.maxDeformation) ~= nil and tonumber(part.initialDeformation) ~= nil then
            return {init = part.initialDeformation, max = part.maxDeformation, nodes = type(part.tireNodes) == "table" and #part.tireNodes or 0}
        end
    end
    return nil
end

-- GUMI-KORREKCIO: a rugo szorzoja a gumi merete szerint (1 = nincs korrekcio). front: elso tengely (igaz) / hatso (hamis).
-- Visszaad: szorzo, a gumi adatai (vagy nil), es - ha a szorzo azert 1, mert nem alkalmazhato - az ok szovege (kulonben nil).
function RealisticPhysics.tireSpringFactor(p, front)
    local T = RealisticPhysics.machines.tire
    if type(T) ~= "table" or not T.enabled then
        return 1, nil, "ki van kapcsolva"
    end
    local b = RealisticPhysics.tireBand(p.wheel)
    if b == nil then
        return 1, nil, "nincs gumi-adat"
    end
    local maxD = tonumber(b.max)
    if maxD == nil or b.nodes <= 0 or maxD < (tonumber(T.minBand) or 0.01) or maxD > (tonumber(T.maxBand) or 0.2) then
        return 1, b, "a gumi nem deformalhato / az adata nem hiheto"
    end
    local ref = type(T.ref) == "table" and tonumber(front and T.ref.front or T.ref.rear) or nil
    if ref == nil or ref <= 0 then
        return 1, b, "nincs referencia"
    end
    local limit = math.max(0, math.min(0.9, tonumber(T.limit) or 0.2))
    local f = (ref / maxD) ^ (tonumber(T.exponent) or 0.5)
    return math.max(1 - limit, math.min(1 + limit, f)), b, nil
end

-- Fixen all-e a kerek a tengelyen: a lenges teljes tartomanyaban (0..travel) a gumi deformacioja veszi fel a mozgast, a kerekagy nem mozdul.
-- A jatek kepletei szerint (WheelVisualPartTire): deformacio = clamp(init - (hossz - deltaY), 0, max); a kerekagy akkor all, ha
-- deltaY <= max - init es travel - deltaY <= init. Visszaad: allE (igaz / hamis), vagy nil, ha nincs gumi-adat
function RealisticPhysics.wheelFixedOnAxle(p)
    local b = RealisticPhysics.tireBand(p.wheel)
    if b == nil or b.max <= 0 or b.nodes == 0 then
        return nil, b
    end
    local t = tonumber(p.suspTravel) or 0
    local d = tonumber(p.deltaYOriginal or p.deltaY) or 0
    return d <= b.max - b.init + 0.0005 and t - d <= b.init + 0.0005, b
end

local function setDamper(p, v)
    p.damperRelaxationLowSpeed = v
    p.damperRelaxationHighSpeed = v * 0.7
    p.damperCompressionLowSpeed = v * 0.9
    p.damperCompressionHighSpeed = p.damperCompressionLowSpeed * 0.2
end

-- Egy kerek atallitasa a tengely ertekei szerint (v = machineSettings eredmenye)
local function applyWheel(p, v, front)
    local tv = RealisticPhysics.wheelTravelInfo(p)
    local o = {front = front, spring0 = tonumber(p.spring), travel0 = tv.travel0, delta0 = tv.delta0, restLoad0 = tonumber(p.restLoad),
               lat0 = tonumber(p.maxLatStiffness), latLoad0 = tonumber(p.maxLatStiffnessLoad), friction0 = tonumber(p.frictionScale),
               rsDamper0 = p.rsDamper, damper0 = {p.damperRelaxationLowSpeed, p.damperRelaxationHighSpeed, p.damperCompressionLowSpeed,
               p.damperCompressionHighSpeed}}
    p.rsMachine = o
    if v.travel ~= nil or v.initialCompression ~= nil then
        local t = v.travel or tv.travel0
        local ic = v.initialCompression ~= nil and math.min(100, v.initialCompression) / 100 or (tv.travel0 > 0 and tv.comp0 / tv.travel0 or 0.5)
        local d = math.max(0, (1 - ic) * t)
        p.suspTravel = t
        p.deltaYOriginal = d
        p.deltaY = d + (p.sink or 0)
        RealisticPhysics.markDirty(p, "gepek")
    end
    if v.spring ~= nil then
        p.spring = v.spring * ((Vehicle ~= nil and Vehicle.SPRING_SCALE) or 10)
        RealisticPhysics.markDirty(p, "gepek")
    end
    if v.damper ~= nil then
        setDamper(p, v.damper)
        p.rsDamper = nil                       -- a Core csillapitas-modul ezt a kereket nem irja at
        RealisticPhysics.markDirty(p, "gepek")
    end
    if v.restLoad ~= nil and o.restLoad0 ~= nil and o.restLoad0 > 0 then
        local ratio = v.restLoad / o.restLoad0
        p.restLoad = v.restLoad
        if o.lat0 ~= nil then p.maxLatStiffness = o.lat0 * ratio end
        if o.latLoad0 ~= nil then p.maxLatStiffnessLoad = o.latLoad0 * ratio end
        p.isFrictionDirty = true
    end
    if v.frictionScale ~= nil then
        p.frictionScale = math.max(0.01, v.frictionScale)
        p.isFrictionDirty = true
    end
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
    o.v = v
end

local function restoreWheel(p)
    local o = p.rsMachine
    if o == nil then
        return false
    end
    RealisticPhysics.setWheelTravel(p, nil)
    p.spring = o.spring0
    if o.damper0 ~= nil then
        p.damperRelaxationLowSpeed, p.damperRelaxationHighSpeed = o.damper0[1], o.damper0[2]
        p.damperCompressionLowSpeed, p.damperCompressionHighSpeed = o.damper0[3], o.damper0[4]
    end
    p.rsDamper = o.rsDamper0
    if o.restLoad0 ~= nil then p.restLoad = o.restLoad0 end
    if o.lat0 ~= nil then p.maxLatStiffness = o.lat0 end
    if o.latLoad0 ~= nil then p.maxLatStiffnessLoad = o.latLoad0 end
    if o.friction0 ~= nil then p.frictionScale = o.friction0 end
    p.isFrictionDirty = true
    p.rsMachine = nil
    RealisticPhysics.markDirty(p, "gepek")
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
    return true
end

---------------------------------------------------------------------
-- Lengo elso tengely csuklo (a gyari meghajtas lazitasa)
---------------------------------------------------------------------
-- A kerek komponensenek sorszama (1 = a jarmu fo komponense, a test); nil, ha nem allapithato meg
local function wheelComponentIndex(vehicle, wheel)
    local comps = vehicle.components
    if type(comps) ~= "table" or #comps < 2 or getParent == nil then
        return nil
    end
    local byNode = {}
    for i, c in ipairs(comps) do
        if c.node ~= nil then
            byNode[c.node] = i
        end
    end
    local node = wheel.repr or wheel.driveNode or wheel.node
    if node == nil then
        return nil
    end
    for _ = 1, 64 do
        if byNode[node] ~= nil then
            return byNode[node]
        end
        local ok, parent = pcall(getParent, node)
        if not ok or parent == nil or parent == 0 then
            break
        end
        node = parent
    end
    if wheel.node ~= nil and byNode[wheel.node] ~= nil then
        return byNode[wheel.node]
    end
    return nil
end

-- Az uj meghajtas-ertekek beirasa a csuklo leirojaba (ezt olvassa a jatek, ha a csuklot ujra letrehozza) es - ha a csuklo mar letezik -
-- a fizikai motorba is
local function writeDrive(jd, axis, spring, damping, force)
    jd.rotDriveSpring[axis] = spring
    jd.rotDriveDamping[axis] = damping
    jd.maxRotDriveForce[axis] = force
    if jd.jointIndex ~= nil and jd.jointIndex ~= 0 and setJointAngularDrive ~= nil then
        local pos = jd.rotDriveRotation[axis] or 0
        local vel = jd.rotDriveVelocity[axis] or 0
        pcall(setJointAngularDrive, jd.jointIndex, axis - 1, jd.rotDriveRotation[axis] ~= nil, jd.rotDriveVelocity[axis] ~= nil, spring, damping, force, pos, vel)
    end
end

-- Azok a csuklok, amelyeket a modul kezel: {desc = jointDesc, axes = {1..3}, comp = a kereket hordozo komponens, wheels = kerekek szama}
local function findJoints(vehicle)
    local out = {}
    if type(vehicle.componentJoints) ~= "table" or vehicle.spec_wheels == nil or vehicle.spec_wheels.wheels == nil then
        return out
    end
    local wheelComps = {}
    for _, w in ipairs(vehicle.spec_wheels.wheels) do
        local idx = wheelComponentIndex(vehicle, w)
        if idx ~= nil and idx > 1 then
            wheelComps[idx] = (wheelComps[idx] or 0) + 1
        end
    end
    local artic = vehicle.spec_articulatedAxis ~= nil and vehicle.spec_articulatedAxis.componentJoint or nil
    for _, jd in pairs(vehicle.componentJoints) do
        if type(jd) == "table" and jd ~= artic and type(jd.componentIndices) == "table" and type(jd.maxRotDriveForce) == "table"
            and type(jd.rotDriveSpring) == "table" and type(jd.rotDriveDamping) == "table" and type(jd.rotDriveRotation) == "table" then
            local comp = nil
            for _, ci in ipairs(jd.componentIndices) do
                if ci ~= nil and ci > 1 and wheelComps[ci] ~= nil then
                    comp = ci
                end
            end
            if comp ~= nil then
                local axes = {}
                for i = 1, 3 do
                    -- csak a helyzet-meghajtas (rugo a kozepallas fele) van; a sebesseg-meghajtashoz nem nyul
                    local base = jd.rsJoint ~= nil and jd.rsJoint.force0[i] or tonumber(jd.maxRotDriveForce[i]) or 0
                    if base > 0.0001 and jd.rotDriveRotation[i] ~= nil then
                        axes[#axes + 1] = i
                    end
                end
                if #axes > 0 then
                    out[#out + 1] = {desc = jd, axes = axes, comp = comp, wheels = wheelComps[comp]}
                end
            end
        end
    end
    return out
end

-- A jarmu csukloinak atallitasa a kategoria joint szorzoi szerint; visszaadja az atallitott csuklo-tengelyek szamat
local function applyJoints(vehicle, cfg)
    local J = cfg.joint
    if type(J) ~= "table" or vehicle.isServer == false then
        return 0, nil
    end
    local ks = math.max(0, tonumber(J.spring) or 1)
    local kd = math.max(0, tonumber(J.damping) or 1)
    local kf = math.max(0, tonumber(J.force) or 1)
    if ks == 1 and kd == 1 and kf == 1 then
        return 0, nil                       -- gyari ertek: a csuklohoz nem nyul
    end
    local n, last = 0, nil
    for _, j in ipairs(findJoints(vehicle)) do
        local jd = j.desc
        if jd.rsJoint == nil then
            jd.rsJoint = {spring0 = {}, damping0 = {}, force0 = {}}
            for i = 1, 3 do
                jd.rsJoint.spring0[i] = tonumber(jd.rotDriveSpring[i]) or 0
                jd.rsJoint.damping0[i] = tonumber(jd.rotDriveDamping[i]) or 0
                jd.rsJoint.force0[i] = tonumber(jd.maxRotDriveForce[i]) or 0
            end
        end
        local o = jd.rsJoint
        for _, i in ipairs(j.axes) do
            writeDrive(jd, i, o.spring0[i] * ks, o.damping0[i] * kd, o.force0[i] * kf)
            n = n + 1
            last = {joint = jd, axis = i, comp = j.comp, ks = ks, kd = kd, kf = kf}
        end
    end
    return n, last
end

-- Visszaallitja a gyari meghajtast
local function restoreJoints(vehicle)
    local n = 0
    if type(vehicle.componentJoints) ~= "table" then
        return 0
    end
    for _, jd in pairs(vehicle.componentJoints) do
        local o = type(jd) == "table" and jd.rsJoint or nil
        if o ~= nil then
            for i = 1, 3 do
                if o.force0[i] > 0.0001 and jd.rotDriveRotation ~= nil and jd.rotDriveRotation[i] ~= nil then
                    writeDrive(jd, i, o.spring0[i], o.damping0[i], o.force0[i])
                    n = n + 1
                end
            end
        end
    end
    return n
end

---------------------------------------------------------------------
-- A jarmu atallitasa
---------------------------------------------------------------------
-- A jarmu kerekeinek es csukloinak atallitasa; visszaadja az atallitott kerekek szamat
function RealisticPhysics.applyMachines(vehicle)
    local M = RealisticPhysics.machines
    if not M.enabled or vehicle == nil or vehicle.spec_wheels == nil or vehicle.spec_wheels.wheels == nil or vehicle.spec_motorized == nil then
        return 0
    end
    if RealisticPhysics.isExcluded(vehicle) then
        return 0
    end
    local cfg, grp = categoryOf(vehicle)
    if cfg == nil then
        return 0
    end
    local factoryAll, factoryFront = RealisticPhysics.machineFactory(vehicle)
    if factoryAll then
        return 0                                  -- teljesen gyari gep (pl. Unimog): semmi nem valtozik
    end
    local hydroFront = false
    if M.hydroFrontFactory and RealisticPhysics.hydroProfile ~= nil then
        hydroFront = RealisticPhysics.hydroProfile(vehicle) ~= nil
    end
    local mass = RealisticPhysics.getEmptyMass(vehicle)
    local vf, vr = RealisticPhysics.machineSettings(cfg, cfg.front or {}, mass), RealisticPhysics.machineSettings(cfg, cfg.rear or {}, mass)
    local frontKept = factoryFront or hydroFront
    if frontKept then
        vf = nil                                  -- az elso tengely gyari marad (MB-trac) / a Hydro modul kezeli
    end
    local n, fitted, tired = 0, 0, 0
    if vf ~= nil or vr ~= nil then
        for _, w in ipairs(vehicle.spec_wheels.wheels) do
            local p = w.physics
            if p ~= nil and p.suspTravel ~= nil and p.rsMachine == nil then
                local front = wheelIsFront(vehicle, p)
                local v = front == true and vf or (front == false and vr or nil)
                if v ~= nil then
                    local tv = RealisticPhysics.wheelTravelInfo(p)
                    if tv.travel0 >= (M.minFactoryTravel or 0) then
                        local b = (M.fitToTire or cfg.fitToTire == true) and RealisticPhysics.tireBand(p.wheel) or nil
                        if b ~= nil and b.max >= 0.01 and b.nodes > 0 and b.init > 0 and b.init <= b.max then
                            -- a lenges a gumi teljes deformacios sava, a nyugalmi osszenyomodas pont a kezdeti deformacio: a kerekagy fixen all
                            v = setmetatable({travel = b.max, initialCompression = 100 * b.init / b.max}, {__index = v})
                            fitted = fitted + 1
                        end
                        -- gumi-korrekcio: csak ahol a tengelyen a rugo meg van adva (a gyari rugohoz nem nyul); a kivetelek (gyari gep, gyari /
                        -- hidraulikus elso tengely, merev kerek) ide mar el sem jutnak
                        local tf = 1
                        if v.spring ~= nil then
                            tf = RealisticPhysics.tireSpringFactor(p, front)
                            if tf ~= 1 then
                                v = setmetatable({spring = v.spring * tf}, {__index = v})
                                tired = tired + 1
                            end
                        end
                        applyWheel(p, v, front)
                        if p.rsMachine ~= nil then
                            p.rsMachine.tireMult = tf
                        end
                        n = n + 1
                    end
                end
            end
        end
    end
    local nj, lastJoint = 0, nil
    if not frontKept then
        nj, lastJoint = applyJoints(vehicle, cfg)    -- az elso tengely csuklojahoz csak akkor nyul, ha az elso tengely nem gyari
    end
    if n > 0 or nj > 0 then
        local file = tostring(string.match(tostring(vehicle.configFileName), "[^/]+$"))
        M.logged = M.logged or {}
        if not M.logged[file] and (M.logCount or 0) < MAX_LOG then
            M.logged[file] = true
            M.logCount = (M.logCount or 0) + 1
            local function fmt(v)
                if v == nil then return "gyari" end
                local parts = {}
                for _, k in ipairs(KEYS) do
                    if v[k] ~= nil then parts[#parts + 1] = ("%s %.3g"):format(k, v[k]) end
                end
                return table.concat(parts, ", ")
            end
            local jtxt = ""
            if lastJoint ~= nil then
                local o = lastJoint.joint.rsJoint
                local i = lastJoint.axis
                jtxt = (" | csuklo (%s. komponens): rugo %.1f -> %.1f, csillapitas %.1f -> %.1f, max. nyomatek %.1f -> %.1f"):format(tostring(lastJoint.comp),
                    o.spring0[i], o.spring0[i] * lastJoint.ks, o.damping0[i], o.damping0[i] * lastJoint.kd, o.force0[i], o.force0[i] * lastJoint.kf)
            end
            RealisticPhysics.logInfo(("RealisticPhysics: gep: %s (%s, %s t): %d kerek%s%s | elol: %s | hatul: %s%s"):format(
                file, grp, mass ~= nil and ("%.1f"):format(mass) or "?", n, fitted > 0 and (" (" .. fitted .. " gumi-savhoz igazitva)") or "",
                tired > 0 and (" (" .. tired .. " kereken gumi-korrekcio)") or "", fmt(vf), fmt(vr), jtxt))
        end
    end
    return n
end

---------------------------------------------------------------------
-- GYARI MEREV TENGELY: minden jarmu (potkocsi, balazo, munkagep, motoros gep) merev kerekei (gyari lenges < minFactoryTravel)
---------------------------------------------------------------------
-- A kerekagy akkor all fixen, ha deltaY <= max - kezdeti es lenges - deltaY <= kezdeti (lasd KEREK A TENGELYEN). A gyari merev kerekek
-- tobbnyire eleve ebben a savban vannak; ahol nem, a nyugalmi helyzetet (deltaY) a savba tolja, es ha a lenges nagyobb, mint a gumi
-- legnagyobb benyomodasa, azt arra csokkenti. A lenges nem nohet, igy a rugozast kezelo modulok (< 3 cm: kihagyjak) tovabbra sem nyulnak hozza.
-- A bolti "Merev tengely" valasztas (Shop fajl) kesobb fut, es ugyanezt a gumi-savot allitja be.
-- Visszaadja az atallitott kerekek szamat.
function RealisticPhysics.fixRigidWheels(vehicle)
    local M = RealisticPhysics.machines
    if not M.enabled or not M.fixRigidWheels or vehicle == nil or vehicle.spec_wheels == nil or vehicle.spec_wheels.wheels == nil then
        return 0
    end
    if RealisticPhysics.isExcluded(vehicle) then
        return 0
    end
    local factoryAll, factoryFront = RealisticPhysics.machineFactory(vehicle)
    if factoryAll then
        return 0
    end
    local n = 0
    for _, w in ipairs(vehicle.spec_wheels.wheels) do
        local p = w.physics
        if p ~= nil and p.suspTravel ~= nil and p.rsMachine == nil and p.rsRigidFix == nil then
            local tv = RealisticPhysics.wheelTravelInfo(p)
            local skip = tv.travel0 <= 0 or tv.travel0 >= (M.minFactoryTravel or 0)
            if not skip and factoryFront and wheelIsFront(vehicle, p) ~= false then
                skip = true
            end
            local b = not skip and RealisticPhysics.tireBand(p.wheel) or nil
            if b ~= nil and b.max >= 0.01 and b.nodes > 0 and b.init > 0 and b.init < b.max then
                local fixed = RealisticPhysics.wheelFixedOnAxle(p)
                if fixed == false then
                    local t = math.min(tv.travel0, b.max)
                    local d = math.max(t - b.init, math.min(tv.delta0, b.max - b.init))
                    if RealisticPhysics.setWheelTravel(p, t, d) then
                        p.rsRigidFix = true
                        if p.updateBase ~= nil then
                            pcall(p.updateBase, p)
                        end
                        n = n + 1
                    end
                end
            end
        end
    end
    if n > 0 then
        M.fixLogged = M.fixLogged or {}
        local file = tostring(string.match(tostring(vehicle.configFileName), "[^/]+$"))
        if not M.fixLogged[file] and (M.logCount or 0) < MAX_LOG then
            M.fixLogged[file] = true
            M.logCount = (M.logCount or 0) + 1
            RealisticPhysics.logInfo(("RealisticPhysics: merev tengely: %s: %d kerek a gumi savjaba allitva (a kerekagy fixen all)"):format(file, n))
        end
    end
    return n
end

-- Betoltes: kliensen es szerveren egyarant. A Hydro (elso futomu) fajl ELOTT fut: a Hydro mar az itt beallitott ertekeket menti
-- alapertekkent. A csuklokat a jatek mar letrehozta (addToPhysics), az onLoadFinished esemenynel mar atirhatok.
RealisticPhysics.addLoadHandler("gepek", function(vehicle)
    RealisticPhysics.applyMachines(vehicle)
    RealisticPhysics.fixRigidWheels(vehicle)
end)

local function restoreVehicle(vehicle)
    local n = 0
    if vehicle.spec_wheels ~= nil and vehicle.spec_wheels.wheels ~= nil then
        for _, w in ipairs(vehicle.spec_wheels.wheels) do
            local p = w.physics
            if p ~= nil and p.rsRigidFix then
                p.rsRigidFix = nil
                RealisticPhysics.setWheelTravel(p, nil)
                if p.updateBase ~= nil then
                    pcall(p.updateBase, p)
                end
            end
            if p ~= nil and restoreWheel(p) then
                n = n + 1
            end
        end
    end
    restoreJoints(vehicle)
    return n
end

function RealisticPhysics:consoleMachines(arg, arg2)
    local M = RealisticPhysics.machines
    local mode = arg ~= nil and string.lower(arg) or nil
    local changed = 0
    if mode == "tire" then
        -- rsMachines tire on|off: a gumi-korrekcio kapcsolasa, es azonnali ujraalkalmazas
        local a2 = arg2 ~= nil and string.lower(arg2) or nil
        if a2 == "on" or a2 == "off" then
            M.tire.enabled = (a2 == "on")
            mode = "apply"
        else
            mode = nil
        end
    end
    if mode == "on" or mode == "off" or mode == "apply" then
        if mode ~= "apply" then
            M.enabled = mode == "on"
        end
        for _, v in pairs(RealisticPhysics.getVehicles()) do
            if type(v) == "table" and v.spec_wheels ~= nil then
                v.rsMachFactory = nil
                restoreVehicle(v)
                if M.enabled then
                    changed = changed + RealisticPhysics.applyMachines(v) + RealisticPhysics.fixRigidWheels(v)
                end
            end
        end
    end
    local T = M.tire
    local lines = {("Gepek (traktor, kombajn, rakodo, erdeszeti gep): %s%s | gumi-korrekcio: %s (kitevo %.2f, hatar +-%.0f%%, ref. sav elol %.1f / hatul %.1f cm) | rsMachines [apply|on|off|tire on|tire off]"):format(
        M.enabled and "BE" or "KI", mode ~= nil and (" | atallitott kerek: " .. changed) or "", T.enabled and "BE" or "KI",
        tonumber(T.exponent) or 0, (tonumber(T.limit) or 0) * 100, (tonumber(T.ref.front) or 0) * 100, (tonumber(T.ref.rear) or 0) * 100)}
    local v = RealisticPhysics.controlledVehicle()
    if v == nil or v.spec_wheels == nil or v.spec_wheels.wheels == nil then
        lines[#lines + 1] = "Nem ulsz jarmuben."
        return table.concat(lines, "\n")
    end
    local mass = RealisticPhysics.getEmptyMass(v)
    local cfg, grp, rng = categoryOf(v)
    local fAll, fFront = RealisticPhysics.machineFactory(v)
    local hf = RealisticPhysics.hydroProfile ~= nil and RealisticPhysics.hydroProfile(v) ~= nil
    if fAll or fFront or hf then
        lines[#lines + 1] = ("GYARI: %s"):format(fAll and ("teljesen gyari (nev: " .. tostring(fAll) .. ")") or (fFront and ("elso tengely gyari (nev: " .. tostring(fFront) .. ")") or "hidraulikus elso futomu (Hydro): az elso kerekekhez a Gepek nem nyul"))
    end
    lines[#lines + 1] = ("%s | csoport %s | ures tomeg %s t | kiindulo tomeg %s t"):format(tostring(string.match(tostring(v.configFileName), "[^/]+$")),
        tostring(grp) .. (rng ~= nil and (" (" .. rng .. ")") or ""), mass and ("%.2f"):format(mass) or "?", cfg ~= nil and tostring(cfg.refT) or "-")
    for i, w in ipairs(v.spec_wheels.wheels) do
        local p = w.physics
        if p ~= nil then
            local o = p.rsMachine
            local fixed, b = RealisticPhysics.wheelFixedOnAxle(p)
            local tireTxt
            if b == nil then
                tireTxt = "gumi: nincs adat"
            elseif fixed == nil then
                tireTxt = ("gumi: nem deformalhato (max %.1f cm, %d csomopont)"):format(b.max * 100, b.nodes)
            else
                tireTxt = ("gumi: kezdeti %.1f / max %.1f cm | kerek a tengelyen: %s"):format(b.init * 100, b.max * 100, fixed and "FIXEN ALL" or "MOZOG (a lenges kilog a gumi savjabol)")
            end
            local corrTxt = ""
            if o ~= nil and T.enabled then
                local tf, _, why = RealisticPhysics.tireSpringFactor(p, o.front)
                corrTxt = why ~= nil and (" | gumi-korrekcio: nincs (" .. why .. ")") or (" | gumi-korrekcio: rugo x%.2f"):format(o.tireMult or tf)
            end
            lines[#lines + 1] = ("  kerek %d (%s) | rugo %.1f%s | csillapitas %.1f | lenges %.1f cm | deltaY %.1f cm | restLoad %.2f | frictionScale %.2f | %s%s%s"):format(
                i, o ~= nil and (o.front and "elso" or "hatso") or "-", (tonumber(p.spring) or 0) / ((Vehicle ~= nil and Vehicle.SPRING_SCALE) or 10),
                o ~= nil and " (beallitva)" or "", tonumber(p.damperRelaxationLowSpeed) or 0, (tonumber(p.suspTravel) or 0) * 100,
                (tonumber(p.deltaYOriginal or p.deltaY) or 0) * 100, tonumber(p.restLoad) or 0, tonumber(p.frictionScale) or 0, tireTxt,
                corrTxt, o ~= nil and "" or " | nincs atallitva")
        end
    end
    if type(v.componentJoints) == "table" then
        local handled = {}
        for _, j in ipairs(findJoints(v)) do
            handled[j.desc] = j
        end
        for k, jd in pairs(v.componentJoints) do
            local h = handled[jd]
            if h ~= nil then
                local parts = {}
                for _, i in ipairs(h.axes) do
                    local o = jd.rsJoint
                    parts[#parts + 1] = ("tengely %d: rugo %.1f%s, csill. %.1f%s, max. nyomatek %.1f%s"):format(i,
                        jd.rotDriveSpring[i], o ~= nil and (" (gyari " .. ("%.1f"):format(o.spring0[i]) .. ")") or "",
                        jd.rotDriveDamping[i], o ~= nil and (" (gyari " .. ("%.1f"):format(o.damping0[i]) .. ")") or "",
                        jd.maxRotDriveForce[i], o ~= nil and (" (gyari " .. ("%.1f"):format(o.force0[i]) .. ")") or "")
                end
                local ci = type(jd.componentIndices) == "table" and ("%s-%s"):format(tostring(jd.componentIndices[1]), tostring(jd.componentIndices[2])) or "?"
                lines[#lines + 1] = ("  csuklo %s (komponensek %s, %d kerek a(z) %s. komponensen, rotLimit z %.0f fok) | %s"):format(tostring(k), ci, h.wheels or 0,
                    tostring(h.comp), math.deg(jd.rotLimit ~= nil and jd.rotLimit[3] or 0), table.concat(parts, "; "))
            end
        end
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsMachines", "Gepek (traktor, kombajn, rakodo, erdeszeti gep) kerekei es csukloi: rsMachines [apply|on|off|tire on|tire off]", "consoleMachines", RealisticPhysics)
