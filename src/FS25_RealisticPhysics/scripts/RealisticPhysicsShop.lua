-- Realistic Physics (FS25) - bolti futomu-valaszto a potkocsikhoz
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- BOLTI FUTOMU-VALASZTO: a potkocsik bolti lapjan megjelenik egy "Futomu" valasztas (a lista sorrendje a bolti sorrend):
--   Laprugo       - az ALAP minden potkocsin (a nyerges / melyagyu is): kerekenkent fix rugo (40), csillapitas az ures tomegbol
--   Merev tengely - mint a laprugo, de a kerekek lengesi hossza (suspTravel) FIXEN 0.10 m
--   Hidraulikus   - puhabb, terheles szerint szintezo futomu (nem ul le leallitott vontatonal), hidraulikus hanggal
--   Legrugo       - meg puhabb, terheles szerint szintezo futomu; leallitott vontatonal leul
-- A valasztast a jatek a jarmuvel egyutt menti, es a tobbjatekos modban is szinkronizalja (mint a bolti szin- vagy keremezo-
-- valasztast). A valasztasbol a mod a RealisticPhysics.getGroup()-on keresztul a megfelelo csoportot kapja (TRAILERS /
-- TRAILERS_HYDRO / TRAILERS_AIR); a rugo, a magassag-kompenzalas, a szintezes a TrailerSusp fajl, a csillapitas a Core fajl dolga.
-- A technika (uj konfiguracios tipus + ConfigurationUtil.getConfigurationsFromXML kiegeszitese) ugyanaz, amit mas modok is
-- hasznalnak arra, hogy az alapjatek jarmuveihez uj bolti valasztast adjanak.
-- AUTOKNAL (CARS kategoria, motoros) a valasztek: Szemelyauto (utcai) / Sportauto / Terepjaro / Kisteherauto; alapertelmezett: utcai. A futomuvet a Car fajl
-- valositja meg (tipusonkent rugoerő, csillapitas, rugout, tomeg szerinti skalazas).
-- KAMIONOKNAL (TRUCKS kategoria, motoros) a valasztek: Laprugo / Legrugo hatul (elol laprugo) / Legrugo elol es hatul; alapertelmezett:
-- legrugo hatul. A kamion futomuvet a Truck fajl valositja meg.
-- Konzol: rsSusp - a vezetett jarmu es a hozzacsatolt jarmuvek futomu-valasztasa.
-- REALISTIC PHYSICS KAPCSOLO: minden kerekes jarmu (motoros vagy csatolhato) boltlapjan megjelenik a "Realistic Physics" valasztas:
-- Be (alap) / Ki. Ki eseten a mod semmihez nem nyul azon a jarmun (a core RealisticPhysics.physicsOff() dolga): gyari fizika, pl. gondosan
-- hangolt modjarmuveknel. A regi mentesek jarmuvei Be-n maradnak.
---------------------------------------------------------------------
RealisticPhysics.shop = {
    enabled = true,
    toggle = true,               -- false: nincs Be / Ki valasztas a boltban
    toggleName = "rsPhysics",
    toggleXmlKey = "vehicle.rsPhysics",
    configName = "rsSuspension",
    xmlKey = "vehicle.rsSuspension",
    -- A valasztek sorrendje a bolti lista sorrendje; az 1. az alapertelmezett. group = nil: nincs felulbiralas (automatikus).
    choices = {
        {key = "leaf",  textKey = "rs_susp_leaf",  fallback = "Leaf spring",           group = "TRAILERS",       minimumPrice = 0, priceFraction = 0},
        {key = "rigid", textKey = "rs_susp_rigid", fallback = "Rigid axle",            group = "TRAILERS",       minimumPrice = 0, priceFraction = 0},
        {key = "hydro", textKey = "rs_susp_hydro", fallback = "Hydraulic suspension",  group = "TRAILERS_HYDRO", minimumPrice = 0, priceFraction = 0},
        {key = "air",   textKey = "rs_susp_air",   fallback = "Air suspension",        group = "TRAILERS_AIR",   minimumPrice = 0, priceFraction = 0},
    },
    -- kamionok (a key a Truck fajl setups tablajanak kulcsa)
    truckChoices = {
        {key = "leaf",    textKey = "rs_susp_truck_leaf",    fallback = "Leaf springs",                    minimumPrice = 0, priceFraction = 0},
        {key = "airRear", textKey = "rs_susp_truck_airrear", fallback = "Air suspension (rear)",           minimumPrice = 0, priceFraction = 0},
        {key = "airBoth", textKey = "rs_susp_truck_airboth", fallback = "Air suspension (front and rear)", minimumPrice = 0, priceFraction = 0},
    },
    truckDefault = 2,
    -- autok (CARS kategoria, motoros): a key a Car fajl types tablajanak kulcsa; alapertelmezett: szemelyauto (utcai)
    carChoices = {
        {key = "street",  textKey = "rs_susp_car_street",  fallback = "Passenger car (street)",  minimumPrice = 0, priceFraction = 0},
        {key = "sport",   textKey = "rs_susp_car_sport",   fallback = "Sports car",              minimumPrice = 0, priceFraction = 0},
        {key = "offroad", textKey = "rs_susp_car_offroad", fallback = "Off-road vehicle",        minimumPrice = 0, priceFraction = 0},
        {key = "van",     textKey = "rs_susp_car_van",     fallback = "Light van",               minimumPrice = 0, priceFraction = 0},
    },
    carDefault = 1,
    -- MEREV TENGELY (potkocsi): a rugozas a laprugoval azonos, a kerekek lengesi hossza (suspTravel) pontosan ennyi (m): a gyarilag
    -- hosszabb lengest leroviditi, a rovidebbet (a gyari merev tengelyek ~0.01 m) megnoveli. A nyugalmi magassag nem valtozik.
    rigidTravel = 0.10,
    -- true: ahol a gumi deformalhato (a jatek gumi-adataval), a lenges a gumi deformacios sava (travel = legnagyobb benyomodas, nyugalmi
    -- helyzet = kezdeti deformacio szerint): a kerekagy FIXEN all a tengelyen, csak a gumi nyomodik be. Egyebkent rigidTravel marad.
    rigidFitToTire = true,
}

local S = RealisticPhysics.shop

-- Lokalizalt szoveg; ha nincs, az angol tartalek
local function text(key, fallback)
    local ok, has = pcall(function()
        return g_i18n ~= nil and g_i18n:hasText(key)
    end)
    if ok and has then
        local ok2, s = pcall(g_i18n.getText, g_i18n, key)
        if ok2 and type(s) == "string" and s ~= "" then
            return s
        end
    end
    return fallback
end

local function normalizeIndex(value)
    if type(value) == "table" then
        value = value.index or value.configIndex or value.id or value[1]
    end
    return tonumber(value)
end

-- A jarmu futomu-valasztasa: (valasztek vagy nil, motoros-e, fajta). A motoros jarmu (isTruck = true) listaja: CARS kategoriaban az auto-lista
-- (kind = "car"), egyebkent a kamion-lista (kind = "truck"); ha nincs mentett valasztas, az alapertelmezett (carDefault / truckDefault).
-- Potkocsinal ha nincs valasztas, nil (automatikus).
function RealisticPhysics.suspensionChoice(vehicle)
    local conf = vehicle ~= nil and vehicle.configurations or nil
    if type(conf) ~= "table" then
        return nil, false
    end
    local isTruck = vehicle.spec_motorized ~= nil
    local kind = nil
    local list, default = S.choices, nil
    if isTruck then
        local C = RealisticPhysics.car
        local cat = RealisticPhysics.getCategoryName ~= nil and RealisticPhysics.getCategoryName(vehicle) or nil
        if C ~= nil and cat ~= nil and C.categories[cat] == true then
            list, default, kind = S.carChoices, S.carDefault, "car"
        else
            list, default, kind = S.truckChoices, S.truckDefault, "truck"
        end
    end
    local idx = normalizeIndex(conf[S.configName])
    if idx == nil then
        idx = default
    end
    return idx ~= nil and list[idx] or nil, isTruck, kind
end

-- Potkocsinal a felulbiralt csoport (TRAILERS / TRAILERS_AIR), vagy nil (automatikus, vagy kamion)
function RealisticPhysics.suspensionGroup(vehicle)
    local c, isTruck = RealisticPhysics.suspensionChoice(vehicle)
    if c == nil or isTruck then
        return nil, c
    end
    return c.group, c
end

---------------------------------------------------------------------
-- Melyik jarmuveknek jelenik meg a valasztas: motor nelkuli, csatolhato, kerekes eszkoz, amelynek bolti kategoriaja a
-- Trailer fajl listajaban van (vagy a tipusa). A bolti kategoria a jarmu XML-jebol szarmazik.
---------------------------------------------------------------------
local function xmlString(xmlFile, path)
    local ok, v = pcall(function()
        return xmlFile:getValue(path)
    end)
    if ok and type(v) == "string" and v ~= "" then
        return v
    end
    return nil
end

local function isShopTrailer(xmlFile, key, storeItem)
    local T = RealisticPhysics.trailer
    if T == nil then
        return false
    end
    if xmlFile:hasProperty(key .. ".motorized") or not xmlFile:hasProperty(key .. ".wheels")
        or not xmlFile:hasProperty(key .. ".attachable") then
        return false
    end
    local cat = xmlString(xmlFile, key .. ".storeData.category")
    if cat == nil and storeItem ~= nil and type(storeItem.categoryName) == "string" then
        cat = storeItem.categoryName
    end
    if cat ~= nil and T.categories[string.upper(cat)] == true then
        return true
    end
    local typ = xmlString(xmlFile, key .. "#type")
    if typ ~= nil then
        typ = string.lower(typ)
        typ = string.match(typ, "[^%.]+$") or typ
        if T.types[typ] == true then
            return true
        end
    end
    return false
end

-- Kamion: motoros, kerekes jarmu, amelynek bolti kategoriaja a Truck fajl listajaban van (TRUCKS)
local function isShopTruck(xmlFile, key, storeItem)
    local T = RealisticPhysics.truck
    if T == nil or not xmlFile:hasProperty(key .. ".motorized") or not xmlFile:hasProperty(key .. ".wheels") then
        return false
    end
    local cat = xmlString(xmlFile, key .. ".storeData.category")
    if cat == nil and storeItem ~= nil and type(storeItem.categoryName) == "string" then
        cat = storeItem.categoryName
    end
    return cat ~= nil and T.categories[string.upper(cat)] == true
end

-- Auto: motoros, kerekes jarmu, amelynek bolti kategoriaja a Car fajl listajaban van (CARS)
local function isShopCar(xmlFile, key, storeItem)
    local C = RealisticPhysics.car
    if C == nil or not xmlFile:hasProperty(key .. ".motorized") or not xmlFile:hasProperty(key .. ".wheels") then
        return false
    end
    local cat = xmlString(xmlFile, key .. ".storeData.category")
    if cat == nil and storeItem ~= nil and type(storeItem.categoryName) == "string" then
        cat = storeItem.categoryName
    end
    return cat ~= nil and C.categories[string.upper(cat)] == true
end

-- Kerekes jarmu-e (motoros vagy csatolhato, van kereke): ennek jelenik meg a Be / Ki valasztas
local function isShopWheeled(xmlFile, key)
    if not xmlFile:hasProperty(key .. ".wheels") then
        return false
    end
    return xmlFile:hasProperty(key .. ".motorized") or xmlFile:hasProperty(key .. ".attachable")
end

local TOGGLE_CHOICES = {
    {key = "on",  textKey = "rs_phys_on",  fallback = "On"},
    {key = "off", textKey = "rs_phys_off", fallback = "Off"},
}

local function makeChoices(list, vehiclePrice, configName)
    local choices = {}
    for i, c in ipairs(list) do
        local item = VehicleConfigurationItem.new(configName or S.configName)
        item:setIndex(i)
        item.name = text(c.textKey, c.fallback)
        local raw = math.max(c.minimumPrice or 0, (vehiclePrice or 0) * (c.priceFraction or 0))
        item.price = math.floor((raw + 50) / 100) * 100
        item.data = {key = c.key, group = c.group}
        item.isDefault = false
        choices[i] = item
    end
    return choices
end

local function extendStoreConfigurations(manager, originalLoader, xmlFile, key, baseDir, customEnv, isMod, storeItem)
    local configurations, defaults = originalLoader(manager, xmlFile, key, baseDir, customEnv, isMod, storeItem)
    if S.enabled and storeItem ~= nil then
        local ok, err = pcall(function()
            local list, default = nil, 1
            if isShopTruck(xmlFile, key, storeItem) then
                list, default = S.truckChoices, S.truckDefault
            elseif isShopCar(xmlFile, key, storeItem) then
                list, default = S.carChoices, S.carDefault
            elseif isShopTrailer(xmlFile, key, storeItem) then
                list, default = S.choices, 1
            end
            if S.toggle and isShopWheeled(xmlFile, key) then
                local tc = makeChoices(TOGGLE_CHOICES, 0, S.toggleName)
                tc[1].isDefault = true
                configurations = configurations or {}
                configurations[S.toggleName] = tc
                defaults = defaults or {}
                defaults[S.toggleName] = 1
                S.toggleInjected = (S.toggleInjected or 0) + 1
            end
            if list ~= nil then
                local price = xmlFile:getValue(key .. ".storeData.price", 0) or 0
                local choices = makeChoices(list, price)
                if choices[default] ~= nil then
                    choices[default].isDefault = true
                end
                configurations = configurations or {}
                configurations[S.configName] = choices
                defaults = defaults or {}
                defaults[S.configName] = default
                S.injected = (S.injected or 0) + 1
            end
        end)
        if not ok and not S.hookErr then
            S.hookErr = true
            print("RealisticPhysics: bolti futomu-valaszto hiba: " .. tostring(err))
        end
    end
    return configurations, defaults
end

---------------------------------------------------------------------
-- Regisztracio: uj konfiguracios tipus + a bolti beolvasas kiegeszitese. Ha a jatek ezt nem tamogatja (hianyzo fuggveny),
-- a valaszto nem jelenik meg, a mod tobbi resze valtozatlanul mukodik.
---------------------------------------------------------------------
local function register()
    local mgr = g_vehicleConfigurationManager
    if mgr == nil or mgr.addConfigurationType == nil or VehicleConfigurationItem == nil
        or ConfigurationUtil == nil or ConfigurationUtil.getConfigurationsFromXML == nil then
        S.enabled = false
        print("RealisticPhysics: FIGYELEM: a bolti futomu-valaszto nem koethetok be (hianyzo jatekfuggveny), kihagyva")
        return
    end
    if mgr.configurations == nil or mgr.configurations[S.configName] == nil then
        mgr:addConfigurationType(S.configName, text("rs_susp_title", "Suspension"), S.xmlKey, VehicleConfigurationItem)
    end
    if S.toggle and (mgr.configurations == nil or mgr.configurations[S.toggleName] == nil) then
        mgr:addConfigurationType(S.toggleName, text("rs_phys_title", "Realistic Physics"), S.toggleXmlKey, VehicleConfigurationItem)
    end
    ConfigurationUtil.getConfigurationsFromXML = Utils.overwrittenFunction(
        ConfigurationUtil.getConfigurationsFromXML, extendStoreConfigurations)
end

local okReg, errReg = pcall(register)
if not okReg then
    S.enabled = false
    print("RealisticPhysics: bolti futomu-valaszto regisztracio hiba: " .. tostring(errReg))
end

---------------------------------------------------------------------
-- MEREV TENGELY (potkocsi): a kerekek lengesi hosszat FIXEN rigidTravel-re allitja (a nyugalmi magassag nem valtozik, lasd a Core
-- fajl setWheelTravel fuggvenyet). A rugozas / csillapitas a laprugos (TRAILERS) csoporte. Rovidebb gyari lengest is megnoveli.
-- Kliensen is lefut, hogy a megjelenites egyezzen a szerverevel.
---------------------------------------------------------------------
RealisticPhysics.addLoadHandler("potkocsi_merev_tengely", function(vehicle)
    local c, isTruck = RealisticPhysics.suspensionChoice(vehicle)
    if c == nil or isTruck or c.key ~= "rigid" then
        return
    end
    local spec = vehicle.spec_wheels
    if spec == nil or spec.wheels == nil then
        return
    end
    local travel = S.rigidTravel
    local n, fitted = 0, 0
    for _, w in ipairs(spec.wheels) do
        local p = w.physics
        if p ~= nil and p.suspTravel ~= nil then
            local tv = RealisticPhysics.wheelTravelInfo(p)
            local band = S.rigidFitToTire and RealisticPhysics.tireBand ~= nil and RealisticPhysics.tireBand(p.wheel) or nil
            local t, rest = travel, nil
            if band ~= nil and band.max >= 0.01 and band.nodes > 0 and band.init > 0 and band.init < band.max then
                t, rest = band.max, band.max - band.init        -- a kerekagy fixen all: lasd a Machines fajl "KEREK A TENGELYEN" leirasat
                fitted = fitted + 1
            end
            if (math.abs((tonumber(p.suspTravel) or 0) - t) > 0.0001 or rest ~= nil) and RealisticPhysics.setWheelTravel(p, t, rest) then
                n = n + 1
                if p.updateBase ~= nil then
                    pcall(p.updateBase, p)
                end
            end
        end
    end
    if n > 0 and not S.rigidLogged then
        S.rigidLogged = true
        RealisticPhysics.logInfo(("RealisticPhysics: merev tengely: %s: %d kerek lengese %.2f m-re allitva (%d a gumi savjahoz igazitva: a kerekagy fixen all)"):format(
            tostring(string.match(tostring(vehicle.configFileName), "[^/]+$")), n, travel, fitted))
    end
end)

---------------------------------------------------------------------
-- Konzol: rsSusp
---------------------------------------------------------------------
function RealisticPhysics:consoleSusp()
    local role = g_server ~= nil and "" or " | KLIENS: a potkocsi-fizika a szerveren (host) szamolodik"
    local lines = {("Bolti futomu-valaszto: %s | valasztek ennyi boltelemnel jelent meg: %s | Realistic Physics Be/Ki kapcsolo: %s (%s boltelemnel)%s"):format(
        S.enabled and "BE" or "KI", tostring(S.injected or 0), S.toggle and "BE" or "KI", tostring(S.toggleInjected or 0), role)}
    local list = RealisticPhysics.listChain(function(v)
        if RealisticPhysics.physicsOff(v) then
            return "Realistic Physics: KI (bolti valasztas) - gyari fizika"
        end
        local c, isTruck, kind = RealisticPhysics.suspensionChoice(v)
        local conf = type(v.configurations) == "table" and v.configurations[S.configName] or nil
        if kind == "car" then
            return ("auto | valasztas: %s (index %s) | tipus: %s"):format(
                c ~= nil and c.key or "nincs", tostring(conf), tostring(RealisticPhysics.carTypeKey ~= nil and RealisticPhysics.carTypeKey(v) or "?"))
        end
        if isTruck then
            return ("kamion | valasztas: %s (index %s) | setup: %s"):format(
                c ~= nil and c.key or "nincs", tostring(conf), tostring(RealisticPhysics.truckSetupKey ~= nil and RealisticPhysics.truckSetupKey(v) or "?"))
        end
        local d = RealisticPhysics.damperParams(v)
        return ("valasztas: %s (index %s) | csoport: %s | csillapitas: %s"):format(
            c ~= nil and c.key or "nincs", tostring(conf), tostring(RealisticPhysics.getGroup(v)),
            v.rsDamperValue ~= nil and ("%.2f"):format(v.rsDamperValue) or ("alap " .. tostring(d.value)))
    end)
    for _, l in ipairs(list) do
        lines[#lines + 1] = l
    end
    return table.concat(lines, "\n")
end

addConsoleCommand("rsSusp", "Bolti futomu-valasztas a vezetett jarmun es a csatoltakon", "consoleSusp", RealisticPhysics)
