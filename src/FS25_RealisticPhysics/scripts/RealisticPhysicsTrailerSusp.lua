-- Realistic Physics (FS25) - potkocsi futomu: rugo, magassag-kompenzalas, szintezes (hidraulikus / legrugos)
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- POTKOCSI FUTOMU. A bolti "Futomu" valasztas (Shop fajl) csoportjat a RealisticPhysics.getGroup adja:
--   TRAILERS        laprugo (alap, MINDEN potkocsin) es merev tengely: kerekenkent fix rugo (spring = 40, a gyari xml-ben is kerekenkent van)
--   TRAILERS_HYDRO  hidraulikus: puhabb rugo, terheles szerinti szintezes, hang; NEM ul le leallitott vontatonal
--   TRAILERS_AIR    legrugos: meg puhabb rugo, terheles szerinti szintezes; leul leallitott vontatonal (Truck fajl)
-- A csillapitast a Core fajl damper.groups blokkja adja (csak az URES tomegbol, egyszer); a szintezett futomuvon ezt a rugo-
-- szorzoval (arany) szorozzuk, hogy a lengesszam es a csillapitasi tenyezo ne valtozzon.
-- MAGASSAG-KOMPENZALAS (compensate): a gyari xml a kerek nyugalmi helyzetet a gyari rugohoz igazitja. Ha a rugo mas, ugyanaz az uresen
-- allo suly mashogy nyomja ossze, az ures potkocsi (es a vonofej) par cm-rel magasabban / alacsonyabban allna. A kompenzalas a
-- kerek nyugalmi helyzetet (deltaY) annyival tolja, hogy az ures potkocsi a gyari magassagon maradjon:
--   eltolas = F * g / uj_rugo - F * g / gyari_rugo,   F = az ures potkocsi egy kerekere eso terheles (ures tomeg * (1 - vonofej-resz) / kerekek)
-- Laprugonal (fix rugo) a rakomany lejjebb nyomja a kocsit, ha kell, felutkozik. Szintezett futomunel (hidraulikus, legrugo) a rugo a
-- jarmu aktualis tomegevel aranyosan no: arany = 1 + erosseg * (aktualis tomeg / ures tomeg - 1), a magassag ugyanaz marad.
-- A szintezes lassan, kis lepesekben fut (a rugo atirasakor a kerek ujraepul). A kerek-fizika csak a szerveren / egyjatekos modban modosul.
-- Konzol: rsTSusp [on|off|spring <n>|rigid <n>|mult <csoport> <x>|level on|off|comp on|off|guard on|off] - elo hangolas, es a potkocsik allapota
---------------------------------------------------------------------
RealisticPhysics.trailerSusp = {
    enabled = true,
    spring = 40,           -- kerekenkent, a gyari xml-ben hasznalt egysegben (a jatek 10-zel szorozza)
    rigidSpring = 70,      -- MEREV TENGELY (bolti valasztas): sajat rugo kerekenkent, ugyanabban az egysegben (a laprugo a fenti 'spring'-et hasznalja)
    minTravel = 0.03,      -- m: ennel kisebb lengesu kerekhez nem nyul (merev tengely)
    compensate = true,     -- az ures potkocsi gyari magassaga megmarad (lasd fent)
    -- csoportonkent: springMult = a fenti rugo szorzoja; level = terheles szerinti szintezes; sound = hidraulikus hang szintezeskor
    profiles = {
        TRAILERS = {springMult = 1.0},
        TRAILERS_HYDRO = {springMult = 0.85, level = true, sound = true},
        TRAILERS_AIR = {springMult = 0.70, level = true},
    },
    -- MEREV TENGELY VEDELEM (rigid): a merev tengelynel a rugo fix (rigidSpring), ezert a megrakott potkocsi tul melyen ulne be, es a gumi
    -- a foldbe nyomodna. A rugo a potkocsi AKTUALIS tomegehez (rakomany) igazodik, az ures allapot nem valtozik:
    --   guardFrac : nyugalmi allapotban a lenges legfeljebb ennyi resze nyomodhat ossze (0.6 = 60%): ha a terhelt kocsi ennel jobban ulne be,
    --               a rugo annyival kemenyebb lesz (ez a "gatlo")
    --   strength  : 0..1 tomegszorzo: a rugo az ures tomeghez kepesti tomegarannyal no (1 = teljesen aranyos: a beulas minden terhelesnel
    --               ugyanannyi; 0 = csak a gatlo dolgozik)
    --   maxRatio  : a rugoszorzo felso korlatja
    -- A beallasi idok a level szakasz raiseS / lowerS ertekei. Ki: enabled = false
    rigid = {
        enabled = true,
        guardFrac = 0.6,
        strength = 0.0,
        maxRatio = 6.0,
        minStep = 0.15,        -- ennyi (aranyos) valtozasnal kisebbet nem ir at: a kerek ujraepul minden atirasnal, rakodas kozben igy csak par atiras van
    },
    level = {
        enabled = true,
        strength = 1.0,       -- 0..1: mennyire kompenzalja a terhelest (1 = teljes szintezes)
        maxRatio = 4.0,       -- a rugoszorzo felso korlatja (a rakomany akar 3-szorosa az ures tomegnek)
        everyS = 1.0,         -- s: legfeljebb ilyen gyakran vizsgal / ir at
        raiseS = 5.0,         -- s: terhelesnovekedes: ennyi ido alatt all be a rugo (~95%)
        lowerS = 8.0,         -- s: terhelescsokkenes: ennyi ido alatt all be (~95%)
        settleFrac = 3.0,     -- a beallasi ido / ez = az elsorendu kovetes idoallandoja
        minStep = 0.05,       -- ennyi (aranyos) valtozasnal kisebbet nem ir at (a kerek ujraepul minden atirasnal)
    },
    -- HANG (hidraulikus): a jatek sajat hangsablonjai (mint a traktorok hidraulikus elso futomuvenel). Kiserleti: ha nem toltheto, nem szol.
    sound = {
        enabled = true,
        openTemplate = "hydraulicOpen01",    -- emelkedeskor (a rugo no)
        closeTemplate = "hydraulicClose01",  -- sullyedeskor (a rugo csokken)
        volumeScale = 2.5,
        pitchScale = 1.0,
        playMs = 2500,         -- ms: ennyi ideig szol egy esemenynel
        minGapS = 4.0,         -- s: ket hang kozott legalabb ennyi ido
        minStep = 0.08,        -- a rugoszorzo ekkora valtozasanal szol
        afterS = 10.0,         -- s: betoltes utan ennyi ideig nem szol (az indulo igazodas ne zajongjon)
    },
}

local G = 9.81

local function clamp(x, lo, hi)
    return math.max(lo, math.min(hi, x))
end

local function springScale()
    return (Vehicle ~= nil and tonumber(Vehicle.SPRING_SCALE)) or 10
end

local function setDamperFields(p, v)
    v = v * (p.rsDamperMult or 1)
    p.damperRelaxationLowSpeed = v
    p.damperRelaxationHighSpeed = v * 0.7
    p.damperCompressionLowSpeed = v * 0.9
    p.damperCompressionHighSpeed = p.damperCompressionLowSpeed * 0.2
end

local function profileOf(vehicle)
    local grp = RealisticPhysics.getGroup(vehicle)
    local prof = grp ~= nil and RealisticPhysics.trailerSusp.profiles[grp] or nil
    return prof, grp
end

-- A bolti futomu-valasztas a MEREV TENGELY? (a Shop fajl valasztasa; nincs valasztas / kamion: nem)
local function isRigidChoice(vehicle)
    local fn = RealisticPhysics.suspensionChoice
    if fn == nil then
        return false
    end
    local ok, c, isTruck = pcall(fn, vehicle)
    return ok and c ~= nil and not isTruck and c.key == "rigid"
end

-- Az ures potkocsi egy kerekere eso terheles (t): ures tomeg * (1 - a vonofejre eso resz) / kerekek szama
local function emptyWheelLoad(vehicle, nWheels)
    local m0, src = RealisticPhysics.getEmptyMass(vehicle)
    if m0 == nil or m0 <= 0 or nWheels <= 0 then
        return nil, nil, nil
    end
    local T = RealisticPhysics.trailer
    local cat = RealisticPhysics.getCategoryName(vehicle)
    local share = (T ~= nil and T.hitchShare ~= nil and cat ~= nil and T.hitchShare[cat]) or (T ~= nil and T.hitchShareDefault) or 0.1
    return m0 * (1 - share) / nWheels, m0, src
end

-- A cel rugoszorzo az aktualis tomegbol (csak szintezett futomuvon); masodik ertek: az aktualis tomeg (t)
-- A merev tengely vedelem be van-e kapcsolva ennel a potkocsinal (nem szintezett profil, bolti merev tengely)
local function rigidGuardOn(st)
    local R = RealisticPhysics.trailerSusp.rigid
    return st.rigid and not st.prof.level and R ~= nil and R.enabled
end

local function targetRatio(vehicle, st)
    local TS = RealisticPhysics.trailerSusp
    local L = TS.level
    if rigidGuardOn(st) and vehicle.getTotalMass ~= nil then
        local R = TS.rigid
        local ok, m = pcall(vehicle.getTotalMass, vehicle, true)
        if not ok or type(m) ~= "number" or m <= 0 then
            return nil, nil
        end
        local travel = math.huge
        for _, p in ipairs(st.wheels) do
            travel = math.min(travel, tonumber(p.suspTravel) or math.huge)
        end
        local ratio = 1 + (R.strength or 0) * (m / st.m0 - 1)
        local kEmpty = TS.rigidSpring * springScale() * st.prof.springMult
        if travel ~= math.huge and travel > 0 and kEmpty > 0 and st.F ~= nil and R.guardFrac > 0 then
            -- a terhelt kerek terhelese (t) -> a szukseges rugo, hogy a nyugalmi osszenyomodas legfeljebb guardFrac * lenges legyen
            local need = (st.F * (m / st.m0) * G) / (R.guardFrac * travel * kEmpty)
            ratio = math.max(ratio, need)
        end
        -- tartalek: ha a rugo emelese kell, az szamitott ertek fole megy (minStep-nyivel), igy a toltes kozbeni kis tomegnovekedes nem ir
        -- ujra a kerekeket (a kerek minden atirasnal ujraepul): a beules igy nem eri el a hatart, es csak nagyobb valtozasnal ir at
        if ratio > 1 then
            ratio = ratio * (1 + (R.minStep or 0))
        end
        return clamp(ratio, 1, R.maxRatio), m
    end
    if not st.prof.level or not L.enabled or vehicle.getTotalMass == nil then
        return 1, nil
    end
    local ok, m = pcall(vehicle.getTotalMass, vehicle, true)
    if not ok or type(m) ~= "number" or m <= 0 then
        return nil, nil
    end
    return clamp(1 + (L.strength or 1) * (m / st.m0 - 1), 1, L.maxRatio), m
end

-- Egy kerek: rugo (ures allapotban a beallitott, szintezve arannyal szorozva), kompenzalt nyugalmi helyzet, szintezett csillapitas
local function wheelApply(vehicle, st, p, ratio)
    local TS = RealisticPhysics.trailerSusp
    local o = p.rsTS
    local kEmpty = (st.rigid and TS.rigidSpring or TS.spring) * springScale() * st.prof.springMult
    local lift = 0
    if TS.compensate and st.F ~= nil and st.F > 0 and o.spring0 > 0 and kEmpty > 0 then
        lift = st.F * G / kEmpty - st.F * G / o.spring0
        lift = clamp(lift, -o.comp1, math.max(0, o.delta1 - 0.005))
    end
    local delta = o.delta1 - lift
    p.spring = kEmpty * ratio
    if p.rsAT ~= nil then
        p.rsAT.delta0 = delta                      -- a legrugos leules (Truck fajl) ehhez adja a leulest
        delta = delta + (p.rsAT.kneel or 0)
    end
    p.deltaYOriginal = delta
    p.deltaY = delta + (p.sink or 0)
    if st.prof.level and type(p.rsDamper) == "number" and p.rsDamper > 0 then
        setDamperFields(p, p.rsDamper * ratio)
    end
    o.k, o.lift, o.dampBase = p.spring, lift, p.rsDamper
    RealisticPhysics.markDirty(p, "TrSusp")
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
end

-- Visszaallitja a gyari rugot / nyugalmi helyzetet (rsTSusp off)
local function wheelRestore(vehicle, st, p)
    local o = p.rsTS
    p.spring = o.spring0
    local delta = o.delta1
    if p.rsAT ~= nil then
        p.rsAT.delta0 = delta
        delta = delta + (p.rsAT.kneel or 0)
    end
    p.deltaYOriginal = delta
    p.deltaY = delta + (p.sink or 0)
    if type(p.rsDamper) == "number" and p.rsDamper > 0 then
        setDamperFields(p, p.rsDamper)
    end
    o.k, o.lift = nil, nil
    RealisticPhysics.markDirty(p, "TrSusp")
    if p.updateBase ~= nil then
        pcall(p.updateBase, p)
    end
end

local function applyAll(vehicle, st, ratio)
    for _, p in ipairs(st.wheels) do
        wheelApply(vehicle, st, p, ratio)
    end
    st.applied = ratio
end

---------------------------------------------------------------------
-- HANG (hidraulikus): a jatek sajat hangsablonjabol egy memoriabeli XML-lel hozunk letre mintat (mint a Hydro fajl)
---------------------------------------------------------------------
local function soundCreate(vehicle, template)
    local S = RealisticPhysics.trailerSusp.sound
    if g_soundManager == nil or AudioGroup == nil then
        error("nincs g_soundManager / AudioGroup")
    end
    local handle = nil
    if createXMLFile ~= nil and setXMLString ~= nil then
        local h = createXMLFile("RealisticPhysicsTrSusp", "RealisticPhysicsTrSusp.xml", "vehicle")
        if h ~= nil and h ~= 0 then
            setXMLString(h, "vehicle.sounds.hydraulic#template", template)
            setXMLString(h, "vehicle.sounds.hydraulic#linkNode", "0>")
            if setXMLFloat ~= nil then
                setXMLFloat(h, "vehicle.sounds.hydraulic#volumeScale", S.volumeScale)
                setXMLFloat(h, "vehicle.sounds.hydraulic#pitchScale", S.pitchScale)
            end
            handle = h
        end
    end
    if handle == nil then
        local xml = ('<vehicle><sounds><hydraulic template="%s" linkNode="0&gt;" volumeScale="%.2f" pitchScale="%.2f"/></sounds></vehicle>'):format(
            template, S.volumeScale, S.pitchScale)
        if loadXMLFileFromMemory ~= nil then
            handle = loadXMLFileFromMemory("RealisticPhysicsTrSusp", xml)
        elseif XMLFile ~= nil and XMLFile.loadFromString ~= nil then
            local f = XMLFile.loadFromString("RealisticPhysicsTrSusp", xml, nil)
            handle = f ~= nil and f.handle or nil
        end
    end
    if handle == nil or handle == 0 then
        error("a memoriabeli XML nem hozhato letre")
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

-- kind: "open" (a rugo no, a kocsi emelkedik) vagy "close" (csokken)
local function soundPlay(vehicle, st, kind)
    local S = RealisticPhysics.trailerSusp.sound
    if not S.enabled then
        return
    end
    -- tobbjatekos: a szerver tovabbitja a hangot a csatlakozo klienseknek is (Sound fajl)
    if not st.remote then
        RealisticPhysics.soundRelay(vehicle, 2, kind)
    end
    if not vehicle.isClient or g_soundManager == nil then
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
        local ok, res = pcall(soundCreate, vehicle, kind == "open" and S.openTemplate or S.closeTemplate)
        if not ok then
            snd.failed, snd.why = true, tostring(res)
            if not RealisticPhysics.trSuspSoundWarned then
                RealisticPhysics.trSuspSoundWarned = true
                print("RealisticPhysics: a hidraulikus potkocsi hangja nem toltheto, hang nelkul folytatja: " .. tostring(res))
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
end

local function soundTick(st, dt)
    st.soundGapMs = math.max(0, (st.soundGapMs or 0) - dt)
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

function RealisticPhysics.trailerSuspSoundDelete(vehicle)
    local st = vehicle.rsTS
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
function RealisticPhysics.trailerSuspTick(vehicle, dt)
    local TS = RealisticPhysics.trailerSusp
    if vehicle.rsTSOk == false or not vehicle.isServer then
        return
    end
    if vehicle.rsTSOk == nil then
        if RealisticPhysics.trailerEligible == nil or not RealisticPhysics.trailerEligible(vehicle) then
            vehicle.rsTSOk = false
            return
        end
        local prof, grp = profileOf(vehicle)
        if prof == nil then
            vehicle.rsTSOk = false
            return
        end
        local spec = vehicle.spec_wheels
        local wheels = {}
        for _, w in ipairs(spec.wheels) do
            local p = w.physics
            if p == nil or p.spring == nil or p.suspTravel == nil then
                vehicle.rsTSTries = (vehicle.rsTSTries or 0) + 1
                if vehicle.rsTSTries >= 20 then
                    vehicle.rsTSOk = false
                end
                return
            end
            if p.suspTravel >= TS.minTravel and p.spring > 0 then
                if p.rsTS == nil then
                    local d1 = (p.rsAT ~= nil and tonumber(p.rsAT.delta0)) or tonumber(p.deltaYOriginal) or tonumber(p.deltaY) or 0
                    -- d1: a nyugalmi helyzet a merev tengely (Shop fajl) lengesallitasa UTAN, a legrugos leules (Truck fajl) nelkul; comp1: a nyugalmi osszenyomodas
                    p.rsTS = {spring0 = p.spring, delta1 = d1, comp1 = math.max(0, p.suspTravel - d1)}
                end
                wheels[#wheels + 1] = p
            end
        end
        if #wheels == 0 then
            vehicle.rsTSOk = false
            return
        end
        local F, m0, src = emptyWheelLoad(vehicle, #spec.wheels)
        if m0 == nil then
            vehicle.rsTSTries = (vehicle.rsTSTries or 0) + 1
            if vehicle.rsTSTries >= 20 then
                vehicle.rsTSOk = false
            end
            return
        end
        local st = {wheels = wheels, prof = prof, group = grp, F = F, m0 = m0, m0src = src, ratio = 1, applied = 1, acc = 0,
                    age = 0, soundGapMs = 0, rigid = isRigidChoice(vehicle)}
        vehicle.rsTSOk = true
        vehicle.rsTS = st
        if TS.enabled then
            local r, m = targetRatio(vehicle, st)
            r = r or 1
            st.ratio, st.mNow, st.soundRatio = r, m, r
            applyAll(vehicle, st, r)    -- a betoltott (pl. mentesbol megrakott) potkocsi azonnal a terhelesehez igazodik
        end
        if not RealisticPhysics.trailerSuspLogged then
            RealisticPhysics.trailerSuspLogged = true
            RealisticPhysics.logInfo(("RealisticPhysics: potkocsi futomu: pelda: %s | csoport %s | %d lengo kerek | ures tomeg %.1f t (%s), kerekterheles %.2f t"):format(
                tostring(string.match(tostring(vehicle.configFileName), "[^/]+$")), tostring(grp), #wheels, m0, tostring(src), F))
        end
        if dt == nil then
            return
        end
    end
    local st = vehicle.rsTS
    if st == nil or dt == nil then
        return
    end
    st.age = st.age + dt
    soundTick(st, dt)
    if not TS.enabled then
        if st.applied ~= nil then
            for _, p in ipairs(st.wheels) do
                wheelRestore(vehicle, st, p)
            end
            st.applied, st.ratio = nil, 1
        end
        return
    elseif st.applied == nil then
        applyAll(vehicle, st, st.ratio or 1)
    end
    if not st.prof.level and not rigidGuardOn(st) then
        return
    end
    local L = TS.level
    st.acc = st.acc + dt
    if st.acc < L.everyS * 1000 then
        return
    end
    local elapsed = st.acc
    st.acc = 0
    local target, m = targetRatio(vehicle, st)
    if target == nil then
        return
    end
    st.mNow, st.target = m, target
    local timeS = target > st.ratio and L.raiseS or L.lowerS
    local tau = math.max(0.05, timeS / L.settleFrac) * 1000
    st.ratio = st.ratio + (target - st.ratio) * (1 - math.exp(-elapsed / tau))
    local damperStale = false
    local rigidOnly = rigidGuardOn(st)
    if not rigidOnly then
        for _, p in ipairs(st.wheels) do
            if p.rsTS.dampBase ~= p.rsDamper then
                damperStale = true
                break
            end
        end
    end
    local minStep = rigidOnly and (TS.rigid.minStep or L.minStep) or L.minStep
    if math.abs(st.ratio / st.applied - 1) >= minStep or damperStale then
        local before = st.applied
        applyAll(vehicle, st, st.ratio)
        local S = TS.sound
        if st.prof.sound and st.age >= S.afterS * 1000 and st.soundGapMs <= 0
            and math.abs(st.ratio / (st.soundRatio or 1) - 1) >= S.minStep then
            soundPlay(vehicle, st, st.ratio > before and "open" or "close")
            st.soundRatio = st.ratio
            st.soundGapMs = S.minGapS * 1000
        elseif st.age < S.afterS * 1000 then
            st.soundRatio = st.ratio
        end
    end
    if math.abs(target - st.ratio) > 0.01 and vehicle.raiseActive ~= nil then
        vehicle:raiseActive()    -- hogy a potkocsi frissitese ne alljon le, amig a rugo beall
    end
end

RealisticPhysics.registerSoundModule(2, {"open", "close"}, soundPlay, soundTick)
RealisticPhysics.addTicker("potkocsi_futomu", RealisticPhysics.trailerSuspTick, {server = true, attached = true})
RealisticPhysics.addLoadHandler("potkocsi_futomu", function(vehicle)
    RealisticPhysics.trailerSuspTick(vehicle, nil)
end)

if Wheels ~= nil and Wheels.onDelete ~= nil then
    Wheels.onDelete = Utils.appendedFunction(Wheels.onDelete, function(self, ...)
        pcall(RealisticPhysics.trailerSuspSoundDelete, self)
    end)
end

---------------------------------------------------------------------
-- Konzol: rsTSusp
---------------------------------------------------------------------
function RealisticPhysics:consoleTSusp(arg, arg2, arg3)
    local TS = RealisticPhysics.trailerSusp
    local mode = arg ~= nil and string.lower(arg) or nil
    local note = nil
    if mode == "on" then
        TS.enabled = true
    elseif mode == "off" then
        TS.enabled = false
    elseif mode == "spring" and tonumber(arg2) ~= nil then
        TS.spring = clamp(tonumber(arg2), 1, 500)
        note = ("rugo: %.1f kerekenkent"):format(TS.spring)
    elseif mode == "rigid" and tonumber(arg2) ~= nil then
        TS.rigidSpring = clamp(tonumber(arg2), 1, 500)
        note = ("merev tengely rugo: %.1f kerekenkent"):format(TS.rigidSpring)
    elseif mode == "mult" and arg2 ~= nil and tonumber(arg3) ~= nil then
        local prof = TS.profiles[string.upper(arg2)]
        if prof ~= nil then
            prof.springMult = clamp(tonumber(arg3), 0.05, 5)
            note = ("%s rugoszorzo: %.2f"):format(string.upper(arg2), prof.springMult)
        else
            note = "ismeretlen csoport (TRAILERS, TRAILERS_HYDRO, TRAILERS_AIR)"
        end
    elseif mode == "level" and arg2 ~= nil then
        TS.level.enabled = string.lower(arg2) ~= "off"
    elseif mode == "comp" and arg2 ~= nil then
        TS.compensate = string.lower(arg2) ~= "off"
    elseif mode == "guard" and arg2 ~= nil then
        TS.rigid.enabled = string.lower(arg2) ~= "off"
    end
    local count = 0
    for _, v in pairs(RealisticPhysics.getVehicles()) do
        if type(v) == "table" and v.rsTS ~= nil then
            if mode ~= nil and v.isServer then
                local st = v.rsTS
                if TS.enabled then
                    st.applied = nil     -- ujra felirja
                end
                RealisticPhysics.trailerSuspTick(v, 0)
            end
            count = count + 1
        end
    end
    local role = g_server ~= nil and "" or " | KLIENS: a futomu a szerveren (host) szamolodik, itt nincs adat"
    local lines = {("Potkocsi futomu: %s | rugo %.0f kerekenkent (merev tengely: %.0f) | szorzok: laprugo %.2f, hidraulikus %.2f, legrugo %.2f | kompenzalas: %s | szintezes: %s (erosseg %.2f, fel %.0f mp / le %.0f mp)%s"):format(
        TS.enabled and "BE" or "KI", TS.spring, TS.rigidSpring, TS.profiles.TRAILERS.springMult, TS.profiles.TRAILERS_HYDRO.springMult,
        TS.profiles.TRAILERS_AIR.springMult, TS.compensate and "BE" or "KI", TS.level.enabled and "BE" or "KI",
        TS.level.strength, TS.level.raiseS, TS.level.lowerS, role)}
    if note ~= nil then
        lines[#lines + 1] = note
    end
    for _, v in pairs(RealisticPhysics.getVehicles()) do
        if type(v) == "table" and v.rsTS ~= nil then
            local st = v.rsTS
            local p1 = st.wheels[1]
            local o = p1 ~= nil and p1.rsTS or {}
            lines[#lines + 1] = ("  %s | %s | tomeg %s t (ures %.1f t) | rugoszorzo %.2f | rugo %.0f (gyari %.0f) | kompenzalas %.1f cm | %d kerek"):format(
                tostring(string.match(tostring(v.configFileName), "[^/]+$")), tostring(st.group),
                st.mNow ~= nil and ("%.1f"):format(st.mNow) or "?", st.m0, st.applied or 1,
                p1 ~= nil and p1.spring or 0, o.spring0 or 0, (o.lift or 0) * 100, #st.wheels)
            if st.rigid and p1 ~= nil and st.F ~= nil and st.mNow ~= nil and tonumber(p1.suspTravel) and p1.suspTravel > 0 and p1.spring > 0 then
                local sag = st.F * (st.mNow / st.m0) * G / p1.spring
                lines[#lines] = lines[#lines] .. (" | MEREV TENGELY: vedelem %s, nyugalmi beules %.1f cm = a lenges %.0f%% (hatar %.0f%%)"):format(
                    TS.rigid.enabled and "BE" or "KI", sag * 100, sag / p1.suspTravel * 100, TS.rigid.guardFrac * 100)
            end
        end
    end
    if count == 0 then
        lines[#lines + 1] = "Nincs potkocsi futomu betoltve (potkocsi kell, es a szerveren / egyjatekos modban)."
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsTSusp", "Potkocsi futomu: rsTSusp [on|off|spring <n>|rigid <n>|mult <csoport> <x>|level on|off|comp on|off|guard on|off]", "consoleTSusp", RealisticPhysics)
