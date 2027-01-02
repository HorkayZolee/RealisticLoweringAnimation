-- Client-side water from the current tire-displaced terrain. The map's ordinary
-- height is the bank reference, even if the rut was made before this session.
local TILE = 2
local STEPS = 8
local RUT_SAMPLES = (STEPS + 1) ^ 2
local RUT_SAMPLE_SPACING = TILE / STEPS
local FLOOR_SMOOTH_LIMIT = 0.02
local SCAN_RADIUS = 20
local PREFETCH_CHUNK = 8
local MAX_TILES = 4800
local PREFETCH_TILE_RESERVE = 512
local PREFETCH_MOVE_CHUNKS = 3
local WAVES_RADIUS = 32
-- Use the existing prefetch band for the settled surface. Keep the mirror
-- and the rising surface at the configured distance.
local STATIC_DRAW_MARGIN = 40
local MIN_DISPLACEMENT = 0.012
local RUT_SHORE_RESERVE = 0.10
local DRAIN_START_GRADE = 0.08
local DRAIN_END_GRADE = 0.20
local WHEEL_SAMPLE_DELAY_MS = 8
local WHEEL_RECHECK_MS = 160
local WHEEL_RETRY_DELAYS_MS = {32, 64, 120, 240, 420, 550}
local SHORE_FLOW_RADIUS = 8
local SHORE_FLOW_MS_PER_METER = 85
local PAINTED_CACHE_MS = 900000
local RISE_INTERVAL_MS = 16
local MAX_RISE_STEP_MS = 90
local RAIN_RISE_MS = 2400
local RAIN_INITIAL_FRACTION = 0.12
local RUT_DRY_METERS_PER_GAME_HOUR = 0.65
local RUT_DRY_LEVEL_STEP = 0.001
local PAINTED_RUT_DEPTH = 0.035
local PAINTED_WETNESS = 0.58
local hardBrushNames = {"ASPHALT", "CONCRETE", "GRAVEL", "STONE", "COBBLE", "ROCK", "PAVEMENT", "TARMAC", "BRICK", "BALLAST", "ROAD"}
local livingBrushNames = {"GRASS", "MEADOW", "TURF", "FOREST", "LEAVES"}

local function matchesBrush(name, tokens)
    for _, token in ipairs(tokens) do
        if name:find(token, 1, true) then return true end
    end
    return false
end

local function readRutBrushes(terrain)
    local layers = {}
    if getTerrainNumOfLayers == nil or getTerrainLayerName == nil
        or getTerrainLayerAtWorldPos == nil or getTerrainLayerXmlAttribute == nil then return layers end
    for id = 0, getTerrainNumOfLayers(terrain) - 1 do
        local name = string.upper(getTerrainLayerName(terrain, id) or "")
        local hard = matchesBrush(name, hardBrushNames)
        if hard then
            layers[#layers + 1] = {id = id, hard = true}
        elseif not matchesBrush(name, livingBrushNames) then
            local firmness = tonumber(getTerrainLayerXmlAttribute(terrain, id, "firmnessWet"))
            local viscosity = tonumber(getTerrainLayerXmlAttribute(terrain, id, "viscosity"))
            local mud = name:find("MUD", 1, true) ~= nil
            local dirt = not mud and name:find("DIRT", 1, true) ~= nil
            if firmness ~= nil and viscosity ~= nil
                and ((mud and firmness <= 0.92 and viscosity <= 0.97)
                    or (firmness <= 0.90 and viscosity <= 0.94)) then
                layers[#layers + 1] = {id = id, dirt = dirt}
            end
        end
    end
    -- Evaluate soft layers first in presence tests. Preserve their summation order.
    local ordered = {}
    for _, layer in ipairs(layers) do
        if not layer.hard then ordered[#ordered + 1] = layer end
    end
    for _, layer in ipairs(layers) do
        if layer.hard then ordered[#ordered + 1] = layer end
    end
    return ordered
end

local function paintedRutMargin(state, x, z, presenceOnly)
    local soft, hard = 0, 0
    local dirtAllowed = MudPhysics == nil or MudPhysics.useDIRTBrushes ~= false
    for _, layer in ipairs(state.brushes) do
        if layer.hard then
            if presenceOnly and soft <= 0.50 then return 0 end
            hard = math.max(hard, getTerrainLayerAtWorldPos(g_terrainNode, layer.id, x, 0, z) or 0)
            if presenceOnly and hard >= 0.20 then return 0 end
        elseif (not layer.dirt or dirtAllowed) and (not presenceOnly or soft <= 0.50) then
            soft = soft + (getTerrainLayerAtWorldPos(g_terrainNode, layer.id, x, 0, z) or 0)
        end
    end
    return math.min(soft - 0.50, 0.20 - hard)
end

local function isFieldAt(x, z)
    return FSDensityMapUtil ~= nil and FSDensityMapUtil.getFieldDataAtWorldPosition ~= nil
        and FieldDensityMap ~= nil and g_currentMission.fieldGroundSystem ~= nil
        and FSDensityMapUtil.getFieldDataAtWorldPosition(x, 0, z) == true
end

local function hasFieldGround(x, z, size)
    for _, dz in ipairs({0, 0.5, 1}) do
        for _, dx in ipairs({0, 0.5, 1}) do
            if isFieldAt(x + dx * size, z + dz * size) then return true end
        end
    end
    return false
end

local getTile
local function buildOffsets(radius)
    local offsets = {}
    for z = -radius, radius do
        for x = -radius, radius do
            local distance = x * x + z * z
            if distance <= radius ^ 2 then
                offsets[#offsets + 1] = {x = x, z = z, distance = distance}
            end
        end
    end
    table.sort(offsets, function(a, b) return a.distance < b.distance end)
    return offsets
end

local scanOffsets
local prefetchOffsets, prefetchRadius = {}, -1

-- Extend by one annulus only when the cursor gets there. Sorting the entire
-- 448 m disk on the first request used to run outside the time slice.
local function prefetchOffset(cursor, radius)
    while prefetchOffsets[cursor] == nil and prefetchRadius < math.ceil(radius / PREFETCH_CHUNK) do
        local inner = prefetchRadius
        local outer = inner + 1
        local ring = {}
        for z = -outer, outer do
            local last = math.floor(math.sqrt(outer * outer - z * z))
            local first = math.abs(z) > inner and 0 or math.floor(math.sqrt(inner * inner - z * z)) + 1
            for x = first, last do
                local distance = x * x + z * z
                ring[#ring + 1] = {x=x, z=z, distance=distance}
                if x > 0 then ring[#ring + 1] = {x=-x, z=z, distance=distance} end
            end
        end
        table.sort(ring, function(a, b) return a.distance < b.distance end)
        for _, offset in ipairs(ring) do prefetchOffsets[#prefetchOffsets + 1] = offset end
        prefetchRadius = outer
    end
    return prefetchOffsets[cursor]
end

-- Visit distant areas a chunk at a time. Skip chunks beyond the reach of a
-- puddle before spending work on the displacement samples in each 2 m tile.
-- Only cache negative results of the distant painted-ground search.
-- Field water, nearby tiles and wheel passes always use live data.
local function brushSlot(x, z)
    return (x / PREFETCH_CHUNK) % 128 + 128 * ((z / PREFETCH_CHUNK) % 128)
end

local function nextPrefetchTile(self, state, now, deadline)
    local tilesPerSide = PREFETCH_CHUNK / TILE
    if state.prefetchTile == nil then
        local probe = state.prefetchProbe
        if probe == nil then
            if now < (state.prefetchAt or 0) then return nil end
            local radius = state.distance + self.VISUAL_PREFETCH_METERS
            local offset = prefetchOffset(state.prefetchCursor, radius)
            if offset == nil or offset.distance * PREFETCH_CHUNK ^ 2 > radius ^ 2 then
                state.prefetchCursor, state.prefetchAt = 1, now + 2000
                return nil
            end
            state.prefetchCursor = state.prefetchCursor + 1
            local x = (state.prefetchX + offset.x) * PREFETCH_CHUNK
            local z = (state.prefetchZ + offset.z) * PREFETCH_CHUNK
            local half = PREFETCH_CHUNK / 2
            local field = (state.fieldEverywhere and state.raining and hasFieldGround(x, z, PREFETCH_CHUNK))
                or (state.fieldNear and self:getRutPuddleProximity(x + half, z + half, half * 1.42, state.raining) > 0)
            if field then
                state.prefetchTile, state.prefetchTX, state.prefetchTZ = 0, x / TILE, z / TILE
            elseif #state.brushes > 0 then
                local slot = brushSlot(x, z)
                local cached = state.emptyBrushChunks[slot]
                if cached ~= nil and cached.x == x and cached.z == z and now < cached.expires then return nil end
                probe = {x = x, z = z, sample = 0, slot = slot}
                state.prefetchProbe = probe
            end
        end
        if probe ~= nil then
            -- Preserve the full 1 m brush grid, including across frames.
            for i = probe.sample, 63 do
                if paintedRutMargin(state, probe.x + i % 8 + 0.5,
                    probe.z + math.floor(i / 8) + 0.5, true) > 0 then
                    state.prefetchTile, state.prefetchTX, state.prefetchTZ = 0, probe.x / TILE, probe.z / TILE
                    state.prefetchProbe = nil
                    break
                end
                probe.sample = i + 1
                if deadline ~= nil and getTimeSec() >= deadline then break end
            end
            if probe.sample == 64 then
                probe.expires = now + 30000
                state.emptyBrushChunks[probe.slot] = probe
                state.prefetchProbe = nil
            end
        end
        if state.prefetchTile == nil then return nil end
    end
    local i = state.prefetchTile
    state.prefetchTile = i + 1 < tilesPerSide ^ 2 and i + 1 or nil
    local tx, tz = state.prefetchTX + i % tilesPerSide, state.prefetchTZ + math.floor(i / tilesPerSide)
    if (tx - state.tx) ^ 2 + (tz - state.tz) ^ 2 <= (SCAN_RADIUS / TILE) ^ 2 then return nil end
    return getTile(state, tx, tz, true)
end

local function tileKey(tx, tz)
    return tx .. ":" .. tz
end

function LocalPuddleSystem:clearRutWater()
    local state = self.rutWater
    if state == nil then return end
    for _, tile in pairs(state.tiles) do
        if tile.visual ~= nil then self:deleteVisualCell(tile.visual) end
    end
    if state.basis ~= nil then delete(state.basis) end
    self.rutWater = nil
end

function LocalPuddleSystem:onRutFloorHit(node, _, y)
    if node ~= 0 then self.rutHitHeight = y end
end

getTile = function(state, tx, tz, prefetch)
    local key = tileKey(tx, tz)
    local tile = state.tiles[key]
    local capacity = prefetch and MAX_TILES - PREFETCH_TILE_RESERVE or MAX_TILES
    if tile == nil and state.count < capacity then
        tile = {tx = tx, tz = tz, retryAt = 0}
        state.tiles[key], state.count = tile, state.count + 1
    end
    return tile
end

local function enqueueRutTile(state, tile, sampleAt, freshPass)
    local queue = state.wheelTiles
    if tile.queued then
        if sampleAt >= tile.sampleAt and (not freshPass or tile.freshPass) then return end
        for i, pending in ipairs(queue) do
            if pending == tile then table.remove(queue, i); break end
        end
        sampleAt = math.min(sampleAt, tile.sampleAt)
    end
    tile.sampleAt = sampleAt
    tile.freshPass = freshPass
    tile.queued = true
    local index = #queue + 1
    while index > 1 and queue[index - 1].sampleAt > sampleAt do index = index - 1 end
    table.insert(queue, index, tile)
    if #queue > 64 then
        local index = #queue
        while index > 1 and queue[index].freshPass do index = index - 1 end
        if queue[index].freshPass then index = #queue end
        local last = table.remove(queue, index)
        last.queued = nil
    end
end

local function readyWheelTile(state, now)
    local queue = state.wheelTiles
    local first = queue[1]
    if first == nil or now < first.sampleAt then return nil end
    local fresh, closest
    for i, tile in ipairs(queue) do
        if now < tile.sampleAt then break end
        if tile.freshPass then
            local distance = tile.shoreDistance or math.huge
            if fresh == nil or distance < closest then fresh, closest = i, distance end
        end
    end
    return fresh or 1
end

local function queueWheelTile(self, state, x, z, now)
    local tile = getTile(state, math.floor(x / TILE), math.floor(z / TILE))
    if tile == nil or (tile.wheelAt ~= nil and now < tile.wheelAt) then return end
    -- Queue the pass even if a background or earlier wheel sample is in flight.
    tile.wheelAt = now + WHEEL_RECHECK_MS
    tile.drivenAt = now
    tile.wheelX, tile.wheelZ = x, z
    tile.wheelAttempt = 0
    local sampleAt = now + WHEEL_SAMPLE_DELAY_MS
    if tile.visual == nil and tile.shoreDistance == nil and state.shoreFlow then
        local distance = self:getRutPuddleDistance((tile.tx + 0.5) * TILE,
            (tile.tz + 0.5) * TILE, SHORE_FLOW_RADIUS, 0)
        if distance < SHORE_FLOW_RADIUS then
            tile.shoreDistance = distance
            tile.shoreSampleAt = sampleAt + distance * SHORE_FLOW_MS_PER_METER
            sampleAt = tile.shoreSampleAt
        end
    elseif tile.visual == nil and tile.shoreSampleAt ~= nil then
        sampleAt = math.max(sampleAt, tile.shoreSampleAt)
    end
    enqueueRutTile(state, tile, sampleAt, true)
end

local function recordWheelTiles(self, state, vehicle, now)
    if vehicle ~= state.vehicle then
        state.vehicle, state.wheels = vehicle, {}
    end
    if vehicle == nil or now < (state.nextWheelAt or 0) then return end
    state.nextWheelAt = now + 25
    local vehicles = vehicle.getChildVehicles ~= nil and vehicle:getChildVehicles() or nil
    for _, child in ipairs(vehicles or {vehicle}) do
        local spec = child.spec_wheels
        for _, wheel in ipairs(spec ~= nil and spec.wheels or {}) do
            local node, physics = wheel.driveNode, wheel.physics
            if node ~= nil and node ~= 0 and physics ~= nil and WheelContactType ~= nil
                and (physics.contact or (physics.netInfo and physics.netInfo.contact)) == WheelContactType.GROUND then
                local x, _, z = getWorldTranslation(node)
                local prev = state.wheels[wheel]
                if prev == nil then
                    state.wheels[wheel] = {x = x, z = z}
                else
                    local dx, dz = x - prev.x, z - prev.z
                    local distance = math.sqrt(dx * dx + dz * dz)
                    if distance >= 0.15 then
                        if distance <= 12 then
                            local steps = math.ceil(distance / 0.65)
                            local side = math.min(0.65, (physics.wheelShapeWidth or physics.width or 0.5) * 0.5)
                            local sx, sz = -dz / distance * side, dx / distance * side
                            for i = 0, steps do
                                local px, pz = prev.x + dx * i / steps, prev.z + dz * i / steps
                                queueWheelTile(self, state, px, pz, now)
                                queueWheelTile(self, state, px + sx, pz + sz, now)
                                queueWheelTile(self, state, px - sx, pz - sz, now)
                            end
                        end
                        prev.x, prev.z = x, z
                    end
                end
            else
                state.wheels[wheel] = nil
            end
        end
    end
end

local function getWeatherWater(waterFreezingEnabled)
    local environment = g_currentMission.environment
    local weather = environment ~= nil and environment.weather or nil
    if weather == nil then return 0, false, false, 0 end
    local rain = weather.getRainFallScale ~= nil and weather:getRainFallScale() or 0
    local hail = weather.getHailFallScale ~= nil and weather:getHailFallScale() or 0
    local wetness = weather.getGroundWetness ~= nil and weather:getGroundWetness() or 0
    local temperature = weather.getCurrentTemperature ~= nil and weather:getCurrentTemperature() or 10
    return math.max(wetness, rain, hail), rain > 0.001, waterFreezingEnabled and temperature < -1, rain
end

local function readDisplacement(mission)
    local fields = mission.fieldGroundSystem
    if getDensityAtWorldPos == nil or fields == nil or fields.getDisplacementData == nil then return nil end
    local id, first, channels = fields:getDisplacementData()
    if id == nil or id == 0 or channels == nil or channels < 2
        or fields.getDisplacementResetValue == nil then return nil end
    local neutral = fields:getDisplacementResetValue()
    if neutral == nil or neutral <= 0 then return nil end
    local height = 0.2
    if mission.xmlFile ~= nil and Utils ~= nil and loadXMLFile ~= nil then
        local filename = getXMLString(mission.xmlFile, "map.filename")
        if filename ~= nil then
            local map = loadXMLFile("mudSystemRutTerrain", Utils.getFilename(filename, mission.baseDirectory))
            if map ~= nil and map ~= 0 then
                local terrain = "i3D.Scene.TerrainTransformGroup"
                local layer = terrain .. ".Layers.DisplacementLayer"
                -- Different exporters can place the layer in its own section.
                height = getXMLFloat(map, layer .. "#maxHeight")
                    or getXMLFloat(map, terrain .. ".DisplacementLayers.DisplacementLayer#maxHeight")
                    or 0.2
                delete(map)
            end
        end
    end
    local halfSize = (mission.terrainSize or 0) / 2
    local pixelsX, pixelsZ
    if getDensityMapSize ~= nil then pixelsX, pixelsZ = getDensityMapSize(id) end
    pixelsZ = pixelsZ or pixelsX
    local spacingX = halfSize > 0 and pixelsX ~= nil and pixelsX > 0 and 2 * halfSize / pixelsX or nil
    local spacingZ = halfSize > 0 and pixelsZ ~= nil and pixelsZ > 0 and 2 * halfSize / pixelsZ or nil
    return {id = id, divisor = 2 ^ (first or 0), range = 2 ^ channels, neutral = neutral, halfSize = halfSize,
        spacingX = spacingX, spacingZ = spacingZ, pixelsX = pixelsX, pixelsZ = pixelsZ,
        metersPerValue = math.max(0.01, height) / neutral}
end

local function densityValue(map, x, y, z)
    local raw = getDensityAtWorldPos(map.id, x, y, z)
    if raw == nil then return nil end
    return math.floor(raw / map.divisor) % map.range
end

local function densityPixel(map, ix, iz, x, y, z)
    local pixels = map.framePixels
    if pixels == nil then return densityValue(map, x, y, z) end
    local key = iz * map.pixelsX + ix
    local value = pixels[key]
    if value == nil then
        value = densityValue(map, x, y, z)
        pixels[key] = value or false
    end
    if value ~= false then return value end
end

local function readDensityDepth(map, x, y, z)
    if map.halfSize > 0 and (math.abs(x) >= map.halfSize or math.abs(z) >= map.halfSize) then return nil end
    if map.spacingX == nil or map.spacingZ == nil then
        local value = densityValue(map, x, y, z)
        return value ~= nil and (map.neutral - value) * map.metersPerValue or nil
    end
    -- Density reads return discrete pixels. Interpolate around their centers
    -- before clipping, including when adjacent tiles share a sample.
    local u = math.max(0, math.min(map.pixelsX - 1, (x + map.halfSize) / map.spacingX - 0.5))
    local v = math.max(0, math.min(map.pixelsZ - 1, (z + map.halfSize) / map.spacingZ - 0.5))
    local ix, iz = math.floor(u), math.floor(v)
    local x0, z0 = (ix + 0.5) * map.spacingX - map.halfSize, (iz + 0.5) * map.spacingZ - map.halfSize
    local x1 = math.min(x0 + map.spacingX, map.halfSize - map.spacingX * 0.5)
    local z1 = math.min(z0 + map.spacingZ, map.halfSize - map.spacingZ * 0.5)
    local ix1, iz1 = math.min(ix + 1, map.pixelsX - 1), math.min(iz + 1, map.pixelsZ - 1)
    local a, b = densityPixel(map, ix, iz, x0, y, z0), densityPixel(map, ix1, iz, x1, y, z0)
    local c, d = densityPixel(map, ix, iz1, x0, y, z1), densityPixel(map, ix1, iz1, x1, y, z1)
    if a == nil or b == nil or c == nil or d == nil then return nil end
    local near, far = a + (b - a) * (u - ix), c + (d - c) * (u - ix)
    return (map.neutral - near - (far - near) * (v - iz)) * map.metersPerValue
end

-- All callers sample the same world-space grid. A field bank can ask for
-- the same interpolated depth from four neighbors in addition to itself.
local function densityDepth(map, x, y, z)
    if map.framePixels == nil or map.spacingX == nil or map.spacingZ == nil then
        return readDensityDepth(map, x, y, z)
    end
    local rows = map.depthRows
    if rows == nil then rows = {}; map.depthRows = rows end
    local row = rows[z]
    if row == nil then row = {}; rows[z] = row end
    local depth = row[x]
    if depth == nil then
        depth = readDensityDepth(map, x, y, z)
        row[x] = depth or false
    end
    if depth ~= false then return depth end
end

-- Bilinear interpolation cannot exceed the deepest contributing pixel.
-- Reject flat tiles before the 9x9 pass, including its field-neighbor,
-- terrain and brush queries. Unknown pixels must still use the normal path.
local function flatRutTile(map, job, deadline)
    local x, z, field = job.x, job.z, job.field
    if map == nil or map.spacingX == nil or map.spacingZ == nil then return false end
    local half = map.halfSize
    if x <= -half or z <= -half or x + TILE >= half or z + TILE >= half then return false end
    local sx, sz = map.spacingX, map.spacingZ
    local left = math.max(0, math.floor((x + half) / sx - 0.5))
    local top = math.max(0, math.floor((z + half) / sz - 0.5))
    local right = math.min(map.pixelsX - 1, math.floor((x + TILE + half) / sx - 0.5) + 1)
    local bottom = math.min(map.pixelsZ - 1, math.floor((z + TILE + half) / sz - 0.5) + 1)
    if right - left > 17 or bottom - top > 17 then return false end
    local threshold = (field and MIN_DISPLACEMENT or PAINTED_RUT_DEPTH) - 0.000001
    for iz = job.flatRow or top, bottom do
        local pz = (iz + 0.5) * sz - half
        for ix = left, right do
            local raw = densityPixel(map, ix, iz, (ix + 0.5) * sx - half, 0, pz)
            if raw == nil or (map.neutral - raw) * map.metersPerValue >= threshold then return false end
        end
        if deadline ~= nil and iz < bottom and getTimeSec() >= deadline then
            job.flatRow = iz + 1
            return nil
        end
    end
    return true
end

local function planeAt(a, b, c, d, u, v, half)
    if half == 1 then return a + (b - a) * u + (c - b) * v end
    return a + (c - d) * u + (d - a) * v
end

local function rutRiseOffset(rise)
    if rise == nil then return 0 end
    local t = rise.elapsed / rise.duration
    if rise.rainFed then
        -- Ease both ends while keeping the first movement visible in shallow ruts.
        t = 0.5 * (t + t * t * (3 - 2 * t))
    end
    return rise.depth * (1 - t)
end

local function rutSurfaceDistance(entry, distance)
    return entry.rising and distance or distance + STATIC_DRAW_MARGIN
end

local function rutCross(ax, az, bx, bz, cx, cz)
    return (bx - ax) * (cz - az) - (bz - az) * (cx - ax)
end

local function cleanRutContour(projected)
    local epsilon = 0.0001
    local epsilonSquared = epsilon * epsilon
    local coordinates = {}
    local function near(x, z, otherX, otherZ)
        return (x - otherX)^2 + (z - otherZ)^2 < epsilonSquared
    end

    for i = 1, #projected, 2 do
        local x, z = projected[i], projected[i + 1]
        if not (math.abs(x) < math.huge and math.abs(z) < math.huge) then return nil end
        local n = #coordinates
        if n == 0 or not near(x, z, coordinates[n - 1], coordinates[n]) then
            coordinates[n + 1], coordinates[n + 2] = x, z
        end
    end
    local n = #coordinates
    if n >= 4 and near(coordinates[n - 1], coordinates[n], coordinates[1], coordinates[2]) then
        coordinates[n - 1], coordinates[n] = nil, nil
    end

    local i = 1
    while #coordinates >= 6 and i <= #coordinates do
        local previous, following = (i - 3) % #coordinates + 1, (i + 1) % #coordinates + 1
        local ax, az = coordinates[previous], coordinates[previous + 1]
        local bx, bz = coordinates[i], coordinates[i + 1]
        local cx, cz = coordinates[following], coordinates[following + 1]
        if math.abs(rutCross(ax, az, bx, bz, cx, cz)) <= epsilonSquared then
            if (bx - ax) * (cx - bx) + (bz - az) * (cz - bz) <= 0 then return nil end
            table.remove(coordinates, i + 1)
            table.remove(coordinates, i)
            -- Recheck the previous turn, including the closed seam.
            i = i > #coordinates and 1 or math.max(1, i - 2)
        else
            i = i + 2
        end
    end
    n = #coordinates
    if n < 6 then return nil end

    local area = 0
    for a = 1, n, 2 do
        local b = (a + 1) % n + 1
        local ax, az, bx, bz = coordinates[a], coordinates[a + 1], coordinates[b], coordinates[b + 1]
        area = area + ax * bz - bx * az
        -- Adjacent edges share an endpoint. Any other crossing or touch
        -- leaves a polygon the native triangulator cannot reliably process.
        for c = a + 4, a == 1 and n - 2 or n, 2 do
            local d = (c + 1) % n + 1
            local cx, cz, dx, dz = coordinates[c], coordinates[c + 1], coordinates[d], coordinates[d + 1]
            if math.max(ax, bx) >= math.min(cx, dx) and math.max(cx, dx) >= math.min(ax, bx)
                and math.max(az, bz) >= math.min(cz, dz) and math.max(cz, dz) >= math.min(az, bz)
                and rutCross(ax, az, bx, bz, cx, cz) * rutCross(ax, az, bx, bz, dx, dz) <= 0
                and rutCross(cx, cz, dx, dz, ax, az) * rutCross(cx, cz, dx, dz, bx, bz) <= 0 then
                return nil
            end
        end
    end
    if area <= epsilonSquared then return nil end
    return coordinates
end

function LocalPuddleSystem:buildRutShape(state, entry, contour, x0, z0, a, b, c, d, half)
    if state.basis == nil then
        state.basis = createTransformGroup("mudSystemRutWaterBasis")
        link(getRootNode(), state.basis)
    end
    local gx = (half == 1 and (b - a) or (c - d)) / TILE
    local gz = (half == 1 and (c - b) or (d - a)) / TILE
    local nx, ny, nz = -gx, 1, -gz
    local normalLength = math.sqrt(nx * nx + 1 + nz * nz)
    local tangentLength = math.sqrt(gz * gz + 1)
    local dy, dz = gz / tangentLength, 1 / tangentLength
    nx, ny, nz = nx / normalLength, ny / normalLength, nz / normalLength
    setTranslation(state.basis, x0, a, z0)
    setDirection(state.basis, 0, dy, dz, nx, ny, nz)
    local coordinates = {}
    for i = 1, #contour, 2 do
        local x, z = contour[i], contour[i + 1]
        if not (math.abs(x) < math.huge and math.abs(z) < math.huge) then return false end
        local y = a + gx * (x - x0) + gz * (z - z0)
        local px, _, pz = worldToLocal(state.basis, x, y, z)
        coordinates[i], coordinates[i + 1] = px, pz
    end
    coordinates = cleanRutContour(coordinates)
    if coordinates == nil then return false end
    local shape = createPlaneShapeFrom2DContour("mudSystemRutWater", coordinates, false)
    if shape == nil or shape == 0 then return end
    link(getRootNode(), shape)
    local x, y, z = getTranslation(shape)
    x, y, z = localToWorld(state.basis, x, y, z)
    local offset = rutRiseOffset(entry.rising)
    setTranslation(shape, x, y - offset, z)
    setDirection(shape, 0, dy, dz, nx, ny, nz)
    local distance = state.distance or self:getVisualDistance()
    local node = self:configureWaterShape(entry, shape, rutSurfaceDistance(entry, distance))
    if node.mirror ~= nil then setClipDistance(node.mirror, distance) end
    node.y = y
    node.contour = contour
    node.geometry = {coordinates = coordinates, contour = contour, x = x, y = y, z = z,
        dy = dy, dz = dz, nx = nx, ny = ny, nz = nz}
    return true
end

-- Clip once at the final level. Lowering this footprint can only hide more
-- of it under the banks. Retain the native-water and dry-ridge masks.
local function buildRutLevel(self, state, entry, geometry)
    local hasWetCore = false
    for _, cache in ipairs(geometry.surfaces) do
        for z = 0, STEPS do
            for x = 0, STEPS do
                if cache.limits[z][x] < 0 and cache.floors[z][x] < 0 then
                    hasWetCore = true
                    break
                end
            end
            if hasWetCore then break end
        end
        if hasWetCore then break end
    end
    if not hasWetCore then return end
    for half, cache in ipairs(geometry.surfaces) do
        for z = 0, STEPS do
            for x = 0, STEPS do
                local floor = cache.floors[z][x]
                local exact = math.max(cache.limits[z][x], floor)
                -- Extend at the current water height into measured banks.
                -- A flat dry cell has neither a wet core nor displaced walls.
                local buried = math.max(cache.reserveLimits[z][x], floor - RUT_SHORE_RESERVE)
                cache.heights[z][x] = math.min(exact, buried)
            end
        end
        local contours = self:terrainContours(cache.x, cache.z, TILE, 0, nil, cache, nil, 0, nil, half)
        for i = 1, math.min(#contours, 4) do
            local outline = contours[i]
            local contour = cache.nativeMask and outline or self:smoothWaterContour(outline, cache.x, cache.z, TILE, true)
            local built = self:buildRutShape(state, entry, contour, cache.x, cache.z,
                geometry.a, geometry.b, geometry.c, geometry.d, half)
            if built == false and contour ~= outline then
                self:buildRutShape(state, entry, outline, cache.x, cache.z,
                    geometry.a, geometry.b, geometry.c, geometry.d, half)
            end
        end
    end
end

local function updateRutRise(self, state, now)
    if next(state.rising) == nil then return end
    local deadline = self:waterDeadline(0.0008)
    -- Resume after the last processed tile even if every frame is busy.
    local tile = state.riseCursor
    if tile == nil or state.rising[tile] == nil then tile = next(state.rising) end
    while tile ~= nil do
        local entry = state.rising[tile]
        state.riseCursor = next(state.rising, tile)
        if not tile.parked and entry.riseUpdateAt <= now then
            local rise = entry.rising
            rise.elapsed = math.min(rise.duration, rise.elapsed + math.min(now - rise.drawnAt, MAX_RISE_STEP_MS))
            rise.drawnAt = now
            entry.riseUpdateAt = now + RISE_INTERVAL_MS
            local offset = rutRiseOffset(rise)
            for _, node in ipairs(entry.nodes) do
                local g = node.geometry
                setTranslation(node.shape, g.x, g.y - offset, g.z)
                if node.mirror ~= nil then setTranslation(node.mirror, g.x, g.y - offset, g.z) end
                if offset == 0 then setClipDistance(node.shape, state.distance + STATIC_DRAW_MARGIN) end
            end
            if entry.waveSimulation then self:moveWaveSurface(entry, offset) end
            if offset == 0 then
                entry.rising, state.rising[tile] = nil, nil
            end
        end
        tile = state.riseCursor
        if deadline ~= nil and getTimeSec() >= deadline then break end
    end
end

local function updateDryingRuts(self, state, now)
    local drying = state.drying
    if drying == nil then return end
    local mission = g_currentMission
    local scale = mission.getEffectiveTimeScale ~= nil and mission:getEffectiveTimeScale() or 1
    drying.drop = drying.drop + math.max(0, now - drying.time) * math.max(0, math.min(30, scale))
        * RUT_DRY_METERS_PER_GAME_HOUR / 3600000
    drying.time = now
    local deadline = self:waterDeadline(0.00075)
    for _ = 1, math.min(32, #drying.tiles) do
        local cursor = drying.cursor
        local tile = drying.tiles[cursor]
        local entry = tile.visual
        if entry ~= nil and entry.dryStart ~= nil then
            local offset = entry.dryStart + drying.drop
            if offset >= entry.maxDryDepth then
                self:deleteVisualCell(entry)
                tile.visual, tile.signature, tile.cacheCheck, tile.sampledEmpty = nil, nil, nil, true
            elseif not tile.parked and offset - entry.dryOffset >= RUT_DRY_LEVEL_STEP then
                -- The lowered surface stays inside the original footprint.
                -- The terrain gradually hides the shallower parts.
                for _, node in ipairs(entry.nodes) do
                    local x, _, z = getTranslation(node.shape)
                    setTranslation(node.shape, x, node.y - offset, z)
                    if node.mirror ~= nil then setTranslation(node.mirror, x, node.y - offset, z) end
                end
                if entry.waveSimulation then self:moveWaveSurface(entry, offset) end
                entry.dryOffset = offset
            end
        end
        if tile.visual == nil or tile.visual.dryStart == nil then
            local last = #drying.tiles
            drying.tiles[cursor] = drying.tiles[last]
            drying.tiles[last] = nil
            if last == 1 then
                state.drying = nil
                break
            end
            if cursor == last then drying.cursor = 1 end
        else
            drying.cursor = cursor % #drying.tiles + 1
        end
        if deadline ~= nil and getTimeSec() >= deadline then break end
    end
end

local function terrainHeight(x, z)
    return getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
end

local function measureRutFloor(self, state, x, z, bank)
    local depth = state.displacement ~= nil and densityDepth(state.displacement, x, bank, z) or nil
    if depth ~= nil then
        if depth >= MIN_DISPLACEMENT then state.densityHits = state.densityHits + 1 end
        return bank - depth
    end
    if state.rayMask ~= nil then
        self.rutHitHeight = nil
        raycastClosest(x, bank + 0.35, z, 0, -1, 0, 1.5, "onRutFloorHit", self, state.rayMask)
        if self.rutHitHeight ~= nil then
            if bank - self.rutHitHeight >= MIN_DISPLACEMENT then state.rayHits = state.rayHits + 1 end
            return self.rutHitHeight
        end
    end
    return bank
end

function LocalPuddleSystem:getSubmergedRutFloor(x, y, z, level)
    local state = self.rutWater
    if state == nil or (state.displacement == nil and state.rayMask == nil) then return end
    local bank = terrainHeight(x, z)
    if y > bank + 0.035 then return end
    local floor = measureRutFloor(self, state, x, z, bank)
    if bank - floor >= MIN_DISPLACEMENT and level > floor + 0.003 then return floor end
end

local function sampleRutApron(self, state, job)
    local edge = math.floor(job.apronSample / (STEPS + 1))
    local along = job.apronSample % (STEPS + 1)
    local ix, iz
    if edge < 2 then
        ix, iz = edge == 0 and -1 or STEPS + 1, along
    else
        ix, iz = along, edge == 2 and -1 or STEPS + 1
    end
    local x, z = job.x + ix * RUT_SAMPLE_SPACING, job.z + iz * RUT_SAMPLE_SPACING
    local bank = terrainHeight(x, z)
    job.apron[edge][along] = math.max(0, bank - measureRutFloor(self, state, x, z, bank))
    job.apronSample = job.apronSample + 1
    return job.apronSample == 4 * (STEPS + 1)
end

local function rutContourFloors(job)
    local floors = {}
    local points, apron = job.points, job.apron
    for z = 0, STEPS do
        floors[z] = {}
        for x = 0, STEPS do
            local p = points[z][x]
            local floor = p.floor
            local depth = p.bank - floor
            if apron ~= nil and depth > 0 then
                -- Filter the deformation, preserving the underlying grade.
                -- The exterior probes give both sides of a seam the same stencil.
                local left = points[z][x - 1]
                local right = points[z][x + 1]
                local front = points[z - 1] and points[z - 1][x]
                local back = points[z + 1] and points[z + 1][x]
                local average = (4 * depth
                    + (left and math.max(0, left.bank - left.floor) or apron[0][z])
                    + (right and math.max(0, right.bank - right.floor) or apron[1][z])
                    + (front and math.max(0, front.bank - front.floor) or apron[2][x])
                    + (back and math.max(0, back.bank - back.floor) or apron[3][x])) / 8
                floor = floor + math.max(-FLOOR_SMOOTH_LIMIT, math.min(FLOOR_SMOOTH_LIMIT, depth - average))
            end
            floors[z][x] = floor
        end
    end
    return floors
end

local function rutDrainage(x, z)
    -- Sample the underlying slope across two meters. Tire treads and the
    -- water surface itself should not determine whether a slope drains.
    local gx = (terrainHeight(x + 1, z) - terrainHeight(x - 1, z)) / 2
    local gz = (terrainHeight(x, z + 1) - terrainHeight(x, z - 1)) / 2
    local grade = math.sqrt(gx * gx + gz * gz)
    local t = math.max(0, math.min(1, (grade - DRAIN_START_GRADE) / (DRAIN_END_GRADE - DRAIN_START_GRADE)))
    return t * t * (3 - 2 * t)
end

function LocalPuddleSystem:finishRutTile(state, tile, job)
    local visual
    local previousCheck, previousSignature = tile.cacheCheck, tile.signature
    tile.cacheCheck = nil
    if job.hasRut then
        local x0, z0 = job.x, job.z
        -- Adjacent tiles use the same bank samples and water depth at a shared
        -- vertex. A slope is represented by two triangles meeting at a diagonal.
        local a = job.points[0][0].level
        local b = job.points[0][STEPS].level
        local c = job.points[STEPS][STEPS].level
        local d = job.points[STEPS][0].level
        if math.max(a, b, c, d) - math.min(a, b, c, d) < TILE * 0.30 then
            local contourFloors = rutContourFloors(job)
            local signature, surfaces, maxDepth, maxDryDepth, probes = {}, {}, 0, 0, {}
            for half = 1, 2 do
                local best = 0
                local cache = {x = x0, z = z0, size = TILE, steps = STEPS, heights = {},
                    limits = {}, floors = {}, reserveLimits = {}, sampleMeters = TILE / STEPS}
                for z = 0, STEPS do
                    cache.heights[z] = {}
                    cache.limits[z], cache.floors[z] = {}, {}
                    cache.reserveLimits[z] = {}
                    for x = 0, STEPS do
                        local p = job.points[z][x]
                        local level = planeAt(a, b, c, d, x / STEPS, z / STEPS, half)
                        maxDryDepth = math.max(maxDryDepth, level - p.floor)
                        -- Clip against both the actual rut floor and undisturbed
                        -- terrain so a slope or a crest cannot expose a broad sheet.
                        local floor = contourFloors[z][x] + (p.field and 0.001 or 0.004) - level
                        local reserve = math.max(level + (p.field and 0.004 or 0.021) - p.bank,
                            p.fieldBank and -0.01 or (0.005 - (p.bank - p.floor)),
                            p.coverLimit or -math.huge)
                        local h = math.max(level + 0.004 - p.bank,
                            MIN_DISPLACEMENT - (p.bank - p.floor))
                        if not p.field then h = math.max(h, p.paintLimit, level + 0.021 - p.bank) end
                        if p.puddle ~= nil and (level > p.puddle - 0.002 or p.puddle > p.bank + 0.03) then
                            h = math.max(h, 0.025)
                            reserve = math.max(reserve, 0.025)
                            cache.masked = true
                        end
                        if p.water ~= nil and p.water >= p.floor - 0.004 then
                            h = math.max(h, 0.025)
                            reserve = math.max(reserve, 0.025)
                            cache.masked, cache.nativeMask = true, true
                        end
                        cache.limits[z][x], cache.floors[z][x] = h, floor
                        cache.reserveLimits[z][x] = reserve
                        h = math.max(h, floor)
                        if h < 0 then
                            maxDepth = math.max(maxDepth, level - contourFloors[z][x])
                            if ((half == 1 and x >= z) or (half == 2 and x <= z)) and -h > best then
                                best = -h
                                probes[half] = {sample = z * (STEPS + 1) + x, point = p}
                            end
                        end
                        signature[#signature + 1] = math.floor(h * 500 + 0.5)
                        signature[#signature + 1] = math.floor(reserve * 500 + 0.5)
                        signature[#signature + 1] = math.floor(floor * 500 + 0.5)
                    end
                end
                surfaces[half] = cache
            end
            local key = table.concat(signature, ",") .. string.format("/%.3f/%.3f/%.3f/%.3f/%s/%s/%s/%s",
                a, b, c, d, tostring(surfaces[1].masked), tostring(surfaces[2].masked),
                tostring(surfaces[1].nativeMask), tostring(surfaces[2].nativeMask))
            tile.cacheCheck = {probes = probes, corners = {a, b, c, d}, field = job.field,
                raining = job.raining, generation = self.generation, terrainEditedAt = state.terrainEditedAt,
                expires = (g_time or 0) + (job.field and 300000 or PAINTED_CACHE_MS)}
            if key == tile.signature and (tile.visual == nil or tile.visual.dryStart == nil) then return false end
            tile.signature = key
            visual = {nodes = {}, nearEffects = tile.near, frozen = false, maxDryDepth = maxDryDepth + MIN_DISPLACEMENT}
            local now = g_time or 0
            if tile.visual ~= nil and tile.visual.dryStart ~= nil and job.raining and tile.visual.dryOffset > 0 then
                visual.rising = {depth = tile.visual.dryOffset, drawnAt = now, elapsed = 0,
                    duration = RAIN_RISE_MS, rainFed = true}
            elseif tile.visual ~= nil then
                visual.rising = tile.visual.rising
            elseif maxDepth > 0.004 and (tile.drivenAt ~= nil or tile.sampledEmpty) then
                -- Start at the deepest confirmed point and let the terrain
                -- reveal the higher parts of the contour as the water rises.
                if job.raining then
                    visual.rising = {depth = maxDepth * (1 - RAIN_INITIAL_FRACTION), drawnAt = now,
                        elapsed = 0, duration = RAIN_RISE_MS, rainFed = true}
                else
                    visual.rising = {depth = maxDepth, drawnAt = now, elapsed = 2400 * 0.22, duration = 2400}
                end
            end
            local geometry = {surfaces = surfaces, a = a, b = b, c = c, d = d}
            if visual.rising ~= nil then
                visual.riseUpdateAt = now + RISE_INTERVAL_MS
            end
            buildRutLevel(self, state, visual, geometry)
            if #visual.nodes == 0 then visual = nil end
            if visual ~= nil and #visual.nodes > 0 and tile.visual == nil and tile.drivenAt ~= nil
                and not state.reportedDriven and Logging ~= nil then
                state.reportedDriven = true
                Logging.info("[LocalPuddles] First wheel-track water: %d ms since wheel sample, rising=%s",
                    math.floor(now - tile.drivenAt), tostring(visual.rising ~= nil))
            end
            if visual ~= nil and #visual.nodes > 0 and not state.reported and Logging ~= nil then
                state.reported = true
                Logging.info("[LocalPuddles] First rut water mesh: position=%.2f %.2f, sections=%d",
                    x0, z0, #visual.nodes)
            end
        else
            tile.signature = nil
        end
    else
        tile.signature = nil
    end
    if visual == nil and state.drying ~= nil and tile.visual ~= nil and tile.visual.dryStart ~= nil then
        tile.cacheCheck, tile.signature = previousCheck, previousSignature
        return false
    end
    if tile.visual ~= nil then
        self:transferWaterContact(tile.visual, visual)
        self:deleteVisualCell(tile.visual)
    end
    tile.visual = visual
    tile.sampledEmpty = visual == nil
    state.rising[tile] = visual ~= nil and visual.rising ~= nil and visual or nil
    return true
end

local function moistureAt(x, z, fallback)
    local owner = FieldLocalWetness
    if owner ~= nil and owner.getWetnessAt ~= nil then
        return math.max(fallback, owner:getWetnessAt(x, z) or 0)
    end
    return fallback
end

-- Without a camera the server has no contours. Approximate the shore by
-- the closest submerged sample in each nearby hydrology cell.
local function reservoirProximity(self, x, z, raining, sink)
    if not self.ready or not self:isActive() then return 0 end
    local layer = self.layer
    local col, row = layer:getWorldIndex(x, z)
    local radius = self.fieldRutRadius * (raining and 8 / 3 or 1)
    local full = self.fieldRutRadius * (raining and 1 or 5 / 12)
    local reach, n = math.ceil(radius / layer.cellMeters), layer.gridSize
    local best = radius * radius
    for iz = math.max(0, row - reach), math.min(n-1, row + reach) do
        for ix = math.max(0, col - reach), math.min(n-1, col + reach) do
            local index = iz * n + ix + 1
            local basin = self.basins[self.basinAt[index]]
            if basin and basin.volume > 0 and basin.level - sink > self:floorAt(index)
                and not self:isFrozen(basin) then
                local cell = layer.cells[index]
                best = math.min(best, ((cell.terrainMinimumX or cell.x)-x)^2 + ((cell.terrainMinimumZ or cell.z)-z)^2)
                if best <= full * full then return 1 end
            end
        end
    end
    local t = (radius - math.sqrt(best)) / (radius - full)
    return t * t * (3 - 2 * t)
end

local function rutRainLevel(bank, field, wetness, limit, proximity)
    return bank - (field and 0.006 or 0.023) - 0.04 * (1 - math.min(1, wetness)) ^ 2
        - limit * (1 - proximity) ^ 5
end

function LocalPuddleSystem:wheelInUnrenderedRut(x, y, z, sink)
    local mission = g_currentMission
    if g_terrainNode == nil or mission.rutFlow or mission.waterInDeepTireTracks then return false end
    local bank = terrainHeight(x, z)
    if y >= bank - 0.005 then return false end
    local state = self.rutWater or self.serverRutProbe
    if state == nil then
        local conflicts = WaterModsConflictDialog and WaterModsConflictDialog:detect()
        state = {external = conflicts ~= nil and #conflicts.RutFlow > 0,
            displacement = readDisplacement(mission), brushes = readRutBrushes(g_terrainNode),
            densityHits = 0, rayHits = 0}
        if raycastClosest and CollisionFlag then state.rayMask = CollisionFlag.TERRAIN_DISPLACEMENT end
        self.serverRutProbe = state
    end
    if state.external then return false end
    local floor = measureRutFloor(self, state, x, z, bank)
    if bank - floor < MIN_DISPLACEMENT then return false end
    local fallback, raining, frozen = getWeatherWater(self.waterFreezingEnabled)
    if frozen then return false end
    local moisture = moistureAt(x, z, fallback)
    local proximity = 0
    if self.fieldRutWaterEnabled and isFieldAt(x, z) then
        if self.fieldRutMode == 2 then
            proximity = raining and 1 or 0
        else
            proximity = reservoirProximity(self, x, z, raining, sink)
        end
    end
    local field = proximity > 0
    if not field then
        if not self.rutWaterEnabled or bank - floor <= PAINTED_RUT_DEPTH or moisture < PAINTED_WETNESS
            or paintedRutMargin(state, x, z, true) <= 0 then return false end
        proximity = 1
    end
    local limit = state.displacement and state.displacement.metersPerValue * state.displacement.neutral or 0.4
    local level = rutRainLevel(bank, field, moisture, limit, proximity) - limit * rutDrainage(x, z)
    if level <= math.max(y + 0.003, floor + (field and 0.001 or 0.004)) then return false end
    local native = self:mapWaterHeightAt(x, z, bank)
    return native == nil or native < floor - 0.004
end

local function hasPaintedRutAtProbe(state, tile, x0, z0, fallback)
    if tile.wheelX ~= nil and paintedRutMargin(state, tile.wheelX, tile.wheelZ, true) > 0
        and moistureAt(tile.wheelX, tile.wheelZ, fallback) >= PAINTED_WETNESS then return true end
    if paintedRutMargin(state, x0 + TILE / 2, z0 + TILE / 2, true) > 0
        and moistureAt(x0 + TILE / 2, z0 + TILE / 2, fallback) >= PAINTED_WETNESS then return true end
    return false
end

local function stepPaintedRutProbe(state, job)
    -- Keep all edges eligible, but return to the scheduler after each point.
    local spacing = TILE / STEPS
    local x = job.x + job.probe % (STEPS + 1) * spacing
    local z = job.z + math.floor(job.probe / (STEPS + 1)) * spacing
    local depth = state.displacement ~= nil and densityDepth(state.displacement, x, 0, z) or nil
    if (depth == nil or depth > PAINTED_RUT_DEPTH) and paintedRutMargin(state, x, z, true) > 0
        and moistureAt(x, z, job.fallback) >= PAINTED_WETNESS then
        job.probe = nil
        return false
    end
    job.probe = job.probe + 1
    return job.probe == (STEPS + 1) ^ 2
end

function LocalPuddleSystem:sampleRutTile(job, fallback, state)
    local i = job.sample
    local ix, iz = i % (STEPS + 1), math.floor(i / (STEPS + 1))
    local x, z = job.x + ix * TILE / STEPS, job.z + iz * TILE / STEPS
    local bank = terrainHeight(x, z)
    local floor = measureRutFloor(self, state, x, z, bank)
    local displaced = bank - floor > 0.005
    local fieldBank = false
    if job.field and not displaced and state.displacement ~= nil and isFieldAt(x, z) then
        -- Use world-space neighbors, including across tile boundaries.
        -- A bank can hide the surface even if this sample was never pressed.
        local spacing = TILE / STEPS
        fieldBank = (densityDepth(state.displacement, x - spacing, bank, z) or 0) >= MIN_DISPLACEMENT
            or (densityDepth(state.displacement, x + spacing, bank, z) or 0) >= MIN_DISPLACEMENT
            or (densityDepth(state.displacement, x, bank, z - spacing) or 0) >= MIN_DISPLACEMENT
            or (densityDepth(state.displacement, x, bank, z + spacing) or 0) >= MIN_DISPLACEMENT
    end
    local field = fieldBank or (job.field and displaced and isFieldAt(x, z))
    local p = {floor = floor, bank = bank, field = field, fieldBank = fieldBank}
    if not field then
        -- Clip along the measured gradients instead of spanning every
        -- qualifying vertex as a full-height patch.
        local depthMargin = bank - floor - PAINTED_RUT_DEPTH
        p.paintLimit = -depthMargin
        p.coverLimit = 0.012
        if #state.brushes == 0 then
            p.paintLimit = math.max(p.paintLimit, 0.012)
        elseif bank - floor > 0.005 then
            p.coverLimit = math.max(-0.05 * paintedRutMargin(state, x, z),
                0.05 * (PAINTED_WETNESS - moistureAt(x, z, fallback)))
            p.paintLimit = math.max(p.paintLimit, p.coverLimit)
        end
    end
    if (ix == 0 or ix == STEPS) and (iz == 0 or iz == STEPS) then
        local wetness = moistureAt(x, z, fallback)
        local proximity = job.field and not state.fieldEverywhere
            and self:getRutPuddleProximity(x, z, nil, job.raining) or 1
        local limit = state.displacement ~= nil
            and state.displacement.metersPerValue * state.displacement.neutral or 0.4
        local rainLevel = rutRainLevel(bank, job.field, wetness, limit, proximity)
        local pondLevel, mix
        if job.field and self:isActive() then pondLevel, mix = self:getRutShoreLevel(x, z) end
        -- Underlap the existing surface by a few millimeters. As the bank
        -- rises, rainwater in the rut can take over at its normal level.
        p.level = rainLevel
        if pondLevel ~= nil then
            local joined = math.min(bank - 0.005, pondLevel - 0.004)
            p.level = rainLevel + (joined - rainLevel) * mix
        end
        -- Leave a continuous dry end where the slope drains downhill.
        p.level = p.level - limit * rutDrainage(x, z)
    end
    if field or (p.coverLimit ~= nil and p.coverLimit < 0) then
        if bank - floor >= MIN_DISPLACEMENT and (field or p.paintLimit < 0) then job.hasRut = true end
        p.water = self:mapWaterHeightAt(x, z, bank)
        p.puddle = self:getRenderedPuddleLevelAt(x, z, floor)
    end
    job.points[iz] = job.points[iz] or {}
    job.points[iz][ix] = p
    job.sample = i + 1
end

local function rememberRut(self, state, key, tile, now)
    local visual, check = tile.visual, tile.cacheCheck
    if check ~= nil and not check.field and #visual.nodes > 0 then
        -- Keep a discovery hint even if the heavier contour has expired.
        state.paintedHistory = self:putWaterGeometry(state.paintedHistory, key,
            {cost = 1, data = {tx = tile.tx, tz = tile.tz}})
    end
    if visual == nil or visual.rising ~= nil or visual.dryStart ~= nil or check == nil or check.expires < now
        or check.terrainEditedAt ~= state.terrainEditedAt or (check.field and check.raining ~= state.raining)
        or check.generation ~= self.generation then return end
    local shapes, cost = {}, math.ceil(#tile.signature / 8) + 32
    for _, node in ipairs(visual.nodes) do
        if node.geometry == nil then return end
        shapes[#shapes + 1] = node.geometry
        cost = cost + #node.geometry.coordinates + #node.geometry.contour + 8
    end
    state.geometryCache = self:putWaterGeometry(state.geometryCache, key,
        {cost = cost, data = {shapes = shapes, check = check, signature = tile.signature,
            tx = tile.tx, tz = tile.tz, maxDryDepth = visual.maxDryDepth}})
end

local cornerSamples = {0, STEPS, (STEPS + 1) ^ 2 - 1, STEPS * (STEPS + 1)}

local function restoreRut(self, state, tile, x, z, field, now)
    if state.geometryCache == nil or state.geometryCache.count == 0 then return false end
    local key = tileKey(tile.tx, tile.tz)
    local slot = state.geometryCache.entries[key]
    if slot == nil then return false end
    -- The reservoir renderer can still be building the nearby source tiles.
    if slot.data.check.field and not field and state.fieldNear then return false end
    local cached = self:takeWaterGeometry(state.geometryCache, key)
    local check = cached.check
    if check.field ~= field or (check.field and check.raining ~= state.raining) or check.expires < now
        or check.generation ~= self.generation then return false end
    local job = {x = x, z = z, points = {}, field = field, raining = state.raining}
    local function sample(index)
        job.sample = index
        self:sampleRutTile(job, state.fallback, state)
        return job.points[math.floor(index / (STEPS + 1))][index % (STEPS + 1)]
    end
    for i, index in ipairs(cornerSamples) do
        if math.abs(sample(index).level - check.corners[i]) > 0.004 then return false end
    end
    for _, probe in pairs(check.probes) do
        local p, old = sample(probe.sample), probe.point
        if math.abs(p.floor - old.floor) > 0.004 or math.abs(p.bank - old.bank) > 0.004
            or p.field ~= old.field or p.water ~= old.water or p.puddle ~= old.puddle
            or math.abs((p.paintLimit or 0) - (old.paintLimit or 0)) > 0.004 then return false end
    end
    local entry = {nodes = {}, nearEffects = tile.near, frozen = false, maxDryDepth = cached.maxDryDepth}
    for _, geometry in ipairs(cached.shapes) do
        local shape = createPlaneShapeFrom2DContour("mudSystemRutWater", geometry.coordinates, false)
        if shape == nil or shape == 0 then
            self:deleteVisualCell(entry)
            return false
        end
        link(getRootNode(), shape)
        setTranslation(shape, geometry.x, geometry.y, geometry.z)
        setDirection(shape, 0, geometry.dy, geometry.dz, geometry.nx, geometry.ny, geometry.nz)
        local node = self:configureWaterShape(entry, shape, rutSurfaceDistance(entry, state.distance))
        if node.mirror ~= nil then setClipDistance(node.mirror, state.distance) end
        node.y, node.geometry, node.contour = geometry.y, geometry, geometry.contour
    end
    tile.visual, tile.signature, tile.cacheCheck = entry, cached.signature, check
    tile.retryAt = now + 750
    return true
end

function LocalPuddleSystem:getRutVisualAt(x, z)
    local state = self.rutWater
    local tile = state ~= nil and state.tiles[tileKey(math.floor(x / TILE), math.floor(z / TILE))] or nil
    return tile ~= nil and tile.visual or nil
end

local function queueCachedRuts(self, state, x, z)
    state.cacheQueue, state.cacheCursor = nil, 1
    if state.geometryCache == nil and state.paintedHistory == nil then return end
    local radius = state.distance + self.VISUAL_PREFETCH_METERS
    local queue, included = {}, {}
    local function add(cache)
        if cache == nil then return end
        for key, slot in pairs(cache.entries) do
            local tx, tz = slot.data.tx, slot.data.tz
            local d2 = ((tx + 0.5) * TILE - x) ^ 2 + ((tz + 0.5) * TILE - z) ^ 2
            if d2 <= radius ^ 2 and not included[key] and state.tiles[key] == nil then
                queue[#queue + 1] = {key = key, tx = tx, tz = tz, distance = d2}
                included[key] = true
            end
        end
    end
    add(state.geometryCache)
    add(state.paintedHistory)
    table.sort(queue, function(a, b) return a.distance < b.distance end)
    state.cacheQueue = queue
end

function LocalPuddleSystem:updateRutWater(x, z, startupPreview)
    if not self:hasRutWaterEnabled() or g_terrainNode == nil then return end
    local mission = g_currentMission
    local now = g_time or 0
    local state = self.rutWater
    if state == nil then
        local conflicts = WaterModsConflictDialog ~= nil and WaterModsConflictDialog:detect() or nil
        state = {tiles = {}, count = 0, cursor = 1, pruneAt = now, weatherAt = now,
            external = conflicts ~= nil and #conflicts.RutFlow > 0,
            displacement = readDisplacement(mission), reportAt = now + 20000, rayHits = 0, densityHits = 0,
            wheels = {}, wheelTiles = {}, rising = {}, brushes = self.rutWaterEnabled and readRutBrushes(g_terrainNode) or {},
            brushEnabled = self.rutWaterEnabled, fieldEnabled = self.fieldRutWaterEnabled,
            fieldMode = self.fieldRutMode, fieldRadius = self.fieldRutRadius,
            fieldEverywhere = self.fieldRutWaterEnabled and self.fieldRutMode == 2}
        if raycastClosest ~= nil and CollisionFlag ~= nil then state.rayMask = CollisionFlag.TERRAIN_DISPLACEMENT end
        self.rutWater = state
    end
    state.focusX, state.focusZ = x, z
    local allowDirt = MudPhysics == nil or MudPhysics.useDIRTBrushes ~= false
    if state.allowDirt ~= allowDirt or state.brushRevision ~= self.waterGeometryRevision then
        state.allowDirt, state.brushRevision = allowDirt, self.waterGeometryRevision
        state.emptyBrushChunks, state.prefetchProbe, state.prefetchX = {}, nil, nil
    end
    local puddlesActive = self:isActive()
    state.fieldNear = state.fieldEnabled and not state.fieldEverywhere and puddlesActive
    state.shoreFlow = puddlesActive and self.visuals ~= nil
    if state.external or (state.rayMask == nil and state.displacement == nil) then return end
    if mission.rutFlow ~= nil or mission.waterInDeepTireTracks ~= nil then
        if state.count > 0 or state.geometryCache ~= nil then self:clearRutWater() end
        return
    end
    if now >= state.weatherAt then
        local previous = state.raining
        state.fallback, state.raining, state.frozen, state.rainScale = getWeatherWater(self.waterFreezingEnabled)
        state.weatherAt = now + 250
        if previous ~= state.raining then
            state.cursor, state.pruneAt = 1, now
            state.prefetchCursor, state.prefetchTile, state.prefetchAt = 1, nil, nil
            state.prefetchProbe = nil
            -- Do not publish a partial tile built using the old reach.
            state.job, state.backgroundJob = nil, nil
            local rainEnded = previous == true and not state.raining
            local dryingTiles = {}
            for _, tile in pairs(state.tiles) do
                tile.retryAt = now
                local entry = tile.visual
                if rainEnded and entry ~= nil and tile.cacheCheck ~= nil and tile.cacheCheck.raining then
                    entry.dryStart = entry.dryOffset or rutRiseOffset(entry.rising)
                    entry.dryOffset, entry.rising = entry.dryStart, nil
                    state.rising[tile] = nil
                    dryingTiles[#dryingTiles + 1] = tile
                end
            end
            state.drying = #dryingTiles > 0 and {tiles = dryingTiles, cursor = 1, time = now, drop = 0} or nil
            if Logging ~= nil then
                Logging.info("[LocalPuddles] Rut water source: %s rain=%.4f",
                    state.raining and "rain and puddles" or "puddles", state.rainScale)
            end
        end
    end
    local fallback = state.fallback
    if state.frozen then
        if state.count > 0 or state.geometryCache ~= nil then self:clearRutWater() end
        return
    end
    local wasDrying = state.drying ~= nil
    updateDryingRuts(self, state, now)
    if state.fieldEverywhere and not state.raining and #state.brushes == 0 then
        if wasDrying and state.drying == nil then self:clearRutWater() end
        return
    end
    if scanOffsets == nil then scanOffsets = buildOffsets(SCAN_RADIUS / TILE) end
    recordWheelTiles(self, state, self:getWaterVehicle(), now)
    local distance = self:getVisualDistance()
    local chunkX, chunkZ = math.floor(x / PREFETCH_CHUNK), math.floor(z / PREFETCH_CHUNK)
    local rangeReduced = state.distance ~= nil and distance < state.distance
    if state.distance ~= distance then
        state.distance, state.pruneAt, state.prefetchX = distance, now, nil
        state.prune = nil
        for _, tile in pairs(state.tiles) do
            if tile.visual ~= nil then
                local surfaceDistance = rutSurfaceDistance(tile.visual, distance)
                for _, node in ipairs(tile.visual.nodes) do
                    setClipDistance(node.shape, surfaceDistance)
                    if node.mirror ~= nil then setClipDistance(node.mirror, distance) end
                end
            end
        end
    end
    if state.prefetchX == nil or math.abs(state.prefetchX - chunkX) >= PREFETCH_MOVE_CHUNKS
        or math.abs(state.prefetchZ - chunkZ) >= PREFETCH_MOVE_CHUNKS then
        state.prefetchX, state.prefetchZ = chunkX, chunkZ
        state.prefetchCursor, state.prefetchTile, state.prefetchAt = 1, nil, nil
        state.prefetchProbe = nil
        queueCachedRuts(self, state, x, z)
        if state.cacheQueue ~= nil and #state.cacheQueue > 0 and state.job ~= nil and not state.job.wheelPriority then
            state.job = nil
        end
    end
    local tx, tz = math.floor(x / TILE), math.floor(z / TILE)
    if state.tx == nil or math.abs(state.tx - tx) >= 4 or math.abs(state.tz - tz) >= 4 then
        state.tx, state.tz, state.cursor = tx, tz, 1
    end
    if state.prune ~= nil and (x - state.prune.x) ^ 2 + (z - state.prune.z) ^ 2 > SCAN_RADIUS ^ 2 then
        state.prune, state.pruneAt = nil, now
    end
    if state.prune == nil and now >= state.pruneAt then
        state.pruneAt = now + 1500
        state.far = nil
        local loadRadius = distance + self.VISUAL_PREFETCH_METERS
        local retainRadius = loadRadius + self.VISUAL_RETENTION_METERS
        local residentRadius = retainRadius
        if not startupPreview and not rangeReduced then residentRadius = residentRadius + self.VISUAL_RESIDENT_METERS end
        -- Reclaim expired negative results in batches so distant discovery
        -- cannot fill the slots needed by the wheel and near-camera queues.
        local evictEmpty = math.max(0, state.count - (MAX_TILES - 2 * PREFETCH_TILE_RESERVE))
        if state.count < MAX_TILES - PREFETCH_TILE_RESERVE then evictEmpty = 0 end
        state.prune = {key = next(state.tiles), x = x, z = z, loadRadius = loadRadius,
            retainRadius = retainRadius, residentRadius = residentRadius, evictEmpty = evictEmpty}
    end
    local prune = state.prune
    if prune ~= nil and not self:waterBudgetSpent() then
        local stop = self:waterDeadline(0.0004)
        local processed = 0
        while prune.key ~= nil do
            local key, tile = prune.key, state.tiles[prune.key]
            prune.key = next(state.tiles, key)
            local d2 = ((tile.tx + 0.5) * TILE - prune.x) ^ 2 + ((tile.tz + 0.5) * TILE - prune.z) ^ 2
            local emptyPressure = prune.evictEmpty > 0 and d2 > (2 * SCAN_RADIUS) ^ 2
                and now >= tile.retryAt
            local limit = tile.visual ~= nil and prune.residentRadius or prune.retainRadius
            if d2 > limit ^ 2 or (tile.visual == nil and (emptyPressure or now - tile.retryAt > 15000) and not tile.queued
                and (state.job == nil or state.job.tile ~= tile)
                and (state.backgroundJob == nil or state.backgroundJob.tile ~= tile)) then
                if tile.visual ~= nil then
                    if not startupPreview then rememberRut(self, state, key, tile, now) end
                    self:deleteVisualCell(tile.visual)
                end
                if tile.visual == nil and emptyPressure then prune.evictEmpty = prune.evictEmpty - 1 end
                state.rising[tile] = nil
                if tile.queued then
                    for i, pending in ipairs(state.wheelTiles) do
                        if pending == tile then table.remove(state.wheelTiles, i); break end
                    end
                end
                if state.job ~= nil and state.job.tile == tile then state.job = nil end
                if state.backgroundJob ~= nil and state.backgroundJob.tile == tile then state.backgroundJob = nil end
                tile.visual = nil
                state.tiles[key], state.count = nil, state.count - 1
            elseif tile.visual ~= nil then
                tile.parked = d2 > prune.loadRadius ^ 2
                tile.near = d2 <= WAVES_RADIUS ^ 2
                if not tile.parked or tile.visual.nearEffects ~= tile.near then
                    self:refreshRutVisual(tile.visual, tile.near)
                end
                if d2 > SCAN_RADIUS ^ 2 and not tile.parked and tile.retryAt <= now
                    and (state.far == nil or tile.retryAt < state.far.retryAt) then
                    state.far = tile
                end
            end
            processed = processed + 1
            if stop ~= nil and (processed >= 512 or getTimeSec() >= stop) then break end
        end
        if prune.key == nil then state.prune = nil end
    end
    local ready = state.wheelTiles[1]
    local wheelWork = (ready ~= nil and now >= ready.sampleAt)
        or (state.job ~= nil and state.job.wheelPriority)
    -- Give new tracks priority. Do not burn the entire background slice
    -- repeatedly walking a sleeping queue when the camera is stationary.
    if not wheelWork and state.job == nil and state.backgroundJob == nil and state.far == nil
        and state.cacheQueue == nil and now < (state.prefetchAt or 0)
        and now < (state.nextNearScan or 0) then
        updateRutRise(self, state, now)
        return
    end
    if not wheelWork and self:waterBudgetSpent() then
        updateRutRise(self, state, now)
        return
    end
    local deadline = self:waterDeadline(wheelWork and 0.0015 or 0.00055)
    if state.displacement ~= nil then state.displacement.framePixels = {} end
    local completed, flatChecks = 0, 0
    -- A qualifying tile can now spend a work unit on both discovery and
    -- detailed sampling. Keep the clockless fallback useful for callers.
    for _ = 1, wheelWork and 350 or 260 do
        local wheelIndex
        if state.job == nil or not state.job.wheelPriority then wheelIndex = readyWheelTile(state, now) end
        local wheelReady = wheelIndex ~= nil
        if wheelReady and state.job ~= nil and not state.job.wheelPriority then
            state.backgroundJob, state.job = state.job, nil
        end
        local job = state.job
        local cached = not startupPreview and state.cacheQueue ~= nil and state.cacheQueue[state.cacheCursor] or nil
        if job == nil and not wheelReady and cached == nil then
            state.job, state.backgroundJob = state.backgroundJob, nil
            job = state.job
        end
        if job == nil then
            local tile, wheelPriority, cachePriority
            if wheelReady then
                tile = table.remove(state.wheelTiles, wheelIndex)
                tile.queued, tile.freshPass, wheelPriority = nil, nil, true
                if state.backgroundJob ~= nil and state.backgroundJob.tile == tile then state.backgroundJob = nil end
            else
                if cached ~= nil then
                    state.cacheCursor = state.cacheCursor + 1
                    if (state.geometryCache ~= nil and state.geometryCache.entries[cached.key] ~= nil)
                        or (state.paintedHistory ~= nil and state.paintedHistory.entries[cached.key] ~= nil) then
                        tile = getTile(state, cached.tx, cached.tz)
                        cachePriority = tile ~= nil
                    end
                end
                if tile == nil then tile, state.far = state.far, nil end
            end
            if tile == nil then
                local offset = scanOffsets[state.cursor]
                if not startupPreview
                    and (offset == nil or (state.cursor > 8 and state.cursor % 4 == 0 and not state.prefetchTurn)) then
                    tile = nextPrefetchTile(self, state, now, deadline)
                    state.prefetchTurn = true
                    if offset == nil then
                        state.cursor = 1
                        state.nextNearScan = now + 100
                    end
                elseif offset ~= nil then
                    state.prefetchTurn = false
                    state.cursor = state.cursor + 1
                    tile = getTile(state, state.tx + offset.x, state.tz + offset.z)
                else
                    state.cursor = 1
                    break
                end
            end
            if tile ~= nil and state.tiles[tileKey(tile.tx, tile.tz)] == tile
                and (wheelPriority or (not tile.queued and now >= tile.retryAt)) then
                local x0, z0 = tile.tx * TILE, tile.tz * TILE
                tile.near = (x0 + TILE / 2 - x) ^ 2 + (z0 + TILE / 2 - z) ^ 2 <= WAVES_RADIUS ^ 2
                local field = (state.fieldEverywhere and state.raining) or (state.fieldNear
                    and self:getRutPuddleProximity(x0 + TILE / 2, z0 + TILE / 2, TILE * 0.71, state.raining) > 0)
                field = field and (isFieldAt(tile.wheelX or x0 + TILE / 2, tile.wheelZ or z0 + TILE / 2)
                    or hasFieldGround(x0, z0, TILE))
                if tile.visual == nil and not startupPreview and not wheelPriority
                    and restoreRut(self, state, tile, x0, z0, field, now) then
                    completed = completed + 1
                    if completed >= (wheelWork and 3 or 2) then break end
                elseif (not cachePriority or field or not state.fieldNear or state.geometryCache == nil
                        or state.geometryCache.entries[tileKey(tile.tx, tile.tz)] == nil)
                    and (field or #state.brushes > 0) then
                    if wheelPriority and state.geometryCache ~= nil then
                        self:takeWaterGeometry(state.geometryCache, tileKey(tile.tx, tile.tz))
                    end
                    state.job = {tile = tile, x = x0, z = z0, sample = 0, points = {}, fallback = fallback,
                        wheelPriority = wheelPriority, raining = state.raining, field = field}
                    state.job.checkFlat = true
                    state.job.checkPaint = not field and not cachePriority and tile.visual == nil
                elseif not cachePriority then
                    tile.retryAt = now + 500
                    self:finishRutTile(state, tile, {})
                end
            end
        elseif job.checkFlat then
            job.flat = flatRutTile(state.displacement, job, deadline)
            if job.flat == nil then break end
            job.checkFlat = nil
            if not job.flat and job.checkPaint
                and not hasPaintedRutAtProbe(state, job.tile, job.x, job.z, job.fallback) then
                job.probe = 0
            end
        elseif job.probe ~= nil then
            if stepPaintedRutProbe(state, job) then
                job.tile.retryAt = now + 500
                self:finishRutTile(state, job.tile, {})
                state.job = nil
            end
        else
            local complete
            if job.flat then
                complete = true
            elseif job.apron ~= nil then
                complete = sampleRutApron(self, state, job)
            else
                self:sampleRutTile(job, job.fallback, state)
                if job.sample == RUT_SAMPLES then
                    if job.hasRut then
                        job.apron, job.apronSample = {[0] = {}, {}, {}, {}}, 0
                    else
                        complete = true
                    end
                end
            end
            if complete then
                local changed = self:finishRutTile(state, job.tile, job)
                local recent = job.tile.drivenAt ~= nil and now - job.tile.drivenAt < 5000
                local d2 = (job.x + TILE / 2 - x) ^ 2 + (job.z + TILE / 2 - z) ^ 2
                local visibleNearby = job.tile.visual ~= nil and d2 <= (2 * SCAN_RADIUS) ^ 2
                job.tile.retryAt = now + (recent and 350 or (job.flat and not job.field and 500)
                    or (visibleNearby and 2500 or 6000))
                state.job = nil
                local tile = job.tile
                if tile.visual == nil and not job.wheelPriority and state.paintedHistory ~= nil then
                    self:takeWaterGeometry(state.paintedHistory, tileKey(tile.tx, tile.tz))
                end
                if job.wheelPriority and not tile.queued then
                    local attempt = (tile.wheelAttempt or 0) + 1
                    local delay = WHEEL_RETRY_DELAYS_MS[attempt]
                    -- A first wet fragment may precede the rest of the track.
                    if delay ~= nil and (attempt <= 3 or changed or tile.visual == nil) then
                        tile.wheelAttempt = attempt
                        enqueueRutTile(state, tile, now + delay)
                    end
                end
                if job.flat and not job.field and not job.wheelPriority then
                    -- Empty painted probes used to consume 81 work units.
                    flatChecks = flatChecks + 1
                    if flatChecks >= 8 then break end
                else
                    completed = completed + 1
                    if completed >= (wheelWork and 3 or 2) then break end
                end
            end
        end
        if deadline ~= nil and getTimeSec() >= deadline then break end
    end
    if state.displacement ~= nil then
        state.displacement.framePixels, state.displacement.depthRows = nil, nil
    end
    if state.cacheQueue ~= nil and state.cacheQueue[state.cacheCursor] == nil then state.cacheQueue = nil end
    updateRutRise(self, state, now)
    if state.reportAt ~= nil and now >= state.reportAt and Logging ~= nil then
        Logging.info("[LocalPuddles] Rut probes: ray=%d density=%d densityLayer=%s mesh=%s wetness=%.2f",
            state.rayHits, state.densityHits, tostring(state.displacement ~= nil), tostring(state.reported == true), fallback)
        state.reportAt = nil
    end
end
