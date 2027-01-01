-- Realistic Physics (FS25) - BEALLITASOK: az EGYETLEN fajl, amit hangolashoz szerkesztened kell
-- Copyright (c) Rónai Márk. All rights reserved.
-- Re-uploading, redistributing or modifying this mod without the written permission of the author is not allowed.

---------------------------------------------------------------------
-- HASZNALAT
--   0. Ez a fajl a mod ZIP-jeben van (scripts/ mappa). Szerkesztheted a zip-ben (7-Zip / WinRAR: megnyitas, fajl szerkesztese, mentes),
--      vagy kicsomagolhatod a mods mappaba egy FS25_RealisticPhysics nevu mappaba (a zip-et ilyenkor told ki onnan). Tobbjatekosban
--      a fizikat a szerver / host szamolja, ezert a hangolt fajlnak a hoston kell lennie.
--   1. Szerkeszd az alabbi ertekeket (az egyenlosegjel utan), mentsd a fajlt, inditsd ujra a jatekot / a mentest.
--   2. Barmelyik sort torolheted vagy kikommentezheted ("--" a sor elejen): akkor annak az ertek-nek a mod beepitett alapja marad.
--   3. Az itt levo ertekek = a mod alapertekei. Amig nem irsz at semmit, a mod pont ugy mukodik, mintha ez a fajl ott sem lenne.
--   4. Elgepeles vedelem: ha egy kulcs neve nem letezik, a log.txt-be "FIGYELEM ... ismeretlen kulcs" sor kerul (rsSettings is kiirja).
--   5. Szamok: tizedespont (0.5, nem 0,5). Igaz / hamis: true / false. Szoveg: idezojelben ("..."). Lista: {"A", "B"}.
--   6. A listak (pl. categories = {"A", "B"}) EGYBEN cserelodnek: ha hozzaadsz egy elemet, a teljes listat add meg.
--      A "tablak" (pl. ground = {road = 1.0, ...}) kulcsonkent: elegendo csak azt a kulcsot megadni, amit modositasz.
--
-- ELO PARANCSOK (a jatek konzoljan, ~ gomb; csak a szerveren / egyjatekos modban hatnak; a mentes ujratoltese felulirja)
--   rsGet                        a szakaszok listaja
--   rsGet hop                    egy szakasz osszes erteke            rsGet hop.ground     egy alszakasz
--   rsSet hop.kick 15            ertek azonnali atirasa (elo)         rsSet trailerSusp.spring 45
--   rsSet damper.groups.TRAILERS.value 6                              (kis-nagybetu nem szamit; igaz / hamis: on / off)
--   rsSettings                   ennek a fajlnak az allapota (betoltodott-e, hany ertek ter el az alaptol, elgepeles)
--   Az rsSet csak az aktualis jatekra szol. Ami bevalt, azt IDE kell beirni, hogy megmaradjon (az rsSet ki is irja, melyik sorba).
--
-- TARTALOM (a szakaszok sorrendje)
--    1. core         kozos: eroatadasi pont a kereken
--    2. groups       jarmu-csoportok (melyik bolti kategoria melyik csoportba tartozik)
--    3. filter       kizart jarmuvek (vasuti kocsik)
--    4. machines     GEPEK: traktor / kombajn / rakodo / erdeszeti gep, elso es hatso kerekek spring, damper, travel, ..., tomeg szerint skalazva + lengo elso tengely csuklo
--    5. damper       csillapitas (munkagep, potkocsi, kamion...) tomeg szerint, csoportonkent
--    6. trailer      potkocsi besorolas + vonofej-terheles
--   6b. trailerBalance  orrnehez potkocsik javitasa (tomegeloszlas, rsBalance)
--   6c. cog         sulypont-emelkedes a toltottseg szerint (rsCog)
--    7. trailerSusp  POTKOCSI FUTOMU: rugo, magassag-kompenzalas, szintezes, hang (laprugo / hidraulikus / legrugo)
--    8. shop         bolti futomu-valaszto (merev tengely lengese, kamion alapertelmezes)
--    9. airTrailer   legrugos potkocsi leules
--   10. axleVisual   merev tengely latvany (csak vizualis)
--   11. truck        KAMION futomu: laprugo / legrugo, leules, szintezes, hang
--   12. hydro        hidraulikus elso futomu traktoroknal (szintezes, leules, hang) + traktor-lista
--   13. hop          PATTOGAS kipoergeskor
--   14. grip        TAPADAS: Gyari / Realisztikus kapcsolo + talajonkenti % a gyari tapadasra (ut, kemeny, szanto, sar, homok, fu, ho, nedves); ABS talajonkenti csucs-csuszas (kappa)
--  14b. abs         ABS hangolasa (fekero visszaepitese, also hatar, savok)
--   15. tyrePressure    GUMINYOMAS traktorban / kombajnban gombnyomasra: alacsony / kozepes / magas (gepmagassag, csillapitas, tapadas)
--   (17. abs         ABS BILLENTYUZETES JATEKOSOKNAK: sajat fajl, scripts/RealisticPhysicsAbs.lua (kerekenkenti fekero-szabalyozas a csucs-csuszas korul); konzol: rsAbs)
--   (16. stab        MOTOROS SULYPONT-KOREKCIO: sajat fajl, scripts/RealisticPhysicsStab.lua (a tul magas / elcsuszott sulypontot huzza a valos hatarok koze); konzol: rsStab)
---------------------------------------------------------------------

local U = {}

---------------------------------------------------------------------
-- 1. KOZOS
---------------------------------------------------------------------
U.core = {
    forcePointRatio = 0.9,   -- 0..1: az eroatadasi pont helye a kereken, MINDEN kereken, minden jarmuvon (csak betolteskor hat: uj jarmu / mentes)
    debug = false,           -- true: tajekoztato sorok a logba (kerekenkent az eredeti es az uj ertek, jarmuvenkenti peldak); kiadashoz: false
}

---------------------------------------------------------------------
-- 2. JARMU-CSOPORTOK. A bolti kategoriakat csoportokba vonja ossze; amelyik kategoria nincs itt, az sajat neven csoport (TRUCKS, CARS...).
-- Egy csoport = categories (bolti kategoriak) + types (jarmutipusok, kisbetuvel; csak akkor szamit, ha a kategoria nem ismert).
-- A TRAILERS_AIR es TRAILERS_HYDRO csoportnak nincs tagja: oda csak a bolti "Futomu" valasztas teszi a potkocsit.
---------------------------------------------------------------------
U.groups = {
    TRACTORS = {categories = {"TRACTORSS", "TRACTORSM", "TRACTORSL"}},
    IMPLEMENTS = {categories = {"PLOWS", "SEEDERS", "DISCHARROWS", "CULTIVATORS", "POWERHARROWS", "SUBSOILERS", "PLANTERS",
                                "WEEDERS", "FORAGEMIXERS"}},
    -- potkocsik: laprugos rugozas az alap MINDEN potkocsin (nyerges, melyagyu is)
    TRAILERS = {categories = {"TRAILERS", "AUGERWAGONS", "SLURRYTANKS", "MANURESPREADERS", "TRAILERSSEMI", "LOWLOADERS"},
                types = {"trailer", "trailerliftableaxle", "augerwagon", "tippingaugerwagon", "livestocktrailer", "manuretrailer",
                         "manurebarrel", "manurespreader", "watertrailer", "fueltrailer", "foragewagon", "overloadingforagewagon",
                         "mixerwagon", "baleloader", "transporttrailer", "hooklifttrailer", "hookliftcontainertrailer",
                         "cranetrailer", "forwardertrailer", "dolly", "semitrailerfront"}},
    TRAILERS_AIR = {categories = {}, types = {}},
    TRAILERS_HYDRO = {categories = {}, types = {}},
    HARVESTERS = {categories = {"HARVESTERS", "FORAGEHARVESTERS", "BEETHARVESTERS", "POTATOHARVESTERS", "VEGETABLEHARVESTERS",
                                "GRAPEHARVESTERS", "OLIVEHARVESTERS", "COTTONHARVESTERS", "SUGARCANEHARVESTERS", "RICEHARVESTERS"}},
    LOADERS = {categories = {"FRONTLOADERVEHICLES", "WHEELLOADERVEHICLES", "TELELOADERVEHICLES", "SKIDSTEERS", "FORKLIFTS"}},
    FORESTRY = {categories = {"FORESTRYHARVESTERS", "FORESTRYFORWARDERS", "FORESTRYEXCAVATORS"}},
}

---------------------------------------------------------------------
-- 3. KIZART JARMUVEK (a vasuti kocsik / mozdonyok a "MISC" kategoriaban vannak)
---------------------------------------------------------------------
U.filter = {
    excludeCategories = {MISC = true},       -- bolti kategoriak (nagybetuvel): ezekhez a mod nem nyul. Torles: MISC = false
    excludeNames = {"/train", "locomotive"}, -- a jarmu fajlnevenek reszletei: az ilyen nevu jarmuvek kimaradnak
}

---------------------------------------------------------------------
-- 4. GEPEK (traktor, kombajn, rakodo, erdeszeti gep). Kategoriankent (a groups szakasz csoportjai: TRACTORS, HARVESTERS, LOADERS, FORESTRY) kulon-kulon
-- allithatod az ELSO es a HATSO kerekek rugojat, csillapitasat, lengeset, nyugalmi osszenyomodasat, restLoad-jat es tapadasat.
-- 0 = a gyari ertek marad. Ha egy tengelyen BARMIT megadsz, azt a tengelyt ez a szakasz kezeli.
-- A TRAKTOROK ures tomeg szerint harom osztalyra vannak osztva (TRACTORS_1: legfeljebb 6 t, TRACTORS_2: 6 t felett 11 t-ig, TRACTORS_3: 11 t felett),
-- mindegyiknek sajat ertekei, hatarai es kitevoi vannak (lasd lent). A kombajn, a rakodo es az erdeszeti gep egy-egy blokk.
-- TOMEG SZERINTI SKALAZAS: a megadott ertekeket EGY gepre allitod be (a kategoria refT tomege, pl. egy 4.5 t-s traktor). Minden mas gep
-- (ures tomeg, minT..maxT koze szoritva) az ertekeket (tomeg / refT) ^ kitevo szorzoval kapja. A kitevok az exponents tablaban vannak:
--   1 = egyenesen aranyos (ketszer nehezebb gep = ketszeres rugo, igy minden tomegnel ugyanannyira ul be), 0 = nem skalazodik.
-- Alapbol a rugo (spring) es a restLoad aranyos, a csillapitas (damper) allando. FIGYELEM: ha csak a rugo aranyos, a csillapitasi
-- tenyezo forditva aranyos a tomeggel (a ketszer nehezebb gep fele annyira csillapitott). Ha a nehez gepek lotyognek, emeld a damper kitevojet (pl. 0.5).
-- CSUKLO (joint): az elso tengelyt kulon alkatreszkent csuklaval tarto gepeknel (pl. Belarus MTZ) a csuklo gyari "meghajtasa" (rugo +
-- csillapitas + nyomatek) stabilizatorkent a kozepallas fele huzza es fekezi a tengelyt. A joint szorzoi lazitjak: spring = visszahuzo rugo,
-- damping = fekezes, force = legnagyobb nyomatek (1 = gyari, 0 = nincs). A csuklos kormanyzashoz es a kabinrugozashoz nem nyul.
-- KEREK A TENGELYEN: a jatek a gumi deformaciojat a rugo mozgasabol szamolja (a gumi benyomodik, es csak a maradek mozgatja a kerekagyat). A
-- kerekagy akkor all fixen, ha a lenges (travel) a gumi deformacios savjan belul van: deltaY <= max - kezdeti es travel - deltaY <= kezdeti
-- (deltaY = (1 - initialCompression) * travel; a gumi adatait az rsMachines kerekenkent kiirja). A tomeggel aranyos rugo mellett a nyugalmi
-- beulas minden tomegnel ugyanannyi, ezert a kerek mindenhol a savban marad. fitToTire = true: ezt a mod magatol allitja be.
-- Az ertekek a kovetkezo betoltesnel (uj jarmu / mentes) lepnek eletbe, vagy jatek kozben: rsMachines apply
-- Elo atiras: rsSet machines.TRACTORS_2.rear.spring 60  majd  rsMachines apply.   A parancs (rsMachines) a vezetett jarmu kerekeit is kiirja.
---------------------------------------------------------------------
U.machines = {
    enabled = true,
    minFactoryTravel = 0.03,    -- m: ennel rovidebb gyari lengesu (merev) kerekhez nem nyul (0 = azokhoz is)
    fitToTire = false,          -- true: a kerek lengese (travel) es nyugalmi osszenyomodasa a gumi sajat deformacios savjabol szamolodik (a travel / initialCompression
                                --       ertekeidet ilyenkor nem hasznalja): a kerekagy FIXEN all a tengelyen, csak a gumi nyomodik be. rsMachines kiirja kerekenkent, fixen all-e
    minT = 1.0,                 -- t: ennel konnyebb gep ugy szamit, mintha minT lenne (a skalazas also hatara)
    maxT = 15.0,                -- t: ennel nehezebb gep ugy szamit, mintha maxT lenne (a skalazas felso hatara)
    exponents = {spring = 0.9, damper = 0, travel = 0, initialCompression = 0, restLoad = 1, frictionScale = 0},   -- spring 0.9: a nehezebb gep rugoja kicsit puhabb a tomeggel aranyosnal (1 = pontosan aranyos; 0.85 / 0.8 = meg puhabb). Elo proba: rsSet machines.exponents.spring 0.85 majd rsMachines apply
    factoryNames = {"unimog"},        -- TELJESEN GYARI: az ilyen nevreszletet tartalmazo gephez (nev / gyarto / fajlnev, kisbetu, csak betuk es szamok) se a Gepek, se a csillapitas nem nyul (rugo, lenges, damper gyari)
    factoryFrontNames = {"mbtrac"},   -- az ELSO tengely gyari (lenges, rugo, nyugalmi helyzet, csuklo): a Gepek csak a hatso kerekekhez nyul; a csillapitas (damper) igen
    fixRigidWheels = true,            -- true: a gyari MEREV tengelyes kerekek (lenges < minFactoryTravel; potkocsi, balazo, munkagep, gep) kerekagya a gumi deformacios savjaba kerul: fixen all a tengelyen, csak a gumi nyomodik be
    hydroFrontFactory = true,         -- true: a hidraulikus elso futomuves (Hydro szakasz) traktor elso kerekeit a Gepek nem irja felul (a hatsot igen)
    -- GUMI-KORREKCIO: a rugo (spring) kerekenkent a gumi merete szerint modosul: szorzo = (referencia sav / a gumi deformacios sava) ^ kitevo,
    -- 1 - limit .. 1 + limit koze vagva. Szelesebb (nagyobb savu) gumi = puhabb, keskenyebb = kemenyebb rugo. A tipikus gumi (a referencia) valtozatlan.
    -- NEM nyul hozza: teljesen gyari gep (factoryNames), gyari elso tengely (factoryFrontNames), hidraulikus elso futomu, gyari merev kerek,
    -- olyan tengely, ahol a rugo 0 (gyari); hianyzo / nem deformalhato / nem hiheto gumi-adatnal a szorzo 1.
    -- Alapbol BE. Elo kapcsolas osszehasonlitashoz: rsMachines tire on / rsMachines tire off. rsMachines kerekenkent kiirja a szorzot.
    tire = {
        enabled = true,
        exponent = 0.5,           -- (ref / sav) ^ kitevo; 1 = a sav forditottan aranyos a rugoval, 0 = nincs hatas
        limit = 0.2,              -- a szorzo legfeljebb ennyivel ter el 1-tol (0.2 = 0.8 .. 1.2)
        minBand = 0.01,           -- m: ennel kisebb gumi-sav nem szamit (nem deformalhato gumi)
        maxBand = 0.2,            -- m: ennel nagyobb gumi-sav nem hiheto (hibas mod-adat)
        ref = {front = 0.057, rear = 0.083},   -- m: referencia gumi-sav az elso / hatso tengelyen (a katalogus traktorgumijainak mediansava)
    },
    -- TRAKTOROK: TOMEGOSZTALYOK. A classes a TRACTORS csoport ures tomeg szerinti hatarai (t, novekvo); az osztalyok blokkjai: TRACTORS_1 / _2 / _3.
    -- Minden osztalynak sajat refT-je (az ott megadott ertekek ehhez a tomeghez tartoznak), sajat minT / maxT hatara, sajat kitevoi (exponents)
    -- es sajat elso / hatso ertekei vannak. A kiindulo ertekek a regi, egyetlen blokkbol szamolodtak (rugo 40 @ 4.5 t, kitevo 0.9, restLoad
    -- 1.2 / 1.3 @ 4.5 t), ezert az uj felosztas elso lepesben minden tomegnel ugyanazt adja, mint elotte - innen hangolhatod osztalyonkent.
    -- Elo atiras: rsSet machines.TRACTORS_2.rear.spring 60  majd  rsMachines apply.  (A kivetelek - gyari gep, MB-trac, hidraulikus elso
    -- futomu, merev kerek - az osztalyokra is ugyanugy ervenyesek.)
    classes = {TRACTORS = {6.0, 11.0}},   -- 1. osztaly: legfeljebb 6.0 t; 2.: 6.0 felett 11.0 t-ig; 3.: 11.0 t felett (ures tomeg)
    TRACTORS_1 = {                -- traktorok, ures tomeg legfeljebb 6.0 t (TRACTORSS / TRACTORSM / TRACTORSL)
        refT = 4.5,                 -- t: az itt megadott ertekek ehhez a tomeghez (kiindulo gep) tartoznak
        minT = 1.0, maxT = 6.0,      -- t: a skalazas ezek koze szoritja a gep tomeget
        exponents = {spring = 0.9, damper = 0, travel = 0, initialCompression = 0, restLoad = 1, frictionScale = 0},   -- az osztaly sajat kitevoi (0 = nem skalazodik)
        joint = {spring = 0.25, damping = 0.5, force = 1.0},   -- lengo elso tengely csuklo: a gyari meghajtas szorzoi (1 = gyari, 0 = nincs)
        front = {
            spring = 40,   -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,   -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0.10,   -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 50,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,   -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,   -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
        rear = {
            spring = 50,   -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,   -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0.10,   -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 50,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,   -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,   -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
    },
    TRACTORS_2 = {                -- traktorok, 6.0 t felett 11.0 t-ig
        refT = 8.5,                 -- t: az itt megadott ertekek ehhez a tomeghez (kiindulo gep) tartoznak
        minT = 6.0, maxT = 11.0,      -- t: a skalazas ezek koze szoritja a gep tomeget
        exponents = {spring = 0.9, damper = 0, travel = 0, initialCompression = 0, restLoad = 1, frictionScale = 0},   -- az osztaly sajat kitevoi (0 = nem skalazodik)
        joint = {spring = 0.25, damping = 0.5, force = 1.0},   -- lengo elso tengely csuklo: a gyari meghajtas szorzoi (1 = gyari, 0 = nincs)
        front = {
            spring = 70.8999,
            damper = 6,
            travel = 0.10,
            initialCompression = 50,
            restLoad = 0,
            frictionScale = 0,
        },
        rear = {
            spring = 84.8999,
            damper = 6,
            travel = 0.10,
            initialCompression = 50,
            restLoad = 0,
            frictionScale = 0,
        },
    },
    TRACTORS_3 = {                -- traktorok, 11.0 t felett
        refT = 13.0,                 -- t: az itt megadott ertekek ehhez a tomeghez (kiindulo gep) tartoznak
        minT = 11.0, maxT = 15.0,      -- t: a skalazas ezek koze szoritja a gep tomeget
        exponents = {spring = 0.9, damper = 0, travel = 0, initialCompression = 0, restLoad = 1, frictionScale = 0},   -- az osztaly sajat kitevoi (0 = nem skalazodik)
        joint = {spring = 0.25, damping = 0.5, force = 1.0},   -- lengo elso tengely csuklo: a gyari meghajtas szorzoi (1 = gyari, 0 = nincs)
        front = {
            spring = 80,
            damper = 6,
            travel = 0.10,
            initialCompression = 50,
            restLoad = 0,
            frictionScale = 0,
        },
        rear = {
            spring = 95,
            damper = 6,
            travel = 0.10,
            initialCompression = 50,
            restLoad = 0,
            frictionScale = 0,
        },
    },
    HARVESTERS = {                  -- kombajnok es betakaritok (a groups szakasz HARVESTERS csoportja)
        refT = 12.0,                 -- t: az itt megadott ertekek ehhez a tomeghez (kiindulo gep) tartoznak
        joint = {spring = 1.0, damping = 1.0, force = 1.0},   -- lengo elso tengely csuklo: a gyari meghajtas szorzoi (1 = gyari, 0 = nincs)
        front = {
            spring = 150,              -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,              -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0,           -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 0,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,            -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,         -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
        rear = {
            spring = 70,              -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,              -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0,           -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 0,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,            -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,         -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
    },
    LOADERS = {                  -- rakodogepek (a groups szakasz LOADERS csoportja: homlokrakodo, kerekes rakodo, teleszkopos, skid steer, villas targonca)
        refT = 6.0,                  -- t: az itt megadott ertekek ehhez a tomeghez (kiindulo gep) tartoznak
        fitToTire = true,            -- true: a rakodo kerekeinek lengese a gumi deformacios savjara all (a kerekagy fixen marad a tengelyen, csak a gumi nyomodik be)
        joint = {spring = 1.0, damping = 1.0, force = 1.0},   -- lengo elso tengely csuklo: a gyari meghajtas szorzoi (1 = gyari, 0 = nincs)
        front = {
            spring = 90,              -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,              -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0,           -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 0,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,            -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,         -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
        rear = {
            spring = 60,              -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,              -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0,           -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 0,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,            -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,         -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
    },
    FORESTRY = {                  -- erdeszeti gepek (a groups szakasz FORESTRY csoportja)
        refT = 9.0,                 -- t: az itt megadott ertekek ehhez a tomeghez (kiindulo gep) tartoznak
        joint = {spring = 1.0, damping = 1.0, force = 1.0},   -- lengo elso tengely csuklo: a gyari meghajtas szorzoi (1 = gyari, 0 = nincs)
        front = {
            spring = 90,              -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,              -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0,           -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 0,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,            -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,         -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
        rear = {
            spring = 90,              -- rugo a refT tomegnel (XML egyseg, pl. 25 = 250 kN/m). 0 = gyari
            damper = 6,              -- csillapitas a refT tomegnel (XML egyseg, pl. 5). 0 = gyari / a mod tomeg szerinti csillapitasa
            travel = 0,           -- suspTravel, a lenges hossza (m, pl. 0.10). 0 = gyari
            initialCompression = 0,   -- % (pl. 50): a nyugalmi osszenyomodas a lenges hanyadresze (deltaY = (1 - ic) * lenges). 0 = gyari
            restLoad = 0,            -- a kerek nyugalmi terhelese a refT tomegnel (t, pl. 1.2). 0 = gyari. A gumi oldalvezeto merevseget aranyosan igazitja
            frictionScale = 0,         -- a gumi tapadas szorzoja (1 = gyari; nagyobb = jobb tapadas). 0 = gyari
        },
    },
}

---------------------------------------------------------------------
-- 5. CSILLAPITAS (damper). Azokra a jarmuvekre, amelyeken a valosagban NINCS lengescsillapito: traktorok, potkocsik, munkagepek,
-- kombajnok, rakodok, erdeszeti gepek. Ezek gyari csillapitasa helyett a mod erteke kerul a kerekekre.
-- Az ertek a jarmu tomegetol fugg: massFromT alatt 'value', fole tonnankent 'perTonne'-nal nagyobb, legfeljebb 'maxValue'.
-- A tobbi csillapitas-mezot a jatek sajat szabalya szerint szarmaztatjuk (relaxation high 70%, compression low 90%, compression high 20% ebbol).
-- Az auto / kamion / motor gyari csillapitasa marad (keepCategories / keepTypes).
-- Elo: rsSet damper.<kulcs> <ertek> (a jarmuvek csillapitasa azonnal ujraszamolodik)
---------------------------------------------------------------------
U.damper = {
    enabled = true,
    value = 6,          -- alap csillapitas: MINDEN gepen 6 (kamion / auto / motor gyari), a potkocsik a csoportjuk szerinti sajat ertekkel (lent)
    massFromT = 5.0,    -- t: ettol a tomegtol emelkedik
    perTonne = 0,       -- 0 = nincs tomeg szerinti emelkedes (fix ertek)
    maxValue = 6,       -- felso korlat
    -- Minimalis csillapitasi tenyezo (zeta, 1 = kritikus csillapitas): kerekenkent legalabb c = 2 * zeta * sqrt(rugo * tomeg/kerek).
    -- 0 = nincs minimum (csak a tomeg szerinti ertek). Ez gatolja, hogy a nagy rugos, konnyu gep allva "csengjen".
    zetaMin = 0,
    -- A minimum miatt a csillapitas legfeljebb eddig emelkedik (a tomeg szerinti ertek ezt meghaladhatja, max. maxValue-ig).
    zetaMaxValue = 6,
    useLoad = false,     -- true: a rakomany (toltes) is szamit a tomegbe; false: csak az ures tomeg
    minStep = 1.0,      -- ennyi valtozasnal kisebbet nem frissit (a kerek ujraepul minden frissitesnel)
    updateS = 1.5,      -- s: legfeljebb ilyen gyakran frissit
    -- Bolti kategoriankent egyedi beallitas (nagybetuvel), csak a megadott mezok irjak felul az alapot. Mezok: value, massFromT,
    -- perTonne, maxValue, zetaMin, zetaMaxValue, useLoad. Peldak:  PLOWS = {zetaMaxValue = 9},  TRACTORSL = {value = 3, zetaMin = 0.15}
    categories = {},
    -- Csoportonkenti egyedi beallitas (a csoportok neve a "groups" szakasz szerint). POTKOCSIK: a csillapitas csak az URES tomegbol
    -- szamolodik, egyszer (useLoad = false): a rakodas kozbeni tomegvaltozas nem irja ujra a kereket (az pattogast okozott).
    -- Laprugo (es merev tengely): 5 alap, 5 t ures tomeg felett tonnankent +0.2. Hidraulikus: x1.4, legrugos: x2.
    groups = {
        TRAILERS = {
            value = 6,
            massFromT = 4.0,   -- t: ettol az (ures) tomegtol emelkedik
            perTonne = 0.2,    -- ennyivel no tonnankent massFromT felett
            maxValue = 12,     -- felso korlat
            useLoad = false,   -- false: csak az ures tomeg szamit
            zetaMin = 0,       -- 0 = nincs minimum
            zetaMaxValue = 12,
            minStep = 0.5,
            updateS = 1.5,
        },
        TRAILERS_HYDRO = {     -- 5 * 1.4
            value = 8,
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
            value = 11,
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
    -- bolti kategoriak (nagybetuvel), amelyeknek a gyari csillapitasa marad (torles: CARS = false)
    keepCategories = {CARS = true, TRUCKS = true, MOTORBIKES = true},
    -- jarmutipusok (kisbetuvel), amelyeknek a gyari csillapitasa marad - csak akkor szamit, ha a bolti kategoria nem ismert
    keepTypes = {car = true, carfillable = true, motorbike = true},
}

---------------------------------------------------------------------
-- 6. POTKOCSI BESOROLAS + VONOFEJ-TERHELES. A "categories" es "types" mondja meg, mi szamit potkocsinak (a potkocsi futomu es a bolti
-- futomu-valaszto ezekre hat). hitchShare = a tomeg ekkora reszet a vontato hordja (rudterheles / nyeregterheles).
---------------------------------------------------------------------
U.trailer = {
    categories = {TRAILERS = true, TRAILERSSEMI = true, LOWLOADERS = true, AUGERWAGONS = true, SLURRYTANKS = true,
                  MANURESPREADERS = true},
    types = {trailer = true, trailerliftableaxle = true, augerwagon = true, tippingaugerwagon = true,
             livestocktrailer = true, manuretrailer = true, manurebarrel = true, manurespreader = true,
             watertrailer = true, fueltrailer = true, foragewagon = true, overloadingforagewagon = true,
             mixerwagon = true, baleloader = true, transporttrailer = true, hooklifttrailer = true,
             hookliftcontainertrailer = true, cranetrailer = true, forwardertrailer = true,
             semitrailerfront = true, dolly = true},      -- (kisbetuvel; a tipus utolso, pont utani resze)
    hitchShare = {TRAILERS = 0.2, TRAILERSSEMI = 0.8},   -- a tomeg ekkora reszet a vontato hordja
    hitchShareDefault = 0.1,                              -- amelyik kategoria nincs fent
    maxComponents = 2,     -- ennel TOBB komponensu potkocsinal nem nyul a sulyponthoz (a komponensek elcsuszanak egymashoz kepest)
    updateS = 1.0,         -- s: legfeljebb ilyen gyakran probalkozik, amig nincs meresi adat
}

---------------------------------------------------------------------
-- 6b. ORRNEHEZ POTKOCSIK JAVITASA (tomegeloszlas). Ha a vonofejre eso arany a cel (hitchShare) folott van, a legnehezebb komponens
-- sulypontjat hatrebb tolja. Csak az ures tomeget korrigalja. (Betolteskor hat: uj jarmu / mentes.) Konzol: rsBalance [on|off]
---------------------------------------------------------------------
U.trailerBalance = {
    enabled = true,
    tolerance = 0.03,      -- ennyi (arany) eltereset nem javit (0.03 = 3 szazalekpont)
    minArm = 0.8,          -- m: a vonofej es a kerekek kozti tavolsag legalabb ennyi legyen (kulonben nem szamol)
    maxShift = 1.2,        -- m: a sulypontot legfeljebb ennyivel tolja el a komponensben
    onlyNoseHeavy = true,  -- true: csak az orrnehez potkocsit javitja, a farnehezhez nem nyul
    -- Fokozatos eltolas: rampStepM-es lepesekben, rampEveryS-enkent (egy nagy, egyszeri ugras megrantja a kocsit). rampMinM alatt egy lepesben.
    rampStepM = 0.03,
    rampEveryS = 0.1,
    rampMinM = 0.1,
    logShiftM = 0.6,       -- ekkora (vagy nagyobb) eltolasnal egy sort ir a logba
}

---------------------------------------------------------------------
-- 6c. SULYPONT-EMELKEDES: a rakomany a potkocsi fole kerul, ezert minel tobb a rakomany, annal magasabb a teljes sulypont.
--   emelkedes = rakomany aranya a teljes tomegbol * (baseOffset + fullRise * telitettseg)
-- Elo: rsSet cog.<kulcs> <ertek>   Konzol: rsCog [on|off]
---------------------------------------------------------------------
U.cog = {
    enabled = true,
    baseOffset = 0.15,   -- m: a rakomany sulypontja ennyivel van az ures potkocsi sulypontja folott, alig toltott allapotban
    fullRise = 0.7,      -- m: ennyivel emelkedik meg ez teljesen tele allapotra
    maxRise = 0.8,       -- m: a sulypont legfeljebb ennyivel emelkedhet
    minLoadT = 0.05,     -- t: ennyi rakomany alatt nincs emelkedes
    minStep = 0.02,      -- m: ennel kisebb valtozasnal nem frissit
    updateS = 1.0,       -- s: legfeljebb ilyen gyakran frissit
    maxStepM = 0.1,      -- m: egy frissitesnel legfeljebb ennyivel mozdul a sulypont (nincs hirtelen ugras)
}

---------------------------------------------------------------------
-- 7. POTKOCSI FUTOMU. A bolti "Futomu" valasztas (laprugo / merev tengely / hidraulikus / legrugo) csoportjat a "groups" adja:
--   TRAILERS        laprugo (alap, MINDEN potkocsin) es merev tengely: kerekenkent fix rugo
--   TRAILERS_HYDRO  hidraulikus: puhabb rugo, terheles szerinti szintezes, hang; NEM ul le leallitott vontatonal
--   TRAILERS_AIR    legrugos: meg puhabb rugo, terheles szerinti szintezes; leul leallitott vontatonal (lasd airTrailer)
-- A csillapitast a "damper.groups" blokk adja (csak az ures tomegbol); a szintezett futomuvon a rugoszorzoval aranyosan no.
-- MAGASSAG-KOMPENZALAS (compensate): az ures potkocsi a gyari magassagon marad, akkor is, ha a rugo mas:
--   eltolas = F * g / uj_rugo - F * g / gyari_rugo,   F = az ures potkocsi egy kerekere eso terheles
-- Elo: rsSet trailerSusp.spring 45  (a potkocsik futomuve azonnal ujraalkalmazodik)
---------------------------------------------------------------------
U.trailerSusp = {
    enabled = true,
    spring = 44,           -- kerekenkent, a gyari xml-ben hasznalt egysegben (a jatek 10-zel szorozza)
    rigidSpring = 70,      -- MEREV TENGELY (bolti valasztas): sajat rugo kerekenkent, ugyanabban az egysegben (a laprugo a fenti 'spring'-et hasznalja)
    minTravel = 0.03,      -- m: ennel kisebb lengesu kerekhez nem nyul (merev tengely)
    compensate = true,     -- az ures potkocsi gyari magassaga megmarad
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
    -- A beallasi idok a level szakasz raiseS / lowerS ertekei. Ki: enabled = false.  Elo: rsTSusp guard on|off, rsTSusp (kiirja a beulast)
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
    -- HANG (hidraulikus): a jatek sajat hangsablonjai. Kiserleti: ha nem toltheto, nem szol.
    sound = {
        enabled = true,
        openTemplate = "hydraulicOpen01",    -- emelkedeskor (a rugo no)
        closeTemplate = "hydraulicClose01",  -- sullyedeskor (a rugo csokken)
        volumeScale = 2.5,     -- hangero szorzo (1.0 = a sablon gyari hangereje); halk -> noveld
        pitchScale = 1.0,
        playMs = 2500,         -- ms: ennyi ideig szol egy esemenynel
        minGapS = 4.0,         -- s: ket hang kozott legalabb ennyi ido
        minStep = 0.08,        -- a rugoszorzo ekkora valtozasanal szol
        afterS = 10.0,         -- s: betoltes utan ennyi ideig nem szol (az indulo igazodas ne zajongjon)
    },
}

---------------------------------------------------------------------
-- 8. BOLTI FUTOMU-VALASZTO. (A valasztek listaja - choices - betolteskor kerul a boltba, azt itt nem lehet atirni.)
---------------------------------------------------------------------
U.shop = {
    toggle = true,         -- true: minden kerekes jarmu boltlapjan megjelenik a "Realistic Physics" Be / Ki valasztas (Ki: a mod semmihez nem nyul azon a jarmun)
    -- MEREV TENGELY (potkocsi): a kerekek lengesi hossza (suspTravel) pontosan ennyi (m): a gyarilag hosszabb lengest leroviditi,
    -- a rovidebbet (a gyari merev tengelyek ~0.01 m) megnoveli. A nyugalmi magassag nem valtozik.
    rigidTravel = 0.04,
    rigidFitToTire = true, -- true: ahol a gumi deformalhato, a lenges a gumi sajat deformacios sava: a kerekagy FIXEN all a tengelyen, csak a gumi nyomodik be
                           --       (a rigidTravel csak azokon a kerekeken marad, ahol nincs deformalhato gumi). false: mindenhol rigidTravel
    truckDefault = 2,      -- ha a kamionhoz nincs mentett bolti valasztas: 1 = laprugo, 2 = legrugo hatul, 3 = legrugo elol-hatul
}

---------------------------------------------------------------------
-- 9. LEGRUGOS POTKOCSI: a TRAILERS_AIR csoport potkocsijai leulnek, ha nincs csatolva, vagy a vontato motorja all; a vontato
-- motorjanak inditasa utan felemelkednek. Ugyanaz a leules, mint a kamion legrugoja, de a rugo nem valtozik.
---------------------------------------------------------------------
U.airTrailer = {
    enabled = true,
    groups = {TRAILERS_AIR = true},
    minTravel = 0.03,       -- m: ennel kisebb gyari lengesu kerekhez nem nyul (merev tengely)
    kneel = {
        enabled = true,
        drop = 0.065,         -- m: ennyivel ul le a legrugos potkocsi
        sign = 1,             -- 1 vagy -1: ha a potkocsi leules helyett emelkedik, allitsd -1-re
        lowerS = 30.0,        -- s: ennyi ido alatt ul le
        raiseDelayS = 2.0,    -- s: a vontato motorjanak inditasa utan ennyit var, mielott emelkedik
        raiseS = 4.0,         -- s: ennyi ido alatt emelkedik fel
        minStep = 0.0004,     -- m: ennyi valtozasnal kisebbet nem ir at
        applyMs = 80,         -- ms: legfeljebb ilyen gyakran ir at (a kerek ujraepul minden atirasnal)
    },
}

---------------------------------------------------------------------
-- 10. MEREV TENGELY LATVANY (csak vizualis): a lengo tengelyu potkocsikon, eszkozokon es kamionokon a kerekek nem doldnek a kaszni
-- dolesevel, hanem a tengely vonalat koveti, mint egy merev tengelynel. A fizika nem valtozik.
---------------------------------------------------------------------
U.axleVisual = {
    enabled = true,
    categories = {TRAILERS = true, TRAILERSSEMI = true, TRUCKS = true},
    sign = 1,              -- 1 vagy -1: ha a kerekek a kaszni dolese helyett tobb dolest mutatnak, allitsd -1-re
    maxAngleDeg = 7,       -- ennyi foknal tobbet nem dont a kerekeken
    minTravel = 0,         -- m: csak azok a kerekek, amelyeknek ennyi lengese van (0 = minden kerek)
    groupZ = 0.25,         -- m: az ennyin belul levo kerekek egy tengelyhez tartoznak
    minTrack = 0.6,        -- m: legalabb ekkora nyomtav kell a tengelyhez
    minChange = 0.0003,    -- rad: ennel kisebb valtozasnal nem frissit
}

---------------------------------------------------------------------
-- 11. KAMION FUTOMU. A bolti kategoriaja TRUCKS (motoros) jarmuvek MINDEN lengo kereke kozos ALAP rugozast kap, tengelyenkent
-- (elso / hatso) laprugos vagy legrugos valtozatban. A valasztast a bolti "Futomu" adja; ha nincs, a 'default' setup.
--   rugo = (nyugalmi terheles) * (2 * pi * frekvencia)^2;  csillapitas: c = zeta * 2 * sqrt(rugo * tomeg)
-- LEGRUGO: puhabb, a rugo merevsege a terheleshez igazodik (automata szintezes), leallitott motornal leul, inditaskor felemelkedik.
-- Elo: rsSet truck.types.air.rear.freq 1.3  (a jarmuveken a valtozas a jarmu / mentes ujratoltese utan latszik)
---------------------------------------------------------------------
U.truck = {
    enabled = true,
    categories = {TRUCKS = true},
    minWheels = 4,
    minTravel = 0.03,       -- m: ennel kisebb gyari lengesu kerekhez nem nyul (merev tengely)
    minRestT = 0.3,         -- t: ennel kisebb nyugalmi terhelesu kereket kihagy (nincs megbizhato adat)
    travel = 0.20,          -- m: a kamion kerekek lengese (laprugo es legrugo is)
    default = "airRear",    -- ha nincs bolti valasztas (pl. a mentesben mar meglevo kamion): leaf / airRear / airBoth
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
        sign = 1,             -- 1 vagy -1: ha a jarmu leules helyett emelkedik, allitsd -1-re
        lowerS = 30.0,        -- s: ennyi ido alatt ul le a motor leallitasa utan
        raiseDelayS = 2.0,    -- s: a motor inditasa utan ennyit var, mielott emelkedik
        raiseS = 4.0,         -- s: ennyi ido alatt emelkedik fel
        minStep = 0.0004,     -- m: ennyi valtozasnal kisebbet nem ir at
        applyMs = 80,         -- ms: legfeljebb ilyen gyakran ir at (a kerek ujraepul minden atirasnal)
    },
    -- AUTOMATA SZINTEZES (csak legrugo): a tengely kerekeinek atlagos terhelese / nyugalmi terhelese adja a "legnyomast"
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
    -- HANG: leveg-sziszeges a leuleskor / felemelkedeskor / szintezeskor. mode = "file": sajat, hosszu sziszegesek a mod sounds/
    -- mappajabol; ha a fajl nem toltheto, a jatek sajat sablonjara all vissza. mode = "template": mindig a gyari sablon.
    sound = {
        enabled = true,
        mode = "file",
        files = {raise = "sounds/airRaise.ogg", lower = "sounds/airLower.ogg", levelUp = "sounds/airLevelUp.ogg",
                 levelDown = "sounds/airLevelDown.ogg"},
        fileMs = {raise = 5600, lower = 14000, levelUp = 2800, levelDown = 3400},   -- ms: a fajlok hossza
        fileVolume = 1.0,     -- sajat fajlok hangereje (halk -> noveld, hangos -> csokkentsd)
        innerRadius = 4,      -- m: eddig teljes hangero
        outerRadius = 45,     -- m: ennel messzebb nem hallatszik
        raiseTemplate = "compressedAir",             -- tartalek (gyari sablon): felemelkedeskor
        lowerTemplate = "truckBrakeRegulatorValve",  -- tartalek (gyari sablon): leengedeskor
        volumeScale = 1.9,    -- a gyari sablonok hangero szorzoja (1.0 = gyari hangero)
        pitchScale = 1.0,
        playMs = 2500,        -- ms: a gyari sablonok ennyi ideig szolnak egy esemenynel
        minStep = 0.06,       -- a legnyomas ekkora (aranyos) valtozasanal szol a hang
        minGapS = 4.0,        -- s: ket hang kozott legalabb ennyi ido
        afterS = 10.0,        -- s: betoltes utan ennyi ideig nem szol (az indulo igazodas ne sziszegjen)
    },
}

---------------------------------------------------------------------
-- 12. HIDRAULIKUS ELSO FUTOMU (traktorok). Amelyik jarmu neve illeszkedik a 'profiles' lista valamelyik nevreszletere, az kapja:
--   springMult : az elso, lengo kerekek rugoja ennyiszerese a gyarinak (puhabb elso futomu)
--   damperMult : (nem kotelezo) az elso, lengo kerekek csillapitasa ennyiszerese a mod altal beallitottnak
--   kneel      : leallitott motornal az elso futomu lassan leul (kneelDrop m), motorinditaskor visszaemelkedik
-- A nevreszletek a jarmu gyartojanak es uzleti nevenek (pl. "John Deere 8R Series") ekezet-, szokoz- es kisbetu-fuggetlen osszevetesei
-- (ezert a modolt jarmuvekre is mukodnek). A '#' jel nulla vagy tobb SZAMJEGYET jelent: "john deere 8#r" = "8R Series", "8R 410", "8370R".
-- FIGYELEM: a profiles lista EGYBEN cserelodik: uj traktort ugy vehetsz fel, hogy ide beirsz egy sort a tobbi koze.
---------------------------------------------------------------------
U.hydro = {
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
    -- GYARTO + KATEGORIA TARTALEK: ha egyik nevreszlet sem illett, a felsorolt gyartok kozepes / nagy traktorai hidropneumatikus
    -- elso futomut kapnak. Kikapcsolas: enabled = false.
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
        sign = 1,              -- 1 vagy -1: ha terhelesre az elso resz lejjebb megy ahelyett, hogy emelkedne, allitsd -1-re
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
        sign = 1,              -- 1 vagy -1: ha leules helyett emelkedik, allitsd -1-re
        lowerTime = 3.0,       -- s: ennyi ido alatt ul le a motor leallitasa utan
        raiseDelay = 2.0,      -- s: a motor inditasa utan ennyit var, mielott emelkedik
        raiseTime = 4.0,       -- s: ennyi ido alatt emelkedik fel
        -- maxDropOfTravel = 1.5, -- ha szam (pl. 1.5): a leules legfeljebb ennyiszerese a gyari lengesnek (alapbol nincs korlat)
    },
    -- HANG: hidraulikus zaj a leuleskor / emelkedeskor, a jatek sajat hangmintaibol. Kiserleti.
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
-- VEGE: ne torold ezt a sort, ez tolti be a fenti ertekeket.
---------------------------------------------------------------------
---------------------------------------------------------------------
-- 13. PATTOGAS KIPOERGESKOR (hop): tapadas-hullamzas + valodi fuggoleges loke, ha a kerek kaparva forog.
-- A kipoerges = a kerek keruleti sebessege - a jarmu sebessege.
-- Elo: rsSet hop.kick 15,  rsSet hop.ground.field 0.2,  rsSet hop.frequency 3   (azonnal hat)
---------------------------------------------------------------------
U.hop = {
    enabled = true,
    cars = false,          -- true: az autok (szemelyauto, sport, terepjaro, kisteher) is pattognak; false: autoknal nincs pattogas
    minSlipSpeed = 0.2,    -- m/s: ennyivel kell gyorsabban forognia a kerek keruletenek, mint a jarmu halad (ennel kisebb kipoerges nem pattog)
    minWheelSpeed = 0.2,   -- m/s, ez alatt nem vizsgalja
    -- RITMUS (alap, rpmFollow = true): az EGESZ gepnek egyetlen KOZOS frekvenciaja van (a kis elso es a nagy hatso kerek ugyanannyi Hz-cel ugrik), a pattogo
    -- kerekek KERULETI SEBESSEGEVEL (fordulat x sugar) no: frequency Hz, ha a keruleti sebesseg refSpeed; ketszer gyorsabb = ketszer gyorsabb ugras.
    -- A tengelyek ugyanazon a frekvencian, de kulon fazison mennek (egy tengely bal + jobb kereke egyutt ugrik). A hatarok (minFrequency / maxFrequency) minden kerekre
    -- egyformak. A talaj szerint lassul: groundFreq (szanto / ho: lassu, selymes hullamzas).
    -- rpmFollow = false: fix ritmus a kerek MERETE szerint (kisebb kerek = gyorsabb ugras), a fordulatszamtol fuggetlen (a regi viselkedes).
    rpmFollow = true,
    frequency = 2.0,       -- Hz a referencia keruleti sebessegnel (rpmFollow = false: fix ritmus a refRadius sugaru kerekre)
    refRadius = 0.77,      -- m: a referencia kerek sugara (traktor hatso kerek); csak a fix ritmusnal (rpmFollow = false) szamit
    refSpeed = 3.0,        -- m/s (10.8 km/h): ennyi keruleti sebessegnel (kerek-felulet, nem a jarmu sebessege) ugrik pontosan 'frequency' Hz-cel
    rpmExp = 1.0,          -- a frekvencia ~ (keruleti sebesseg / refSpeed)^rpmExp (1 = aranyos, kisebb = laposabb)
    radiusExp = 1.0,       -- rpmFollow = false: a frekvencia ~ (refRadius / sugar)^radiusExp (0 = nem fugg a merettol)
    freqSmoothMs = 250,    -- ms: a keruleti sebesseg-zaj simitasa (a ritmus ennyi ido alatt koveti a valtozast; talajvaltasnal is ennyi ido alatt lassul / gyorsul)
    minFrequency = 2.0,    -- Hz, also korlat (utra / kemeny talajra; a talaj-szorzo (groundFreq) ezutan szorozza)
    maxFrequency = 3.5,    -- Hz, felso korlat (utra / kemeny talajra)
    fullSlipSpeed = 5.0,   -- m/s kerek-csuszas: ennel a kiporgesi sebessegnel teljes a pattogas (5 m/s = 18 km/h)
    baseline = 0.05,       -- a pattogas ereje a kuszobnel (minSlipSpeed): mar lassu kerekforgasnal is van egy pici hatas
    curve = 2.0,           -- a hop erosodese a kipoergessel: 1 = egyenletes, 2 = negyzetes (lassu kipoergesnel kicsi, gyorsnal gyorsan no)
    -- Talajtipus szerinti szorzo (a pattogas erossegere). Osztalyok: road (beton/aszfalt), hard (kemeny: kavics, kemeny fold),
    -- field (szanto/muvelt fold), soft (puha: homok, sar, fu). Kapcsolo: groundEnabled.
    groundEnabled = true,
    ground = {road = 1.0, hard = 0.7, field = 0.2, soft = 0.15, snow = 0.07},
    -- Talajtipus szerinti RITMUS-szorzo (a min / max frekvencia utan): 1 = az uton szokasos ritmus, 0.4 = 40%-os frekvencia (lassu hullamzas). A kerekek talajanak
    -- (a pattogas erosseggel sulyozott) atlagabol szamol, simitva. Kapcsolo: groundEnabled.
    groundFreq = {road = 1.0, hard = 1.0, field = 0.4, soft = 0.4, snow = 0.3},
    fieldDensityMin = 2,   -- densityType ettol felfele = muvelt fold (beton: 1, szantott fold: 5 a logok szerint)
    roadCoeff = 1.1,       -- a kerek alatti surlodasi egyutthato (tireGroundFrictionCoeff) ettol felfele = road
    hardCoeff = 0.8,       -- ettol felfele (de roadCoeff alatt) = hard, alatta soft
    -- Motor-terheles: nagy nyomatek / teljes gaz = erosebb pattogas, finom gazadas = gyengebb.
    loadEnabled = true,
    loadMin = 0.3,         -- ennyi marad a pattogasbol alacsony terhelesnel / gazadasnal (0 = semennyi)
    -- Vontatott / felcsatolt teher: a kerekekre nehezedo tobblet-suly javitja a tapadast -> gyengebb pattogas.
    towEnabled = true,
    towReduction = 0.2,    -- a legnagyobb csokkenes (0.5 = -50%)
    towFullRatio = 2.0,    -- ekkora (csatolt tomeg / sajat tomeg) aranynal ervenyes a teljes csokkenes
    towFrontWeight = 0.2,  -- elore kapcsolt eszkoz ennyi sullyal szamit (hatulra kapcsolt: teljes)
    fadeStartSpeed = 1.39, -- m/s (5 km/h): ettol a jarmu-sebessegtol kezd csengeni lefele a pattogas (allo/lassu jarmunel a legnagyobb)
    fadeEndSpeed = 2.78,   -- m/s (10 km/h): ennel a sebessegnel mar nincs pattogas; a ketto kozott sima (S-gorbes) lecsengés
    kick = 15.0,           -- VALODI fuggoleges loke a kerekeknel (m/s2); 0 = ki. Nagyobb = nagyobb pattogas
    -- A kerek forgasi sebessegenek forrasa: false = a kerek csomopontjanak elforgatasa frame-rol frame-re (a regi, jol mukodo
    -- modszer); true = a motor sajat fuggvenye (getWheelShapeAxleSpeed), ez pillanatnyi, zajosabb ertek.
    useMotorSpeed = false,
    -- KAMION-PROFIL: a 'categories' bolti kategoriaju (TRUCKS) motoros jarmuveken a hop mas: a nehez kamion merev (laprugos / tandem) tengelye GYORSAN, kis kiteressel
    -- razkodik (tengely-razkodas), nem lassan, nagyot ugral, mint a traktor. A 'set' tabla kulcsai FELULIRJAK a a hop alapertekeit CSAK a kamionoknal (barmelyik fenti
    -- kulcs lehet: frequency, minFrequency, maxFrequency, kick, fullSlipSpeed, towReduction, ground, groundFreq ...); ami nincs a 'set'-ben, az a hop alapja.
    -- A mozgas kiteresse ~ kick / (2 * pi * frekvencia)^2: gyors ritmusnal ugyanaz a loke sokkal kisebb mozgast ad, ezert a kamion 'kick'-je szamszeruen nagyobb a traktorenal.
    -- Gyorsabb / kisebb: rsSet hop.truck.set.frequency / .minFrequency / .maxFrequency (Hz), kisebb ugralas: rsSet hop.truck.set.kick; ki: rsSet hop.truck.enabled off
    truck = {
        enabled = true,
        categories = {TRUCKS = true},
        cargoReduction = 0.6,  -- a kamion SAJAT rakomanya (teli plato / kasztni) ennyivel csokkenti a pattogast (0.6 = -60%); ures kamionnal nincs csokkenes
        cargoFullRatio = 1.0,  -- ekkora (rakomany tomege / ures tomeg) aranynal ervenyes a teljes csokkenes
        set = {
            frequency = 6.0,      -- Hz a referencia keruleti sebessegnel (refSpeed)
            minFrequency = 6.0,   -- Hz, also korlat
            maxFrequency = 9.0,   -- Hz, felso korlat
            kick = 18.0,          -- gyors ritmusnal ez is kis mozgast ad (kiteres ~ kick / (2 * pi * Hz)^2); kisebb = finomabb razkodas
            towReduction = 0.6,   -- a vontatott (csatolt) potkocsi tomege jobban csokkenti (alap: 0.2)
        },
    },
}

---------------------------------------------------------------------
-- 14. TAPADAS (grip): Gyari / Realisztikus / Egyeni kapcsolo + talajonkenti szazalek a jatek GYARI tapadasara.
-- real = false: Gyari, a mod a gumi tapadasahoz nem nyul. real = true: a gyari tapadas talajonkent a szazalekkal szorzodik
--   custom = false: Realisztikus, a FIX preset szazalekokkal (a menuben nem allithato); custom = true: Egyeni, a pct szazalekokkal (a menuben allithato)
-- (100 = gyari; minden gumitipusra ugyanugy, a nedvesseg-hatas gyari marad, hoban a talaj- es a ho-% kozott a jatek ho-aranya szerint csuszik).
-- A szelesseg-tenyezo (keskeny gumi szanton / hon kevesebbet fog) a Realisztikus modban kulon hat (width.enabled = false: ki).
-- A jatek-beallitasban (Esc -> Beallitasok -> Altalanos -> Realistic Physics) allithato; az ott mentett ertek ennel erosebb.
-- Konzol: rsGrip [realistic|egyeni|gyari|ut|kemeny|szanto|sar|homok|fu|ho|nedves <szazalek>]
-- kappa: az ABS talajonkenti fekezesi csucs-csuszasa (a fekezest szabalyozza, a tapadas nagysagat nem).
---------------------------------------------------------------------
U.grip = {
    real = false,                                                       -- false = Gyari | true = a mod aktiv (Realisztikus vagy Egyeni, lasd custom)
    custom = false,                                                     -- real = true eseten: false = Realisztikus (preset) | true = Egyeni (pct)
    preset = {road = 75, hard = 75, field = 80, mud = 40, sand = 70, grass = 80, snow = 100, wet = 80},  -- a REALISZTIKUS mod fix szazalekai (100 = gyari); mud / sand / grass: a festett sar / homok / fu retegen az osztaly (ut / kemeny / szanto) helyett; wet: teljesen nedves talajon az extra szorzo (a nedvesseggel aranyosan hat, havon nem)
    pct = {road = 75, hard = 75, field = 80, mud = 40, sand = 70, grass = 80, snow = 100, wet = 80},     -- az EGYENI mod szazalekai (a menuben allithatok; 100 = gyari)
    width = {
        enabled = true,
        ref = 0.60,           -- m: a "normal" gumiszelesseg (ennel a szorzo 1.0)
        min = 0.60,           -- a szorzo also hatara
        max = 1.15,           -- a szorzo felso hatara
        exp = {road = 0.04, hard = 0.08, field = 0.25, soft = 0.35, snow = 0.25},   -- kitevo talajonkent: 0 = a szelesseg nem szamit
    },
    -- HO: ha a jatek a keréknek nem ad hot (pl. havas ut: a snowScale 0 marad), a mod a kerek alatti HELYI homagassagot olvassa a horendszerbol
    snow = {
        localEnabled = true,  -- true: a helyi homagassag olvasasa (snowSystem:getSnowHeightAtArea a kerek erintkezesi pontjanal)
        fullHeight = 0.06,    -- m: ennyi (vagy tobb) helyi ho = teljes ho; ez alatt aranyosan kevesebb
        minHeight = 0.005,    -- m: ennel kevesebb ho nem szamit
        everyMs = 300,        -- ms: a helyi homagassag olvasasanak gyakorisaga kerekenkent
        emulate = true,       -- true: helyi hoval a jatek gyari ho-tapadasat is rateszi (a ho-% igy is a gyari HAVAS tapadas szazaleka); false: csak a ho-%
    },
    -- FESTETT TALAJ-RETEG: a kerek erintkezesi pontjan a mud* / sand* / grass* terep-reteg sulya; ott a sar / homok / fu % hat az osztaly % helyett
    layers = {
        enabled = true,       -- true: a sar / homok / fu retegen a sajat szazalek hat; false: csak az osztaly (ut / kemeny / szanto) szazaleka
        everyMs = 300,        -- ms: a reteg-sulyok olvasasanak gyakorisaga kerekenkent
        minSpeed = 0.5,       -- km/h: ennel lassabb (allo) jarmunel nem olvas ujra; a vezetett jarmu mindig olvas
        mudField = true,      -- true: festett sar felett a pattogas (hop) es az ABS a talajt SZANTONAK veszi (nem kemenynek); a tapadas-% a sar % marad
        mudMin = 0.5,         -- a sar-reteg ekkora (0..1) suly felett szamit szantonak
    },
    -- Mud System Physics (FS25_MudSystemPhysics) egyuttmukodes: ha be van toltve, az ugyanazt csinalo funkcioink kikapcsolnak
    mudSystem = {
        wet = true,           -- true: a nedves % kikapcsol, ha a Mud System esocsuszasa (Rain slipping) aktiv; false: mindketto hat
        snow = true,          -- true: a ho % kikapcsol, ha a Mud System teli tapadasa (Winter traction) aktiv
        field = true,         -- true: a szanto % kikapcsol, ha a Mud System szanto-profiljai (mezogazdasagi talaj) aktivak
    },
    kappa = {road = 0.12, hard = 0.16, field = 0.22, soft = 0.30},   -- ABS: a fekezesi csucs-csuszas talajonkent
}

---------------------------------------------------------------------
-- 14b. ABS (abs): blokkolasgatlo billentyuzetes jatekosoknak (a jatek-beallitasban ki / be kapcsolhato; az ott mentett 'enabled' ertek ennel erosebb).
-- A fekut korlatja a gumi tapadasa (grip.pct); az ABS a kereket a tapadasi hatar (grip.kappa) kozeleben tartja.
--   Alapbol a csuszas-szabalyozas megy (slipControl): a fekero-szorzo a csucs-csuszas koruli szinten tartja a kereket. false = a regi sav-szabalyozas.
-- Elo: rsSet abs.slipApply 30, rsSet abs.slipRelease 40, rsSet abs.slipControl off, ...   Konzol: rsAbs
---------------------------------------------------------------------
U.abs = {
    enabled = true,
    keyboardOnly = true,       -- true: csak billentyuzetes bemenetnel; false: gamepadnel / kormanynal is
    minSpeedKmh = 8,           -- km/h: ennel lassabban nincs ABS
    hiFactor = 1.25,           -- (sav-szabalyozas, slipControl = false) a csucs-csuszas ennyiszerese folott a fekero csokken
    loFactor = 0.85,           -- (sav-szabalyozas) a csucs-csuszas ennyiszerese alatt a fekero no vissza
    releaseS = 0.05,           -- (sav-szabalyozas) s: ennyi ido alatt oldja ki teljesen a fekeret
    applyS = 0.22,             -- (sav-szabalyozas) s: ennyi ido alatt epiti vissza teljesen
    minMul = 0.02,             -- a fekero szorzo also hatara (NE emeld: eros fekeknel a kerek nem tudna kioldani)
    holdFrac = 0.85,           -- (sav-szabalyozas) kioldas utan gyorsan visszaall a blokkolasi szint ennyi szazalekara; 0 = ki
    holdApplyS = 0.06,         -- (sav-szabalyozas) s: a gyors visszaepites ideje
    slipControl = true,        -- CSUSZAS-SZABALYOZAS: a kereket folyamatosan a tapadasi hatar koruli csuszason tartja (rovidebb fekut); false = a regi sav-szabalyozas
    slipTarget = 1.0,          -- cel-csuszas a talaj csucs-csuszasanak ennyiszerese
    slipRelease = 25,          -- 1/s: ennyire gyorsan oldja a fekeret, ha a csuszas a cel folott van
    slipApply = 20,            -- 1/s: ennyire gyorsan epiti vissza, ha a csuszas a cel alatt van
    defaultKappa = 0.12,       -- a csucs-csuszas, ha a Gumifizika modul adata nincs meg
}

---------------------------------------------------------------------
-- 15. GUMINYOMAS (tyrePressure): minden motoros gepben (traktor, kombajn, rakodo, erdeszeti gep, teherauto...; az autok, kamionok es motorok kivetelevel: excludeCategories) gombnyomasra (alapbol bal Alt + T) alacsony / kozepes / magas guminyomas.
-- Fokozatonkent a gep magassaga (lower), a csillapitas erteke (a damper szakasz "value" ertekehez kepest) es a csucs-tapadas (g) szorzoja valtozik.
-- A kozepes (2) a mod jelenlegi viselkedese. A valasztas jarmunkent mentodik, tobbjatekosban szinkronizalodik.
-- A gomb a jatek beallitasaiban (Vezerles, Jarmu) atallithato. Konzol: rsTyrePressure [alacsony|kozepes|magas]
---------------------------------------------------------------------
U.tyrePressure = {
    enabled = true,
    groups = {"TRACTORS", "HARVESTERS"},   -- melyik jarmu-csoportokon (lasd 2. szakasz) elerheto MINDENKEPP (ezek a lanctalpas gepeken is)
    allMotorized = true,                    -- true: minden MOTOROS jarmun elerheto (rakodo, erdeszeti gep, teherauto, auto, onjaro permetezo...), nem csak a groups csoportokon
    excludeCategories = {"CARS", "TRUCKS", "MOTORBIKES"},   -- ezeken a bolti kategoriakon NINCS guminyomas (a groups-t is felulirja): alapbol az autok, a kamionok es a motorok. Ures lista = nincs kivetel
    skipTracks = true,                      -- allMotorized eseten: a lanctalpas gepeken (CRAWLER kerek) nem; a groups csoportok lanctalpasai valtozatlanul megkapjak
    maxRadiusRatio = 0.065,                 -- egy kerek legfeljebb a sajat sugaranak ennyiszerese lehet lapos (0 = nincs korlat): kis keréknel (minirakodo, targonca, auto) kevesebb a lapulas
    mudCompat = true,                       -- true: ha a Mud System Physics mod is be van toltve, a lapulast az o kozos sugar-osszegzojen (tp csatorna) keresztul adjuk at, igy nem harcolunk vele a kerek sugaraert; false: mindig kozvetlenul irjuk a sugarat
    mult = {0.9, 1.0, 1.1},                 -- a kerek-rugo szorzoja: alacsony -10%, kozepes valtozatlan, magas +10%
    lower = {0.055, 0.03, 0},               -- ennyivel (m) lejjebb ul a gep es ennyivel laposabb a gumi (a kerek fizikai sugara csokken): alacsony 5,5 cm, kozepes 3 cm, magas 0 (alap); a rugohoz nem nyul, nem fugg a tomegtol
    rate = 0.07,                            -- a magassag-valtas sebessege (m/s): 0.07 = 5,5 cm kb. 0.8 s alatt
    grip = {1.3, 1.0, 0.9},               -- a csucs-tapadas (g) szorzoja: alacsony +30%, magas -10% (a grip szakasz korlatja utan)
    damper = {-2, 0, 2},                   -- a csillapitas erteke ennyivel valtozik (a damper szakasz "value" ertekehez kepest, alapbol 6: alacsony 4, magas 8)
    default = 2,                           -- az uj jarmu modja (1 alacsony, 2 kozepes, 3 magas)
    notify = true,                         -- true: valtaskor ertesites a kepernyon
}


RealisticPhysics.applySettings(U)
