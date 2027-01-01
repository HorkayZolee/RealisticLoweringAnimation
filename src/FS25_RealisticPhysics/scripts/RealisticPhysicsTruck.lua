-- Realistic Physics (FS25) - kamion futomu: laprugo / legrugo (hatul, vagy elol-hatul)
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- KAMION FUTOMU. A bolti kategoriaja TRUCKS (motoros) jarmuvek MINDEN lengo kereke kozos ALAP rugozast kap, a gyari rugotol
-- es csillapitastol fuggetlenul (a gyari ertekek csak biztonsagi hatarok): tengelyenkent (elso / hatso) laprugos vagy
-- legrugos valtozatban. A valasztast a Shop fajl adja (bolti "Futomu" valasztas); ha nincs, a 'default' setup ervenyes.
--   setups: laprugo (mind a ket tengely), legrugo hatul (elol laprugo), legrugo elol-hatul
--
-- ALAP (minden kamion): a kerekek lengese (suspTravel) 0.20 m (T.travel; ahol a gyari mar nagyobb, az marad). A rugo a kerek
--   nyugalmi terhelesebol (restLoad) szamolodik, hogy a sajatfrekvencia a megadott legyen:
--     rugo = (nyugalmi terheles) * (2 * pi * frekvencia)^2,
--   a csillapitas pedig a csillapitasi tenyezobol (zeta): c = zeta * 2 * sqrt(rugo * tomeg). Az ules magassagat (deltaY) a gyari
--   ertekre emeli vissza (a puhabb rugo melyebb nyugalmi osszenyomodasat kompenzalja), igy a kamion nem ul le a puha rugotol.
--   Biztonsagi hatarok: a rugo a gyari 5% - 300%-a koze, a nyugalmi osszenyomodas legfeljebb a lenges 55%-a, a csillapitas a
--   gyari 5% - 150%-a koze esik. A nagyon rovid (< minTravel) lengesu, merev kerekekhez nem nyul.
-- LAPRUGO: allando rugo (kb. 1.8 Hz elol, 2.3 Hz hatul), zeta 0.40.
-- LEGRUGO: puhabb (kb. 1.5 Hz), zeta 0.40, es a rugo merevsege a terheleshez igazodik (a legzsak nyomasa a terheleshez), ezert a
--   sajatfrekvencia allando marad, a rakomany / a csatolt nyerges potkocsi nem ulteti le a kamiont.
-- LEULES / FELEMELES (csak legrugo): leallitott motornal a legrugos tengely kneel.drop (6.5 cm) -rel leul, kneel.lowerS (30 mp)
--   alatt; a motor inditasa utan kneel.raiseDelayS (2 mp) varakozas utan kneel.raiseS (4 mp) alatt felemelkedik. A magassag
--   a deltaY eltolasaval valtozik (mint a regi mod legrugoja). Konzol: rsTruck down|up|auto a vezetett kamionra.
-- AUTOMATA SZINTEZES (csak legrugo): a tengely kerekeinek atlagos terhelese / nyugalmi terhelese (szurve) adja a "legnyomast":
--   a rugo ezzel aranyosan modosul. Gyors: terhelesnovekedesnel level.raiseS, csokkenesnel level.lowerS alatt all be.
-- A kerek-fizika (rugo, csillapitas, ules, lenges) csak a szerveren / egyjatekos modban modosul.
-- Konzol: rsTruck [on|off|...] - a vezetett kamion setupja, tengelyei, kerekei, rugoi es a szintezes allapota
---------------------------------------------------------------------
RealisticPhysics.truck = {
    enabled = true,
    categories = {TRUCKS = true},
    minWheels = 4,
    minTravel = 0.03,       -- m: ennel kisebb gyari lengesu kerekhez nem nyul (merev tengely)
    minRestT = 0.3,         -- t: ennel kisebb nyugalmi terhelesu kereket kihagy (nincs megbizhato adat)
    travel = 0.17,          -- m: a kamion kerekek lengese (laprugo es legrugo is)
    default = "airRear",    -- ha nincs bolti valasztas (pl. a mentesben mar meglevo kamion)
    setups = {
        leaf = {front = "leaf", rear = "leaf"},
        airRear = {front = "leaf", rear = "air"},
        airBoth = {front = "air", rear = "air"},
    },
    -- ALAP rugozas hatarai es tartalek ertekei (minden kamion minden lengo kerekere)
    base = {
        maxCompressFrac = 0.55, -- nyugalmi allapotban legfeljebb a lenges ennyi resze nyomodik ossze
        springMin = 0.05,       -- a rugo a gyari rugo ennyi - ennyiszerese koze esik
        springMax = 3.0,
        damperMin = 0.05,       -- a csillapitas a gyari ertek ennyi - ennyiszerese koze esik
        damperMax = 1.5,
        fallbackMult = 0.5,     -- ha a gyari csillapitas mertekegysege nem hiheto: gyari * ez * sqrt(uj rugo / gyari rugo)
    },
    -- a ket valtozat tengelyenkenti hangolasa: freq = sajatfrekvencia (Hz), zeta = csillapitasi tenyezo
    types = {
        leaf = {front = {freq = 1.8, zeta = 0.40}, rear = {freq = 2.3, zeta = 0.40}},
        air = {front = {freq = 1.5, zeta = 0.40}, rear = {freq = 1.5, zeta = 0.40}},
    },
    -- LEULES / FELEMELES a motor ki- / bekapcsolasakor (csak legrugos tengelyeken)
    kneel = {
        enabled = true,
        drop = 0.065,         -- m: ennyivel ul le a legrugos tengely leallitott motornal
        sign = 1,             -- 1 vagy -1: ha a jarmu leules helyett emelkedik, allitsd -1-re (konzol: rsTruck kflip)
        lowerS = 30.0,        -- s: ennyi ido alatt ul le a motor leallitasa utan
        raiseDelayS = 2.0,    -- s: a motor inditasa utan ennyit var, mielott emelkedik
        raiseS = 4.0,         -- s: ennyi ido alatt emelkedik fel
        minStep = 0.0004,     -- m: ennyi valtozasnal kisebbet nem ir at
        applyMs = 80,         -- ms: legfeljebb ilyen gyakran ir at (a kerek ujraepul minden atirasnal)
    },
    level = {
        warmupS = 4.0,        -- s: betoltes utan ennyit var, mielott a terheleshez igazodik
        everyS = 0.25,        -- s: legfeljebb ilyen gyakran vizsgal / ir at
        raiseS = 3.0,         -- s: terhelesnovekedes: ennyi ido alatt all be a legnyomas (~95%)
        lowerS = 6.0,         -- s: terhelescsokkenes: ennyi ido alatt all be (~95%)
        settleFrac = 3.0,     -- a beallasi ido / ez = az elsorendu kovetes idoallandoja
        standKmh = 1.5,       -- km/h: ennel lassabban "all" a jarmu
        settleS = 1.5,        -- s: megallas utan ennyit var, mire a gyors (allo) szurest hasznalja
        filterS = 1.0,        -- s: a terheles zajszurese menet kozben
        filterStillS = 0.3,   -- s: a terheles zajszurese allva
        minRatio = 0.4,       -- a terheles / nyugalmi terheles arany also korlatja
        maxRatio = 3.0,       -- felso korlat
        minStep = 0.03,       -- ennyi (aranyos) valtozasnal kisebbet nem ir at (a kerek ujraepul minden atirasnal)
        badRatio = 10,        -- ennel nagyobb (vagy 1/ennel kisebb) arany: a mertekegyseg nem stimmel, nem szamol
    },
    -- HANG: leveg-sziszeges a leuleskor / felemelkedeskor / szintezeskor. mode = "file": sajat, hosszu sziszegesek a mod sounds/ mappajabol
    -- (a jatek gyari mintai csak rovid pisszenesek); ha a fajl nem toltheto, a jatek sajat sablonjara ('compressedAir',
    -- 'truckBrakeRegulatorValve', az FH16 hangfajljabol) all vissza. mode = "template": mindig a gyari sablon.
    -- Kiserleti: ha a jatek hang-API-ja nem eri el, nem szol, a futomu igy is mukodik.
    sound = {
        enabled = true,
        mode = "file",
        files = {raise = "sounds/airRaise.ogg", lower = "sounds/airLower.ogg", levelUp = "sounds/airLevelUp.ogg",
                 levelDown = "sounds/airLevelDown.ogg"},
        fileMs = {raise = 5600, lower = 14000, levelUp = 2800, levelDown = 3400},   -- ms: a fajlok hossza
        fileVolume = 1.0,     -- sajat fajlok hangereje (halk -> noveld, hangos -> csokkentsd)
        innerRadius = 4,      -- m: eddig teljes hangero
        outerRadius = 45,     -- m: ennel messzebb nem hallatszik
        raiseTemplate = "compressedAir",             -- tartalek (gyari sablon): felemelkedeskor (a legzsak tolt)
        lowerTemplate = "truckBrakeRegulatorValve",  -- tartalek (gyari sablon): leengedeskor (a leveg kiengedese)
        volumeScale = 1.9,    -- a gyari sablonok hangero szorzoja (1.0 = gyari hangero)
        pitchScale = 1.0,
        playMs = 2500,        -- ms: a gyari sablonok ennyi ideig szolnak egy esemenynel
        minStep = 0.06,       -- a legnyomas ekkora (aranyos) valtozasanal szol a hang
        minGapS = 4.0,        -- s: ket hang kozott legalabb ennyi ido
        afterS = 10.0,        -- s: betoltes utan ennyi ideig nem szol (az indulo igazodas ne sziszegjen)
    },
}

local G = 9.81
-- a mod mappaja (a sajat hangfajlokhoz): a fajl betoltesekor erheto el
RealisticPhysics.modDirectory = RealisticPhysics.modDirectory or g_currentModDirectory
local TWO_PI = 2 * math.pi

-- Kamion-e (motoros, TRUCKS kategoria, legalabb minWheels kerek, nem kizart)
function RealisticPhysics.truckEligible(vehicle)
    local T = RealisticPhysics.truck
    if vehicle == nil or vehicle.spec_wheels == nil or vehicle.spec_motorized == nil then
        return false, "nem motoros jarmu"
    end
    local spec = vehicle.spec_wheels
    if spec.wheels == nil or #spec.wheels < T.minWheels then
        return false, "kevesebb mint " .. T.minWheels .. " kerek"
    end
    local excluded, why = RealisticPhysics.isExcluded(vehicle)
    if excluded then
        return false, why
    end
    local cat = RealisticPhysics.getCategoryName(vehicle)
    if cat == nil or T.categories[cat] ~= true then
        return false, "a kategoria (" .. tostring(cat) .. ") nem kamion"
    end
    return true
end

-- A jarmu setupja: a bolti valasztas, vagy az alap
function RealisticPhysics.truckSetupKey(vehicle)
    local T = RealisticPhysics.truck
    local fn = RealisticPhysics.suspensionChoice
    if fn ~= nil then
        local ok, c, isTruck = pcall(fn, vehicle)
        if ok and c ~= nil and isTruck and T.setups[c.key] ~= nil then
            return c.key
        end
    end
    return T.default
end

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

local function setDamper(p, v)
    p.damperRelaxationLowSpeed = v
    p.damperRelaxationHighSpeed = v * 0.7
    p.damperCompressionLowSpeed = v * 0.9
    p.damperCompressionHighSpeed = p.damperCompressionLowSpeed * 0.2
end

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

-- Egy kerek terv-adatai (egyszer): az ALAP rugo (a nyugalmi terhelesbol, a frekvenciabol) es az ules-emeles
local function wheelPlan(p, kind, axle)
    local T = RealisticPhysics.truck
    local B = T.base
    local o = p.rsT
    local ty = T.types[kind][axle]
    local rest = o.rest0
    local plan = {kind = kind, axle = axle, zeta = ty.zeta, freq = ty.freq}
    -- a gyari csillapitasi tenyezo: ha nem hiheto, a mertekegyseg nem stimmel -> a gyari ertekbol szamol
    local zf = o.damper0 / (2 * math.sqrt(o.spring0 * rest))
    plan.zetaFactory = zf
    plan.unitsBad = zf < 0.03 or zf > 3
    local k = math.max(rest * (TWO_PI * ty.freq) ^ 2, rest * G / (B.maxCompressFrac * o.travel1))
    k = clamp(k, o.spring0 * B.springMin, o.spring0 * B.springMax)
    plan.k = k
    -- m: a gyari rugohoz kepest az uj rugo nyugalmi osszenyomodasanak kulonbsege -> a nyugalmi helyzetet (deltaY) ennyivel
    -- visszaemeljuk (pozitiv = puhabb rugo, negativ = kemenyebb)
    local lift = rest * G / k - rest * G / o.spring0
    plan.lift = clamp(lift, -o.comp0, math.max(0, o.delta1 - 0.005))
    return plan
end

-- A tervet ralepteti a kerekre. ratio: a legnyomas (terheles / nyugalmi terheles aranya), csak legrugonal szamit
-- Megjegyzes: a rugo valtoztatasa es a deltaY emelese egymast ellensulyozza a jatek tengelyhossz-szamolasaban
-- (suspensionLength - deltaYOriginal), ezert a gumi lapulasat csak a leules (kneel) miatt kell korrigalni (p.rsLift).
local function wheelApply(p, ratio)
    local T = RealisticPhysics.truck
    local B = T.base
    local o = p.rsT
    local plan = o.plan
    local isAir = plan.kind == "air"
    local m = isAir and ratio or 1
    local k = plan.k * m
    local c
    if plan.unitsBad then
        c = o.damper0 * B.fallbackMult * math.sqrt(k / o.spring0)
    else
        c = plan.zeta * 2 * math.sqrt(k * o.rest0 * m)
        c = clamp(c, B.damperMin * o.damper0, B.damperMax * o.damper0 * math.max(1, m))
    end
    local delta = o.delta1 - plan.lift + (isAir and (o.kneel or 0) or 0)    -- a leules a deltaY novelese (a kocsi lejjebb ul)
    p.spring = k
    setDamper(p, c)
    p.suspTravel = o.travel1
    p.deltaYOriginal = delta
    p.deltaY = delta + (p.sink or 0)
    -- a gumi lapulasanak korrekcioja (lasd a Hydro fajl WheelVisual.update): a leules a jatek szemeben gumi-osszenyomodas lenne
    p.rsLift = (isAir and (o.kneel or 0) ~= 0) and -(o.kneel) or nil
    o.k, o.c, o.lift = k, c, plan.lift
    RealisticPhysics.markDirty(p, "Truck")
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
end

-- Visszaallitja a gyari ertekeket (rsTruck off)
local function wheelRestore(p)
    local o = p.rsT
    if o == nil then
        return
    end
    p.spring = o.spring0
    p.suspTravel = o.travel0
    p.deltaYOriginal = o.delta0
    p.deltaY = o.delta0 + (p.sink or 0)
    p.rsLift = nil
    o.k, o.c, o.lift = nil, nil, nil
    setDamper(p, o.damper0)
    RealisticPhysics.markDirty(p, "Truck")
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
end

local function truckSetup(vehicle)
    local T = RealisticPhysics.truck
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil or #spec.wheels == 0 then
        return nil
    end
    local key = RealisticPhysics.truckSetupKey(vehicle)
    local setup = T.setups[key] or T.setups[T.default]
    local groups = {front = {wheels = {}}, rear = {wheels = {}}}
    local info = {}
    for i, w in ipairs(spec.wheels) do
        local p = w.physics
        if p == nil or p.spring == nil or p.suspTravel == nil or p.damperRelaxationLowSpeed == nil then
            return nil
        end
        if p.rsT == nil then
            local tv = RealisticPhysics.wheelTravelInfo(p)
            local travel1 = math.max(tv.travel0, T.travel)
            p.rsT = {
                spring0 = p.spring, delta0 = tv.delta0, travel0 = tv.travel0, comp0 = tv.comp0,
                travel1 = travel1, delta1 = math.max(0.002, travel1 - tv.comp0),
                rest0 = tonumber(p.restLoad) or 0, damper0 = p.damperRelaxationLowSpeed,
            }
        end
        local o = p.rsT
        local front = wheelIsFront(vehicle, p)
        local row = {index = i, travel = o.travel0, travel1 = o.travel1, rest = o.rest0}
        if front == nil then
            row.status = "ismeretlen helyzet"
        elseif o.travel0 < T.minTravel then
            row.status = ("kimarad: gyari lenges %.1f cm (merev tengely)"):format(o.travel0 * 100)
        elseif o.rest0 < T.minRestT or o.spring0 <= 0 or o.damper0 <= 0 then
            row.status = "kimarad: nincs megbizhato nyugalmi terheles / rugo / csillapitas"
        else
            local axle = front and "front" or "rear"
            local kind = setup[axle]
            o.plan = wheelPlan(p, kind, axle)
            row.axle, row.kind = axle, kind
            row.status = (axle == "front" and "ELSO " or "HATSO ") .. (kind == "air" and "LEGRUGO" or "LAPRUGO")
            local g = groups[axle]
            g.kind = kind
            g.wheels[#g.wheels + 1] = p
        end
        info[#info + 1] = row
    end
    return key, groups, info
end

---------------------------------------------------------------------
-- HANG (kiserleti): a jatek sajat hangsablonjaibol egy memoriabeli XML-lel hozunk letre mintat (mint a Hydro fajl)
---------------------------------------------------------------------
-- Egy hangminta letrehozasa memoriabeli XML-bol. file ~= nil: sajat hangfajl (baseDir = a mod mappaja); kulonben a jatek sablonja (template).
local function truckSoundBuild(vehicle, template, file, baseDir)
    local S = RealisticPhysics.truck.sound
    if g_soundManager == nil or AudioGroup == nil then
        error("nincs g_soundManager / AudioGroup")
    end
    local handle = nil
    local how = "nincs XML-fuggveny"
    if createXMLFile ~= nil and setXMLString ~= nil then
        local h = createXMLFile("RealisticPhysicsTruck", "RealisticPhysicsTruck.xml", "vehicle")
        if h ~= nil and h ~= 0 then
            local key = "vehicle.sounds.airSuspension"
            setXMLString(h, key .. "#linkNode", "0>")
            if file ~= nil then
                setXMLString(h, key .. "#file", file)
                if setXMLFloat ~= nil then
                    setXMLFloat(h, key .. "#volume", S.fileVolume)
                    setXMLFloat(h, key .. "#innerRadius", S.innerRadius)
                    setXMLFloat(h, key .. "#outerRadius", S.outerRadius)
                    setXMLFloat(h, key .. "#fadeOut", 0.4)
                end
            else
                setXMLString(h, key .. "#template", template)
                if setXMLFloat ~= nil then
                    setXMLFloat(h, key .. "#volumeScale", S.volumeScale)
                    setXMLFloat(h, key .. "#pitchScale", S.pitchScale)
                end
            end
            handle, how = h, "createXMLFile"
        end
    end
    if handle == nil then
        local attrs
        if file ~= nil then
            attrs = ('file="%s" volume="%.2f" innerRadius="%.1f" outerRadius="%.1f" fadeOut="0.4"'):format(file, S.fileVolume, S.innerRadius, S.outerRadius)
        else
            attrs = ('template="%s" volumeScale="%.2f" pitchScale="%.2f"'):format(template, S.volumeScale, S.pitchScale)
        end
        local xml = ('<vehicle><sounds><airSuspension %s linkNode="0&gt;"/></sounds></vehicle>'):format(attrs)
        if loadXMLFileFromMemory ~= nil then
            handle, how = loadXMLFileFromMemory("RealisticPhysicsTruck", xml), "loadXMLFileFromMemory"
        elseif XMLFile ~= nil and XMLFile.loadFromString ~= nil then
            local f = XMLFile.loadFromString("RealisticPhysicsTruck", xml, nil)
            handle, how = (f ~= nil and f.handle or nil), "XMLFile.loadFromString"
        end
    end
    if handle == nil or handle == 0 then
        error("a memoriabeli XML nem hozhato letre (" .. how .. ")")
    end
    local ok, sample = pcall(g_soundManager.loadSampleFromXML, g_soundManager, handle, "vehicle.sounds", "airSuspension",
        baseDir, vehicle.components, 1, AudioGroup.VEHICLE, vehicle.i3dMappings, vehicle)
    pcall(delete, handle)
    if not ok then
        error(tostring(sample))
    end
    if sample == nil then
        error("a hang (" .. tostring(file or template) .. ") nem toltheto")
    end
    return sample
end

local TEMPLATE_OF = {raise = "raiseTemplate", levelUp = "raiseTemplate", lower = "lowerTemplate", levelDown = "lowerTemplate"}

-- kind: raise / lower / levelUp / levelDown. Visszaad: minta, lejatszasi ido (ms), forras ("file" vagy "sablon")
local function truckSoundCreate(vehicle, kind)
    local S = RealisticPhysics.truck.sound
    local dir = RealisticPhysics.modDirectory or g_currentModDirectory
    if S.mode == "file" and dir ~= nil and S.files[kind] ~= nil then
        local ok, res = pcall(truckSoundBuild, vehicle, nil, S.files[kind], dir)
        if ok and res ~= nil then
            return res, (S.fileMs[kind] or S.playMs) + 300, "file"
        end
        if not RealisticPhysics.truckSoundFileWarned then
            RealisticPhysics.truckSoundFileWarned = true
            print("RealisticPhysics: a legrugo sajat hangfajlja nem toltheto, a jatek sablonjat hasznalja: " .. tostring(res))
        end
    end
    return truckSoundBuild(vehicle, S[TEMPLATE_OF[kind] or "raiseTemplate"], nil, vehicle.baseDirectory), S.playMs, "sablon"
end

-- kind: "raise" / "lower" (a leules / felemelkedes), "levelUp" / "levelDown" (szintezes: rovid)
local function truckSoundPlay(vehicle, st, kind)
    local S = RealisticPhysics.truck.sound
    if not S.enabled then
        return
    end
    -- tobbjatekos: a szerver tovabbitja a hangot a csatlakozo klienseknek is (Sound fajl)
    if not st.remote then
        RealisticPhysics.soundRelay(vehicle, 3, kind)
    end
    if not vehicle.isClient or g_soundManager == nil then
        return
    end
    local snd = st.snd
    if snd == nil then
        snd = {samples = {}, ms = {}, src = {}}
        st.snd = snd
    end
    if snd.failed then
        return
    end
    local sample = snd.samples[kind]
    if sample == nil then
        local ok, res, ms, src = pcall(truckSoundCreate, vehicle, kind)
        if not ok then
            snd.failed, snd.why = true, tostring(res)
            if not RealisticPhysics.truckSoundWarned then
                RealisticPhysics.truckSoundWarned = true
                print("RealisticPhysics: a legrugo hangja nem toltheto, hang nelkul folytatja: " .. tostring(res))
            end
            return
        end
        sample = res
        snd.samples[kind], snd.ms[kind], snd.src[kind] = sample, ms, src
    end
    -- a masik hang (ha meg szol) elall
    for k, other in pairs(snd.samples) do
        if k ~= kind and g_soundManager.getIsSamplePlaying ~= nil and g_soundManager:getIsSamplePlaying(other) then
            pcall(g_soundManager.stopSample, g_soundManager, other)
        end
    end
    local ok, err = pcall(g_soundManager.playSample, g_soundManager, sample)
    if not ok then
        snd.failed, snd.why = true, tostring(err)
        return
    end
    snd.playing, snd.stopMs = sample, snd.ms[kind] or S.playMs
    snd.count = (snd.count or 0) + 1
    snd.last = kind
end

local function truckSoundTick(st, dt)
    if st.soundGapMs > 0 then
        st.soundGapMs = st.soundGapMs - dt
    end
    local snd = st.snd
    if snd == nil or snd.playing == nil then
        return
    end
    snd.stopMs = snd.stopMs - dt
    if snd.stopMs <= 0 then
        pcall(g_soundManager.stopSample, g_soundManager, snd.playing)
        snd.playing = nil
    end
end

function RealisticPhysics.truckSoundDelete(vehicle)
    if g_soundManager == nil then
        return
    end
    for _, st in ipairs({vehicle.rsTruck or false, vehicle.rsAirT or false}) do
        if st and st.snd ~= nil then
            for _, sample in pairs(st.snd.samples) do
                pcall(g_soundManager.deleteSample, g_soundManager, sample)
            end
            st.snd.samples = {}
            st.snd.playing = nil
        end
    end
end

---------------------------------------------------------------------
-- LEULES / FELEMELES: leallitott motornal a legrugos tengely leul, inditas utan (kis varakozas utan) felemelkedik
---------------------------------------------------------------------
local function truckMotorOn(vehicle)
    if vehicle.getIsMotorStarted ~= nil then
        local ok, v = pcall(vehicle.getIsMotorStarted, vehicle)
        if ok then
            return v == true
        end
    end
    local m = vehicle.spec_motorized
    return m ~= nil and m.isMotorStarted == true
end

-- A leules merteke (m, pozitiv = lejjebb ul) a motor allapotabol; a st.lift (0 = leulve, 1 = felemelve) lepteti dt ms-sal
-- K: a leules beallitasai (kamion: truck.kneel, potkocsi: airTrailer.kneel); motorOn: jar-e a (vontato) motor
local function kneelStep(vehicle, st, dt, K, motorOn)
    if not K.enabled or not st.hasAir then
        st.kneelMoving = false
        return 0
    end
    local on = motorOn == true
    st.motorOn = on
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
    local target = (on and st.onT >= K.raiseDelayS * 1000) and 1 or 0
    if st.lastTarget ~= nil and st.lastTarget ~= target and dt > 0 then
        truckSoundPlay(vehicle, st, target == 1 and "raise" or "lower")
    end
    st.lastTarget = target
    local speed = (target > st.lift) and (1 / (K.raiseS * 1000)) or (1 / (K.lowerS * 1000))
    if st.lift < target then
        st.lift = math.min(target, st.lift + speed * dt)
    elseif st.lift > target then
        st.lift = math.max(target, st.lift - speed * dt)
    end
    st.kneelMoving = st.lift ~= target
    local k = st.lift
    return (1 - k * k * (3 - 2 * k)) * K.drop * K.sign
end

-- Az axle legnyomasa: a szurt cel fele a terheles novekedesekor gyorsan (raiseS), csokkenesekor lassan (lowerS) kozelit
local function levelFollow(g, target, elapsedMs)
    local L = RealisticPhysics.truck.level
    local cur = g.ratio or 1
    local timeS = target > cur and L.raiseS or L.lowerS
    local tau = math.max(0.05, timeS / L.settleFrac) * 1000
    local a = 1 - math.exp(-elapsedMs / tau)
    g.ratio = cur + (target - cur) * a
    return g.ratio
end

function RealisticPhysics.truckTick(vehicle, dt)
    local T = RealisticPhysics.truck
    if vehicle.rsTruckOk == false or not vehicle.isServer then
        return
    end
    if vehicle.rsTruckOk == nil then
        if not RealisticPhysics.truckEligible(vehicle) then
            vehicle.rsTruckOk = false
            return
        end
        local key, groups, info = truckSetup(vehicle)
        if key == nil then
            vehicle.rsTruckTries = (vehicle.rsTruckTries or 0) + 1
            if vehicle.rsTruckTries >= 20 then
                vehicle.rsTruckOk = false
                vehicle.rsTruckWhy = "a kerekek fizikaja nem toltott be"
            end
            return
        end
        local any = false
        for _, g in pairs(groups) do
            any = any or (#g.wheels > 0)
        end
        if not any then
            vehicle.rsTruckOk = false
            vehicle.rsTruckWhy = "nincs lengo kerek"
            vehicle.rsTruckInfo = info
            return
        end
        vehicle.rsTruckOk = true
        local st0 = {key = key, groups = groups, info = info, age = 0, acc = 0, slowT = 0, applied = false, soundGapMs = 0,
                      hasAir = false, kneelApplied = 0, kneelApplyT = 0}
        for _, g in pairs(groups) do
            if g.kind == "air" and #g.wheels > 0 then
                st0.hasAir = true
            end
        end
        local motorOn = truckMotorOn(vehicle)
        st0.lift, st0.onT = motorOn and 1 or 0, motorOn and 1e9 or 0
        vehicle.rsTruck = st0
        -- induloallapot: motor nelkul leulve, jaro motornal felemelve (azonnal)
        st0.kneelApplied = kneelStep(vehicle, st0, 0, T.kneel, motorOn)
        for _, g in pairs(groups) do
            if g.kind == "air" then
                for _, p in ipairs(g.wheels) do
                    p.rsT.kneel = st0.kneelApplied
                end
            end
        end
        if T.enabled then
            for _, g in pairs(groups) do
                for _, p in ipairs(g.wheels) do
                    wheelApply(p, 1)
                end
                g.ratio, g.appliedRatio = 1, 1
            end
            vehicle.rsTruck.applied = true
        end
        if not RealisticPhysics.truckLogged then
            RealisticPhysics.truckLogged = true
            RealisticPhysics.logInfo(("RealisticPhysics: kamion futomu: pelda: %s | setup: %s"):format(
                tostring(string.match(tostring(vehicle.configFileName), "[^/]+$")), key))
        end
        if dt == nil then
            return
        end
    end
    local st = vehicle.rsTruck
    if st == nil or dt == nil then
        return
    end
    if not T.enabled then
        if st.applied then
            for _, g in pairs(st.groups) do
                for _, p in ipairs(g.wheels) do
                    wheelRestore(p)
                end
                g.appliedRatio = 1
            end
            st.applied = false
        end
        return
    elseif not st.applied then
        for _, g in pairs(st.groups) do
            for _, p in ipairs(g.wheels) do
                wheelApply(p, g.appliedRatio or 1)
            end
        end
        st.applied = true
    end

    local L = T.level
    st.age = st.age + dt
    truckSoundTick(st, dt)

    -- leules / felemeles (a betoltes utani bemelegedes nelkul is mukodik)
    local K = T.kneel
    local off = kneelStep(vehicle, st, dt, K, truckMotorOn(vehicle))
    st.kneelApplyT = st.kneelApplyT + dt
    if st.hasAir and st.kneelApplyT >= K.applyMs
        and (math.abs(off - st.kneelApplied) > K.minStep or (not st.kneelMoving and off ~= st.kneelApplied)) then
        st.kneelApplied = off
        st.kneelApplyT = 0
        for _, g in pairs(st.groups) do
            if g.kind == "air" then
                for _, p in ipairs(g.wheels) do
                    p.rsT.kneel = off
                    wheelApply(p, g.appliedRatio or 1)
                end
            end
        end
    end
    if st.kneelMoving and vehicle.raiseActive ~= nil then
        vehicle:raiseActive()    -- hogy a jarmu frissitese ne alljon le a leules / emelkedes kozben
    end

    if st.age < L.warmupS * 1000 or not vehicle.isAddedToPhysics then
        return
    end
    st.acc = st.acc + dt
    if st.acc < L.everyS * 1000 then
        return
    end
    local elapsed = st.acc
    st.acc = 0

    if vehicle.lastSpeedReal ~= nil and math.abs(vehicle.lastSpeedReal) * 3600 >= L.standKmh then
        st.slowT = 0
    else
        st.slowT = st.slowT + elapsed
    end
    local filterS = st.slowT >= L.settleS * 1000 and L.filterStillS or L.filterS
    local alpha = math.min(1, elapsed / (filterS * 1000))

    for _, g in pairs(st.groups) do
        if g.kind == "air" and #g.wheels > 0 and not g.bad then
            local sum, n = 0, 0
            for _, p in ipairs(g.wheels) do
                if p.getTireLoad ~= nil and p.hasGroundContact ~= false then
                    local ok, load = pcall(p.getTireLoad, p)
                    if ok and type(load) == "number" and load > 0 and p.rsT.rest0 > 0 then
                        sum = sum + load / p.rsT.rest0
                        n = n + 1
                    end
                end
            end
            if n > 0 then
                local r = sum / n
                if r > L.badRatio or r < 1 / L.badRatio then
                    g.bad = true    -- a mertekegyseg nem stimmel: inkabb nem csinal semmit
                else
                    g.filt = g.filt == nil and r or (g.filt + (r - g.filt) * alpha)
                    g.target = clamp(g.filt, L.minRatio, L.maxRatio)
                    local ratio = levelFollow(g, g.target, elapsed)
                    if math.abs(ratio / (g.appliedRatio or 1) - 1) >= L.minStep then
                        g.appliedRatio = ratio
                        for _, p in ipairs(g.wheels) do
                            wheelApply(p, ratio)
                        end
                        -- leveg-szisszenes: a legnyomas elegendo valtozasanal, nem az indulo igazodasnal
                        local sr = g.soundRatio or 1
                        if st.age < (T.sound.afterS * 1000) then
                            g.soundRatio = ratio
                        elseif math.abs(ratio / sr - 1) >= T.sound.minStep and st.soundGapMs <= 0 then
                            truckSoundPlay(vehicle, st, ratio > sr and "levelUp" or "levelDown")
                            g.soundRatio = ratio
                            st.soundGapMs = T.sound.minGapS * 1000
                        end
                        if vehicle.raiseActive ~= nil then
                            vehicle:raiseActive()
                        end
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------
-- LEGRUGOS POTKOCSI: a TRAILERS_AIR csoport potkocsijai (a bolti "Legrugo" valasztas) leulnek,
-- ha nincs csatolva, vagy a vontato motorja all; a vontato motorjanak inditasa utan (2 mp) felemelkednek (4 mp).
-- Ugyanaz a leules, mint a kamion legrugoja (deltaY eltolas, 30 mp / 2 mp / 4 mp, 6.5 cm), de a rugo nem valtozik.
-- Konzol: rsAirTrailer [on|off|kflip|down|up|auto]
---------------------------------------------------------------------
RealisticPhysics.airTrailer = {
    enabled = true,
    groups = {TRAILERS_AIR = true},
    minTravel = 0.03,       -- m: ennel kisebb gyari lengesu kerekhez nem nyul (merev tengely)
    kneel = {
        enabled = true,
        drop = 0.065,         -- m: ennyivel ul le a legrugos potkocsi
        sign = 1,             -- 1 vagy -1: ha a potkocsi leules helyett emelkedik, allitsd -1-re (konzol: rsAirTrailer kflip)
        lowerS = 30.0,        -- s: ennyi ido alatt ul le
        raiseDelayS = 2.0,    -- s: a vontato motorjanak inditasa utan ennyit var, mielott emelkedik
        raiseS = 4.0,         -- s: ennyi ido alatt emelkedik fel
        minStep = 0.0004,     -- m: ennyi valtozasnal kisebbet nem ir at
        applyMs = 80,         -- ms: legfeljebb ilyen gyakran ir at (a kerek ujraepul minden atirasnal)
    },
}

-- Legrugos potkocsi-e (potkocsi, es a csoportja a bolti valasztas vagy a besorolas szerint TRAILERS_AIR)
function RealisticPhysics.airTrailerEligible(vehicle)
    local A = RealisticPhysics.airTrailer
    if vehicle == nil or RealisticPhysics.trailerEligible == nil or not RealisticPhysics.trailerEligible(vehicle) then
        return false, "nem potkocsi"
    end
    local grp = RealisticPhysics.getGroup(vehicle)
    if grp == nil or A.groups[grp] ~= true then
        return false, "a csoport (" .. tostring(grp) .. ") nem legrugos"
    end
    return true
end

-- A vontato (a legfelso jarmu) motorja jar-e; csatolatlan potkocsinal: nem
local function towMotorOn(vehicle)
    if vehicle.getRootVehicle == nil then
        return false
    end
    local ok, root = pcall(vehicle.getRootVehicle, vehicle)
    if not ok or root == nil or root == vehicle then
        return false
    end
    return truckMotorOn(root)
end

local function airTrailerApply(st, off)
    for _, p in ipairs(st.wheels) do
        local o = p.rsAT
        o.kneel = off
        local delta = o.delta0 + off
        p.deltaYOriginal = delta
        p.deltaY = delta + (p.sink or 0)
        p.rsLift = off ~= 0 and -off or nil     -- a gumi lapulasanak korrekcioja (lasd a Hydro fajl WheelVisual.update)
        RealisticPhysics.markDirty(p, "Truck")
        if p.updateBase ~= nil then
            pcall(p.updateBase, p)
        end
    end
end

function RealisticPhysics.airTrailerTick(vehicle, dt)
    local A = RealisticPhysics.airTrailer
    if vehicle.rsAirTOk == false or not vehicle.isServer then
        return
    end
    local K = A.kneel
    if vehicle.rsAirTOk == nil then
        if not RealisticPhysics.airTrailerEligible(vehicle) then
            vehicle.rsAirTOk = false
            return
        end
        local spec = vehicle.spec_wheels
        local wheels = {}
        for _, w in ipairs(spec.wheels) do
            local p = w.physics
            if p == nil or p.spring == nil or p.suspTravel == nil then
                vehicle.rsAirTTries = (vehicle.rsAirTTries or 0) + 1
                if vehicle.rsAirTTries >= 20 then
                    vehicle.rsAirTOk = false
                end
                return
            end
            if p.suspTravel >= A.minTravel then
                if p.rsAT == nil then
                    p.rsAT = {delta0 = tonumber(p.deltaYOriginal) or tonumber(p.deltaY) or 0, kneel = 0}
                end
                wheels[#wheels + 1] = p
            end
        end
        if #wheels == 0 then
            vehicle.rsAirTOk = false
            return
        end
        local on = towMotorOn(vehicle)
        local st = {wheels = wheels, hasAir = true, lift = on and 1 or 0, onT = on and 1e9 or 0,
                    kneelApplied = 0, kneelApplyT = 0, soundGapMs = 0}
        vehicle.rsAirTOk = true
        vehicle.rsAirT = st
        -- induloallapot: csatolatlanul / motor nelkul leulve, jaro vontatoval felemelve (azonnal)
        st.kneelApplied = kneelStep(vehicle, st, 0, K, on)
        if st.kneelApplied ~= 0 then
            airTrailerApply(st, st.kneelApplied)
        end
        if not RealisticPhysics.airTrailerLogged then
            RealisticPhysics.airTrailerLogged = true
            RealisticPhysics.logInfo(("RealisticPhysics: legrugos potkocsi: pelda: %s | %d lengo kerek"):format(
                tostring(string.match(tostring(vehicle.configFileName), "[^/]+$")), #wheels))
        end
        if dt == nil then
            return
        end
    end
    local st = vehicle.rsAirT
    if st == nil or dt == nil then
        return
    end
    truckSoundTick(st, dt)
    local off = A.enabled and kneelStep(vehicle, st, dt, K, towMotorOn(vehicle)) or 0
    st.kneelApplyT = st.kneelApplyT + dt
    if st.kneelApplyT >= K.applyMs
        and (math.abs(off - st.kneelApplied) > K.minStep or (not st.kneelMoving and off ~= st.kneelApplied)) then
        st.kneelApplied = off
        st.kneelApplyT = 0
        airTrailerApply(st, off)
    end
    if (st.kneelMoving or off ~= st.kneelApplied) and vehicle.raiseActive ~= nil then
        vehicle:raiseActive()    -- hogy a potkocsi frissitese ne alljon le a leules / emelkedes kozben
    end
end

RealisticPhysics.addTicker("legrugos_potkocsi", RealisticPhysics.airTrailerTick, {server = true, attached = true})
RealisticPhysics.addLoadHandler("legrugos_potkocsi", function(vehicle)
    RealisticPhysics.airTrailerTick(vehicle, nil)
end)

-- Lecsatolaskor a potkocsi frissitese ne alljon le, mielott leul (a lecsatolt, ures kocsi frissitese nem biztos, hogy fut)
if Attachable ~= nil and Attachable.onPostDetach ~= nil then
    Attachable.onPostDetach = Utils.appendedFunction(Attachable.onPostDetach, function(self, ...)
        if self.rsAirT ~= nil and self.raiseActive ~= nil then
            pcall(self.raiseActive, self)
        end
    end)
end

function RealisticPhysics:consoleAirTrailer(arg)
    local A = RealisticPhysics.airTrailer
    local K = A.kneel
    local mode = arg ~= nil and string.lower(arg) or nil
    if mode == "on" then
        K.enabled = true
    elseif mode == "off" then
        K.enabled = false
    elseif mode == "kflip" then
        K.sign = -K.sign
    end
    local forceSet = nil
    if mode == "down" or mode == "up" then
        forceSet = mode
    elseif mode == "auto" then
        forceSet = false
    end
    for _, v in pairs(RealisticPhysics.getVehicles()) do
        if type(v) == "table" and v.rsAirT ~= nil then
            if forceSet ~= nil then
                v.rsAirT.force = forceSet or nil
            end
            RealisticPhysics.airTrailerTick(v, 0)
        end
    end
    local role = g_server ~= nil and "" or " | KLIENS: a futomu a szerveren (host) szamolodik, itt nincs adat"
    local lines = {("Legrugos potkocsi leules: %s (%.1f cm, irany %s): leules %.0f mp, varakozas %.0f mp, felemeles %.0f mp | rsAirTrailer [on|off|kflip|down|up|auto]%s"):format(
        K.enabled and "BE" or "KI", K.drop * 100, K.sign > 0 and "+" or "-", K.lowerS, K.raiseDelayS, K.raiseS, role)}
    for _, v in pairs(RealisticPhysics.getVehicles()) do
        if type(v) == "table" and v.rsAirT ~= nil then
            local st = v.rsAirT
            lines[#lines + 1] = ("  %s | leules %.1f / %.1f cm | vontato motor %s%s | %d kerek"):format(
                tostring(string.match(tostring(v.configFileName), "[^/]+$")), st.kneelApplied * 100, K.drop * 100,
                st.motorOn and "jar" or "all/nincs", st.force ~= nil and (" | kenyszeritve: " .. tostring(st.force)) or "", #st.wheels)
        end
    end
    if #lines == 1 then
        lines[2] = "Nincs legrugos potkocsi betoltve (TRAILERS_AIR csoport: nyerges, melyagyu, vagy a boltban Legrugo)."
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsAirTrailer", "Legrugos potkocsi leules: rsAirTrailer [on|off|kflip|down|up|auto]", "consoleAirTrailer", RealisticPhysics)

if Wheels ~= nil and Wheels.onDelete ~= nil then
    Wheels.onDelete = Utils.appendedFunction(Wheels.onDelete, function(self, ...)
        pcall(RealisticPhysics.truckSoundDelete, self)
    end)
end

RealisticPhysics.registerSoundModule(3, {"raise", "lower", "levelUp", "levelDown"}, truckSoundPlay, truckSoundTick)
RealisticPhysics.addTicker("kamion_futomu", RealisticPhysics.truckTick, {server = true})
RealisticPhysics.addLoadHandler("kamion_futomu", function(vehicle)
    RealisticPhysics.truckTick(vehicle, nil)
end)

---------------------------------------------------------------------
-- KONZOL: rsTruck [on|off]
---------------------------------------------------------------------
function RealisticPhysics:consoleTruck(arg, arg2)
    local T = RealisticPhysics.truck
    local mode = arg ~= nil and string.lower(arg) or nil
    local note = nil
    if mode == "on" then
        T.enabled = true
    elseif mode == "off" then
        T.enabled = false
    elseif mode == "mute" then
        T.sound.enabled = false
    elseif mode == "unmute" then
        T.sound.enabled = true
    elseif mode == "kflip" then
        T.kneel.sign = -T.kneel.sign
    elseif mode == "snd" then
        -- a sajat hosszu sziszegesek es a jatek gyari (rovid) mintai kozotti valtas
        T.sound.mode = (T.sound.mode == "file") and "template" or "file"
        for _, v in pairs(RealisticPhysics.getVehicles()) do
            if type(v) == "table" and (v.rsTruck ~= nil or v.rsAirT ~= nil) then
                pcall(RealisticPhysics.truckSoundDelete, v)
                if v.rsTruck ~= nil then v.rsTruck.snd = nil end
                if v.rsAirT ~= nil then v.rsAirT.snd = nil end
            end
        end
        note = "hang-forras: " .. T.sound.mode
    elseif mode == "hiss" then
        -- proba: a vezetett jarmu hangjanak lejatszasa (raise / lower / levelUp / levelDown)
        local kinds = {raise = "raise", lower = "lower", levelup = "levelUp", leveldown = "levelDown"}
        local kind = kinds[string.lower(arg2 or "lower")]
        local cv = RealisticPhysics.controlledVehicle()
        local st = cv ~= nil and (cv.rsTruck or cv.rsAirT) or nil
        if kind == nil then
            note = "rsTruck hiss <raise|lower|levelUp|levelDown>"
        elseif st == nil or not st.hasAir then
            note = "a vezetett jarmu nem legrugos kamion"
        else
            local was = T.sound.enabled
            T.sound.enabled = true
            truckSoundPlay(cv, st, kind)
            T.sound.enabled = was
            note = ("hang lejatszva: %s (%s)"):format(kind, st.snd ~= nil and st.snd.failed and ("HIBA: " .. tostring(st.snd.why)) or "ok")
        end
    end
    local forceSet = nil
    if mode == "down" or mode == "up" then
        forceSet = mode
    elseif mode == "auto" then
        forceSet = false
    end
    local controlled = (forceSet ~= nil and RealisticPhysics.controlledVehicle ~= nil) and RealisticPhysics.controlledVehicle() or nil
    for _, v in pairs(RealisticPhysics.getVehicles()) do
        if type(v) == "table" and v.rsTruck ~= nil then
            if forceSet ~= nil and v == controlled then
                v.rsTruck.force = forceSet or nil
            end
            RealisticPhysics.truckTick(v, 0)
        end
    end
    local role = g_server ~= nil and "" or " | KLIENS: a futomu a szerveren (host) szamolodik, itt nincs adat"
    local K = T.kneel
    local lines = {("Kamion futomu: %s | alap setup: %s | lenges %.0f cm | leules %.1f cm (%s, irany %s): leules %.0f mp, varakozas %.0f mp, felemeles %.0f mp | hang: %s (%s) | rsTruck [on|off|mute|unmute|snd|hiss <fajta>|kflip|down|up|auto]%s%s"):format(
        T.enabled and "BE" or "KI", T.default, T.travel * 100, K.drop * 100, K.enabled and "BE" or "KI", K.sign > 0 and "+" or "-",
        K.lowerS, K.raiseDelayS, K.raiseS, T.sound.enabled and "BE" or "KI", T.sound.mode, role, note ~= nil and (" | " .. note) or "")}
    local list = RealisticPhysics.listChain(function(v)
        local ok, why = RealisticPhysics.truckEligible(v)
        if not ok then
            return "nem kamion (" .. tostring(why) .. ")"
        end
        if v.rsTruckOk == false then
            return "kihagyva: " .. tostring(v.rsTruckWhy or "?")
        end
        local st = v.rsTruck
        if st == nil then
            return "meg nem futott"
        end
        local out = {("setup: %s"):format(st.key)}
        if st.hasAir then
            out[#out + 1] = ("  leules: %.1f / %.1f cm | motor %s%s"):format(st.kneelApplied * 100, K.drop * 100,
                st.motorOn and "jar" or "all", st.force ~= nil and (" | kenyszeritve: " .. tostring(st.force)) or "")
        end
        if st.snd ~= nil then
            local srcs = {}
            for k, v in pairs(st.snd.src or {}) do
                srcs[#srcs + 1] = k .. "=" .. v
            end
            table.sort(srcs)
            out[#out + 1] = ("  hang: %d lejatszas (utolso: %s)%s%s"):format(st.snd.count or 0, tostring(st.snd.last),
                #srcs > 0 and (" | forras: " .. table.concat(srcs, " ")) or "", st.snd.failed and (" | HIBA: " .. tostring(st.snd.why)) or "")
        end
        for _, row in ipairs(st.info or {}) do
            local p = nil
            local w = v.spec_wheels.wheels[row.index]
            if w ~= nil then
                p = w.physics
            end
            local extra = ""
            if p ~= nil and p.rsT ~= nil and p.rsT.k ~= nil then
                extra = (" | rugo %.0f -> %.0f kN/m, csillapitas %.1f -> %.1f, nyugalmi terheles %.1f t, ules-emeles %.1f cm"):format(
                    p.rsT.spring0, p.rsT.k, p.rsT.damper0, p.rsT.c or 0, p.rsT.rest0, (p.rsT.lift or 0) * 100)
            end
            out[#out + 1] = ("  kerek %d: lenges %.1f -> %.1f cm | %s%s"):format(
                row.index, row.travel * 100, (T.enabled and row.kind ~= nil) and row.travel1 * 100 or row.travel * 100,
                tostring(row.status), extra)
        end
        for name, g in pairs(st.groups) do
            if g.kind == "air" and #g.wheels > 0 then
                out[#out + 1] = ("  %s tengely: terheles/nyugalmi %.2f (szurt), cel %.2f, legnyomas x%.2f, beallitva x%.2f%s"):format(
                    name == "front" and "elso" or "hatso", g.filt or 0, g.target or 0, g.ratio or 1, g.appliedRatio or 1,
                    g.bad and " | FIGYELEM: a mertekegyseg nem stimmel" or "")
            end
        end
        return table.concat(out, "\n")
    end)
    for _, l in ipairs(list) do
        lines[#lines + 1] = l
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsTruck", "Kamion futomu (laprugo / legrugo): rsTruck [on|off|mute|unmute|snd|hiss <raise|lower|levelUp|levelDown>|kflip|down|up|auto]", "consoleTruck", RealisticPhysics)
