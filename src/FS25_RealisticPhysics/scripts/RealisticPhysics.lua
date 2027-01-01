-- Realistic Physics (FS25)
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.
RealisticPhysics = {}

-- szerzoi azonosito (nem befolyasolja a mod mukodeset)
RealisticPhysics.credit = {8,208,207,79,59,122,92,108,153,178,14,74}
function RealisticPhysics.getCredit()
    local key, out = {90, 19, 124, 33}, {}
    for i, v in ipairs(RealisticPhysics.credit) do
        local k, r, bitv = key[(i - 1) % 4 + 1], 0, 1
        for _ = 1, 8 do
            if (v % 2) ~= (k % 2) then r = r + bitv end
            v, k, bitv = math.floor(v / 2), math.floor(k / 2), bitv * 2
        end
        out[i] = string.char(r)
    end
    return table.concat(out)
end

---------------------------------------------------------------------
-- KOZOS ALAPOK (a tobbi fajl - Hop, Trailer, Axle - ezekre epit)
---------------------------------------------------------------------

-- Kategoria-csoportok (a bolti kategoriakat csoportokba vonja ossze; amelyik nincs itt, az sajat neven csoport: TRUCKS, CARS, ...)
RealisticPhysics.groups = {
    TRACTORS = {categories = {"TRACTORSS", "TRACTORSM", "TRACTORSL"}},
    IMPLEMENTS = {categories = {"PLOWS", "SEEDERS", "DISCHARROWS", "CULTIVATORS", "POWERHARROWS", "SUBSOILERS", "PLANTERS",
                                "WEEDERS", "FORAGEMIXERS"}},
    -- potkocsik: laprugos rugozas (ez az alap MINDEN potkocsin, a nyerges / melyagyu is; a hidraulikus / legrugos csak bolti valasztassal)
    TRAILERS = {categories = {"TRAILERS", "AUGERWAGONS", "SLURRYTANKS", "MANURESPREADERS", "TRAILERSSEMI", "LOWLOADERS"},
                types = {"trailer", "trailerliftableaxle", "augerwagon", "tippingaugerwagon", "livestocktrailer", "manuretrailer",
                         "manurebarrel", "manurespreader", "watertrailer", "fueltrailer", "foragewagon", "overloadingforagewagon",
                         "mixerwagon", "baleloader", "transporttrailer", "hooklifttrailer", "hookliftcontainertrailer",
                         "cranetrailer", "forwardertrailer", "dolly", "semitrailerfront"}},
    -- legrugos / hidraulikus potkocsik: csak a bolti futomu-valasztas (Shop fajl) adja ezt a csoportot, kategoria szerint nincs tagja
    TRAILERS_AIR = {categories = {}, types = {}},
    TRAILERS_HYDRO = {categories = {}, types = {}},
    HARVESTERS = {categories = {"HARVESTERS", "FORAGEHARVESTERS", "BEETHARVESTERS", "POTATOHARVESTERS", "VEGETABLEHARVESTERS",
                                "GRAPEHARVESTERS", "OLIVEHARVESTERS", "COTTONHARVESTERS", "SUGARCANEHARVESTERS", "RICEHARVESTERS"}},
    LOADERS = {categories = {"FRONTLOADERVEHICLES", "WHEELLOADERVEHICLES", "TELELOADERVEHICLES", "SKIDSTEERS", "FORKLIFTS"}},
    FORESTRY = {categories = {"FORESTRYHARVESTERS", "FORESTRYFORWARDERS", "FORESTRYEXCAVATORS"}},
}

-- Kizart jarmuvek (a vasuti kocsik / mozdonyok a 'MISC' kategoriaban vannak)
RealisticPhysics.filter = {
    excludeCategories = {MISC = true},
    excludeNames = {"/train", "locomotive"},
}

function RealisticPhysics.getCategoryName(vehicle)
    if vehicle == nil or vehicle.configFileName == nil or g_storeManager == nil then
        return nil
    end
    local item = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    if item == nil or item.categoryName == nil then
        return nil
    end
    return string.upper(item.categoryName)
end

function RealisticPhysics.getTypeName(vehicle)
    if vehicle == nil then
        return nil
    end
    local t = vehicle.typeName
    if t == nil and vehicle.type ~= nil then
        t = vehicle.type.name
    end
    if t == nil then
        return nil
    end
    t = string.lower(tostring(t))
    return string.match(t, "[^%.]+$") or t
end

-- A jarmu csoportja: bolti kategoria alapjan (csoport vagy a kategoria sajat neve); ha nincs kategoria, a tipus alapjan; egyebkent nil
function RealisticPhysics.getGroup(vehicle)
    -- bolti futomu-valasztas (Shop fajl): ha a vevo a boltban merev / laprugos / legrugos futomuvet valasztott, az dont
    local forcedFn = RealisticPhysics.suspensionGroup
    if forcedFn ~= nil and vehicle ~= nil then
        local ok, forced = pcall(forcedFn, vehicle)
        if ok and forced ~= nil then
            return forced
        end
    end
    local idx = RealisticPhysics.groupIndex
    if idx == nil then
        idx = {cat = {}, typ = {}}
        for group, def in pairs(RealisticPhysics.groups) do
            for _, c in ipairs(def.categories or {}) do
                idx.cat[string.upper(c)] = group
            end
            for _, t in ipairs(def.types or {}) do
                idx.typ[string.lower(t)] = group
            end
        end
        RealisticPhysics.groupIndex = idx
    end
    local cat = RealisticPhysics.getCategoryName(vehicle)
    if cat ~= nil then
        return idx.cat[cat] or cat
    end
    local typ = RealisticPhysics.getTypeName(vehicle)
    if typ ~= nil then
        return idx.typ[typ]
    end
    return nil
end

function RealisticPhysics.getVehicles()
    local m = g_currentMission
    if m == nil then
        return {}
    end
    if m.vehicleSystem ~= nil and m.vehicleSystem.vehicles ~= nil then
        return m.vehicleSystem.vehicles
    end
    return m.vehicles or {}
end

-- A jatekos altal vezetett jarmu (a legfelso vontato)
function RealisticPhysics.controlledVehicle()
    local m = g_currentMission
    local vehicle = nil
    if g_localPlayer ~= nil and g_localPlayer.getCurrentVehicle ~= nil then
        local ok, v = pcall(g_localPlayer.getCurrentVehicle, g_localPlayer)
        if ok then
            vehicle = v
        end
    end
    if vehicle == nil and m ~= nil then
        vehicle = m.controlledVehicle
        if vehicle == nil and m.getControlledVehicle ~= nil then
            local ok, v = pcall(m.getControlledVehicle, m)
            if ok then
                vehicle = v
            end
        end
    end
    if vehicle ~= nil and vehicle.getRootVehicle ~= nil then
        vehicle = vehicle:getRootVehicle()
    end
    return vehicle
end

-- BOLTI KAPCSOLO: a jarmu bolti lapjan a "Realistic Physics" valasztas (Be / Ki). Ki (2. valasztek) eseten a mod EGYSEGESEN semmihez
-- nem nyul ezen a jarmun: nem fut rajta egyik ticker / betoltes-kezelo sem, a csillapitas, a tapadas, a rugozas es a tobbi gyari marad.
-- Az alapertelmezett (es a regi mentesek jarmuvei) a Be. A valasztast a jatek a jarmuvel egyutt menti es szinkronizalja.
RealisticPhysics.physicsConfigName = "rsPhysics"
function RealisticPhysics.physicsOff(vehicle)
    if vehicle == nil then
        return false
    end
    local cached = vehicle.rsOffCache
    if cached ~= nil then
        return cached
    end
    local conf = vehicle.configurations
    if type(conf) ~= "table" then
        return false    -- a konfiguraciok meg nem ismertek: nem tarolja el
    end
    local v = conf[RealisticPhysics.physicsConfigName]
    if type(v) == "table" then
        v = v.index or v.configIndex or v.id or v[1]
    end
    local off = tonumber(v) == 2
    vehicle.rsOffCache = off
    return off
end

-- true, ha a jarmu a kizart jarmuvek koze tartozik (vasuti kocsi / mozdony), vagy a boltban kikapcsoltak rajta a modot
function RealisticPhysics.isExcluded(vehicle)
    if RealisticPhysics.physicsOff(vehicle) then
        return true, "a bolti Realistic Physics valasztas: Ki"
    end
    local W = RealisticPhysics.filter
    local cat = RealisticPhysics.getCategoryName(vehicle)
    if cat ~= nil and W.excludeCategories[cat] then
        return true, "a(z) " .. cat .. " kategoria ki van zarva"
    end
    local name = string.lower(tostring(vehicle.configFileName or "") .. " " .. tostring(RealisticPhysics.getTypeName(vehicle) or ""))
    for _, part in ipairs(W.excludeNames) do
        if string.find(name, part, 1, true) then
            return true, "kizart nev: " .. part
        end
    end
    return false
end

-- Motor nelkuli, csatolhato, legalabb 2 kerekes eszkoz (potkocsi, kerekes munkagep); a vasuti kocsik kimaradnak
function RealisticPhysics.implementEligible(vehicle)
    local spec = vehicle.spec_wheels
    if vehicle.spec_motorized ~= nil then
        return false, "motoros jarmu"
    end
    if vehicle.spec_attachable == nil then
        return false, "nem csatolhato eszkoz"
    end
    if spec == nil or spec.wheels == nil or #spec.wheels < 2 then
        return false, "kevesebb mint 2 kerek"
    end
    local excluded, why = RealisticPhysics.isExcluded(vehicle)
    if excluded then
        return false, why
    end
    return true
end

-- TICKEREK: a modulok (Hop, Trailer, Axle, csillapitas) ide regisztralnak egy frissito fuggvenyt.
--   opts.attached: a csatolt (vontatott) jarmuveket is frissiti a vontato frissitesekor (a potkocsi sajat frissitese nem biztos, hogy fut)
--   opts.server / opts.client: csak a szerveren (egyjatekos modban is) / csak kliensen fut
-- Egy jarmuvet egy kepkockan belul egy ticker csak egyszer frissit.
RealisticPhysics.tickers = {}
function RealisticPhysics.addTicker(name, fn, opts)
    opts = opts or {}
    RealisticPhysics.tickers[#RealisticPhysics.tickers + 1] = {
        name = name, fn = fn, attached = opts.attached == true, server = opts.server == true, client = opts.client == true,
    }
end

local function runTicker(t, vehicle, dt)
    if t.server and not vehicle.isServer then
        return
    end
    if RealisticPhysics.physicsOff(vehicle) then
        return
    end
    if t.client and vehicle.isClient == false then
        return
    end
    local stamp = vehicle.rsTickStamp
    if stamp == nil then
        stamp = {}
        vehicle.rsTickStamp = stamp
    end
    local now = g_time
    if now ~= nil and stamp[t.name] == now then
        return
    end
    stamp[t.name] = now
    local ok, err = pcall(t.fn, vehicle, dt)
    if not ok and not t.failed then
        t.failed = true
        print(("RealisticPhysics: %s hiba: %s"):format(t.name, tostring(err)))
    end
end

function RealisticPhysics.tickAttached(vehicle, dt, depth)
    if vehicle.getAttachedImplements == nil then
        return
    end
    for _, imp in ipairs(vehicle:getAttachedImplements()) do
        local obj = imp.object
        if obj ~= nil and obj ~= vehicle then
            for _, t in ipairs(RealisticPhysics.tickers) do
                if t.attached then
                    runTicker(t, obj, dt)
                end
            end
            if (depth or 0) < 3 then
                RealisticPhysics.tickAttached(obj, dt, (depth or 0) + 1)
            end
        end
    end
end

-- BETOLTES-KEZELOK: a jarmu teljes betoltese utan egyszer futnak (a komponensek tomegei ekkor mar ismertek)
RealisticPhysics.loadHandlers = {}
function RealisticPhysics.addLoadHandler(name, fn)
    RealisticPhysics.loadHandlers[#RealisticPhysics.loadHandlers + 1] = {name = name, fn = fn}
end

local loadEvent = nil
local updateEvent = nil
if Wheels ~= nil then
    if Wheels.onLoadFinished ~= nil then
        loadEvent = "onLoadFinished"
    elseif Wheels.onPostLoad ~= nil then
        loadEvent = "onPostLoad"
    end
    updateEvent = Wheels.onUpdate ~= nil and "onUpdate" or "onUpdateTick"
end
if loadEvent ~= nil then
    Wheels[loadEvent] = Utils.appendedFunction(Wheels[loadEvent], function(self, ...)
        for _, h in ipairs(RealisticPhysics.loadHandlers) do
            local ok, err = pcall(function()
                if not RealisticPhysics.physicsOff(self) then
                    h.fn(self)
                end
            end)
            if not ok and not h.failed then
                h.failed = true
                print(("RealisticPhysics: %s (betoltes) hiba: %s"):format(h.name, tostring(err)))
            end
        end
    end)
else
    print("RealisticPhysics: FIGYELEM: a betoltes utani kezelok nem koethetok be (Wheels.onLoadFinished/onPostLoad nincs)")
end
if updateEvent ~= nil and Wheels[updateEvent] ~= nil then
    Wheels[updateEvent] = Utils.appendedFunction(Wheels[updateEvent], function(self, dt, ...)
        for _, t in ipairs(RealisticPhysics.tickers) do
            runTicker(t, self, dt)
        end
        local ok, err = pcall(RealisticPhysics.tickAttached, self, dt, 0)
        if not ok and not RealisticPhysics.attachedErr then
            RealisticPhysics.attachedErr = true
            print("RealisticPhysics: csatolt jarmuvek frissitese hiba: " .. tostring(err))
        end
    end)
else
    print("RealisticPhysics: FIGYELEM: a frissitesek nem koethetok be (Wheels.onUpdate/onUpdateTick nincs)")
end

-- A vezetett jarmu es a hozza csatolt jarmuvek (max. 10 sor) a konzolos diagnosztikahoz; describe(v) adja a sor vegi szoveget
function RealisticPhysics.listChain(describe)
    local lines, seen = {}, {}
    local function add(v, tag)
        if v == nil or seen[v] or #lines >= 10 or v.spec_wheels == nil then
            return
        end
        seen[v] = true
        local name = string.match(tostring(v.configFileName), "[^/]+$") or tostring(v.configFileName)
        lines[#lines + 1] = ("[%s] %s | kategoria: %s | sebesseg: %s | %s"):format(tag, name,
            tostring(RealisticPhysics.getCategoryName(v)),
            v.lastSpeedReal ~= nil and ("%.1f km/h"):format(math.abs(v.lastSpeedReal) * 3600) or "ismeretlen", describe(v))
    end
    local function chain(vehicle, depth)
        if vehicle == nil or vehicle.getAttachedImplements == nil or depth > 3 then
            return
        end
        for _, imp in ipairs(vehicle:getAttachedImplements()) do
            add(imp.object, "csatolt")
            chain(imp.object, depth + 1)
        end
    end
    local cv = RealisticPhysics.controlledVehicle()
    if cv ~= nil then
        add(cv, "vezetett")
        chain(cv, 0)
    end
    if #lines == 0 then
        lines[1] = "Nem ulsz jarmuben."
    end
    return lines
end

---------------------------------------------------------------------
-- KOZPONTI BEALLITASOK. Amit a mod nem listaz itt, az a jatek eredeti erteke marad.
-- 1. LEPES - forcePointRatio: az eroatadasi pont helye a kereken (0..1), MINDEN kereken, minden jarmuvon.
---------------------------------------------------------------------
RealisticPhysics.core = {
    forcePointRatio = 0.9,
    debug = false,          -- true: tajekoztato sorok a logba (kerekenkent az eredeti es az uj ertek, jarmuvenkenti peldak)
}

-- Tajekoztato naplosor: CSAK hibakeresesi modban (core.debug = true) kerul a log.txt-be. A hibak es figyelmeztetesek mindig megjelennek.
function RealisticPhysics.logInfo(text)
    local c = RealisticPhysics.core
    if c ~= nil and c.debug then
        print(text)
    end
end

---------------------------------------------------------------------
-- 2. LEPES: csillapitas (damper) azokra a jarmuvekre, amelyeken a valosagban NINCS lengescsillapito:
-- traktorok, potkocsik, munkagepek (eke, tarcsa, vetogep stb.), kombajnok, rakodok, erdeszeti gepek.
-- Ezek gyari csillapitasa helyett a mod erteke kerul a kerekekre. Az ertek a jarmu tomegetol fugg:
--   massFromT alatt 'value', fole tonnankent 'perTonne'-nal nagyobb (pl. 7 t -> 5.4, 11 t -> 6.2), legfeljebb 'maxValue'.
-- Csoportonkent (groups) egyedi beallitas is megadhato; ami ott nincs, arra a fenti (alap) ertekek ervenyesek.
-- POTKOCSIK (TRAILERS csoport): az alap 4, es a tomegbe a RAKOMANY is beleszamit (useLoad = true): a csillapitas
-- rakodas kozben a terheleshez igazodik (legfeljebb updateS masodpercenkent, es csak ha legalabb minStep-pel valtozna).
-- useLoad = false: a potkocsinal is az ures tomeg szamit.
-- A tobbi csillapitas-mezot a jatek sajat szabalya szerint szarmaztatjuk (relaxation high 70%, compression low 90%,
-- compression high 20% ebbol). Azokon a jarmuveken, ahol a valosagban VAN lengescsillapito (auto, kamion, motor),
-- a gyari csillapitas marad.
---------------------------------------------------------------------
RealisticPhysics.damper = {
    enabled = true,
    value = 5,          -- alap csillapitas
    massFromT = 5.0,    -- t: ettol a tomegtol emelkedik
    perTonne = 0.2,     -- ennyivel no tonnankent massFromT felett
    maxValue = 10,      -- felso korlat
    -- Minimalis csillapitasi tenyezo (zeta, 1 = kritikus csillapitas): kerekenkent legalabb c = 2 * zeta * sqrt(rugo * tomeg/kerek)
    -- (gyari csillapitasnal nem nagyobb). A tomeg szerinti ertek (fent) nagy rugonal es kis tomegnel ~0.03-0.05 tenyezot ad: az ilyen
    -- gep allva is "cseng" (finoman le-fel ugral). 0 = nincs minimum (csak a tomeg szerinti ertek). Konzol: rsDamper zeta <ertek>
    zetaMin = 0.20,
    -- A minimum miatt a csillapitas legfeljebb eddig emelkedik (a tomeg szerinti ertek ezt meghaladhatja, max. maxValue-ig). Igy a
    -- tractorok / munkagepek 5-tol kb. 7-8-ig kapnak csillapitast, nem tobbet: eletszeru marad a lenges. Konzol: rsDamper max <ertek>
    zetaMaxValue = 7.5,
    -- A rakomany (toltes) is szamit a tomegbe, igy a megtoltott szoro / permetezo / vetogep is jo csillapitast kap.
    useLoad = true,
    minStep = 1.0,      -- ennyi valtozasnal kisebbet nem frissit (a kerek ujraepul minden frissitesnel)
    updateS = 1.5,      -- s: legfeljebb ilyen gyakran frissit
    -- Bolti kategoriankent egyedi beallitas (pl. PLOWS, FERTILIZERSPREADERS, TRACTORSL): csak a megadott mezok irjak felul a csoport / alap
    -- ertekeket, a tobbi marad. Peldak: PLOWS = {zetaMaxValue = 9}, TRACTORSL = {value = 3, zetaMin = 0.15}. Mezok: value, massFromT,
    -- perTonne, maxValue, zetaMin, zetaMaxValue, useLoad.
    categories = {},
    -- csoportonkenti egyedi beallitas (a csoport neve a RealisticPhysics.groups szerint)
    groups = {
        -- POTKOCSIK: a csillapitas csak az URES tomegbol szamolodik, egyszer (useLoad = false): a rakodas kozbeni tomegvaltozas nem
        -- irja ujra a kereket (az ujraepites pattogast okozott). Nincs zeta-minimum sem: egyszeru, fix ertekek.
        -- Laprugo (es merev tengely): 5 alap, 5 t ures tomeg felett tonnankent +0.2. Hidraulikus: x1.4, legrugos: x2 (a szintezett
        -- futomuvon a Potkocsi-futomu fajl a rugoszorzoval meg megszorozza).
        TRAILERS = {
            value = 5,
            massFromT = 5.0,   -- t: ettol az (ures) tomegtol emelkedik
            perTonne = 0.2,    -- ennyivel no tonnankent massFromT felett
            maxValue = 12,     -- felso korlat
            useLoad = false,   -- false: csak az ures tomeg szamit
            zetaMin = 0,       -- 0 = nincs minimum
            zetaMaxValue = 12,
            minStep = 0.5,
            updateS = 1.5,
        },
        TRAILERS_HYDRO = {     -- 5 * 1.4
            value = 7,
            massFromT = 5.0,
            perTonne = 0.28,
            maxValue = 17,
            useLoad = false,
            zetaMin = 0,
            zetaMaxValue = 17,
            minStep = 0.5,
            updateS = 1.5,
        },
        TRAILERS_AIR = {       -- 5 * 2
            value = 10,
            massFromT = 5.0,
            perTonne = 0.4,
            maxValue = 24,
            useLoad = false,
            zetaMin = 0,
            zetaMaxValue = 24,
            minStep = 0.5,
            updateS = 1.5,
        },
    },
    -- bolti kategoriak (nagybetuvel), amelyeknek a gyari csillapitasa marad
    keepCategories = {CARS = true, TRUCKS = true, MOTORBIKES = true},
    -- jarmutipusok (kisbetuvel), amelyeknek a gyari csillapitasa marad - csak akkor szamit, ha a bolti kategoria nem ismert
    keepTypes = {car = true, carfillable = true, motorbike = true},
}

RealisticPhysics.count = 0
RealisticPhysics.stats = {}      -- kategoria -> {set = db, kept = db, unknown = db}
RealisticPhysics.massLogged = {} -- kategoria -> true (az elso jarmu tomegenek kiirasa)

local getCategoryName = RealisticPhysics.getCategoryName
local getTypeName = RealisticPhysics.getTypeName

-- A jarmu ures tomege tonnaban (es honnan szamoltuk), vagy nil, ha meg nem ismert
function RealisticPhysics.getEmptyMass(vehicle)
    if vehicle.getDefaultMass ~= nil then
        local ok, v = pcall(vehicle.getDefaultMass, vehicle)
        if ok and type(v) == "number" and v > 0 then
            return v, "default"
        end
    end
    if type(vehicle.components) == "table" and #vehicle.components > 0 then
        local sum, all = 0, true
        for _, c in ipairs(vehicle.components) do
            if type(c.defaultMass) == "number" then
                sum = sum + c.defaultMass
            else
                all = false
            end
        end
        if all and sum > 0 then
            return sum, "components"
        end
    end
    if vehicle.getTotalMass ~= nil then
        local ok, v = pcall(vehicle.getTotalMass, vehicle, true)
        if ok and type(v) == "number" and v > 0 then
            return v, "total"
        end
    end
    return nil, nil
end

-- A jarmu csillapitas-beallitasai: az alapertekek, rajtuk a csoportjahoz tartozo (damper.groups), majd a bolti kategoriahoz tartozo
-- (damper.categories) egyedi beallitas - csak a megadott mezok irjak felul az elozot
function RealisticPhysics.damperParams(vehicle)
    local d = RealisticPhysics.damper
    local group = RealisticPhysics.getGroup(vehicle)
    local cat = RealisticPhysics.getCategoryName(vehicle)
    local g = (group ~= nil and d.groups ~= nil) and d.groups[group] or nil
    local c = (cat ~= nil and d.categories ~= nil) and d.categories[cat] or nil
    if c == nil then
        return g or d
    end
    local cache = RealisticPhysics.damperParamsCache
    if cache == nil then
        cache = {}
        RealisticPhysics.damperParamsCache = cache
    end
    local key = cat .. "|" .. tostring(group)
    local m = cache[key]
    if m == nil then
        m = {}
        for k, v in pairs(d) do
            if type(v) ~= "table" then
                m[k] = v
            end
        end
        for k, v in pairs(g or {}) do
            m[k] = v
        end
        for k, v in pairs(c) do
            m[k] = v
        end
        cache[key] = m
    end
    return m
end

-- A csillapitas erteke a tomeg (t) alapjan; ismeretlen tomegnel az alap ertek
function RealisticPhysics.damperForMass(mass, prm)
    prm = prm or RealisticPhysics.damper
    local v = prm.value
    if mass ~= nil and mass > prm.massFromT then
        v = v + (mass - prm.massFromT) * prm.perTonne
    end
    return math.max(prm.value, math.min(prm.maxValue or v, v))
end

-- A kerek ujraepitesenek kerese (p.isPositionDirty). A tag a kero modul neve (csak informacio).
function RealisticPhysics.markDirty(p, tag)
    p.isPositionDirty = true
end

local function setDamperFields(p, v)
    v = v * (p.rsDamperMult or 1)   -- a hidraulikus futomu profil (Hydro fajl) szorzoja, ha van
    p.damperRelaxationLowSpeed = v
    p.damperRelaxationHighSpeed = v * 0.7
    p.damperCompressionLowSpeed = v * 0.9
    p.damperCompressionHighSpeed = p.damperCompressionLowSpeed * 0.2
end

-- A kerek mar beallitott (alap) csillapitasat ujra beirja a jelenlegi szorzoval (p.rsDamperMult)
function RealisticPhysics.damperRefreshWheel(p)
    if p.rsDamper ~= nil then
        setDamperFields(p, p.rsDamper)
        RealisticPhysics.markDirty(p, "hidr-csill")
    end
end

-- "set": a kerek megkapja az uj csillapitast; "kept": gyari marad (auto, kamion, motor); "unknown": nem besorolhato, gyari marad
function RealisticPhysics.damperDecision(cat, typ)
    local d = RealisticPhysics.damper
    if cat ~= nil then
        if d.keepCategories[cat] then
            return "kept"
        end
        return "set"
    end
    if typ ~= nil then
        if d.keepTypes[typ] then
            return "kept"
        end
        return "set"
    end
    return "unknown"
end

---------------------------------------------------------------------
-- LENGESHOSSZ (suspTravel) atallitasa: a kerek nyugalmi helyzete (deltaY = a lengesnek az a resze, ami a felfuggesztes tetejetol
-- a kerek nyugalmi helyzeteig er) ugy valtozik, hogy a gyari nyugalmi osszenyomodas (suspTravel - deltaY) ne valtozzon: a kocsi
-- magassaga nem valtozik, csak a lenges hossza. Nagyobb lengesnel a plusz lenges FELFELE (a huppanokhoz), kisebbnel a felso
-- resz rovidul. A gyari ertekeket a kerek egyszer elmenti (p.rsTV). travel = nil: visszaall a gyari ertekre.
-- Fontos: a hivas utan a kerek ujraepitesehez a hivonak kell gondoskodnia (p.isPositionDirty beallitva; updateBase opcionalis).
---------------------------------------------------------------------
function RealisticPhysics.wheelTravelInfo(p)
    if p.rsTV == nil then
        local t0 = tonumber(p.suspTravel) or 0
        local d0 = tonumber(p.deltaYOriginal) or tonumber(p.deltaY) or 0
        p.rsTV = {travel0 = t0, delta0 = d0, comp0 = math.max(0, t0 - d0)}
    end
    return p.rsTV
end

function RealisticPhysics.setWheelTravel(p, travel, restDelta)
    local tv = RealisticPhysics.wheelTravelInfo(p)
    if tv.travel0 <= 0 then
        return false
    end
    local t, d
    if travel == nil then
        t, d = tv.travel0, tv.delta0
    else
        t = travel
        d = restDelta or math.max(0.002, travel - tv.comp0)     -- restDelta: a nyugalmi helyzet (deltaY) megadva; egyebkent a gyari osszenyomodas marad
    end
    p.suspTravel = t
    p.deltaYOriginal = d
    p.deltaY = d + (p.sink or 0)
    RealisticPhysics.markDirty(p, "lenges")
    return true
end

-- Kerek betoltesekor: besorolas, es az ALAP csillapitas (a tomeg ekkor meg nem megbizhato; a betoltes utan finomitjuk)
function RealisticPhysics.applyDamper(p)
    local d = RealisticPhysics.damper
    if d == nil or not d.enabled or d.value == nil or d.value <= 0 then
        return nil
    end
    local cat, typ = getCategoryName(p.vehicle), getTypeName(p.vehicle)
    local decision = RealisticPhysics.damperDecision(cat, typ)
    if decision == "set" and RealisticPhysics.machineFactory ~= nil and (RealisticPhysics.machineFactory(p.vehicle)) then
        decision = "kept"       -- teljesen gyari gep (pl. Unimog): a csillapitas is gyari marad
    end
    local prm = RealisticPhysics.damperParams(p.vehicle)

    local key = cat or ("tipus:" .. tostring(typ))
    local st = RealisticPhysics.stats[key]
    if st == nil then
        st = {set = 0, kept = 0, unknown = 0}
        RealisticPhysics.stats[key] = st
        local what = "gyari marad"
        if decision == "set" then
            what = prm.useLoad and "MOD (tomeg + rakomany szerint)" or "MOD (tomeg szerint)"
        end
        RealisticPhysics.logInfo(("RealisticPhysics: uj kategoria: %s (tipus: %s) -> csillapitas: %s (elso kerek gyari csillapitasa: %s)"):format(
            tostring(cat), tostring(typ), what, tostring(p.damperRelaxationLowSpeed)))
    end
    st[decision] = st[decision] + 1

    if decision ~= "set" or prm.value == nil or prm.value <= 0 then
        return false, cat, typ
    end
    if p.rsDamper0 == nil then
        p.rsDamper0 = tonumber(p.damperRelaxationLowSpeed)    -- a gyari csillapitas (a minimum ennel nem lehet nagyobb)
    end
    setDamperFields(p, prm.value)
    p.rsDamper = prm.value
    return true, cat, typ
end

-- Egy kerek csillapitasa: a tomeg szerinti ertek (vMass), de legalabb a zetaMin csillapitasi tenyezohoz tartozo (c = 2*zeta*sqrt(k*m)),
-- ahol m = a jarmu tomege / kerekek szama. A minimum a gyari csillapitasnal es a capValue-nal (zetaMaxValue) nem nagyobb.
function RealisticPhysics.wheelDamperValue(p, vMass, mass, nWheels, zeta, capValue)
    local v = vMass
    if zeta ~= nil and zeta > 0 and nWheels > 0 and mass ~= nil and mass > 0 then
        local k = tonumber(p.spring)
        if k ~= nil and k > 0 then
            local c = 2 * zeta * math.sqrt(k * mass / nWheels)
            local f = p.rsDamper0
            if f ~= nil and f > 0 and c > f then
                c = f
            end
            if capValue ~= nil and capValue > 0 and c > capValue then
                c = capValue
            end
            if c > v then
                v = c
            end
        end
    end
    return v
end

-- A betoltes utan (es ha a tomeg meg nem volt ismert, utana nehany masodpercig ujra): a tomeg szerinti csillapitas beallitasa.
-- A kerek a kovetkezo postUpdate-ben ujraepul a megvaltozott ertekkel (ugyanez a mechanizmus, amit a jatek sajat
-- tengely-rugozasa is hasznal), betoltes kozben meg a fizikaba kerules ugyis az uj erteket hasznalja.
-- Ha a jarmu csoportjanal useLoad = true (potkocsi), a frissites tovabb is fut: a rakomany valtozasaval a csillapitas is igazodik
-- (legfeljebb updateS masodpercenkent, es csak ha az ertek legalabb minStep-pel valtozna).
function RealisticPhysics.refreshDamper(vehicle, dt)
    if vehicle.rsDamperDone and not vehicle.rsDamperLoad then
        return
    end
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil then
        return
    end
    local wheels = {}
    for _, wheel in ipairs(spec.wheels) do
        local p = wheel.physics
        if p ~= nil and p.rsDamper ~= nil then
            wheels[#wheels + 1] = p
        end
    end
    if #wheels == 0 then
        vehicle.rsDamperDone = true
        vehicle.rsDamperLoad = nil
        return
    end

    local prm = RealisticPhysics.damperParams(vehicle)
    if dt ~= nil then
        vehicle.rsDamperTimer = (vehicle.rsDamperTimer or 0) - dt
        if vehicle.rsDamperTimer > 0 then
            return
        end
        if vehicle.rsDamperLoad then
            vehicle.rsDamperTimer = (prm.updateS or 1.5) * 1000
        else
            vehicle.rsDamperTimer = 1000
            vehicle.rsDamperTries = (vehicle.rsDamperTries or 0) + 1
            if vehicle.rsDamperTries > 30 then
                vehicle.rsDamperDone = true
                return
            end
        end
    end

    local mass, src = nil, nil
    if prm.useLoad and vehicle.getTotalMass ~= nil then
        local ok, tm = pcall(vehicle.getTotalMass, vehicle, true)
        if ok and type(tm) == "number" and tm > 0 then
            mass, src = tm, "rakomannyal"
        end
    end
    if mass == nil then
        mass, src = RealisticPhysics.getEmptyMass(vehicle)
    end
    if mass == nil then
        return
    end
    local vMass = RealisticPhysics.damperForMass(mass, prm)
    local zeta = prm.zetaMin or RealisticPhysics.damper.zetaMin or 0
    local capValue = prm.zetaMaxValue or RealisticPhysics.damper.zetaMaxValue
    local minStep = prm.minStep or RealisticPhysics.damper.minStep or 0.5
    local nWheels = #spec.wheels
    local first = not vehicle.rsDamperDone
    vehicle.rsDamperMass, vehicle.rsDamperSrc = mass, src
    -- kerekenkent: a tomeg szerinti ertek, de legalabb a zetaMin csillapitasi tenyezohoz tartozo
    local want, sum, changed = {}, 0, first or vehicle.rsDamperValue == nil
    for i, p in ipairs(wheels) do
        local v = RealisticPhysics.wheelDamperValue(p, vMass, mass, nWheels, zeta, capValue)
        want[i] = v
        sum = sum + v
        if math.abs(v - p.rsDamper) >= minStep then
            changed = true
        end
    end
    local v = sum / #wheels
    if changed then
        vehicle.rsDamperValue = v
        for i, p in ipairs(wheels) do
            if math.abs(want[i] - p.rsDamper) > 0.001 then
                setDamperFields(p, want[i])
                p.rsDamper = want[i]
                RealisticPhysics.markDirty(p, "csill")
            end
        end
    end
    vehicle.rsDamperDone = true
    vehicle.rsDamperLoad = (prm.useLoad == true) or nil

    local cat = getCategoryName(vehicle) or "?"
    if not RealisticPhysics.massLogged[cat] then
        RealisticPhysics.massLogged[cat] = true
        RealisticPhysics.logInfo(("RealisticPhysics: %s: pelda: %s tomege %.1f t (%s) -> csillapitas %.2f"):format(
            cat, tostring(string.match(tostring(vehicle.configFileName), "[^/]+$")), mass, tostring(src), v))
    end
end

function RealisticPhysics.safeRefreshDamper(vehicle, dt)
    local ok, err = pcall(RealisticPhysics.refreshDamper, vehicle, dt)
    if not ok and not RealisticPhysics.damperErr then
        RealisticPhysics.damperErr = true
        print("RealisticPhysics: csillapitas hiba: " .. tostring(err))
    end
end

RealisticPhysics.addLoadHandler("csillapitas", function(vehicle)
    if vehicle.isServer then
        RealisticPhysics.safeRefreshDamper(vehicle, nil)
    end
end)

RealisticPhysics.addTicker("csillapitas", function(vehicle, dt)
    if not vehicle.rsDamperDone or vehicle.rsDamperLoad then
        RealisticPhysics.safeRefreshDamper(vehicle, dt)
    end
end, {server = true, attached = true})

function RealisticPhysics.onWheelLoaded(p)
    if RealisticPhysics.physicsOff(p.vehicle) then
        return    -- bolti valasztas: Ki - gyari kerek
    end
    local value = RealisticPhysics.core.forcePointRatio
    local before = p.forcePointRatio
    if value ~= nil and value >= 0 and value <= 1 then
        p.forcePointRatio = value
    end

    local damperBefore = p.damperRelaxationLowSpeed
    local damperSet, cat, typ = RealisticPhysics.applyDamper(p)

    RealisticPhysics.count = RealisticPhysics.count + 1
    if RealisticPhysics.count == 1 then
        local d = RealisticPhysics.damper
        local tr = (d ~= nil and d.groups ~= nil) and d.groups.TRAILERS or nil
        RealisticPhysics.logInfo(("RealisticPhysics: forcePointRatio = %s minden kereken (elso kerek gyari erteke: %s); csillapitas %s (alap: %s, %s t felett +%s/t, max: %s; potkocsi alap: %s)"):format(
            tostring(value), tostring(before), d ~= nil and d.enabled and "BE" or "KI",
            tostring(d ~= nil and d.value), tostring(d ~= nil and d.massFromT), tostring(d ~= nil and d.perTonne),
            tostring(d ~= nil and d.maxValue), tostring(tr ~= nil and tr.value)))
    end
    if RealisticPhysics.core.debug then
        print(("RealisticPhysics: %s | kat: %s, tipus: %s | forcePointRatio %s -> %s | csillapitas %s -> %s%s"):format(
            tostring(p.vehicle ~= nil and p.vehicle.configFileName), tostring(cat), tostring(typ),
            tostring(before), tostring(p.forcePointRatio), tostring(damperBefore), tostring(p.damperRelaxationLowSpeed),
            damperSet and " (MOD, alap)" or ""))
    end
end

-- Konzol: rsDamper -> kategoriankent hany kerek kapott uj csillapitast, es a legnehezebb jarmuvek tomege / csillapitasa
function RealisticPhysics:consoleSummary(arg, arg2)
    local note = nil
    local sub = arg ~= nil and string.lower(arg) or nil
    if sub == "max" then
        local m = tonumber(arg2)
        if m == nil then
            note = ("zeta-felso korlat: %.1f (rsDamper max <2..30>: a minimum ennel nagyobb csillapitast nem ir elo; alap csoportok)"):format(RealisticPhysics.damper.zetaMaxValue or 0)
        else
            m = math.max(2, math.min(30, m))
            RealisticPhysics.damper.zetaMaxValue = m
            RealisticPhysics.damperParamsCache = nil
            local n = 0
            for _, v in pairs(RealisticPhysics.getVehicles()) do
                if v.isServer and v.spec_wheels ~= nil and v.rsDamperValue ~= nil then
                    v.rsDamperDone, v.rsDamperValue, v.rsDamperTimer, v.rsDamperTries = nil, nil, nil, nil
                    RealisticPhysics.safeRefreshDamper(v, nil)
                    n = n + 1
                end
            end
            note = ("zeta-felso korlat = %.1f (alap csoportok), %d jarmu ujraszamolva"):format(m, n)
        end
    elseif sub == "zeta" then
        local z = tonumber(arg2)
        if z == nil then
            note = ("zeta-minimum: %.2f (rsDamper zeta <0..1.5>: elo allitas minden csoportra)"):format(RealisticPhysics.damper.zetaMin or 0)
        else
            z = math.max(0, math.min(1.5, z))
            local d = RealisticPhysics.damper
            d.zetaMin = z
            RealisticPhysics.damperParamsCache = nil
            for _, g in pairs(d.groups or {}) do
                g.zetaMin = z
            end
            local n = 0
            for _, v in pairs(RealisticPhysics.getVehicles()) do
                if v.isServer and v.spec_wheels ~= nil and v.rsDamperValue ~= nil then
                    v.rsDamperDone, v.rsDamperValue, v.rsDamperTimer, v.rsDamperTries = nil, nil, nil, nil
                    RealisticPhysics.safeRefreshDamper(v, nil)
                    n = n + 1
                end
            end
            note = ("zeta-minimum = %.2f minden csoportra, %d jarmu ujraszamolva"):format(z, n)
        end
    end
    local names = {}
    for key in pairs(RealisticPhysics.stats) do
        names[#names + 1] = key
    end
    table.sort(names)
    local lines = {("RealisticPhysics: %d kerek betoltve. Kategoria: uj csillapitas / gyari marad / nem besorolhato"):format(RealisticPhysics.count)}
    if note ~= nil then
        lines[#lines + 1] = note
    end
    for _, key in ipairs(names) do
        local st = RealisticPhysics.stats[key]
        lines[#lines + 1] = ("  %s: %d / %d / %d"):format(key, st.set, st.kept, st.unknown)
    end

    local list = {}
    for _, v in pairs(RealisticPhysics.getVehicles()) do
        if v.rsDamperValue ~= nil then
            list[#list + 1] = v
        end
    end
    table.sort(list, function(x, y) return x.rsDamperMass > y.rsDamperMass end)
    lines[#lines + 1] = "A legnehezebb jarmuvek (tomeg t | csillapitas; potkocsinal a mostani tomeg a rakomannyal egyutt):"
    for i = 1, math.min(12, #list) do
        local v = list[i]
        lines[#lines + 1] = ("  %s | %.1f t (%s) | %.2f"):format(
            tostring(string.match(tostring(v.configFileName), "[^/]+$")), v.rsDamperMass, tostring(v.rsDamperSrc), v.rsDamperValue)
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsDamper", "RealisticPhysics: csillapitas osszegzes (kategoriak, tomegek); rsDamper zeta <0..1.5>: minimalis csillapitasi tenyezo; rsDamper max <2..30>: a minimum felso korlata", "consoleSummary", RealisticPhysics)

-- Betoltesi hook: minden kerek XML betoltese utan, a finalize() elott
WheelPhysics.loadFromXML = Utils.overwrittenFunction(WheelPhysics.loadFromXML,
    function(self, superFunc, xmlObject)
        local result = superFunc(self, xmlObject)
        if result then
            local ok, err = pcall(RealisticPhysics.onWheelLoaded, self)
            if not ok then
                print("RealisticPhysics: hiba: " .. tostring(err))
            end
        end
        return result
    end)
