-- Realistic Physics (FS25) - hidraulikus elso futomu: lagyabb rugo, terheles szerinti szintezes, leules leallitott motornal
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- HIDRAULIKUS ELSO FUTOMU. A valosagban nehany traktorsorozaton hidropneumatikus (vagy fuggetlen, lengokaros) elso felfuggesztes
-- van. Amelyik jarmu neve illeszkedik a 'profiles' lista valamelyik nevreszletere, az kapja:
--   springMult : az elso, lengo kerekek rugoja ennyiszerese a gyarinak (puhabb elso futomu)
--   damperMult : (nem kotelezo) az elso, lengo kerekek csillapitasa ennyiszerese a mod altal beallitottnak (a fuggetlen futomuveknel 1.5)
--   szintezes  : az elso futomu magassaga a terhelestol (homlokrakodo, elol csatolt eszkoz) fuggetlenul marad (csak jaro motornal)
--   leules     : ('kneel = true') leallitott motornal az elso futomu lassan leul, motorinditaskor visszaemelkedik
-- A NEVRESZLETEK nem fajlutvonalak: a jarmu gyartojanak es uzleti nevenek (pl. "John Deere 8R Series") ekezet-, szokoz- es
-- kisbetu-fuggetlen osszevetese, ezert a modolt jarmuvekre is mukodnek, ha a nevukben benne van (pl. "john deere 8r").
-- A nevreszlet barmilyen rovid lehet, de ne legyen tul altalanos (pl. "t7" tobb gyartonal is elofordulhat -> gyartoval egyutt add meg).
-- A '#' jel nulla vagy tobb SZAMJEGYET jelent: "john deere 8#r" megfelel ennek is: "8R Series", "8R 410", "8370R" (a modok tobbnyire a tipusszamot irjak).
-- Ha egyik nevreszlet sem illik, a 'brandFallback' (gyarto + kategoria, mint a regi modban) ad profilt a nagy markak kozepes / nagy traktorainak.
-- Konzol: rsHydro [on|off|flip|kflip|down|up|auto]  (a vezetett jarmu profilja, kerekei, a szintezes es a leules allapota)
---------------------------------------------------------------------
RealisticPhysics.hydro = {
    enabled = true,
    minTravel = 0.03,      -- m: csak azok az elso kerekek, amelyeknek a gyari lengese legalabb ennyi (a merev tengelyt nem bantja)
    profiles = {
        -- fuggetlen kerekfelfuggesztes (lagyabb rugo + szintezes + leules)
        {name = "John Deere 8R (fuggetlen)", match = {"john deere 8#r"}, exclude = {"8#rt", "8#rx"},
         springMult = 0.7, damperMult = 1.5, kneel = true, kneelDrop = 0.12},
        {name = "Fendt 900 Vario (fuggetlen)", match = {"fendt 9"}, springMult = 0.7, damperMult = 1.5, kneel = true, kneelDrop = 0.12},
        {name = "Fendt 1000 Vario (fuggetlen)", match = {"fendt 10"}, springMult = 0.7, damperMult = 1.5, kneel = true, kneelDrop = 0.12},
        -- hidropneumatikus, szintezo elso futomu (TLS, PROACTIV, Terraglide, stb.)
        {name = "John Deere 6M / 6R / 7R / 7J (TLS)", match = {"john deere 6#m", "john deere 6#r", "john deere 7#r", "john deere 7#j"},
         springMult = 0.8},
        {name = "Fendt 500 / 700 / 800 Vario", match = {"fendt 5", "fendt 7", "fendt 8"}, springMult = 0.8},
        {name = "Claas Arion / Axion (PROACTIV)", match = {"claas arion", "claas axion"}, springMult = 0.8},
        {name = "New Holland T7 / T6 / T5 (Terraglide)", match = {"new holland t7", "new holland t6", "new holland t5"},
         springMult = 0.8},
        {name = "Case IH Quantum / Puma / Magnum / Optum", match = {"case ih quantum", "case ih puma", "case ih magnum", "case ih optum"},
         springMult = 0.8},
        {name = "Steyr Terrus / Expert", match = {"steyr terrus", "steyr expert"}, springMult = 0.8},
        {name = "Massey Ferguson 5S / 6S / 7S", match = {"mf 5", "mf 6s", "mf 7s", "massey ferguson 5", "massey ferguson 6s", "massey ferguson 7s"},
         springMult = 0.8},
        {name = "Valtra T / N / G", match = {"valtra t", "valtra n", "valtra g"}, springMult = 0.8},
        {name = "Deutz-Fahr TTV", match = {"ttv"}, springMult = 0.8},
        {name = "JCB Fastrac 4000 / 8000", match = {"fastrac 4#", "fastrac 8#"}, springMult = 0.8},
        -- Nem ellenorzott jeloltek (a valosagban lehet rajtuk elso felfuggesztes) - ha kell, vedd ki a kommentbol:
        -- {name = "Fendt 300 Vario", match = {"fendt 300"}, springMult = 0.8},
        -- {name = "Valtra S", match = {"valtra s"}, springMult = 0.8},
        -- {name = "Zetor Forterra / Proxima", match = {"zetor forterra", "zetor proxima"}, springMult = 0.8},
        -- {name = "McCormick X8", match = {"mccormick x8"}, springMult = 0.8},
        -- {name = "Steyr Absolut CVT", match = {"steyr absolut"}, springMult = 0.8},
        -- {name = "Case IH Vestrum", match = {"case ih vestrum"}, springMult = 0.8},
        -- {name = "Massey Ferguson 9S", match = {"mf 9s", "massey ferguson 9s"}, springMult = 0.8},
    },
    -- GYARTO + KATEGORIA TARTALEK (mint a regi modban): ha egyik nevreszlet sem illett, a felsorolt gyartok kozepes / nagy traktorai
    -- hidropneumatikus elso futomut kapnak. Kikapcsolas: enabled = false.
    brandFallback = {
        enabled = true,
        name = "Hidropneumatikus elso futomu (gyarto + kategoria)",
        brands = {"JOHNDEERE", "FENDT", "CLAAS", "CASEIH", "NEWHOLLAND", "MASSEYFERGUSON", "VALTRA", "DEUTZFAHR",
                  "STEYR", "MCCORMICK", "KUBOTA", "JCB"},
        categories = {TRACTORSM = true, TRACTORSL = true},
        exclude = {"mt1100", "fendt 11"},
        springMult = 0.8,
    },
    -- SZINTEZES: a mod a szurt kerek-lenyomodasbol latja a terhelest, es az elso futomu nyugalmi helyzetet annyival emeli,
    -- hogy az elso resz a tervezett magassagon maradjon. Lassan es a ket kerek atlaga alapjan szintez.
    level = {
        enabled = true,
        sign = 1,              -- 1 vagy -1: ha terhelesre az elso resz lejjebb megy ahelyett, hogy emelkedne, allitsd -1-re (konzol: rsHydro flip)
        standKmh = 1.5,        -- km/h: ennel lassabban "all" a jarmu
        settleS = 1.5,         -- s: megallas utan ennyit var, mire a gyors (allo) szurest hasznalja
        filterS = 2.0,         -- s: a terheles szuresi ideje menet kozben (a zokkenok atlagolodnak)
        filterStillS = 0.6,    -- s: a terheles szuresi ideje allva
        deadband = 0.01,       -- m: ekkora elterest nem korrigal
        rate = 0.015,          -- m/s: a szintezes sebessege
        rangeFactor = 0.45,    -- a lengeshossz ekkora reszet korrigalhatja
        applyMs = 100,         -- ms: legfeljebb ilyen gyakran irja at a fizikat
    },
    -- LEULES: leallitott motornal az elso futomu 'kneelDrop' metert ul le (csak a 'kneel = true' profiloknal)
    kneel = {
        enabled = true,
        sign = 1,              -- 1 vagy -1: ha leules helyett emelkedik, allitsd -1-re (konzol: rsHydro kflip)
        lowerTime = 3.0,       -- s: ennyi ido alatt ul le a motor leallitasa utan
        raiseDelay = 2.0,      -- s: a motor inditasa utan ennyit var, mielott emelkedik
        raiseTime = 4.0,       -- s: ennyi ido alatt emelkedik fel
        maxDropOfTravel = nil, -- ha szam (pl. 1.5): a leules legfeljebb ennyiszerese a gyari lengesnek (nil = nincs korlat; a profil 'kneelDrop' erteke szamit)
    },
    -- HANG: hidraulikus zaj a leuleskor / emelkedeskor, a jatek sajat hangmintaibol (a Manitou-xml 'hydraulicOpen01' / 'hydraulicClose01' sablonjai).
    -- Kiserleti: ha a jatek hang-API-ja nem eri el, a hang nem szol, a futomu tobbi resze igy is mukodik (konzol: rsHydro mutatja).
    sound = {
        enabled = true,
        openTemplate = "hydraulicOpen01",    -- emelkedeskor
        closeTemplate = "hydraulicClose01",  -- leuleskor
        volumeScale = 2.5,     -- hangero szorzo (1.0 = a sablon gyari hangereje); halk -> noveld, hangos -> csokkentsd
        pitchScale = 1.0,
        playMs = 2500,         -- ms: ennyi ideig szol egy esemenynel
        levelMinGapS = 5.0,    -- s: a szintezes hangja legfeljebb ilyen gyakran szol
        levelMinStep = 0.004,  -- m: ekkora szintezesi valtozasnal szol a hang
    },
}

---------------------------------------------------------------------
-- NEVEK: a jarmu nevei kisbetusen, csak betuk / szamok (szokoz, kotojel, ekezet nelkul)
---------------------------------------------------------------------
local function hydroNorm(s)
    if s == nil then
        return ""
    end
    return (string.lower(tostring(s)):gsub("[^%w]", ""))
end

-- Nevreszlet -> Lua minta: kisbetu, csak betuk / szamok, a '#' nulla vagy tobb szamjegy
local function hydroPattern(needle)
    local n = string.lower(tostring(needle)):gsub("[^%w#]", "")
    n = n:gsub("#", "%%d*")
    return n
end

function RealisticPhysics.hydroKeys(vehicle)
    if vehicle.rsHydroKeys ~= nil then
        return vehicle.rsHydroKeys
    end
    local brandTitle, brandName, itemName, fullName, shortName = nil, nil, nil, nil, nil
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
            fullName = vehicle:getFullName()
        end
    end)
    pcall(function()
        if vehicle.getName ~= nil then
            shortName = vehicle:getName()
        end
    end)
    local name = itemName or shortName or ""
    local keys = {}
    local seen = {}
    local function add(s)
        local k = hydroNorm(s)
        if k ~= "" and not seen[k] then
            seen[k] = true
            keys[#keys + 1] = k
        end
    end
    add(fullName)
    add((brandTitle or "") .. " " .. name)
    add((brandName or "") .. " " .. name)
    add(vehicle.configFileName)
    vehicle.rsHydroKeys = keys
    vehicle.rsHydroBrand = brandName ~= nil and string.upper(tostring(brandName)) or nil
    return keys
end

-- Az elso illeszkedo profil es az a nevreszlet, amelyik illeszkedett (vagy nil)
function RealisticPhysics.hydroProfile(vehicle)
    if vehicle.rsHydroProf ~= nil then
        return vehicle.rsHydroProf or nil, vehicle.rsHydroHit
    end
    if vehicle.spec_wheels == nil or vehicle.spec_motorized == nil then
        vehicle.rsHydroProf = false
        return nil
    end
    local keys = RealisticPhysics.hydroKeys(vehicle)
    local function contains(needle)
        local n = hydroPattern(needle)
        if n == "" then
            return false
        end
        for _, k in ipairs(keys) do
            if string.find(k, n) ~= nil then
                return true
            end
        end
        return false
    end
    local found, hit = false, nil
    for _, pr in ipairs(RealisticPhysics.hydro.profiles) do
        local excluded = false
        for _, e in ipairs(pr.exclude or {}) do
            if contains(e) then
                excluded = true
                break
            end
        end
        if not excluded then
            for _, m in ipairs(pr.match or {}) do
                if contains(m) then
                    found, hit = pr, m
                    break
                end
            end
        end
        if found then
            break
        end
    end
    local fb = RealisticPhysics.hydro.brandFallback
    if not found and fb ~= nil and fb.enabled then
        local brand = vehicle.rsHydroBrand
        local cat = RealisticPhysics.getCategoryName(vehicle)
        local brandOk = false
        for _, b in ipairs(fb.brands or {}) do
            if brand ~= nil and b == brand then
                brandOk = true
                break
            end
        end
        if brandOk and cat ~= nil and fb.categories[cat] == true then
            local excluded = false
            for _, e in ipairs(fb.exclude or {}) do
                if contains(e) then
                    excluded = true
                    break
                end
            end
            if not excluded then
                found, hit = fb, ("gyarto: %s + kategoria: %s"):format(brand, cat)
            end
        end
    end
    vehicle.rsHydroProf = found
    vehicle.rsHydroHit = hit
    return found or nil, hit
end

---------------------------------------------------------------------
-- KEREKEK: az elso, lengo kerekek (a gyari ertekeket egyszer elmenti)
---------------------------------------------------------------------
local function hydroIsFront(vehicle, p)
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
    return z > center, z
end

local function hydroWheels(vehicle)
    local H = RealisticPhysics.hydro
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil or #spec.wheels == 0 then
        return nil
    end
    local out, all = {}, {}
    for i, w in ipairs(spec.wheels) do
        local p = w.physics
        if p == nil or p.spring == nil or p.suspTravel == nil then
            return nil
        end
        if p.rsH == nil then
            p.rsH = {spring0 = p.spring, delta0 = p.deltaYOriginal or p.deltaY or 0, travel0 = p.suspTravel, rest0 = p.restLoad}
        end
        local front, z = hydroIsFront(vehicle, p)
        local info = {index = i, z = z, travel = p.rsH.travel0}
        if front == nil then
            info.status = "ismeretlen helyzet"
        elseif not front then
            info.status = "hatso kerek, nem erinti"
        elseif p.rsH.travel0 < H.minTravel then
            info.status = ("kimarad: gyari lenges %.1f cm, minimum %.1f cm (merev tengely)"):format(p.rsH.travel0 * 100, H.minTravel * 100)
        else
            info.status = "HIDRAULIKUS"
            out[#out + 1] = p
        end
        all[#all + 1] = info
    end
    return out, all
end

---------------------------------------------------------------------
-- FIZIKA: a rugo es a nyugalmi helyzet (deltaY) atirasa. A deltaY csokkentese felemeli, novelese leultetit az elso reszt.
-- A jatek a deltaYOriginal + sink erteket hasznalja (sink = sar / viz sullyedes), ezert mindkettot igazitjuk.
---------------------------------------------------------------------
local function hydroApply(vehicle, force)
    local H = RealisticPhysics.hydro
    local st = vehicle.rsHydro
    if st == nil then
        return
    end
    local lift, mult = 0, 1
    if H.enabled then
        lift = st.levelApplied * H.level.sign - st.kneelApplied * H.kneel.sign
        mult = st.prof.springMult or 1
    end
    if not force and math.abs(lift - st.lastLift) < 0.00005 and mult == st.lastMult then
        return
    end
    st.lastLift, st.lastMult = lift, mult
    for i, p in ipairs(st.wheels) do
        local o = p.rsH
        local base = o.delta0 - lift
        p.deltaYOriginal = base
        p.deltaY = base + (p.sink or 0)
        p.spring = o.spring0 * mult
        local dm = (H.enabled and st.prof.damperMult) or nil
        if p.rsDamperMult ~= dm then
            p.rsDamperMult = dm
            RealisticPhysics.damperRefreshWheel(p)
        end
        p.rsLift = lift         -- a kerek-megjelenites ezzel korrigalja a gumi osszenyomodasat (lasd WheelVisual.update lent)
        RealisticPhysics.markDirty(p, "Hydro")
        -- azonnal ujraepiti a kerekformat (mint a regi mod), nem varja meg a kepkocka vegi frissitest
        if p.updateBase ~= nil then
            pcall(p.updateBase, p)
        end
    end
end

local function hydroMotorOn(vehicle)
    if vehicle.getIsMotorStarted ~= nil then
        local ok, v = pcall(vehicle.getIsMotorStarted, vehicle)
        if ok then
            return v == true
        end
    end
    local m = vehicle.spec_motorized
    return m ~= nil and m.isMotorStarted == true
end

---------------------------------------------------------------------
-- HANG (kiserleti): a jatek sajat hangsablonjaibol egy memoriabeli XML-lel hozunk letre mintat
---------------------------------------------------------------------
local function hydroSoundCreate(vehicle, template)
    local S = RealisticPhysics.hydro.sound
    if g_soundManager == nil or AudioGroup == nil then
        error("nincs g_soundManager / AudioGroup")
    end
    local handle = nil
    local how = "nincs XML-fuggveny"
    -- 1. ut: ures XML a memoriaban (createXMLFile), a sablon beallitasaval
    if createXMLFile ~= nil and setXMLString ~= nil then
        local h = createXMLFile("RealisticPhysicsHydro", "RealisticPhysicsHydro.xml", "vehicle")
        if h ~= nil and h ~= 0 then
            setXMLString(h, "vehicle.sounds.hydraulic#template", template)
            setXMLString(h, "vehicle.sounds.hydraulic#linkNode", "0>")
            if setXMLFloat ~= nil then
                setXMLFloat(h, "vehicle.sounds.hydraulic#volumeScale", S.volumeScale)
                setXMLFloat(h, "vehicle.sounds.hydraulic#pitchScale", S.pitchScale)
            end
            handle, how = h, "createXMLFile"
        end
    end
    -- 2. ut: XML-szoveg betoltese
    if handle == nil then
        local xml = ('<vehicle><sounds><hydraulic template="%s" linkNode="0&gt;" volumeScale="%.2f" pitchScale="%.2f"/></sounds></vehicle>'):format(
            template, S.volumeScale, S.pitchScale)
        if loadXMLFileFromMemory ~= nil then
            handle, how = loadXMLFileFromMemory("RealisticPhysicsHydro", xml), "loadXMLFileFromMemory"
        elseif XMLFile ~= nil and XMLFile.loadFromString ~= nil then
            local f = XMLFile.loadFromString("RealisticPhysicsHydro", xml, nil)
            handle, how = (f ~= nil and f.handle or nil), "XMLFile.loadFromString"
        end
    end
    if handle == nil or handle == 0 then
        error("a memoriabeli XML nem hozhato letre (" .. how .. ")")
    end
    local ok, sample = pcall(g_soundManager.loadSampleFromXML, g_soundManager, handle, "vehicle.sounds", "hydraulic",
        vehicle.baseDirectory, vehicle.components, 1, AudioGroup.VEHICLE, vehicle.i3dMappings, vehicle)
    pcall(delete, handle)
    if not ok then
        error(tostring(sample))
    end
    if sample == nil then
        error("a sablon (" .. tostring(template) .. ") nem toltheto")
    end
    return sample
end

-- kind: "open" (emelkedes) vagy "close" (leules)
local function hydroSoundPlay(vehicle, st, kind)
    local S = RealisticPhysics.hydro.sound
    if st == nil or not S.enabled then
        return
    end
    -- tobbjatekos: a szerver tovabbitja a hangot a csatlakozo klienseknek is (Sound fajl)
    if not st.remote then
        RealisticPhysics.soundRelay(vehicle, 1, kind)
    end
    if not vehicle.isClient then
        return
    end
    local snd = st.snd
    if snd == nil then
        snd = {samples = {}}
        st.snd = snd
    end
    if snd.failed then
        return
    end
    local sample = snd.samples[kind]
    if sample == nil then
        local ok, res = pcall(hydroSoundCreate, vehicle, kind == "open" and S.openTemplate or S.closeTemplate)
        if not ok then
            snd.failed, snd.why = true, tostring(res)
            if not RealisticPhysics.hydroSoundWarned then
                RealisticPhysics.hydroSoundWarned = true
                print("RealisticPhysics: a hidraulikus hang nem toltheto, hang nelkul folytatja: " .. tostring(res))
            end
            return
        end
        sample = res
        snd.samples[kind] = sample
    end
    local other = snd.samples[kind == "open" and "close" or "open"]
    if other ~= nil and g_soundManager.getIsSamplePlaying ~= nil and g_soundManager:getIsSamplePlaying(other) then
        pcall(g_soundManager.stopSample, g_soundManager, other)
    end
    local ok, err = pcall(g_soundManager.playSample, g_soundManager, sample)
    if not ok then
        snd.failed, snd.why = true, tostring(err)
        return
    end
    snd.playing, snd.stopMs = sample, S.playMs
    snd.count = (snd.count or 0) + 1
end

local function hydroSoundTick(st, dt)
    local snd = st ~= nil and st.snd or nil
    if snd == nil or snd.playing == nil then
        return
    end
    snd.stopMs = snd.stopMs - dt
    if snd.stopMs <= 0 then
        pcall(g_soundManager.stopSample, g_soundManager, snd.playing)
        snd.playing = nil
    end
end

function RealisticPhysics.hydroSoundDelete(vehicle)
    local st = vehicle.rsHydro
    if st == nil or st.snd == nil or g_soundManager == nil then
        return
    end
    for _, sample in pairs(st.snd.samples) do
        pcall(g_soundManager.deleteSample, g_soundManager, sample)
    end
    st.snd.samples = {}
    st.snd.playing = nil
end

---------------------------------------------------------------------
-- FRISSITES
---------------------------------------------------------------------
local function hydroLevelTick(vehicle, st, dt)
    local L = RealisticPhysics.hydro.level
    if not L.enabled or st.prof.level == false then
        return
    end
    -- kikapcsolt motornal nem szintez: a magassag marad, ahogy volt
    if not st.motorOn then
        st.slowT = 0
        return
    end
    if vehicle.lastSpeedReal ~= nil and math.abs(vehicle.lastSpeedReal) * 3600 >= L.standKmh then
        st.slowT = 0
    else
        st.slowT = (st.slowT or 0) + dt
    end
    local filterS = st.slowT >= L.settleS * 1000 and L.filterStillS or L.filterS

    -- az elso kerekek atlagos lenyomodasa es a tervezett (gyari rugoval, tervezett terhelesnel) lenyomodas
    local sum, ref, n, travelMax = 0, 0, 0, 0
    for _, p in ipairs(st.wheels) do
        local ni = p.netInfo
        local sl = ni ~= nil and tonumber(ni.suspensionLength) or nil
        local travel = tonumber(p.suspTravel)
        local k0 = tonumber(p.rsH.spring0)
        local rest = tonumber(p.restLoad)
        if sl ~= nil and travel ~= nil and k0 ~= nil and k0 > 0 and rest ~= nil and p.hasGroundContact ~= false then
            sum = sum + (travel - sl)
            ref = ref + rest * 9.81 / k0
            n = n + 1
            travelMax = math.max(travelMax, travel)
        end
    end
    if n == 0 then
        return
    end
    local comp, refc = sum / n, ref / n
    -- ha a ket szam nagysagrendje nem egyezik, a mertekegyseg nem stimmel: inkabb nem csinal semmit
    if refc <= 0.0005 or refc > travelMax * 3 then
        st.bad = true
        return
    end
    st.bad = nil
    st.comp = st.comp == nil and comp or (st.comp + (comp - st.comp) * math.min(1, dt / (filterS * 1000)))
    st.ref = refc

    local target = math.max(0, math.min(L.rangeFactor * travelMax, st.comp - refc))
    local diff = target - st.levelOffset
    if math.abs(diff) > L.deadband then
        local step = L.rate * dt * 0.001
        st.levelOffset = st.levelOffset + math.max(-step, math.min(step, diff))
    end
    st.applyT = st.applyT + dt
    if math.abs(st.levelOffset - st.levelApplied) > 0.0005 and st.applyT >= L.applyMs then
        local before = st.levelApplied
        st.levelApplied = st.levelOffset
        st.applyT = 0
        -- hang: csak ha elegge valtozott az utolso hang ota, es nem tul gyakran
        local S = RealisticPhysics.hydro.sound
        if math.abs(st.levelApplied - (st.soundLevel or 0)) >= S.levelMinStep and (st.soundGapMs or 0) <= 0 then
            hydroSoundPlay(vehicle, st, st.levelApplied > before and "open" or "close")
            st.soundLevel = st.levelApplied
            st.soundGapMs = S.levelMinGapS * 1000
        end
    end
end

local function hydroKneelTick(vehicle, st, dt)
    local K = RealisticPhysics.hydro.kneel
    local prof = st.prof
    if not K.enabled or not prof.kneel then
        st.kneelApplied = 0
        return
    end
    local on = st.motorOn
    if st.force == "down" then
        on = false
    elseif st.force == "up" then
        on = true
    end
    if on then
        st.onT = st.onT + dt
    else
        st.onT = 0
    end
    local target = (on and st.onT >= K.raiseDelay * 1000) and 1 or 0
    if st.lastTarget ~= nil and st.lastTarget ~= target then
        hydroSoundPlay(vehicle, st, target == 1 and "open" or "close")
    end
    st.lastTarget = target
    local speed = (target > st.lift) and (1 / (K.raiseTime * 1000)) or (1 / (K.lowerTime * 1000))
    if st.lift < target then
        st.lift = math.min(target, st.lift + speed * dt)
    elseif st.lift > target then
        st.lift = math.max(target, st.lift - speed * dt)
    end
    local k = st.lift
    local drop = prof.kneelDrop or 0.05
    if K.maxDropOfTravel ~= nil then
        drop = math.min(drop, (st.travelMin or 0.1) * K.maxDropOfTravel)
    end
    st.kneelApplied = (1 - k * k * (3 - 2 * k)) * drop
    st.kneelMoving = (st.lift ~= target)
end

function RealisticPhysics.hydroTick(vehicle, dt)
    local H = RealisticPhysics.hydro
    if vehicle.rsHydroOk == false or not vehicle.isServer then
        return
    end
    if vehicle.rsHydroOk == nil then
        local prof = RealisticPhysics.hydroProfile(vehicle)
        if prof == nil then
            vehicle.rsHydroOk = false
            return
        end
        local wheels, all = hydroWheels(vehicle)
        if wheels == nil then
            vehicle.rsHydroTries = (vehicle.rsHydroTries or 0) + 1
            if vehicle.rsHydroTries >= 20 then
                vehicle.rsHydroOk = false
                vehicle.rsHydroWhy = "a kerekek fizikaja nem toltott be"
            end
            return
        end
        if #wheels == 0 then
            vehicle.rsHydroOk = false
            vehicle.rsHydroWhy = "nincs lengo elso kerek"
            vehicle.rsHydroWheels = all
            return
        end
        local on = hydroMotorOn(vehicle)
        local travelMin = math.huge
        for _, p in ipairs(wheels) do
            travelMin = math.min(travelMin, p.rsH.travel0)
        end
        vehicle.rsHydroOk = true
        vehicle.rsHydroWheels = all
        vehicle.rsHydro = {
            prof = prof, wheels = wheels, motorOn = on, travelMin = travelMin,
            levelOffset = 0, levelApplied = 0, kneelApplied = 0, applyT = 0, slowT = 0,
            lift = on and 1 or 0, onT = on and 1e9 or 0, lastLift = 0, lastMult = 1, soundGapMs = 0,
        }
        hydroKneelTick(vehicle, vehicle.rsHydro, 0)
        hydroApply(vehicle, true)
        if dt == nil then
            return
        end
    end
    local st = vehicle.rsHydro
    if st == nil or dt == nil then
        return
    end
    st.motorOn = hydroMotorOn(vehicle)
    if st.soundGapMs > 0 then
        st.soundGapMs = st.soundGapMs - dt
    end
    if H.enabled then
        hydroKneelTick(vehicle, st, dt)
        hydroLevelTick(vehicle, st, dt)
    end
    hydroApply(vehicle, false)
    hydroSoundTick(st, dt)
    -- hogy a jarmu frissitese ne alljon le a leules / emelkedes kozben
    if (st.kneelMoving or (st.motorOn and st.comp ~= nil and math.abs(st.levelOffset - st.levelApplied) > 0.0005))
        and vehicle.raiseActive ~= nil then
        vehicle:raiseActive()
    end
end

RealisticPhysics.registerSoundModule(1, {"open", "close"}, hydroSoundPlay, hydroSoundTick)
RealisticPhysics.addTicker("hidraulika", RealisticPhysics.hydroTick, {server = true, attached = true})
RealisticPhysics.addLoadHandler("hidraulika", function(vehicle)
    RealisticPhysics.hydroTick(vehicle, nil)
end)

if Wheels ~= nil and Wheels.onDelete ~= nil then
    Wheels.onDelete = Utils.appendedFunction(Wheels.onDelete, function(self, ...)
        pcall(RealisticPhysics.hydroSoundDelete, self)
    end)
end

---------------------------------------------------------------------
-- MEGJELENITES: a jatek a kerek 'nyugalmi helyzethez kepesti' elmozdulasabol szamolja a gumi osszenyomodasat, es a kerekagyat
-- is ezzel mozgatja. Ha a futomu magassagat atallitjuk (deltaYOriginal), a jatek azt gumi-osszenyomodasnak latna: csak a gumi
-- lapulna le, a kerek nem mozdulna a kereklyukban. Ezert a gumi alakjat a mi eltolasunk nelkul szamoltatjuk, az eltolast pedig
-- visszaadjuk az agy mozgatasahoz (a kerek a karosszeriahoz kepest fel-le mozog, a gumi alakja nem valtozik).
---------------------------------------------------------------------
if WheelVisual ~= nil and WheelVisual.update ~= nil then
    WheelVisual.update = Utils.overwrittenFunction(WheelVisual.update,
        function(self, superFunc, x, y, z, xDrive, suspensionLength, steeringAngle, changed)
            local p = self.wheel ~= nil and self.wheel.physics or nil
            local lift = p ~= nil and p.rsLift or nil
            if lift == nil or lift == 0 or suspensionLength == nil then
                return superFunc(self, x, y, z, xDrive, suspensionLength, steeringAngle, changed)
            end
            local ch, sl = superFunc(self, x, y, z, xDrive, suspensionLength - lift, steeringAngle, changed)
            return ch, sl + lift
        end)
end

---------------------------------------------------------------------
-- KONZOL: rsHydro [on|off|flip|kflip|down|up|auto]
---------------------------------------------------------------------
function RealisticPhysics:consoleHydro(arg)
    local H = RealisticPhysics.hydro
    local mode = arg ~= nil and string.lower(arg) or nil
    local forceSet = nil
    if mode == "on" or mode == "off" then
        H.enabled = (mode == "on")
    elseif mode == "flip" then
        H.level.sign = -H.level.sign
    elseif mode == "kflip" then
        H.kneel.sign = -H.kneel.sign
    elseif mode == "down" or mode == "up" then
        forceSet = mode
    elseif mode == "auto" then
        forceSet = false
    end
    for _, v in pairs(RealisticPhysics.getVehicles()) do
        if type(v) == "table" and v.rsHydro ~= nil then
            if forceSet ~= nil and v == RealisticPhysics.controlledVehicle() then
                v.rsHydro.force = forceSet or nil
            end
            hydroApply(v, true)
        end
    end
    local role = g_server ~= nil and "" or " | KLIENS: a futomu a szerveren (host) szamolodik, itt nincs adat"
    local lines = {("Hidraulikus elso futomu: %s | szintezes %s (irany %s) | leules %s (irany %s) | hang %s | rsHydro [on|off|flip|kflip|down|up|auto]%s"):format(
        H.enabled and "BE" or "KI", H.level.enabled and "BE" or "KI", H.level.sign > 0 and "+" or "-",
        H.kneel.enabled and "BE" or "KI", H.kneel.sign > 0 and "+" or "-", H.sound.enabled and "BE" or "KI", role)}
    local list = RealisticPhysics.listChain(function(v)
        if v.spec_motorized == nil then
            return "nem motoros jarmu"
        end
        local prof, hit = RealisticPhysics.hydroProfile(v)
        local keys = table.concat(RealisticPhysics.hydroKeys(v), " | ")
        if prof == nil then
            return ("nincs profil (nincs illeszkedo nevreszlet) | gyarto: %s | kategoria: %s | nevek: %s"):format(
                tostring(v.rsHydroBrand), tostring(RealisticPhysics.getCategoryName(v)), keys)
        end
        local out = {("profil: %s (illeszkedett: \"%s\") | rugoszorzo x%.2f | csillapitas x%.2f%s | nevek: %s"):format(
            prof.name, tostring(hit), prof.springMult or 1, prof.damperMult or 1, prof.kneel and (" | leules " .. ("%.0f"):format((prof.kneelDrop or 0.05) * 100) .. " cm") or "", keys)}
        if v.rsHydroOk == false then
            out[#out + 1] = "  kihagyva: " .. tostring(v.rsHydroWhy or "nincs lengo elso kerek")
        end
        for _, info in ipairs(v.rsHydroWheels or {}) do
            out[#out + 1] = ("  kerek %d: z %s, gyari lenges %.1f cm -> %s"):format(info.index,
                info.z ~= nil and ("%+.2f"):format(info.z) or "?", (info.travel or 0) * 100, tostring(info.status))
        end
        local st = v.rsHydro
        if st == nil then
            out[#out + 1] = "  meg nem futott"
        else
            if st.comp ~= nil then
                out[#out + 1] = ("  szintezes: lenyomodas %.1f cm | tervezett %.1f cm | emeles %.1f cm%s"):format(
                    st.comp * 100, (st.ref or 0) * 100, st.levelApplied * 100, st.bad and " | FIGYELEM: a mertekegyseg nem stimmel" or "")
            else
                out[#out + 1] = st.bad and "  szintezes: FIGYELEM: a mertekegyseg nem stimmel" or "  szintezes: meg nincs adat (inditsd be a motort)"
            end
            if prof.kneel then
                out[#out + 1] = ("  leules: %.1f / %.1f cm | motor %s%s"):format(st.kneelApplied * 100, (prof.kneelDrop or 0.05) * 100,
                    st.motorOn and "jar" or "all", st.force ~= nil and (" | kenyszeritve: " .. tostring(st.force)) or "")
            end
            local snd = st.snd
            if snd == nil then
                out[#out + 1] = "  hang: meg nem szolt"
            elseif snd.failed then
                out[#out + 1] = "  hang: NEM MUKODIK (" .. tostring(snd.why) .. ")"
            else
                out[#out + 1] = ("  hang: OK, %d lejatszas"):format(snd.count or 0)
            end
        end
        return table.concat(out, "\n")
    end)
    for _, l in ipairs(list) do
        lines[#lines + 1] = l
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsHydro", "Hidraulikus elso futomu: rsHydro [on|off|flip|kflip|down|up|auto]", "consoleHydro", RealisticPhysics)
