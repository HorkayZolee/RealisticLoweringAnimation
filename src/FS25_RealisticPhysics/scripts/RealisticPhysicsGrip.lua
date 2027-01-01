-- Realistic Physics (FS25) - TAPADAS: Gyari / Realisztikus kapcsolo + talajonkenti szazalekos szorzo a jatek gyari tapadasara
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- MIT CSINAL
-- KAPCSOLO (jatek-beallitas: Esc -> Beallitasok -> Altalanos -> Realistic Physics -> "Tapadas mod"): HAROM allas
--   Gyari:        a mod a gumi tapadasahoz SEMMIT nem nyul (a jatek sajat tapadasa hat).
--   Realisztikus: a jatek gyari tapadasa talajonkent SZAZALEKKAL modosul, a FIX elore beallitott ertekekkel (preset: ut 75, kemeny 75, szanto 80, ho 100, nedves 80). A menuben nem allithato.
--   Egyeni:       ugyanez, de a szazalekokat (ut, kemeny, szanto, sar, homok, fu, ho, nedves; 100% = gyari) a jatekos allitja a menuben (pct tabla).
--
-- FESTETT TALAJ (sar / homok / fu): a jatek a sarat, a homokot es a kemeny foldet UGYANAZ a tapadas-osztaly (kemeny) szerint kezeli, a fuvet pedig a szanto osztalyba teszi.
--   A mod a kerek erintkezesi pontjan megkerdezi a festett terep-reteg SULYAT (getTerrainLayerAtWorldPos) a mud*, sand*, grass* nevu retegekre
--   (mud01 / mud02 -> sar, sand01 / sand02 / sandWet01 -> homok, grass01 / grassDry01 ... -> fu; a "gravel" nevu retegek nem), es ha a kerek ilyenen all,
--   az osztaly (ut / kemeny / szanto) szazaleka helyett a SAR / HOMOK / FU szazaleka hat (a reteg-sulyok szerint keverve, a festes szelen atmenettel).
--   A tobbi reteg (dirt, dirtDark, dirtMedium, kavics, beton...) a gyari osztalya szerint marad. Kikapcsolas: rsSet grip.layers.enabled off
--
-- A SZAZALEK a gyari tapadasra (g) vonatkozik, MINDEN gumitipusra ugyanugy (a lanc, a lanctalp, a fem tuske is a sajat gyari ertekenek %-at kapja):
--   - a gyari kulonbsegek (gumitipus, frictionScale) megmaradnak
--   - a nedvesseg-hatas a jatek sajatja marad (a nedves / szaraz arany gyari): nedvesen a tapadas aranyosan kisebb. EZRE kerul a NEDVES % (pct.wet):
--     a jatek talaj-nedvessege (0..1, esoben no) szerint arankent hat: szaraz talajon nincs hatas, teljesen nedvesen a tapadas a megadott % (100 = gyari).
--     Pl. nedves = 70: esoben (nedvesseg 1.0) a tapadas meg 30%-kal kisebb, felig nedvesen (0.5) 15%-kal. Havon nem hat (a ho a sajat %-ot kapja).
--   - hoban a szazalek a talaj-% es a ho-% kozott, a ho aranya szerint csuszik at. A ho aranya: a jatek sajat snowScale-je (0..1).
--     HA a jatek a keréknek nem ad hot (pl. a HAVAS UTON a snowScale 0 marad: a jatek az uton levo havat nem rendeli a keréghez), a mod a
--     kerek alatti HELYI homagassagot olvassa a horendszerbol (snowSystem:getSnowHeightAtArea, a kerek erintkezesi pontjanal), es abbol szamol
--     (snow.fullHeight homagassagnal a teljes ho). Ilyenkor a jatek gyari ho-tapadasat is rateszi a mod (snow.emulate): a gumi-talaj tablazat
--     ho-egyutthatojat (getTireFriction) a szaraz / nedves ertekhez kepest, igy a ho-% itt is a gyari HAVAS tapadas szazaleka.
--   - a tapadas (g) a jatek fizikajaban: mu ~ aRef * (frictionScale x gumi-talaj egyutthato)^k  (meresbol: aRef = 1.63, k = 0.55),
--     ezert a g-re vonatkozo p szazalek a frictionScale-t p^(1/k)-szorosara valtoztatja.
--   - "puha" talaj (soft): ha a jatek ilyennek sorolja, a szanto-% hat ra.
-- SZELESSEG: a kerek szelessege a Realisztikus modban tovabbra is kulon tenyezo (keskeny gumi szanton / hon kevesebbet fog). A lanc / lanctalp / tuske nem kap szelesseg-tenyezot.
--   Kikapcsolas: rsSet grip.width.enabled off
-- A jatek gyari tapadasa a Gyari modban teljesen valtozatlan. A Gepek szakasz "teljesen gyari" jarmuveihez a Realisztikus mod sem nyul.
--
-- Konzol: rsGrip                      allapot + a vezetett jarmu kerekei (talaj-osztaly, szazalek, szorzo)
--         rsGrip realistic | gyari    kapcsolo
--         rsGrip <ut|kemeny|szanto|sar|homok|fu|ho|nedves> <szazalek>      pl. rsGrip szanto 80, rsGrip sar 60, rsGrip nedves 70
--         rsGrip egyeni | custom      Egyeni mod (a szazalekok allithatok); egy szazalek parancs (pl. rsGrip ut 80) is Egyeni modra kapcsol, ha a mod be van kapcsolva
-- Allando alapertek: Settings fajl, U.grip blokk (real, custom, preset, pct). A menuben mentett ertek (modSettings/FS25_RealisticPhysics/settings.xml) ennel erosebb.
--
-- Az ABS a talaj osztalyat (p.rsGripClass) innen veszi; a kappa a talajonkenti fekezesi csucs-csuszas.
---------------------------------------------------------------------
RealisticPhysics.grip = {
    real = false,             -- false = Gyari (a mod nem nyul a tapadashoz) | true = a mod aktiv (Realisztikus vagy Egyeni, lasd custom)
    custom = false,           -- real = true eseten: false = Realisztikus (a fix 'preset' ertekek) | true = Egyeni (a 'pct' ertekek, a menuben allithatok)
    preset = {road = 75, hard = 75, field = 80, mud = 40, sand = 70, grass = 80, snow = 100, wet = 80},   -- a REALISZTIKUS mod fix szazalekai (a gyari tapadas (g) szazaleka talajonkent; 100 = gyari; mud / sand / grass: a festett sar / homok / fu retegen az osztaly helyett; wet: a teljesen nedves talaj extra szorzoja)
    pct = {road = 75, hard = 75, field = 80, mud = 40, sand = 70, grass = 80, snow = 100, wet = 80},      -- az EGYENI mod szazalekai (a menuben allithatok)
    pctMin = 30,              -- a menu also hatara
    pctMax = 150,             -- a menu felso hatara
    everyMs = 100,            -- ms: legfeljebb ilyen gyakran szamol / ir at jarmunkent
    minStep = 0.01,           -- ennyi (aranyos) valtozasnal kisebbet nem ir at
    aRef = 1.63,              -- meresbol: a tenyleges tapadas ~ aRef * fsEff^k
    k = 0.55,
    skipFactory = true,       -- true: a Gepek szakasz "teljesen gyari" jarmuveihez nem nyul
    implements = true,        -- true: potkocsik es kerekes munkagepek kerekeire is
    -- SZELESSEG: a tapadast szorozza (szelesseg / ref) ^ kitevo, [min..max] kozott (a Realisztikus modban). A jatek gyari tapadasa nem fugg a szelessegtol.
    width = {
        enabled = true,
        ref = 0.60,           -- m: a "normal" gumiszelesseg (ennel a szorzo 1.0)
        min = 0.60,           -- a szorzo also hatara
        max = 1.15,           -- a szorzo felso hatara
        exp = {road = 0.04, hard = 0.08, field = 0.25, soft = 0.35, snow = 0.25},   -- kitevo talajonkent: 0 = a szelesseg nem szamit
    },
    -- HO: ha a jatek sajat snowScale-je 0 (pl. havas ut), a kerek alatti helyi homagassag szamit
    snow = {
        localEnabled = true,  -- true: a helyi homagassag olvasasa a horendszerbol (snowSystem:getSnowHeightAtArea)
        fullHeight = 0.06,    -- m: ennyi (vagy tobb) helyi ho = teljes ho (arany 1.0); ez alatt aranyosan kevesebb
        minHeight = 0.005,    -- m: ennel kevesebb ho nem szamit
        everyMs = 300,        -- ms: a helyi homagassag olvasasanak gyakorisaga kerekenkent
        emulate = true,       -- true: helyi hoval a jatek gyari ho-tapadasat (gumi-talaj tablazat) is rateszi; false: csak a ho-% hat
    },
    -- FESTETT TALAJ-RETEG (sar / homok / fu): a kerek erintkezesi pontjan a mud* / sand* / grass* reteg sulya (lasd a fejlecet)
    layers = {
        enabled = true,       -- true: a sar / homok / fu retegen a sajat szazalek hat; false: csak az osztaly (ut / kemeny / szanto) szazaleka
        everyMs = 300,        -- ms: a reteg-sulyok olvasasanak gyakorisaga kerekenkent
        minSpeed = 0.5,       -- km/h: ennel lassabb (allo) jarmunel nem olvas ujra (a legutobbi ertek marad); a vezetett jarmu mindig olvas
        mudField = true,      -- true: festett sar felett a pattogas (hop) es az ABS a talajt SZANTONAK veszi (nem kemenynek); a tapadas-% a sar % marad; false: a jatek osztalya
        mudMin = 0.5,         -- a sar-reteg ekkora (0..1) suly felett szamit szantonak
    },
    -- MUD SYSTEM PHYSICS (FS25_MudSystemPhysics) egyuttmukodes: ha a mod be van toltve, az ugyanazt csinalo funkcioink kikapcsolnak (nem szorzodnak ossze)
    mudSystem = {
        wet = true,           -- true: a nedves % kikapcsol, ha a Mud System esocsuszasa (Rain slipping) aktiv; false: mindketto hat
        snow = true,          -- true: a ho % kikapcsol, ha a Mud System teli tapadasa (Winter traction) aktiv
        field = true,         -- true: a szanto % kikapcsol, ha a Mud System szanto-profiljai (mezogazdasagi talaj) aktivak
    },
    -- A fekezesi (hosszanti) csucs-csuszas talajonkent (az ABS ezt hasznalja)
    kappa = {road = 0.12, hard = 0.16, field = 0.22, soft = 0.30},
}

local G = RealisticPhysics.grip

local function clamp(v, lo, hi)
    return math.max(lo, math.min(hi, v))
end

-- Ezeknel a gumitipusoknal nincs szelesseg-tenyezo, es az ABS nem kap talaj-osztalyt: lanctalp, hoalanc, tuskes kerek
local noClassTires = {CRAWLER = true, CHAINS = true, METALSPIKES = true}

local function tireName(p)
    if WheelsUtil ~= nil and WheelsUtil.getTireTypeName ~= nil and p.tireType ~= nil then
        local ok, n = pcall(WheelsUtil.getTireTypeName, p.tireType)
        if ok and n ~= nil then
            return string.upper(tostring(n))
        end
    end
    return nil
end

-- A talaj osztalya: road / hard / field / soft (a jatek sajat besorolasa szerint)
local function groundClass(p)
    if WheelsUtil == nil or WheelsUtil.getGroundType == nil then
        return nil
    end
    local isField = FieldGroundType ~= nil and p.densityType ~= nil and p.densityType ~= FieldGroundType.NONE
    local notGround = WheelContactType ~= nil and p.contact ~= nil and p.contact ~= WheelContactType.GROUND
    local gt = WheelsUtil.getGroundType(isField, notGround, tonumber(p.groundDepth) or 0)
    if gt == WheelsUtil.GROUND_FIELD then
        return "field", gt
    elseif gt == WheelsUtil.GROUND_ROAD then
        return "road", gt
    elseif gt == WheelsUtil.GROUND_SOFT_TERRAIN then
        return "soft", gt
    end
    return "hard", gt
end
RealisticPhysics.gripGroundClass = groundClass

-- A jatek sajat ho-aranya a kerek alatt (0..1): a snowScale (ezzel keveri a gyari ho-tapadast); ha nincs ilyen mezo, a hocontact
local function snowGame(p)
    local s = tonumber(p.snowScale)
    if s == nil then
        return p.hasSnowContact and 1 or 0
    end
    return clamp(s, 0, 1)
end

-- Van-e egyaltalan ho a vilagban (olcso olvasas: ha nincs, a helyi homagassagot nem kerdezzuk)
local function worldSnowHeight()
    local m = g_currentMission
    local h = 0
    if m ~= nil then
        local ss = m.snowSystem
        if ss ~= nil then
            h = math.max(h, tonumber(ss.height) or 0, tonumber(ss.exactHeight) or 0)
        end
        local env = m.environment
        local w = env ~= nil and env.weather or nil
        if w ~= nil then
            h = math.max(h, tonumber(w.snowHeight) or 0)
        end
    end
    return h
end

-- A talaj nedvessege (0..1), a gyari ho-tapadas szamitasahoz
local function groundWetness()
    local m = g_currentMission
    local env = m ~= nil and m.environment or nil
    local w = env ~= nil and env.weather or nil
    return clamp(w ~= nil and tonumber(w.groundWetness) or 0, 0, 1)
end

-- A kerek erintkezesi pontja alatti helyi homagassag (m); nil, ha nem olvashato
local function localSnowHeight(p)
    local m = g_currentMission
    local ss = m ~= nil and m.snowSystem or nil
    if ss == nil or ss.getSnowHeightAtArea == nil then
        return nil
    end
    local cx, cz = tonumber(p.lastContactX), tonumber(p.lastContactZ)
    if cx == nil or cz == nil then
        return nil
    end
    local ok, h = pcall(ss.getSnowHeightAtArea, ss, cx - 0.25, cz - 0.25, cx + 0.25, cz - 0.25, cx - 0.25, cz + 0.25)
    if ok and type(h) == "number" then
        return h
    end
    return nil
end

-- A kerek alatti ho aranya (0..1), a forrasa ("jatek" / "helyi" / nil) es a helyi homagassag (m).
-- fresh = true: a helyi homagassagot most olvassa (konzol); egyebkent kerekenkent snow.everyMs-enkent frissul
local function snowInfo(p, worldSnow, fresh)
    local sg = snowGame(p)
    if sg > 0 then
        return sg, "jatek", nil
    end
    local C = G.snow
    if C == nil or not C.localEnabled or worldSnow <= 0 then
        return 0, nil, nil
    end
    local now = g_time or 0
    if fresh or p.rsGripSnowStamp == nil or now - p.rsGripSnowStamp >= (tonumber(C.everyMs) or 300) or now < p.rsGripSnowStamp then
        p.rsGripSnowStamp = now
        p.rsGripSnowH = localSnowHeight(p)
    end
    local h = p.rsGripSnowH
    if h == nil or h < (tonumber(C.minHeight) or 0.005) then
        return 0, nil, h
    end
    return clamp(h / math.max(tonumber(C.fullHeight) or 0.06, 0.005), 0, 1), "helyi", h
end

-- A jatek gyari ho-tapadasa (gumi-talaj tablazat): az egyutthato ho-val / ho nelkul (az adott nedvesseg mellett); 1, ha nem szamolhato.
-- Ezzel a szorzoval szorozva a frictionScale-t a kerek a gyari havas tapadast kapja.
local function factorySnowMul(p, gt, s)
    if WheelsUtil == nil or WheelsUtil.getTireFriction == nil or p.tireType == nil or gt == nil or s <= 0 then
        return 1
    end
    local w = groundWetness()
    local ok0, c0 = pcall(WheelsUtil.getTireFriction, p.tireType, gt, w, 0)
    local ok1, c1 = pcall(WheelsUtil.getTireFriction, p.tireType, gt, w, s)
    c0, c1 = tonumber(c0), tonumber(c1)
    if ok0 and ok1 and c0 ~= nil and c1 ~= nil and c0 > 0.05 and c1 > 0 then
        return clamp(c1 / c0, 0.1, 2)
    end
    return 1
end

-- A kerek szelessege miatti szorzo (1.0 = nincs hatas)
local function widthFactor(p, gc, s)
    local W = G.width
    if W == nil or not W.enabled or W.exp == nil then
        return 1
    end
    local tn = tireName(p)
    if tn ~= nil and noClassTires[tn] then
        return 1
    end
    local w = tonumber(p.width)
    if w == nil or w <= 0.05 or (tonumber(W.ref) or 0) <= 0 then
        return 1
    end
    local eg = tonumber(W.exp[gc]) or 0
    local es = tonumber(W.exp.snow) or 0
    local e = eg * (1 - s) + es * s
    if e == 0 then
        return 1
    end
    return clamp((w / W.ref) ^ e, tonumber(W.min) or 0.6, tonumber(W.max) or 1.15)
end

-- Az eppen ervenyes szazalekok: Realisztikus = a fix preset, Egyeni (es Gyari modban a menu-sorok kijelzese) = a pct tabla
local function activePct()
    if G.real and not G.custom and G.preset ~= nil then
        return G.preset
    end
    return G.pct
end
RealisticPhysics.getGripPct = activePct

-- MUD SYSTEM PHYSICS (FS25_MudSystemPhysics) egyuttmukodes: ugyanazt a tapadas-hatast ne alkalmazzuk ketszer. Detektalas: g_modIsLoaded, vagy a kozos
-- sugar-osszegzoje (_G.__MudRadiusCombiner). Ha a Mud System beallitasai olvashatok (_G[modNev].MudPhysics / .FieldGroundMudPhysics), a konkret kapcsolokat is
-- nezzuk (esocsuszas, teli tapadas, mezogazdasagi talaj); ha nem, a betoltottseg dont.
--   nedves %  <-> a Mud System esocsuszasa (Rain slipping)
--   ho %      <-> a Mud System teli tapadasa (Winter traction)
--   szanto %  <-> a Mud System szanto-profiljai (a tapadas a mezogazdasagi talajon, nedvesseggel)
-- Nem ut kozott: ut %, kemeny %, festett sar / homok / fu % (ilyen tapadas-hatasa a Mud Systemnek nincs).
local MUD_MOD = "FS25_MudSystemPhysics"
local mudSt = {loaded = false, wet = false, snow = false, field = false}
local function mudSystemState()
    local loaded = (g_modIsLoaded ~= nil and g_modIsLoaded[MUD_MOD] == true) or (_G ~= nil and type(_G.__MudRadiusCombiner) == "table")
    mudSt.loaded, mudSt.wet, mudSt.snow, mudSt.field = loaded, loaded, loaded, loaded
    if not loaded then
        return mudSt
    end
    local env = _G ~= nil and _G[MUD_MOD] or nil
    if type(env) ~= "table" then
        env = nil
    end
    local mp = env ~= nil and env.MudPhysics or nil
    if type(mp) ~= "table" and _G ~= nil then
        mp = _G.MudPhysics
    end
    if type(mp) == "table" then
        local on = mp.enabled ~= false
        if type(mp.rainSlipEnable) == "boolean" then
            mudSt.wet = on and mp.rainSlipEnable
        end
        if type(mp.winterSlipEnable) == "boolean" then
            mudSt.snow = on and mp.winterSlipEnable
        end
    end
    local fg = env ~= nil and env.FieldGroundMudPhysics or nil
    if type(fg) ~= "table" and _G ~= nil then
        fg = _G.FieldGroundMudPhysics
    end
    if type(fg) == "table" and type(fg.enabled) == "boolean" then
        mudSt.field = fg.enabled
    end
    return mudSt
end

-- true: a megadott szazalek (wet / snow / field) hatasat most a Mud System veszi at, ezert a mienk ki van kapcsolva (semleges: 100%)
local MUD_LABEL = {wet = "nedves", snow = "ho", field = "szanto"}
local mudNoted = {}
local function yieldsPct(key)
    local M = G.mudSystem
    if M == nil or MUD_LABEL[key] == nil or M[key] == false then
        return false
    end
    local st = mudSystemState()
    if st.loaded and st[key] then
        if not mudNoted[key] then
            mudNoted[key] = true
            print(("RealisticPhysics: Mud System Physics eszlelve: a(z) '%s' %% hatasa ki van kapcsolva, az o funkcioja dolgozik (rsSet grip.mudSystem.%s off: mindketto hat)"):format(MUD_LABEL[key], key))
        end
        return true
    end
    return false
end
RealisticPhysics.gripYieldsPct = yieldsPct
RealisticPhysics.gripYieldsWet = function() return yieldsPct("wet") end

-- A konzol-sor megjegyzese: mely szazalekok vannak most kikapcsolva a Mud System miatt ("" ha egy sem)
local function mudYieldNote()
    local t = {}
    for _, k in ipairs({"wet", "snow", "field"}) do
        if yieldsPct(k) then
            t[#t + 1] = MUD_LABEL[k]
        end
    end
    return #t > 0 and (" (Mud System mellett KI: " .. table.concat(t, ", ") .. ")") or ""
end

-- A NEDVES % szorzoja (1.0 = nincs hatas): a talaj nedvessegevel (0..1) arankent; havon (s) nem hat
local function wetFactor(s, wetness)
    local w = tonumber(activePct().wet) or 100
    if w == 100 or (wetness or 0) <= 0 or yieldsPct("wet") then
        return 1
    end
    return math.max(0.05, 1 + (w / 100 - 1) * clamp(wetness, 0, 1) * (1 - s))
end

-- FESTETT TALAJ-RETEG csoportok: a terep-reteg neve (kisbetuvel, szamra vegzodo alap-reteg) szerint. A "gravel" nevu retegek nem tartoznak ide.
-- A nagybetus osszetett nevek (MUD, SAND, GRASS) nem vegzodnek szamra: azokat kihagyjuk.
local LAYER_GROUPS = {{key = "mud", prefix = "mud"}, {key = "sand", prefix = "sand"}, {key = "grass", prefix = "grass"}}

local function layerGroupOf(name)
    local n = string.lower(tostring(name or ""))
    if not n:find("%d$") or n:find("gravel", 1, true) then
        return nil
    end
    for _, e in ipairs(LAYER_GROUPS) do
        if n:sub(1, #e.prefix) == e.prefix then
            return e.key
        end
    end
    return nil
end
RealisticPhysics.gripLayerGroupOf = layerGroupOf

-- A csoportba tartozo reteg-azonositok (egyszer, a terep gyokerenkent): {{id = 3, key = "mud"}, ...}; nil, ha a terep (meg) nem olvashato
local layerIds, layerIdsRoot
local function resolveLayers()
    local m = g_currentMission
    local root = m ~= nil and (m.terrainRootNode or g_terrainNode) or nil
    if root == nil or getTerrainNumOfLayers == nil or getTerrainLayerName == nil or getTerrainLayerAtWorldPos == nil then
        return nil
    end
    if layerIds ~= nil and layerIdsRoot == root then
        return layerIds, root
    end
    local okN, n = pcall(getTerrainNumOfLayers, root)
    if not okN or type(n) ~= "number" then
        return nil
    end
    local ids = {}
    for id = 0, math.min(n, 128) - 1 do
        local ok, name = pcall(getTerrainLayerName, root, id)
        if ok then
            local key = layerGroupOf(name)
            if key ~= nil then
                ids[#ids + 1] = {id = id, key = key}
            end
        end
    end
    layerIds, layerIdsRoot = ids, root
    return ids, root
end

-- A kerek alatti festett sar / homok / fu reteg-sulyok: {mud = 0..1, sand = .., grass = ..}, es az osszegzett suly. nil, ha nincs ilyen reteg a kerek alatt.
-- fresh = true: most olvassa (konzol); egyebkent kerekenkent layers.everyMs-enkent frissul, allo jarmunel (moving == false) a legutobbi ertek marad.
-- "road" osztalyban (a jatek az erintkezest nem talajnak latja - pl. a kerek erintkezese rovid idore atvaltozik) csak akkor szamit, ha a reteg egyertelmu (osszeg >= 0.5).
local layerCache = setmetatable({}, {__mode = "k"})

local function layerWeights(p, gc, fresh, moving)
    local L = G.layers
    if L == nil or not L.enabled then
        return nil
    end
    local ids, root = resolveLayers()
    if ids == nil or #ids == 0 then
        return nil
    end
    local x, z = tonumber(p.lastContactX), tonumber(p.lastContactZ)
    if x == nil or z == nil then
        return nil
    end
    local now = g_time or 0
    local c = layerCache[p]
    local stale = c == nil or now < c.t or now - c.t >= (tonumber(L.everyMs) or 300)
    if fresh or (stale and moving ~= false) then
        local w, tot = {}, 0
        for _, e in ipairs(ids) do
            local ok, v = pcall(getTerrainLayerAtWorldPos, root, e.id, x, 0, z)
            if ok and type(v) == "number" and v > 0 then
                w[e.key] = (w[e.key] or 0) + v
                tot = tot + v
            end
        end
        c = {t = now, w = w, tot = tot}
        layerCache[p] = c
    end
    if c == nil or c.tot < 0.01 or (gc == "road" and c.tot < 0.5) then
        return nil
    end
    return c.w, c.tot
end

-- Festett SAR felett a pattogas (hop) es az ABS a talajt szantonak veszi (a jatek a festett sarat "kemeny" osztalyba teszi). Csak az osztalyt valtoztatja, a tapadas-%-ot nem.
local function mudAsField(p, gc, moving)
    local L = G.layers
    if L == nil or not L.enabled or L.mudField == false then
        return false
    end
    local w = layerWeights(p, gc, false, moving)
    return w ~= nil and (tonumber(w.mud) or 0) >= (tonumber(L.mudMin) or 0.5)
end

-- Az alap-szazalek: az osztaly (ut / kemeny / szanto) szazaleka; festett sar / homok / fu reteg felett az o szazalekuk (a reteg-sulyok szerint keverve)
local function basePct(p, P, key, gc, fresh, moving)
    local base = tonumber(P[key or "road"]) or 100
    if key == "field" and yieldsPct("field") then
        base = 100       -- szanton / puha talajon a Mud System szanto-profiljai dolgoznak
    end
    local w, tot = layerWeights(p, gc, fresh, moving)
    if w == nil then
        return base, nil
    end
    local norm = tot > 1 and tot or 1
    local acc, sum = 0, 0
    for k, v in pairs(w) do
        local pv = tonumber(P[k])
        if pv ~= nil then
            acc = acc + pv * v / norm
            sum = sum + v / norm
        end
    end
    if sum <= 0 then
        return base, nil
    end
    return base * (1 - sum) + acc, w
end

-- A kerek tapadas-aranya a gyarihoz kepest (g-ben: 1.0 = gyari), es a szazalek, szelesseg, nedvesseg reszletei (s = a ho aranya), a reteg-sulyok (konzol)
local function wheelRatio(p, gc, s, wetness, fresh, moving)
    local key = gc == "soft" and "field" or gc
    local P = activePct()
    local base, lay = basePct(p, P, key, gc, fresh, moving)
    local pct = base * (1 - s) + (yieldsPct("snow") and 100 or (tonumber(P.snow) or 100)) * s
    pct = clamp(pct, 5, 400)
    local wf = widthFactor(p, gc or "road", s)
    local wm = wetFactor(s, wetness)
    return pct / 100 * wf * wm, pct, wf, wm, lay
end

-- A szorzo, amivel a jatek frictionScale-jet szorozni kell. A tapadas g-ben ratio-szorosa lesz: a frictionScale ratio ^ (1/k)-szorosa.
-- Ha a ho-t a mod talalta (a jatek nem), a gyari ho-tapadast is ratesszi (factorySnowMul).
local function wheelMul(p, gc, gt, s, src, wetness, moving)
    local ratio = wheelRatio(p, gc, s, wetness, false, moving)
    local mul = ratio ^ (1 / G.k)
    if src == "helyi" and G.snow ~= nil and G.snow.emulate then
        mul = mul * factorySnowMul(p, gt, s)
    end
    return clamp(mul, 0.02, 8)
end

local function release(vehicle)
    local spec = vehicle.spec_wheels
    if spec ~= nil and spec.wheels ~= nil then
        for _, wheel in ipairs(spec.wheels) do
            local p = wheel.physics
            if p ~= nil and p.rsGripMul ~= nil then
                p.rsGripMul = nil
                p.isFrictionDirty = true
            end
            if p ~= nil then
                p.rsMudField = nil
            end
        end
    end
    vehicle.rsGripOn = false
    vehicle.rsMudFieldOn = false
end

function RealisticPhysics.updateGrip(vehicle, dt)
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil or #spec.wheels < 1 then
        return
    end
    if vehicle.spec_motorized == nil and not (G.implements and vehicle.spec_attachable ~= nil) then
        return
    end
    local st = vehicle.rsGripState
    if st == nil then
        st = {t = 0}
        vehicle.rsGripState = st
    end
    st.t = st.t + dt
    if st.t < G.everyMs then
        return
    end
    st.t = 0

    local factory = G.skipFactory and RealisticPhysics.machineFactory ~= nil and RealisticPhysics.machineFactory(vehicle) or false
    if factory or RealisticPhysics.isExcluded(vehicle) then
        if vehicle.rsGripOn or vehicle.rsMudFieldOn then
            release(vehicle)
        end
        return
    end

    -- allo jarmunel a festett reteg nem olvasodik ujra (a vezetett jarmu mindig); ismeretlen sebesseg = mozog
    local moving = true
    if G.layers ~= nil and G.layers.enabled then
        local okS, kmh = pcall(function() return vehicle.getLastSpeed ~= nil and vehicle:getLastSpeed() or nil end)
        if okS and type(kmh) == "number" and kmh < (tonumber(G.layers.minSpeed) or 0.5) then
            local okC, ctl = pcall(function() return vehicle.getIsControlled ~= nil and vehicle:getIsControlled() or false end)
            moving = okC and ctl == true
        end
    end

    local anyMul = false
    local anyMud = false
    local worldSnow = G.real and worldSnowHeight() or 0
    local wetness = G.real and groundWetness() or 0
    for _, wheel in ipairs(spec.wheels) do
        local p = wheel.physics
        if p ~= nil then
            local gc, gt = groundClass(p)
            p.rsGripGT = gt
            -- festett sar: a hop es az ABS szantonak veszi (p.rsMudField; a hop a RealisticPhysics.getGroundClass-ban olvassa)
            local mudF = mudAsField(p, gc, moving)
            p.rsMudField = mudF or nil
            if mudF then
                anyMud = true
            end
            -- az ABS talaj-osztalya (a korabbi viselkedes): hoban "snow", lanc / lanctalp / tuske nem kap
            local tn = tireName(p)
            if tn ~= nil and noClassTires[tn] then
                p.rsGripClass = nil
            else
                p.rsGripClass = p.hasSnowContact and "snow" or (mudF and "field" or gc)
            end
            -- a tapadas-szorzo (csak Realisztikus modban)
            local m = 1
            if G.real then
                local s, src = snowInfo(p, worldSnow, false)
                m = wheelMul(p, gc, gt, s, src, wetness, moving)
            end
            local old = p.rsGripMul or 1
            if math.abs(m - old) >= G.minStep * old or (m == 1 and old ~= 1) then
                p.rsGripMul = m
                p.isFrictionDirty = true
            end
            if m ~= 1 then
                anyMul = true
            end
        end
    end
    vehicle.rsGripOn = anyMul
    vehicle.rsMudFieldOn = anyMud
end

RealisticPhysics.addTicker("grip", RealisticPhysics.updateGrip, {server = true, attached = true})

-- A szorzo alkalmazasa a tapadasra (csak a jatek sajat frissitese alatt, utana visszaall: a jatek sajat ertekeihez nem nyul)
if WheelPhysics ~= nil and WheelPhysics.updateTireFriction ~= nil then
    WheelPhysics.updateTireFriction = Utils.overwrittenFunction(WheelPhysics.updateTireFriction, function(self, superFunc, ...)
        local mul = self.rsGripMul
        local old = self.frictionScale
        if type(mul) ~= "number" or mul == 1 or type(old) ~= "number" or not G.real then
            return superFunc(self, ...)
        end
        self.frictionScale = old * mul
        local ok, err = pcall(superFunc, self, ...)
        self.frictionScale = old
        if not ok then
            error(err, 0)
        end
    end)
else
    print("RealisticPhysics: FIGYELEM: a WheelPhysics.updateTireFriction nem erheto el, a tapadas modul nem aktiv")
end

---------------------------------------------------------------------
-- BEALLITAS (jatek-beallitas menu es konzol)
---------------------------------------------------------------------
local function poke()
    for _, v in ipairs(RealisticPhysics.getVehicles()) do
        if v.rsGripState ~= nil then
            v.rsGripState.t = G.everyMs
        end
    end
end

-- Mod: 1 = Gyari, 2 = Realisztikus (fix preset), 3 = Egyeni (a pct tabla). Gyariba kapcsolaskor minden jarmu gyari tapadasa azonnal visszaall
function RealisticPhysics.setGripMode(mode)
    mode = math.floor(tonumber(mode) or 1)
    G.real = mode >= 2
    G.custom = mode >= 3
    if not G.real then
        for _, v in ipairs(RealisticPhysics.getVehicles()) do
            release(v)
        end
    end
    poke()
end

function RealisticPhysics.getGripMode()
    if not G.real then
        return 1
    end
    return G.custom and 3 or 2
end

-- Gyari (false) / Realisztikus (true) - a regi kapcsolo; az Egyeni modot a setGripMode(3) adja
function RealisticPhysics.setGripReal(on)
    RealisticPhysics.setGripMode(on == true and 2 or 1)
end

-- Az EGYENI mod egy talajanak szazaleka: name = road | hard | field | mud | sand | grass | snow | wet (nedves); pct = a gyari tapadas szazaleka
function RealisticPhysics.setGripPct(name, pct)
    if G.pct[name] == nil then
        return false
    end
    G.pct[name] = clamp(tonumber(pct) or 100, 5, 400)
    poke()
    return true
end

---------------------------------------------------------------------
-- KONZOL
---------------------------------------------------------------------
function RealisticPhysics:consoleGrip(a1, a2)
    local mode = a1 ~= nil and string.lower(a1) or nil
    local names = {ut = "road", road = "road", kemeny = "hard", hard = "hard", szanto = "field", field = "field", ho = "snow", snow = "snow",
        nedves = "wet", wet = "wet", sar = "mud", mud = "mud", homok = "sand", sand = "sand", fu = "grass", grass = "grass"}
    local note
    if mode == "realistic" or mode == "realisztikus" or mode == "real" or mode == "on" then
        RealisticPhysics.setGripMode(2)
        note = "kapcsolo: Realisztikus (fix ertekek)"
    elseif mode == "egyeni" or mode == "custom" then
        RealisticPhysics.setGripMode(3)
        note = "kapcsolo: Egyeni"
    elseif mode == "gyari" or mode == "factory" or mode == "off" then
        RealisticPhysics.setGripMode(1)
        note = "kapcsolo: Gyari"
    elseif mode ~= nil and names[mode] ~= nil then
        local pct = tonumber(a2)
        if pct ~= nil and pct >= 5 and pct <= 400 then
            RealisticPhysics.setGripPct(names[mode], pct)
            if G.real and not G.custom then
                RealisticPhysics.setGripMode(3)       -- a Realisztikus ertekei fixek: a szazalek-allitas Egyeni modra kapcsol
                note = ("%s: %.0f%% (Egyeni modra kapcsolt)"):format(names[mode], pct)
            else
                note = ("%s: %.0f%% (az Egyeni mod erteke)"):format(names[mode], pct)
            end
        else
            note = "hasznalat: rsGrip <ut|kemeny|szanto|sar|homok|fu|ho|nedves> <szazalek>  (pl. rsGrip sar 60; az Egyeni mod erteke)"
        end
    elseif mode ~= nil then
        note = "ismeretlen parameter; rsGrip [realistic|egyeni|gyari|ut|kemeny|szanto|sar|homok|fu|ho|nedves <szazalek>]"
    end
    local cv = RealisticPhysics.controlledVehicle ~= nil and RealisticPhysics.controlledVehicle() or nil
    if cv ~= nil and cv.rsGripState ~= nil then
        cv.rsGripState.t = G.everyMs
        RealisticPhysics.updateGrip(cv, 0)
    end
    local wetNow = groundWetness()
    local P = activePct()
    local modeName = not G.real and "GYARI (a mod nem nyul a tapadashoz)" or (G.custom and "EGYENI" or "REALISZTIKUS (fix)")
    local lines = {("Tapadas: %s | ut %.0f%%, kemeny %.0f%%, szanto %.0f%%, sar %.0f%%, homok %.0f%%, fu %.0f%%, ho %.0f%%, nedves %.0f%%%s | szelesseg-tenyezo: %s | vilag homagassag: %.3f m | talaj nedvesseg: %.2f%s"):format(
        modeName, P.road, P.hard, P.field, tonumber(P.mud) or 100, tonumber(P.sand) or 100, tonumber(P.grass) or 100, P.snow, tonumber(P.wet) or 100,
        mudYieldNote(),
        (G.width ~= nil and G.width.enabled) and "be" or "ki", worldSnowHeight(), wetNow, note ~= nil and (" | " .. note) or "")}
    if cv ~= nil and cv.spec_wheels ~= nil and cv.spec_wheels.wheels ~= nil then
        lines[#lines + 1] = ("jarmu: %s%s"):format(string.match(tostring(cv.configFileName), "[^/]+$") or "?",
            (G.skipFactory and RealisticPhysics.machineFactory ~= nil and RealisticPhysics.machineFactory(cv)) and " (teljesen gyari gep: a mod nem nyul hozza)" or "")
        for i, wheel in ipairs(cv.spec_wheels.wheels) do
            if i > 6 then
                break
            end
            local p = wheel.physics
            if p ~= nil then
                local gc, gt = groundClass(p)
                local s, src, h = snowInfo(p, worldSnowHeight(), true)
                local ratio, pct, wf, wm, lay = wheelRatio(p, gc, s, wetNow, true, true)
                local layTxt = "-"
                if lay ~= nil then
                    local t = {}
                    for _, e in ipairs(LAYER_GROUPS) do
                        if lay[e.key] ~= nil then
                            t[#t + 1] = ("%s %.2f"):format(e.key, lay[e.key])
                        end
                    end
                    layTxt = table.concat(t, ", ")
                end
                local emu = (src == "helyi" and G.snow ~= nil and G.snow.emulate) and factorySnowMul(p, gt, s) or 1
                local mul = p.rsGripMul or 1
                lines[#lines + 1] = ("  kerek %d: talaj=%s festett-reteg=%s gumi=%s szel=%.2f m | ho-arany %.2f (forras: %s, helyi ho: %s) | szazalek %.0f%% x szelesseg %.2f x nedves %.2f = tapadas %.0f%% a gyarihoz%s | frictionScale szorzo ebben a pillanatban x%.3f%s"):format(
            i, tostring(gc or "-"), layTxt, tostring(tireName(p) or "?"), tonumber(p.width) or 0, s, src or "nincs", h ~= nil and ("%.3f m"):format(h) or "nem olvashato",
            pct, wf, wm, ratio * 100, emu ~= 1 and (" x gyari ho-tapadas x" .. ("%.2f"):format(emu)) or "", mul, G.real and "" or " (Gyari mod: nincs szorzo)")
            end
        end
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsGrip", "Tapadas: Gyari / Realisztikus / Egyeni kapcsolo + az Egyeni talajonkenti %: rsGrip [realistic|egyeni|gyari|ut|kemeny|szanto|sar|homok|fu|ho|nedves <szazalek>]", "consoleGrip", RealisticPhysics)
