-- Terrain-clipped horizontal contours; a puddle never tilts with a hillside.
LocalPuddleSystem.visualDistance = 160
LocalPuddleSystem.MAX_VISUAL_CELLS = 20000
LocalPuddleSystem.VISUAL_PREFETCH_METERS = 48
LocalPuddleSystem.VISUAL_RETENTION_METERS = 24
LocalPuddleSystem.VISUAL_RESIDENT_METERS = 80
LocalPuddleSystem.SHORE_TERRAIN_PADDING = 0.50
local renderShorePadding = 0.08
-- Leave a small margin under shallow banks and field ridges.
local visualSinkMeters = 0.04
LocalPuddleSystem.VISUAL_SAMPLE_METERS = 1
LocalPuddleSystem.MAP_WATER_SAMPLES_PER_FRAME = 32
LocalPuddleSystem.NEAR_EFFECTS_METERS = 64
LocalPuddleSystem.MIN_VISIBLE_PATCH_AREA = 4
LocalPuddleSystem.MIN_VISIBLE_PATCH_WIDTH = 0.6
local puddleModDirectory = g_currentModDirectory or ""
local SESSION_CACHE_MAX_TILES = 512
local SESSION_CACHE_MAX_COORDINATES = 65536
local FOAM_INTERVAL_MS = 65
local MAX_FOAM_WHEELS = 8

-- Cache only Lua geometry. Engine nodes, mirrors and simulation bindings
-- still leave the scene as soon as their tile is unloaded.
function LocalPuddleSystem:putWaterGeometry(cache, key, geometry)
    if geometry.cost > SESSION_CACHE_MAX_COORDINATES then return cache end
    cache = cache or {entries = {}, count = 0, cost = 0}
    self:takeWaterGeometry(cache, key)
    while cache.count >= SESSION_CACHE_MAX_TILES or cache.cost + geometry.cost > SESSION_CACHE_MAX_COORDINATES do
        self:takeWaterGeometry(cache, cache.first.key)
    end
    geometry.key = key
    geometry.previous = cache.last
    if cache.last ~= nil then cache.last.next = geometry else cache.first = geometry end
    cache.last, cache.entries[key] = geometry, geometry
    cache.count = cache.count + 1
    cache.cost = cache.cost + geometry.cost
    return cache
end

function LocalPuddleSystem:takeWaterGeometry(cache, key)
    if cache == nil then return nil end
    local geometry = cache.entries[key]
    if geometry ~= nil then
        cache.entries[key] = nil
        if geometry.previous ~= nil then geometry.previous.next = geometry.next else cache.first = geometry.next end
        if geometry.next ~= nil then geometry.next.previous = geometry.previous else cache.last = geometry.previous end
        cache.count = cache.count - 1
        cache.cost = cache.cost - geometry.cost
        return geometry.data
    end
end

function LocalPuddleSystem:invalidateWaterGeometry()
    self.puddleGeometryCache = nil
    self.visualRefreshJob = nil
    self.visualRefreshAt = 0
    self.visualQueue, self.visualSampling = nil, nil
    self.waterGeometryRevision = (self.waterGeometryRevision or 0) + 1
    if self.rutWater ~= nil then
        self.rutWater.geometryCache, self.rutWater.cacheQueue = nil, nil
        self.rutWater.job, self.rutWater.backgroundJob = nil, nil
        self.rutWater.terrainEditedAt = g_time or 0
    end
end

local function updateStaticWaterWindow(node, sws)
    if sws == nil or sws.waterSimPos == nil or sws.sizeX == nil or sws.sizeZ == nil
        or ShallowWaterSimulation == nil then return false end
    local x, z = sws.waterSimPos[1] - sws.sizeX / 2, sws.waterSimPos[2] - sws.sizeZ / 2
    if node.windowX ~= x or node.windowZ ~= z or node.windowWidth ~= sws.sizeX
        or node.windowDepth ~= sws.sizeZ then
        setShaderParameter(node.shape, ShallowWaterSimulation.SHADER_PARAMETER_NAME,
            x, z, sws.sizeX, sws.sizeZ, false)
        node.windowX, node.windowZ, node.windowWidth, node.windowDepth = x, z, sws.sizeX, sws.sizeZ
    end
    return true
end

function LocalPuddleSystem:getVisualLayer()
    return self._visualLayer or self.layer
end

function LocalPuddleSystem:visualFloorAt(index)
    local cell = self:getVisualLayer().cells[index]
    return cell.terrainMinimum or cell.surfaceHeight or cell.height
end

function LocalPuddleSystem:getWaterVehicle()
    if g_localPlayer ~= nil and g_localPlayer.getCurrentVehicle ~= nil then
        return g_localPlayer:getCurrentVehicle()
    end
    return g_currentMission and g_currentMission.controlledVehicle
end

function LocalPuddleSystem:getVisualFocus(camera)
    local mission = g_currentMission
    local vehicle = self:getWaterVehicle()
    local player = g_localPlayer or (mission ~= nil and mission.player or nil)
    if vehicle == nil and player ~= nil and player.getPosition ~= nil then
        local x, y, z = player:getPosition()
        if x ~= nil and z ~= nil then return x, y, z, player end
    end
    local node = vehicle ~= nil and vehicle.rootNode or (player ~= nil and player.rootNode or nil)
    if node == nil or node == 0 then node = camera end
    local x, y, z = getWorldTranslation(node)
    return x, y, z, node
end

function LocalPuddleSystem:getVisualDistance()
    return math.max(80, math.min(400, tonumber(self.visualDistance) or 160))
end

function LocalPuddleSystem:onVisualSettingsChanged()
    self.visualRefreshAt = 0
    self.visualRefreshJob = nil
    self.visualQueue, self.visualSampling = nil, nil
    local distance = self:getVisualDistance()
    if self.appliedVisualDistance ~= nil and distance < self.appliedVisualDistance then
        self.visualRangeReduced = true
    end
    for _, entry in pairs(self.visuals or {}) do
        for _, node in ipairs(entry.nodes) do
            setClipDistance(node.shape, distance)
            if node.mirror ~= nil then setClipDistance(node.mirror, distance) end
        end
    end
    self.appliedVisualDistance = distance
end

function LocalPuddleSystem:visualBasinAt(index)
    local basins, basinAt = self._visualBasins or self.basins, self._visualBasinAt or self.basinAt
    local basin = basins[basinAt[index]]
    local draining = self:getDrainingSurface(index)
    if draining ~= nil and draining.level > self:visualFloorAt(index)
        and (basin == nil or basin.volume <= 0 or draining.level > basin.level) then return draining end
    if basin ~= nil and basin.volume > 0 then return basin end
    -- Continue the horizontal surface under dry shore cells too, so a rut
    -- cannot reveal a geometry edge on the hydrology grid boundary.
    local n = self:getVisualLayer().gridSize
    local x, z = (index - 1) % n, math.floor((index - 1) / n)
    local best
    for dz = -1, 1 do for dx = -1, 1 do
        if x + dx >= 0 and x + dx < n and z + dz >= 0 and z + dz < n then
            local other = basins[basinAt[(z + dz) * n + x + dx + 1]]
            if other ~= nil and other.volume > 0 and other.level - visualSinkMeters + self.SHORE_TERRAIN_PADDING > self:visualFloorAt(index)
                and (best == nil or other.level > best.level) then best = other end
        end
    end end
    return best
end

function LocalPuddleSystem:loadIceMaterial()
    if self.iceHolder ~= nil or loadI3DFile == nil then return end
    -- Keep a hidden original carrier alive for the shared material lifetime.
    local root = loadI3DFile(puddleModDirectory .. "assets/puddleIce.i3d", false, false, false)
    if root ~= nil and root ~= 0 then
        self.iceHolder = root
        setVisibility(root, false)
        local shape = getChildAt(root, 0)
        if shape ~= nil and shape ~= 0 then self.iceMaterial = getMaterial(shape, 0) end
    end
end

local function pointKey(x, z)
    return string.format("%d:%d", math.floor(x * 10000 + 0.5), math.floor(z * 10000 + 0.5))
end

local function footprintMetrics(poly)
    local twiceArea, perimeter = 0, 0
    for k = 1, #poly, 2 do
        local j = k + 2
        if j > #poly then j = 1 end
        twiceArea = twiceArea + poly[k] * poly[j + 1] - poly[j] * poly[k + 1]
        perimeter = perimeter + math.sqrt((poly[k] - poly[j]) ^ 2 + (poly[k + 1] - poly[j + 1]) ^ 2)
    end
    return math.abs(twiceArea) * 0.5, math.abs(twiceArea) / math.max(perimeter, 0.000001)
end

local function containsPoint(poly, x, z)
    local inside = false
    for k = 1, #poly, 2 do
        local j = k + 2
        if j > #poly then j = 1 end
        local ax, az, bx, bz = poly[k], poly[k + 1], poly[j], poly[j + 1]
        if math.abs((x - ax) * (bz - az) - (z - az) * (bx - ax)) < 0.000001
            and x >= math.min(ax, bx) - 0.000001 and x <= math.max(ax, bx) + 0.000001
            and z >= math.min(az, bz) - 0.000001 and z <= math.max(az, bz) + 0.000001 then return true end
        if (az > z) ~= (bz > z) and x < ax + (z - az) * (bx - ax) / (bz - az) then inside = not inside end
    end
    return inside
end

-- A tile boundary is not a bank. If it crosses visible water, another tile
-- must continue that exact surface; otherwise the plane ends above the ground.
function LocalPuddleSystem:hasExposedTileCut(poly, cache, level, index)
    if index == nil then return false end
    local n = self:getVisualLayer().gridSize
    local ix, iz = (index - 1) % n, math.floor((index - 1) / n)
    local function unsafe(side, a, b)
        local dx = side == 1 and -1 or (side == 2 and 1 or 0)
        local dz = side == 3 and -1 or (side == 4 and 1 or 0)
        -- The outer map border is not an internal shoreline seam.
        if ix + dx < 0 or ix + dx >= n or iz + dz < 0 or iz + dz >= n then return false end
        local other = self:visualBasinAt((iz + dz) * n + ix + dx + 1)
        if other ~= nil and math.abs(other.level - visualSinkMeters - level) <= 0.004 then return false end
        -- Check every cached terrain vertex on the boundary segment, plus its
        -- endpoints. Its piecewise-linear minimum occurs at one of these points.
        local lo = math.max(0, math.min(a, b) / cache.size * cache.steps)
        local hi = math.min(cache.steps, math.max(a, b) / cache.size * cache.steps)
        local function height(at)
            local k = math.min(cache.steps - 1, math.floor(at))
            local t = at - k
            if side == 1 or side == 2 then
                local x = side == 1 and 0 or cache.steps
                return cache.heights[k][x] * (1 - t) + cache.heights[k + 1][x] * t
            end
            local z = side == 3 and 0 or cache.steps
            return cache.heights[z][k] * (1 - t) + cache.heights[z][k + 1] * t
        end
        if height(lo) < level - 0.005 or height(hi) < level - 0.005 then return true end
        for at = math.ceil(lo), math.floor(hi) do
            if height(at) < level - 0.005 then return true end
        end
        return false
    end
    for k = 1, #poly, 2 do
        local j = k + 2
        if j > #poly then j = 1 end
        local x1, z1, x2, z2 = poly[k], poly[k + 1], poly[j], poly[j + 1]
        if math.abs(x1 - x2) + math.abs(z1 - z2) > 0.00001 then
            if math.abs(x1 - cache.x) < 0.00001 and math.abs(x2 - cache.x) < 0.00001
                and unsafe(1, z1 - cache.z, z2 - cache.z) then return true end
            if math.abs(x1 - cache.x - cache.size) < 0.00001 and math.abs(x2 - cache.x - cache.size) < 0.00001
                and unsafe(2, z1 - cache.z, z2 - cache.z) then return true end
            if math.abs(z1 - cache.z) < 0.00001 and math.abs(z2 - cache.z) < 0.00001
                and unsafe(3, x1 - cache.x, x2 - cache.x) then return true end
            if math.abs(z1 - cache.z - cache.size) < 0.00001 and math.abs(z2 - cache.z - cache.size) < 0.00001
                and unsafe(4, x1 - cache.x, x2 - cache.x) then return true end
        end
    end
    return false
end

-- A small shore tile can be part of a large pool. Preserve it when its actual
-- wet edge leads into a broader submerged neighbor, not just padded terrain.
function LocalPuddleSystem:hasVisibleShoreContinuation(poly, cache, level, index, heightAt)
    if index == nil then return false end
    local layer = self:getVisualLayer()
    local n, steps = layer.gridSize, cache.steps
    local ix, iz = (index - 1) % n, math.floor((index - 1) / n)
    local spacing = cache.size / steps
    cache.neighborHeights = cache.neighborHeights or {}
    local function connects(side, along)
        local dx = side == 1 and -1 or (side == 2 and 1 or 0)
        local dz = side == 3 and -1 or (side == 4 and 1 or 0)
        if ix + dx < 0 or ix + dx >= n or iz + dz < 0 or iz + dz >= n then return false end
        local otherIndex = (iz + dz) * n + ix + dx + 1
        local basin = self:visualBasinAt(otherIndex)
        if basin == nil or math.abs(basin.level - visualSinkMeters - level) > 0.01
            or self:visualFloorAt(otherIndex) >= level - 0.01 then return false end
        local middle = steps >= 2 and math.max(1, math.min(steps - 1, math.floor(along / spacing + 0.5))) or 0.5
        local offset = steps >= 2 and 1 or 0.5
        local values = cache.neighborHeights[side] or {}
        cache.neighborHeights[side] = values
        for k = -1, 1 do
            local at = middle + k * offset
            local height = values[at]
            if height == nil then
                local x = side <= 2 and (side == 1 and cache.x - spacing or cache.x + cache.size + spacing) or cache.x + at * spacing
                local z = side >= 3 and (side == 3 and cache.z - spacing or cache.z + cache.size + spacing) or cache.z + at * spacing
                height = heightAt(x, z)
                values[at] = height
            end
            if height >= level - 0.005 then return false end
        end
        return true
    end
    for k = 1, #poly, 2 do
        local j = k + 2
        if j > #poly then j = 1 end
        local x1, z1, x2, z2 = poly[k], poly[k + 1], poly[j], poly[j + 1]
        if math.abs(x1 - cache.x) < 0.00001 and math.abs(x2 - cache.x) < 0.00001
            and connects(1, (z1 + z2) / 2 - cache.z) then return true end
        if math.abs(x1 - cache.x - cache.size) < 0.00001 and math.abs(x2 - cache.x - cache.size) < 0.00001
            and connects(2, (z1 + z2) / 2 - cache.z) then return true end
        if math.abs(z1 - cache.z) < 0.00001 and math.abs(z2 - cache.z) < 0.00001
            and connects(3, (x1 + x2) / 2 - cache.x) then return true end
        if math.abs(z1 - cache.z - cache.size) < 0.00001 and math.abs(z2 - cache.z - cache.size) < 0.00001
            and connects(4, (x1 + x2) / 2 - cache.x) then return true end
    end
    return false
end

-- Clip a terrain triangle at the horizontal water elevation. Cancel shared
-- triangle edges, then trace the remaining boundary (including concavities).
function LocalPuddleSystem:terrainContours(x0, z0, size, level, heightAt, cached, waterAt, shorePadding, cellIndex, half, visibleShore)
    local meters = cached ~= nil and cached.sampleMeters or self.VISUAL_SAMPLE_METERS
    local steps = math.min(16, math.max(1, math.ceil(size / meters)))
    local shoreLevel = level + (shorePadding or 0)
    local spacing = size / steps
    local heights, edges = nil, {}
    if cached ~= nil and cached.x == x0 and cached.z == z0 and cached.size == size and cached.steps == steps then
        heights = cached.heights
    else
        heights = {}
        for z = 0, steps do
            heights[z] = {}
            for x = 0, steps do heights[z][x] = heightAt(x0 + x * spacing, z0 + z * spacing) end
        end
        cached = {x = x0, z = z0, size = size, steps = steps, heights = heights}
    end
    if waterAt ~= nil and cached.water == nil then
        cached.water = {}
        for z = 0, steps do
            cached.water[z] = {}
            for x = 0, steps do
                cached.water[z][x] = waterAt(x0 + x * spacing, z0 + z * spacing, heights[z][x]) or false
            end
        end
    end
    local excludedByMapWater = false
    local function point(x, z)
        local height = heights[z][x]
        local water = waterAt ~= nil and cached.water[z][x] or false
        if water and height < level and (water - height > self.MAP_WATER_DEPTH_TOLERANCE + 0.000001
            or level <= water + 0.002) then excludedByMapWater = true end
        return {x0 + x * spacing, z0 + z * spacing, shoreLevel - height,
            water and height + self.MAP_WATER_DEPTH_TOLERANCE + 0.000001 - water or 1,
            water and level - water - 0.002 or 1}
    end
    local function triangle(a, b, c)
        -- Intersect with terrain, exposed-water depth, and native water level.
        -- Buried planes do not mask dry land; shallow films allow a higher puddle.
        local output = {a, b, c}
        for axis = 3, waterAt ~= nil and 5 or 3 do
            local input = output
            output = {}
            local previous = input[#input]
            for _, current in ipairs(input) do
                local wasInside, inside = previous[axis] > 0, current[axis] > 0
                if wasInside ~= inside then
                    local alpha = previous[axis] / (previous[axis] - current[axis])
                    local intersection = {}
                    for k = 1, 5 do intersection[k] = previous[k] + alpha * (current[k] - previous[k]) end
                    output[#output + 1] = intersection
                end
                if inside then output[#output + 1] = current end
                previous = current
            end
            if #output < 3 then return end
        end
        if #output < 3 then return end
        for i, a in ipairs(output) do
            local b = output[i % #output + 1]
            local ka, kb = pointKey(a[1], a[2]), pointKey(b[1], b[2])
            if ka ~= kb then
                local key = ka < kb and ka .. "/" .. kb or kb .. "/" .. ka
                if edges[key] ~= nil then edges[key] = nil
                else edges[key] = {a = a, b = b, ka = ka, kb = kb} end
            end
        end
    end
    for z = 0, steps - 1 do
        for x = 0, steps - 1 do
            local a, b = point(x, z), point(x + 1, z)
            local c, d = point(x + 1, z + 1), point(x, z + 1)
            if half == nil or (half == 1 and x >= z) or (half == 2 and x < z) then triangle(a, b, c) end
            if half == nil or (half == 1 and x > z) or (half == 2 and x <= z) then
                triangle(a, c, d)
            end
        end
    end
    local from, contours, waterHole = {}, {}, false
    for key, edge in pairs(edges) do
        from[edge.ka] = from[edge.ka] or {}
        from[edge.ka][#from[edge.ka] + 1] = key
    end
    for key, start in pairs(edges) do
        if not start.used then
            local edge, contour, area, count = start, {}, 0, 0
            repeat
                edge.used = true
                contour[#contour + 1], contour[#contour + 2] = edge.a[1], edge.a[2]
                area = area + edge.a[1] * edge.b[2] - edge.b[1] * edge.a[2]
                count = count + 1
                local nextEdge = nil
                for _, candidate in ipairs(from[edge.kb] or {}) do
                    if not edges[candidate].used then nextEdge = edges[candidate]; break end
                end
                if edge.kb == start.ka then
                    -- Holes remain occluded by terrain; do not create a second
                    -- reversed plane over each dry island.
                    if #contour >= 6 and area > 0.01 then contours[#contours + 1] = contour end
                    -- Native contour meshes cannot encode polygon holes. Never
                    -- fill a closed native-water island back in with our surface.
                    if (excludedByMapWater or cached.masked) and #contour >= 6 and area < -0.01 then
                        waterHole = true
                    end
                    break
                end
                edge = nextEdge
            until edge == nil or count > 4096
        end
    end
    cached.nativeClipped = excludedByMapWater
    if waterHole then return {}, cached end
    if visibleShore or ((shorePadding or 0) > 0 and #contours > 0) then
        -- Padding is buried reserve, not evidence that a visible puddle exists.
        -- Classify the true wet footprint from the same cached samples first.
        local wet = visibleShore and contours
            or self:terrainContours(x0, z0, size, level, heightAt, cached, waterAt, 0)
        local visible, filtered = {}, {}
        local minArea = math.min(self.MIN_VISIBLE_PATCH_AREA, size * size * 0.1)
        local minWidth = math.min(self.MIN_VISIBLE_PATCH_WIDTH, size * 0.1)
        for _, poly in ipairs(wet) do
            local area, width = footprintMetrics(poly)
            if (area >= minArea and width >= minWidth)
                or self:hasVisibleShoreContinuation(poly, cached, level, cellIndex, heightAt) then
                visible[#visible + 1] = poly
            end
        end
        if visibleShore then
            for _, contour in ipairs(visible) do
                if not self:hasExposedTileCut(contour, cached, level, cellIndex) then
                    filtered[#filtered + 1] = contour
                end
            end
            return filtered, cached
        end
        for _, contour in ipairs(contours) do
            if not self:hasExposedTileCut(contour, cached, level, cellIndex) then
                for _, poly in ipairs(visible) do
                    if containsPoint(contour, poly[1], poly[2]) then
                        filtered[#filtered + 1] = contour
                        break
                    end
                end
            end
        end
        return filtered, cached
    end
    return contours, cached
end

function LocalPuddleSystem:smoothWaterContour(contour, x0, z0, size, diagonal)
    local rounded = {}
    for i = 1, #contour, 2 do
        local x, z = contour[i], contour[i + 1]
        local u, v = x - x0, z - z0
        local onSeam = math.min(u, v, size - u, size - v) < 0.0001
        local prev, following = (i - 3) % #contour + 1, (i + 1) % #contour + 1
        if onSeam or (diagonal and math.abs(u - v) < 0.0001) then
            rounded[#rounded + 1], rounded[#rounded + 2] = x, z
        else
            local ax, az = (contour[prev] - x) * 0.36, (contour[prev + 1] - z) * 0.36
            local bx, bz = (contour[following] - x) * 0.36, (contour[following + 1] - z) * 0.36
            -- Three points on the quadratic round the tip without moving
            -- vertices that must match a neighboring mesh.
            rounded[#rounded + 1], rounded[#rounded + 2] = x + ax, z + az
            rounded[#rounded + 1], rounded[#rounded + 2] = x + (ax + bx) * 0.25, z + (az + bz) * 0.25
            rounded[#rounded + 1], rounded[#rounded + 2] = x + bx, z + bz
        end
    end
    return rounded
end

local function readySimulation(sws)
    return sws ~= nil and sws.waterSimulationTexture ~= nil
        and sws.waterSimulationVelocityUTexture ~= nil and sws.waterSimulationVelocityVTexture ~= nil
end

local function setSimulation(node, on)
    if node.simSwitch then
        setShaderParameter(node.shape, "useWaterSimulation", on and 1 or 0, 0, 0, 0, false)
    end
end

local function makeStatic(node, sws)
    node.simSwitch = getHasShaderParameter ~= nil and getHasShaderParameter(node.shape, "useWaterSimulation")
    if node.simSwitch then
        setSimulation(node, false)
    elseif readySimulation(sws) and sws:addWaterPlane(node.shape) then
        -- Older materials need the shared textures even outside the simulation.
        updateStaticWaterWindow(node, sws)
        sws:removeWaterPlane(node.shape)
    end
    node.staticWater = true
end

local function releaseWaves(entry)
    local sws = entry.waveSimulation
    if sws == nil then return end
    for _, node in ipairs(entry.nodes) do
        if node.waves then
            sws:removeAreaGeometry(node.shape)
            sws:removeWaterPlane(node.shape)
            node.waves, node.staticWater = false, true
            setSimulation(node, false)
            if not node.simSwitch then updateStaticWaterWindow(node, sws) end
        end
    end
    entry.waveSimulation = nil
end

-- Keep the sediment hue shared. Only change the optical depth, in small
-- increments, so adjacent patches never acquire unrelated ground colors.
local function setSediment(entry, amount)
    if entry.sediment == amount then return end
    entry.sediment = amount
    for _, node in ipairs(entry.nodes) do
        if getHasShaderParameter ~= nil and getHasShaderParameter(node.shape, "underwaterFogDepth") then
            setShaderParameter(node.shape, "underwaterFogDepth", 0.26, 2, 2.5 + 0.7 * amount, 0.72, false)
        end
    end
end

function LocalPuddleSystem:stopWaterContact(entry)
    releaseWaves(entry)
    local i = entry.contactIndex
    if i == nil then return end
    local list = self.waterContacts
    local last = list[#list]
    list[i], last.contactIndex = last, i
    list[#list] = nil
    entry.contactIndex, entry.touchedAt = nil, nil
    setSediment(entry, 0)
end

local function trackContact(self, entry)
    if entry.contactIndex then return end
    self.waterContacts = self.waterContacts or {}
    entry.contactIndex = #self.waterContacts + 1
    self.waterContacts[entry.contactIndex] = entry
end

-- Level changes or a deeper wheel pass can replace a live contour. Carry
-- the original disturbance time forward without restarting the decay.
function LocalPuddleSystem:transferWaterContact(old, entry)
    if old.touchedAt == nil or entry == nil or entry.frozen or #entry.nodes == 0 then return end
    if old.waveSimulation ~= nil then
        self:touchWater(entry, old.waveSimulation, old.sediment)
    end
    trackContact(self, entry)
    entry.touchedAt, entry.stir = old.touchedAt, old.stir
    setSediment(entry, old.sediment)
end

function LocalPuddleSystem:touchWater(entry, sws, strength)
    if entry.frozen or not readySimulation(sws) then return false end
    if entry.waveSimulation == nil then
        entry.waveOffset = entry.dryOffset or (entry.rising and entry.rising.depth *
            (1 - entry.rising.elapsed / entry.rising.duration)) or 0
        for _, node in ipairs(entry.nodes) do
            if sws:addWaterPlane(node.shape) then
                if sws:addAreaGeometry(node.shape) ~= false then
                    node.waves, node.staticWater, node.windowX = true, nil, nil
                    entry.waveSimulation = sws
                    updateStaticWaterWindow(node, sws)
                    setSimulation(node, true)
                else
                    sws:removeWaterPlane(node.shape)
                end
            end
        end
        if entry.waveSimulation == nil then return false end
    end
    trackContact(self, entry)
    entry.touchedAt = g_time or 0
    entry.stir = math.max(entry.sediment or 0, strength)
    setSediment(entry, entry.stir)
    return true
end

-- Keep the solver geometry close to moving water, without resubmitting
-- every shape on every millimetre of motion.
function LocalPuddleSystem:moveWaveSurface(entry, offset)
    local sws = entry.waveSimulation
    if sws == nil or (offset ~= 0 and math.abs(offset - entry.waveOffset) < 0.015) then return end
    for _, node in ipairs(entry.nodes) do
        if node.waves then
            sws:removeAreaGeometry(node.shape)
            sws:addAreaGeometry(node.shape)
        end
    end
    entry.waveOffset = offset
end

function LocalPuddleSystem:updateWaterContacts(now)
    local list = self.waterContacts
    if list == nil or #list == 0 then return end
    local i = self.waterContactCursor or 1
    for _ = 1, math.min(12, #list) do
        if i > #list then i = 1 end
        local entry = list[i]
        local age = now - entry.touchedAt
        if age >= 6000 then releaseWaves(entry) end
        if age >= 60000 or age < 0 then
            self:stopWaterContact(entry)
        else
            local remaining = 1 - age / 60000
            setSediment(entry, math.floor(entry.stir * remaining * remaining * 64 + 0.5) / 64)
            i = i + 1
        end
    end
    self.waterContactCursor = i
end

function LocalPuddleSystem:deleteVisualCell(entry)
    self:stopWaterContact(entry)
    for _, node in ipairs(entry.nodes) do
        delete(node.shape)
        if node.mirror ~= nil then delete(node.mirror) end
    end
end

function LocalPuddleSystem:setVisualNearEffects(entry, near)
    entry.nearEffects = near
    if not near then releaseWaves(entry) end
end

local function applyMuddyWaterMaterial(shape)
    if getHasShaderParameter == nil then return end
    if getHasShaderParameter(shape, "underwaterFogColor") then
        -- A shared sediment color keeps adjacent puddle and rut meshes continuous.
        -- Refraction carries the local ground color at the pixel, including cultivated soil.
        setShaderParameter(shape, "underwaterFogColor", 0.112, 0.090, 0.075, 1, false)
    end
    if getHasShaderParameter(shape, "underwaterFogDepth") then
        -- oceanShader blends out unchanged refraction over 1 / (Y * Z) meters
        -- of screen-space water depth. Leave the bank and shallow ruts translucent.
        setShaderParameter(shape, "underwaterFogDepth", 0.26, 2, 2.5, 0.72, false)
    end
end

-- Phase changes replace the material/registrations in place. They must never
-- sit behind the terrain/level rebuild queue or wait for another map load.
function LocalPuddleSystem:setVisualPhase(entry, frozen)
    if entry.frozen==frozen then return end
    self:stopWaterContact(entry)
    local sws=g_currentMission.shallowWaterSimulation
    for _,node in ipairs(entry.nodes) do
        node.waves,node.staticWater=false,nil
        node.windowX = nil
        setMaterial(node.shape,frozen and self.iceMaterial or self.waterMaterial,0)
        if not frozen then
            applyMuddyWaterMaterial(node.shape)
            if node.mirror==nil and self.mirrorMaterial~=nil then
                node.mirror=clone(node.shape,false,false,false);link(getRootNode(),node.mirror)
                setMaterial(node.mirror,self.mirrorMaterial,0)
                setObjectMask(node.mirror,ObjectMask.SHAPE_VIS_MIRROR_ONLY)
            end
            makeStatic(node, sws)
        end
        if node.mirror~=nil then setVisibility(node.mirror,not frozen) end
    end
    entry.frozen=frozen
end

function LocalPuddleSystem:clearVisuals()
    self.contactReports, self.waveFailureReported = nil, nil
    self.stepAt, self.waterContactCursor = nil, nil
    self.waterScale, self.waterAverage, self.waterFrame = nil, nil, nil
    self.wheelFoam = nil
    self.puddleGeometryCache = nil
    if self.clearRutWater ~= nil then self:clearRutWater() end
    if self.visuals ~= nil then
        for i, entry in pairs(self.visuals) do self:deleteVisualCell(entry); self.visuals[i] = nil end
    else self.visuals = {} end
    self.visualQueue, self.visualCursor, self.visualRefreshJob = nil, 1, nil
    self.visualRangeReduced = nil
    self.visualSampling = nil
    self.visualSelection = nil
end

-- Contours are immutable for the lifetime of their visual node.
local function contourInRange(node, x, z, limitSquared)
    if node.minX == nil then return true end
    local dx = math.max(node.minX - x, 0, x - node.maxX)
    local dz = math.max(node.minZ - z, 0, z - node.maxZ)
    return dx * dx + dz * dz <= limitSquared
end

function LocalPuddleSystem:getRenderedPuddleLevelAt(x, z, floor, requireWaves)
    local layer = self:getVisualLayer()
    if layer == nil then return nil end
    -- Both the startup preview and the live layer expose the visual grid.
    local size, n = layer.cellMeters, layer.gridSize
    local ix = math.floor((x - layer.minCoord) / size)
    local iz = math.floor((z - layer.minCoord) / size)
    if ix < 0 or iz < 0 or ix >= n or iz >= n then return nil end
    local index = iz * n + ix + 1
    local entry = self.visuals ~= nil and self.visuals[index] or nil
    if entry == nil or (requireWaves and entry.frozen) or entry.level - visualSinkMeters <= floor + 0.003 then return nil end
    for _, node in ipairs(entry.nodes) do
        if (not requireWaves or node.waves) and node.contour ~= nil
            and contourInRange(node, x, z, 0) and containsPoint(node.contour, x, z) then
            return entry.level - visualSinkMeters, entry
        end
    end
    return nil
end

-- Use the drawn plane (including the current animation offset), even when
-- the surface is static and not registered for wave simulation.
local function rutLevel(entry, x, y, z)
    local offset = entry.dryOffset or 0
    local rise = entry.rising
    if rise ~= nil then offset = rise.depth * (1 - rise.elapsed / rise.duration) end
    for _, node in ipairs(entry.nodes) do
        local plane = node.geometry
        if plane ~= nil and containsPoint(node.contour, x, z) then
            local level = plane.y - offset - (plane.nx * (x - plane.x) + plane.nz * (z - plane.z)) / plane.ny
            if level > y + 0.003 then return level end
        end
    end
end

-- Feet and tire collision points can ride the undeformed bank above a
-- narrow groove. Only accept that case over a measured submerged rut floor.
local function contactSurface(self, x, y, z)
    local level, entry
    if self:isActive() then level, entry = self:getRenderedPuddleLevelAt(x, z, y) end
    if level ~= nil then
        if not entry.frozen then return level, entry, y end
        return
    end
    if self.rutWater == nil or not self:hasRutWaterEnabled() then return end
    entry = self:getRutVisualAt(x, z)
    if entry == nil or entry.frozen then return end
    level = rutLevel(entry, x, -math.huge, z)
    if level == nil then return end
    if level <= y + 0.003 then
        y = self:getSubmergedRutFloor(x, y, z, level)
        if y == nil then return end
    end
    return level, entry, y
end

function LocalPuddleSystem:wheelTouchesWater(x, y, z)
    local active = self:isActive()
    local ruts = self:hasRutWaterEnabled()
    if not active and not ruts then return false end
    if contactSurface(self, x, y, z) ~= nil then return true end
    -- In the host's visible area a missing contour means dry ground.
    -- A dedicated server and remote vehicles need the reservoir data instead.
    if g_dedicatedServer == nil and g_client ~= nil then
        local state = self.rutWater
        local fx = (state and state.focusX) or self.visualFocusX
        local fz = (state and state.focusZ) or self.visualFocusZ
        if fx == nil or fz == nil or (x-fx)^2 + (z-fz)^2 <= self:getVisualDistance()^2 then return false end
    end
    if active and self.ready then
        local depth = self:getDepthAt(x, z)
        if depth > visualSinkMeters then
            local bank = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
            if bank + depth - visualSinkMeters > y + 0.003 then return true end
        end
    end
    return ruts and self:wheelInUnrenderedRut(x, y, z, visualSinkMeters)
end

local function simulatedWaterLevel(self, x, y, z, strength)
    local level, entry, floor = contactSurface(self, x, y, z)
    if level == nil then return end
    if self:touchWater(entry, g_currentMission.shallowWaterSimulation, strength or 1) then
        return level, floor
    end
    if Logging ~= nil and Logging.warning ~= nil and not self.waveFailureReported then
        self.waveFailureReported = true
        Logging.warning("[LocalPuddles] Water contact detected but shallow water simulation could not register the surface")
    end
end

local function reportContact(self, kind, depth, sws)
    if Logging == nil then return end
    self.contactReports = self.contactReports or {}
    if self.contactReports[kind] then return end
    self.contactReports[kind] = true
    Logging.info("[LocalPuddles] %s: depth=%.1fcm simulation=%s foamRate=%s", kind,
        depth * 100, tostring(sws and sws.waterSim ~= nil), tostring(sws and sws.foamAccumulationRate))
end

local function wheelPoint(wheel)
    local p = wheel and wheel.physics
    if p == nil or p.contact ~= WheelContactType.GROUND or p.hasWaterContact
        or p.__mudMapIceContact or p.hasSnowContact then return end
    if p.lastContactX ~= nil and p.lastContactY ~= nil and p.lastContactZ ~= nil then
        if p.hasGroundContact ~= false then return p.lastContactX, p.lastContactY, p.lastContactZ end
    elseif g_server == nil and wheel.node ~= nil and p.netInfo and p.netInfo.y and p.radius then
        -- Remote WheelPhysics:updateContactClient uses the suspension position.
        local net = p.netInfo
        return localToWorld(wheel.node, net.x, net.y - p.radius, net.z)
    end
end

-- WheelEffects:update owns the native spray meshes. Supply its visual fade
-- only: a collision flag here would also affect washing, sink and traction.
local function fieldSpeedFoam(node, speed, slip, scale)
    if speed <= 1 or speed >= 16 then return end
    local foam = math.min(0.35, (speed - 1) * 0.065) * math.min(1, (16 - speed) / 4)
    local stock = math.max(0, (speed - 11) / 21 * math.min(1 + slip, 2))
    if foam > stock then setShaderParameter(node, "density", foam * scale, nil, nil, nil, false) end
end

local function localSpray(effects, superFunc, dt, ...)
    local system = LocalPuddleSystem
    local physics = effects.wheel and effects.wheel.physics
    if system.wheelSprayEnabled == false or g_client == nil or not effects.waterEffectsLoaded or dt <= 0
        or (system.visuals == nil and system.rutWater == nil) then
        return superFunc(effects, dt, ...)
    end
    local x, y, z = wheelPoint(effects.wheel)
    if x == nil then return superFunc(effects, dt, ...) end
    local focus = system.rutWater
    local fx, fz = (focus and focus.focusX) or system.visualFocusX, (focus and focus.focusZ) or system.visualFocusZ
    if fx and fz and (x-fx)^2 + (z-fz)^2 > 75^2 then return superFunc(effects, dt, ...) end
    local level, _, floor = contactSurface(system, x, y, z)
    if level == nil then return superFunc(effects, dt, ...) end

    local depth = level - floor
    local target = math.min(1, 0.32 + depth * 6)
    -- Without a WATER collider the stock update subtracts its fade-out
    -- before computing the four spray densities. Compensate for that step.
    local scale = effects.waterEffectScale or 0
    local desired = math.max(scale - dt * WheelEffects.WATER_EFFECT_FADE_OUT_TIME,
        math.min(target, scale + dt * 0.006))
    effects.waterEffectScale = desired + dt * WheelEffects.WATER_EFFECT_FADE_OUT_TIME
    local projected = physics.lastContactX == nil
    if projected then physics.lastContactX, physics.lastContactY, physics.lastContactZ = x, y, z end
    superFunc(effects, dt, ...)
    if projected then physics.lastContactX, physics.lastContactY, physics.lastContactZ = nil, nil, nil end
    if not effects.waterEffectsActive then return end
    reportContact(system, "Wheel spray", depth, g_currentMission.shallowWaterSimulation)
    local speed = math.abs(effects.vehicle.lastSpeedSmoothed or 0) * 3600
    local net = physics.netInfo
    local forward = net.lastSpeedSmoothed >= -0.000277
    local direction = effects.waterParticleDirection
    for _, effect in ipairs(effects.waterEffects) do
        -- Stock placement clamps to the terrain bank. Follow the actual
        -- surface in a deep puddle and below the rim of a rut.
        local node = effect.waterEffectNode
        local px, _, pz = getWorldTranslation(node)
        setWorldTranslation(node, px, level, pz)
        -- GIANTS normally starts spray foam above 11 km/h. A visible
        -- low-speed fringe is useful at field speeds too.
        if direction == 0 or (direction > 0) == forward then
            fieldSpeedFoam(effect.waterFrontFoam, speed, net.slip, desired)
        end
        if direction == 0 or (direction > 0) ~= forward then
            fieldSpeedFoam(effect.waterBackFoam, math.abs(net.lastSpeedSmoothed) * 3600, net.slip, desired)
        end
    end
end

if WheelEffects ~= nil and WheelEffects.update ~= nil and Utils ~= nil and Utils.overwrittenFunction ~= nil then
    WheelEffects.update = Utils.overwrittenFunction(WheelEffects.update, localSpray)
end

local function disturbDepth(sws, x, z, radius, depth)
    if shallowWaterSimulationPaintDepthCircle ~= nil and sws.waterSim ~= nil and sws.waterSim ~= 0 then
        shallowWaterSimulationPaintDepthCircle(sws.waterSim, x, z, radius, depth)
    end
end

local function simulationRadius(sws, radius)
    if sws.gridSizeX and sws.sizeX then return math.max(radius, 1.25 * sws.sizeX / sws.gridSizeX) end
    return radius
end

local function playerStep(self, sws, now)
    local player = g_localPlayer
    if player == nil or player.rootNode == nil or player.rootNode == 0 or player.mover == nil or not player.mover.isGrounded
        or player.mover.isSwimming or (player.getIsInVehicle and player:getIsInVehicle())
        or now < (self.stepAt or 0) then return end
    self.stepAt = now + 100
    local vx, _, vz = player.mover:getVelocity()
    local speed = math.sqrt(vx * vx + vz * vz)
    if speed < 0.3 then return end
    local x, y, z = getWorldTranslation(player.rootNode)
    y = player.mover.groundUnderfootY or y
    local level, floor = simulatedWaterLevel(self, x, y, z, 0.35)
    if level == nil then return end
    local impulse = math.min(1.6, 0.65 + speed * 0.35) / speed
    local radius = simulationRadius(sws, 0.35)
    disturbDepth(sws, x, z, radius, math.min(0.008, (level - floor) * 0.45))
    sws:paintCircle(x, nil, z, radius, vx * impulse, vz * impulse)
    reportContact(self, "Footstep", level - floor, sws)
    self.stepAt = now + math.max(180, math.min(450, 700 / speed))
end

local function paintWheelFoam(self, sws, physics, x, y, z, dx, dz, distance, level)
    local radius = simulationRadius(sws, math.max(0.3, math.min(0.52, (physics.wheelShapeWidth or physics.width or 0.4) * 0.65)))
    local strength = (0.4 + 0.6 * math.min(1, distance / 0.32)) * math.min(1, math.sqrt((level - y) / 0.035))
    local ux, uz = dx / distance, dz / distance
    disturbDepth(sws, x, z, radius, 0.009 * strength)
    reportContact(self, "Wheel wake", level - y, sws)
    -- Narrow ruts may only have water under the center of the tire.
    sws:paintCircle(x, nil, z, radius, -ux * strength * 1.8, -uz * strength * 1.8)
    local nx, nz = -uz, ux
    for side = -1, 1, 2 do
        local px, pz = x + nx * radius * side, z + nz * radius * side
        if simulatedWaterLevel(self, px, y, pz) ~= nil then
            sws:paintCircle(px, nil, pz, radius, nx * side * strength * 1.5, nz * side * strength * 1.5)
        end
    end
end

function LocalPuddleSystem:updateWheelFoam()
    local mission = g_currentMission
    local vehicle = self:getWaterVehicle()
    local sws = mission.shallowWaterSimulation
    self:updateWaterContacts(g_time or 0)
    if vehicle == nil and sws ~= nil and sws.paintCircle ~= nil then playerStep(self, sws, g_time or 0) end
    if vehicle == nil or sws == nil or sws.paintCircle == nil or WheelContactType == nil then
        self.wheelFoam = nil
        return
    end
    local state, now = self.wheelFoam, g_time or 0
    if state == nil or state.vehicle ~= vehicle or now - state.time > 500 then
        state = {vehicle = vehicle, time = now - FOAM_INTERVAL_MS, wheels = {}, skip = 0}
        self.wheelFoam = state
    end
    if now - state.time < FOAM_INTERVAL_MS then return end
    state.time = now
    local previous, current = state.wheels, {}
    state.wheels = current
    local painted, skipped, pending = 0, 0, 0
    local vehicles = vehicle.getChildVehicles ~= nil and vehicle:getChildVehicles() or {vehicle}
    for _, child in ipairs(vehicles) do
        local spec = child.spec_wheels
        for _, wheel in ipairs(spec and spec.wheels or {}) do
            local physics = wheel.physics
            local x, y, z = wheelPoint(wheel)
            if x ~= nil then
                current[wheel] = {x, z}
                local last = previous[wheel]
                if last ~= nil then
                    local dx, dz = x - last[1], z - last[2]
                    local distance = math.sqrt(dx * dx + dz * dz)
                    if distance >= 0.025 and distance <= 6 then
                        if skipped < state.skip then
                            skipped = skipped + 1
                        elseif painted < MAX_FOAM_WHEELS then
                            local level, floor = simulatedWaterLevel(self, x, y, z)
                            if level ~= nil then
                                paintWheelFoam(self, sws, physics, x, floor, z, dx, dz, distance, level)
                                painted = painted + 1
                            end
                            skipped = skipped + 1
                        else
                            pending = pending + 1
                        end
                    end
                end
            end
        end
    end
    state.skip = pending > 0 and skipped or 0
end

local rutShoreOffsets = {-1, 0, 1}

function LocalPuddleSystem:getRutShoreLevel(x, z)
    local level = self:getRenderedPuddleLevelAt(x, z, -math.huge)
    if level ~= nil then return level, 1 end
    -- Follow the nearby rendered surface across a reservoir mesh edge.
    -- The rut floor and banks still determine where the extension is visible.
    for _, step in ipairs({0.5, 1.0, 1.5}) do
        for _, dx in ipairs(rutShoreOffsets) do
            for _, dz in ipairs(rutShoreOffsets) do
                if dx ~= 0 or dz ~= 0 then
                    local other = self:getRenderedPuddleLevelAt(x + dx * step, z + dz * step, -math.huge)
                    if other ~= nil then level = math.max(level or other, other) end
                end
            end
        end
        if level ~= nil then return level, 1 - step / 2 end
    end
    return nil, 0
end

function LocalPuddleSystem:getRutPuddleDistance(x, z, radius, full)
    local layer = self:getVisualLayer()
    if layer == nil or self.visuals == nil then return radius end
    local size, n = layer.cellMeters, layer.gridSize
    local ix, iz = math.floor((x - layer.minCoord) / size), math.floor((z - layer.minCoord) / size)
    local reach = math.ceil(radius / size)
    local nearest = radius ^ 2
    for row = math.max(0, iz - reach), math.min(n - 1, iz + reach) do
        for column = math.max(0, ix - reach), math.min(n - 1, ix + reach) do
            local entry = self.visuals[row * n + column + 1]
            if entry ~= nil and not entry.frozen and entry.nodes[1] ~= nil then
                local left, top = layer.minCoord + column * size, layer.minCoord + row * size
                local gapX = math.max(left - x, 0, x - left - size)
                local gapZ = math.max(top - z, 0, z - top - size)
                if gapX * gapX + gapZ * gapZ < nearest then
                    for _, node in ipairs(entry.nodes) do
                        local contour = node.contour
                        if contour ~= nil and contourInRange(node, x, z, nearest) then
                            if containsPoint(contour, x, z) then return 0 end
                            for i = 1, #contour, 2 do
                                local j = (i + 1) % #contour + 1
                                local ax, az = contour[i], contour[i + 1]
                                local dx, dz = contour[j] - ax, contour[j + 1] - az
                                local length = dx * dx + dz * dz
                                if length > 0 then
                                    local t = math.max(0, math.min(1, ((x - ax) * dx + (z - az) * dz) / length))
                                    nearest = math.min(nearest, (x - ax - dx * t) ^ 2 + (z - az - dz * t) ^ 2)
                                end
                            end
                            if nearest <= full ^ 2 then return math.sqrt(nearest) end
                        end
                    end
                end
            end
        end
    end
    return math.sqrt(nearest)
end

function LocalPuddleSystem:getRutPuddleProximity(x, z, extraRadius, raining)
    local base = self.fieldRutRadius
    local radius = base * (raining and 8 / 3 or 1) + (extraRadius or 0)
    local full = base * (raining and 1 or 5 / 12)
    local distance = self:getRutPuddleDistance(x, z, radius, full)
    local t = math.min(1, (radius - distance) / (radius - full))
    return t * t * (3 - 2 * t)
end

function LocalPuddleSystem:refreshRutVisual(entry, near)
    if entry.rising or entry.dryStart ~= nil then
        entry.nearEffects = near
    elseif entry.nearEffects ~= near then
        self:setVisualNearEffects(entry, near)
    end
    local sws = g_currentMission.shallowWaterSimulation
    for _, node in ipairs(entry.nodes) do
        if node.staticWater and not node.simSwitch then updateStaticWaterWindow(node, sws) end
    end
end

function LocalPuddleSystem:configureWaterShape(entry, shape, distance)
    setMaterial(shape, entry.frozen and self.iceMaterial or self.waterMaterial, 0)
    setShapeReceiveShadowmap(shape, true)
    setShapeCastShadowmap(shape, false)
    setClipDistance(shape, distance)
    if not entry.frozen then applyMuddyWaterMaterial(shape) end
    local node = {shape = shape}
    if not entry.frozen and self.mirrorMaterial ~= nil then
        node.mirror = clone(shape, false, false, false)
        link(getRootNode(), node.mirror)
        setMaterial(node.mirror, self.mirrorMaterial, 0)
        setObjectMask(node.mirror, ObjectMask.SHAPE_VIS_MIRROR_ONLY)
    end
    local sws = g_currentMission.shallowWaterSimulation
    if not entry.frozen then makeStatic(node, sws) end
    entry.nodes[#entry.nodes + 1] = node
    return node
end

function LocalPuddleSystem:prepareMapWaterSamples(index, samples, sampleMeters, samplingLayer)
    local areas = g_currentMission ~= nil and g_currentMission.environmentAreaSystem or nil
    if areas == nil or areas.getWaterYAtWorldPosition == nil then return samples, true end
    local layer = samplingLayer or self:getVisualLayer()
    local cell, size = layer.cells[index], layer.cellMeters
    sampleMeters = sampleMeters or self.VISUAL_SAMPLE_METERS
    if samples ~= nil and samples.sampleMeters ~= nil then sampleMeters = math.min(sampleMeters, samples.sampleMeters) end
    local steps = math.min(16, math.max(1, math.ceil(size / sampleMeters)))
    local x0, z0 = cell.x - size / 2, cell.z - size / 2
    if samples == nil or samples.x ~= x0 or samples.z ~= z0 or samples.size ~= size or samples.steps ~= steps then
        samples = {x = x0, z = z0, size = size, steps = steps, heights = {}, sampleMeters = sampleMeters}
    end
    if samples.water ~= nil and samples.waterCursor == nil then return samples, true end
    samples.water, samples.waterCursor = samples.water or {}, samples.waterCursor or 0
    local count = (steps + 1) ^ 2
    local stop = self:waterDeadline(0.0008)
    for work = 1, self.MAP_WATER_SAMPLES_PER_FRAME do
        local k = samples.waterCursor
        local x, z = k % (steps + 1), math.floor(k / (steps + 1))
        local wx, wz = x0 + x * size / steps, z0 + z * size / steps
        samples.heights[z], samples.water[z] = samples.heights[z] or {}, samples.water[z] or {}
        local h = samples.heights[z][x]
        if h == nil then h = getTerrainHeightAtWorldPos(g_terrainNode, wx, 0, wz);samples.heights[z][x] = h end
        samples.water[z][x] = self:mapWaterHeightAt(wx, wz, h) or false
        samples.waterCursor = k + 1
        if samples.waterCursor >= count then samples.waterCursor = nil;return samples, true end
        if stop ~= nil and getTimeSec() >= stop then break end
    end
    return samples, false
end

function LocalPuddleSystem:hasNativeWater(cell)
    local fieldGround = g_currentMission.fieldGroundSystem
    return fieldGround ~= nil and FieldDensityMap ~= nil and FieldDensityMap.WATER_LEVEL ~= nil
        and (fieldGround:getValueAtWorldPos(FieldDensityMap.WATER_LEVEL, cell.x, 0, cell.z) or 0) > 0
end

local function neighborWaterMask(self, index, level)
    local n = self:getVisualLayer().gridSize
    local column, row = (index - 1) % n, math.floor((index - 1) / n)
    local mask = 0
    local function add(other, bit)
        local basin = self:visualBasinAt(other)
        if basin ~= nil and math.abs(basin.level - level) <= 0.01 then
            mask = mask + bit
            if math.abs(basin.level - level) <= 0.004 then mask = mask + bit * 2 end
        end
    end
    if column > 0 then add(index - 1, 1) end
    if column < n - 1 then add(index + 1, 4) end
    if row > 0 then add(index - n, 16) end
    if row < n - 1 then add(index + n, 64) end
    return mask
end

function LocalPuddleSystem:createVisualCell(index, level, samples, restoredContours)
    local cell = self:getVisualLayer().cells[index]
    local size = self:getVisualLayer().cellMeters
    local entry = {level = level, nodes = {}, time = g_time or 0, samples = samples, generation = self.generation}
    local focusX, focusZ = self.visualFocusX or cell.x, self.visualFocusZ or cell.z
    entry.nearEffects = (cell.x - focusX) ^ 2 + (cell.z - focusZ) ^ 2 <= self.NEAR_EFFECTS_METERS ^ 2
    local basin = self:visualBasinAt(index)
    entry.frozen = basin ~= nil and self:isFrozen(basin) or false
    entry.nativeWater = self:hasNativeWater(cell)
    if entry.nativeWater then
        self.visualNativeSkipped = (self.visualNativeSkipped or 0) + 1
        -- Already flooded rice fields retain their own water surface.
        self.visuals[index] = entry
        return
    end
    local renderLevel = level - visualSinkMeters
    -- A small buried reserve follows the wet shoreline at the same water
    -- level. The contour filter still rejects visible cuts at tile edges.
    local contours = restoredContours
    if contours == nil then
        local grid
        contours, grid = self:terrainContours(cell.x - size / 2, cell.z - size / 2, size, renderLevel,
            function(x, z) return getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z) end, samples,
            function(x, z, terrain) return self:mapWaterHeightAt(x, z, terrain) end, renderShorePadding, index)
        if #contours == 0 then
            contours = self:terrainContours(grid.x, grid.z, size, renderLevel, nil, grid, true, 0, index, nil, true)
        end
        entry.samples = grid
        if #contours == 0 then self.visualEmptyCells = (self.visualEmptyCells or 0) + 1 end
        if not grid.nativeClipped then
            for i = 1, math.min(#contours, 4) do
                contours[i] = self:smoothWaterContour(contours[i], grid.x, grid.z, size)
            end
        end
    end
    for i, contour in ipairs(contours) do
        -- Highly fragmented cells are bounded too (e.g. modded rubble terrain).
        if i > 4 then break end
        -- Keep both vertices and pivot local to this tile. A short clip
        -- distance must never be measured from the terrain/world origin.
        local localContour = {}
        for k = 1, #contour, 2 do
            localContour[k], localContour[k + 1] = contour[k] - cell.x, contour[k + 1] - cell.z
        end
        local shape = createPlaneShapeFrom2DContour("mudSystemLocalPuddle", localContour, false)
        if shape ~= nil and shape ~= 0 then
            link(getRootNode(), shape)
            local x, _, z = getTranslation(shape)
            setTranslation(shape, x + cell.x, renderLevel, z + cell.z)
            local node = self:configureWaterShape(entry, shape, self:getVisualDistance())
            node.contour = contour
            local xmin, xmax, zmin, zmax = contour[1], contour[1], contour[2], contour[2]
            for k = 3, #contour, 2 do
                xmin, xmax = math.min(xmin, contour[k]), math.max(xmax, contour[k])
                zmin, zmax = math.min(zmin, contour[k+1]), math.max(zmax, contour[k+1])
            end
            node.minX, node.maxX = xmin - 0.000001, xmax + 0.000001
            node.minZ, node.maxZ = zmin - 0.000001, zmax + 0.000001
            if not self.reportedFirstVisual and Logging ~= nil then
                self.reportedFirstVisual = true
                Logging.info("[LocalPuddles] First visual mesh: cell=%d origin=%.2f %.2f %.2f clip=%.0fm",
                    index, x + cell.x, renderLevel, z + cell.z, self:getVisualDistance())
            end
        else
            self.visualShapeFailures = (self.visualShapeFailures or 0) + 1
        end
    end
    self.visuals[index] = entry
    if #entry.nodes > 0 then
        entry.neighborMask = neighborWaterMask(self, index, level)
        entry.geometryLevel = level
        entry.geometryRevision = self.waterGeometryRevision
        entry.geometryExpires = (g_time or 0) + 300000
    end
end

local function rememberPuddle(self, layer, index, entry)
    if #entry.nodes == 0 or entry.generation ~= self.generation or entry.geometryRevision ~= self.waterGeometryRevision
        or (entry.samples == nil and entry.sessionProbes == nil)
        or layer.terrainEditAt ~= nil or (entry.geometryExpires or 0) < (g_time or 0) then return end
    local contours, cost = {}, 0
    for _, node in ipairs(entry.nodes) do
        contours[#contours + 1] = node.contour
        cost = cost + #node.contour
    end
    local probes = entry.sessionProbes
    if probes == nil then
        local grid = entry.samples
        probes = {}
        local axes = {0, math.floor(grid.steps / 2), grid.steps}
        for _, iz in ipairs(axes) do
            for _, ix in ipairs(axes) do
                probes[#probes + 1] = {grid.x + ix * grid.size / grid.steps, grid.z + iz * grid.size / grid.steps,
                    grid.heights[iz][ix], grid.water ~= nil and grid.water[iz][ix] or false}
            end
        end
    end
    self.puddleGeometryCache = self:putWaterGeometry(self.puddleGeometryCache, index,
        {cost = cost + #probes * 4, data = {contours = contours, probes = probes, level = entry.geometryLevel,
            layer = layer, generation = entry.generation, expires = entry.geometryExpires, mask = entry.neighborMask}})
end

local function restorePuddle(self, layer, index, level)
    local entry = self:takeWaterGeometry(self.puddleGeometryCache, index)
    if entry == nil or entry.layer ~= layer or entry.generation ~= self.generation
        or layer.terrainEditAt ~= nil or entry.expires < (g_time or 0)
        or math.abs(entry.level - level) > 0.004
        or neighborWaterMask(self, index, level) ~= entry.mask then return false end
    for _, probe in ipairs(entry.probes) do
        local x, z, height, water = unpack(probe)
        local current = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
        if math.abs(current - height) > 0.004
            or (self:mapWaterHeightAt(x, z, current) or false) ~= water then return false end
    end
    self:createVisualCell(index, level, nil, entry.contours)
    if self.visuals[index].nativeWater then return true end
    if #self.visuals[index].nodes ~= #entry.contours then
        self:deleteVisualCell(self.visuals[index])
        self.visuals[index] = nil
        return false
    end
    -- Keep the small validation snapshot for another eviction of this mesh.
    self.visuals[index].sessionProbes = entry.probes
    self.visuals[index].geometryExpires = entry.expires
    self.visuals[index].geometryLevel = entry.level
    return true
end

function LocalPuddleSystem:getWaterVisualCamera()
    if g_dedicatedServer ~= nil or g_client == nil then return end
    if g_cameraManager == nil then return end
    local camera = g_cameraManager:getActiveCamera()
    if camera == nil or camera == 0 then return end
    if self.waterMaterial == nil and g_materialManager ~= nil and (g_time or 0) >= (self.materialRetryAt or 0) then
        self.materialRetryAt = (g_time or 0) + 5000
        self.waterMaterial = g_materialManager:getBaseMaterialByName("riceFieldWaterSimulation")
        self.mirrorMaterial = g_materialManager:getBaseMaterialByName("riceFieldWaterInMirror")
    end
    if self.waterMaterial ~= nil then return camera end
end

-- One cooperative budget for client rendering only. Never throttle the
-- reservoir simulation, wheel physics, network events or ice collisions.
local TARGET_SECONDS = 0.002

function LocalPuddleSystem:waterBudgetSpent()
    return self.waterStop ~= nil and getTimeSec() >= self.waterStop
end

function LocalPuddleSystem:waterDeadline(seconds)
    if getTimeSec == nil then return nil end
    return math.min(self.waterStop or math.huge, getTimeSec() + seconds * (self.waterScale or 1))
end

local function runWaterFrame(self, render, dt)
    if getTimeSec == nil then return render(self, dt) end
    local start = getTimeSec()
    self.waterStop = start + TARGET_SECONDS
    self.waterFrame = (self.waterFrame or 0) + 1
    render(self, dt)
    self.waterStop = nil
    local cost = getTimeSec() - start
    self.waterAverage = (self.waterAverage or cost) * 0.95 + cost * 0.05
    if self.waterFrame % 30 == 0 then
        local scale = self.waterScale or 1
        if self.waterAverage > TARGET_SECONDS * 0.95 then
            self.waterScale = math.max(0.35, scale * 0.85)
        elseif self.waterAverage < TARGET_SECONDS * 0.75 then
            self.waterScale = math.min(1, scale + 0.05)
        end
    end
end

local function renderRuts(self)
    local camera = self:getWaterVisualCamera()
    if camera == nil then return end
    local x, _, z = self:getVisualFocus(camera)
    self:updateRutWater(x, z)
    self:updateWheelFoam()
end

local function startVisualRefresh(self, layer, preview, distance, x, z)
    local generation, revision = self.generation, self.revision
    local receivedRevision, receivedVersion = self.receivedRevision, self.visualReceivedVersion
    local fresh = {}
    local wanted, updates, queued = {}, {}, {}
    local frozenBasins = {}
    local size, n = layer.cellMeters, layer.gridSize
    local ix = math.floor((x - layer.minCoord) / size)
    local iz = math.floor((z - layer.minCoord) / size)
    local loadRadius = distance + self.VISUAL_PREFETCH_METERS
    -- Read only the immediate saved neighborhood before visiting far XML
    -- cache keys. A large draw distance must not delay the first local tile.
    local startupNear = preview ~= nil and not self.previewNearReady
    if startupNear then loadRadius = math.min(loadRadius, 40) end
    -- A short startup build window only limits new work. Keep meshes
    -- already loaded earlier in this preview inside the normal range.
    local retainRadius = distance + self.VISUAL_PREFETCH_METERS + self.VISUAL_RETENTION_METERS
    local residentRadius = retainRadius
    if preview == nil and not self.visualRangeReduced then
        residentRadius = residentRadius + self.VISUAL_RESIDENT_METERS
    end
    local radius = math.min(math.ceil(loadRadius / size) + 1, n + math.max(math.abs(ix), math.abs(iz)))
    -- Capacity follows the selected radius instead of stopping at 128 tiles.
    local limit = math.min(self.MAX_VISUAL_CELLS, (2 * math.ceil(retainRadius / size) + 1) ^ 2)
    -- Cache terrain/basin classification across overlapping view windows.
    -- Keep the selection bounded to the current window, including dry cells.
    local previous = self.visualSelection
    if preview ~= nil or self.drainSurface ~= nil or previous == nil
        or previous.layer ~= layer or previous.basins ~= self._visualBasins
        or previous.generation ~= self.generation or previous.revision ~= self.revision
        or previous.receivedRevision ~= self.receivedRevision
        or previous.receivedVersion ~= self.visualReceivedVersion then
        previous = nil
    end
    local classifications = {}
    local job = {
        layer=layer, preview=preview, x=x, z=z, limit=limit, count=0,
        loadRadius=loadRadius, residentRadius=residentRadius, startupNear=startupNear,
        radius=radius, nearRing=math.ceil(32 / size) + 1, ring=0, offset=0,
        phase="scan", fresh=fresh, updates=updates, queued=queued, wanted=wanted,
        urgent={}, background={}, cursor=1, updateCursor=1,
        selection=preview == nil and self.drainSurface == nil and {
            layer=layer, basins=self._visualBasins, generation=generation, revision=revision,
            receivedRevision=receivedRevision, receivedVersion=receivedVersion, cells=classifications
        } or nil
    }
    function job.add(dx, dz)
        if job.count >= limit or ix + dx < 0 or ix + dx >= n or iz + dz < 0 or iz + dz >= n then return end
        local i = (iz + dz) * n + ix + dx + 1
        local cell = layer.cells[i]
        local d2 = (cell.x - x) ^ 2 + (cell.z - z) ^ 2
        if d2 > loadRadius ^ 2 then return end
        local basin = previous and previous.cells[i]
        if basin == nil then
            basin = self:visualBasinAt(i)
            if basin == nil or basin.level - visualSinkMeters + self.SHORE_TERRAIN_PADDING <= self:visualFloorAt(i) then
                basin = false
            end
        end
        classifications[i] = basin
        if not basin then return end
        local frozen = frozenBasins[basin]
        if frozen == nil then
            frozen = self:isFrozen(basin)
            frozenBasins[basin] = frozen
        end
        wanted[i], job.count = true, job.count + 1
        local entry = self.visuals[i]
        if entry~=nil then self:setVisualPhase(entry,frozen) end
        local nearEffects = d2 <= self.NEAR_EFFECTS_METERS ^ 2
        if entry ~= nil and entry.nearEffects ~= nil and entry.nearEffects ~= nearEffects then
            self:setVisualNearEffects(entry, nearEffects)
        end
        -- Geometry resolution is fixed for the lifetime of a visible tile.
        -- Driving closer must not replace a coarse or startup surface.
        local meters = self.VISUAL_SAMPLE_METERS
        local waterChanged = false
        if entry ~= nil and (g_time or 0) - entry.time >= 15000 then
            waterChanged = entry.nativeWater ~= self:hasNativeWater(cell)
            entry.time = g_time or 0
        end
        if entry == nil or entry.generation ~= self.generation or math.abs(entry.level - basin.level) > 0.004
            or entry.frozen ~= frozen or waterChanged then
            local item = {i, basin.level, meters, d2, wasVisible = entry ~= nil}
            queued[i] = item
            if entry == nil then fresh[#fresh + 1] = item
            else updates[#updates + 1] = item end
        end
        -- Far static surfaces need only the current simulation window at
        -- selection refresh, rather than an engine callback every frame.
        local sws = g_currentMission.shallowWaterSimulation
        if entry ~= nil then
            for _, node in ipairs(entry.nodes) do
                if node.staticWater and not node.simSwitch then updateStaticWaterWindow(node, sws) end
            end
        end
    end
    return job
end

local function closestVisualItem(a, b)
    return a[4] < b[4] or (a[4] == b[4] and a[1] < b[1])
end

local function scanVisualRing(self, job)
    local ring, offset = job.ring, job.offset
    if ring == 0 then
        job.add(0, 0)
        job.ring = 1
        return
    end

    -- Visit top/bottom, then left/right, in the original near-first order.
    local edge = 2 * (2 * ring + 1)
    local side = offset % 2 == 0 and -ring or ring
    if offset < edge then
        job.add(math.floor(offset / 2) - ring, side)
    else
        job.add(side, math.floor((offset - edge) / 2) - ring + 1)
    end
    job.offset = offset + 1
    if job.offset < 8 * ring then return end

    job.ring, job.offset = ring + 1, 0
    if ring == job.nearRing and getTimeSec ~= nil
        and (self.visualQueue == nil or self.visualQueue[self.visualCursor] == nil) then
        local near = {}
        for _, item in ipairs(job.fresh) do
            if item[4] <= 32 ^ 2 then near[#near + 1] = item end
        end
        table.sort(near, closestVisualItem)
        self.visualQueue, self.visualCursor = near, 1
    end
    if ring == job.radius then job.phase = "queue" end
end

local function appendVisualItem(self, job, item)
    local list = item[4] <= 32 ^ 2 and self.visuals[item[1]] == nil and job.urgent or job.background
    list[#list + 1] = item
end

local function stepVisualRefresh(self, job)
    local stop = self:waterDeadline(0.0007)
    local budget = stop ~= nil and 1536 or math.huge
    for work = 1, budget do
        if job.phase == "scan" then
            scanVisualRing(self, job)
        elseif job.phase == "queue" then
            local item = job.fresh[job.cursor]
            local update = job.updates[job.updateCursor]
            if item ~= nil then
                appendVisualItem(self, job, item)
                if job.cursor % 4 == 0 and update ~= nil then
                    appendVisualItem(self, job, update)
                    job.updateCursor = job.updateCursor + 1
                end
                job.cursor = job.cursor + 1
            elseif update ~= nil then
                appendVisualItem(self, job, update)
                job.updateCursor = job.updateCursor + 1
            else
                table.sort(job.urgent, closestVisualItem)
                if job.startupNear and #job.urgent == 0 then
                    self.previewNearReady = true
                    self.visualRefreshAt = 0
                end
                job.phase, job.sweeping = "sweep", true
                job.sweepKey = next(self.visuals)
                local pending = self.visualSampling
                local pendingItem = pending ~= nil and job.queued[pending.index] or nil
                if pendingItem ~= nil and (#job.urgent == 0 or pendingItem[4] <= 32 ^ 2) then
                    job.pendingItem = pendingItem
                    job.queue = {pendingItem}
                else
                    self.visualSampling = nil
                    job.queue = {}
                end
            end
        elseif job.phase == "sweep" then
            local i = job.sweepKey
            if i == nil then
                job.phase, job.cursor = "pack", 1
            else
                job.sweepKey = next(self.visuals, i)
                if not job.wanted[i] then
                    local cell = job.layer.cells[i]
                    local d2 = (cell.x - job.x) ^ 2 + (cell.z - job.z) ^ 2
                    local basin = job.count < job.limit and d2 <= job.residentRadius ^ 2
                        and self:visualBasinAt(i) or nil
                    if basin ~= nil and basin.level - visualSinkMeters + self.SHORE_TERRAIN_PADDING > self:visualFloorAt(i) then
                        job.count = job.count + 1
                    else
                        local entry = self.visuals[i]
                        if job.preview == nil and d2 > job.loadRadius ^ 2 then
                            rememberPuddle(self, job.layer, i, entry)
                        end
                        self:deleteVisualCell(entry)
                        self.visuals[i] = nil
                    end
                end
            end
        else
            local item = job.urgent[job.cursor] or job.background[job.cursor - #job.urgent]
            if item == nil then
                self.visualQueue, self.visualCursor, self.visualSelection = job.queue, 1, job.selection
                if job.selection ~= nil then job.selection.empty = job.count == 0 end
                self.visualRangeReduced = nil
                return true
            end
            if item ~= job.pendingItem then job.queue[#job.queue + 1] = item end
            job.cursor = job.cursor + 1
        end
        if stop ~= nil and work % 32 == 0 and getTimeSec() >= stop then break end
    end
    return false
end

local function renderWater(self, dt)
    if g_dedicatedServer ~= nil or g_client == nil then return end
    if not self:isActive() then return end
    local preview = not self.ready and self.startupPreview or nil
    local layer = self.ready and self.layer or (preview ~= nil and preview.layer or nil)
    if layer == nil then
        if self:hasRutWaterEnabled() then renderRuts(self) end
        return
    end
    local basins = preview ~= nil and preview.basins or self.basins
    local basinAt = preview ~= nil and preview.basinAt or self.basinAt
    if self._visualLayer ~= layer or self._visualBasins ~= basins or self._visualBasinAt ~= basinAt then
        self.visualRefreshAt = 0
        self.visualRefreshJob = nil
        self.visualSampling = nil
        self.visualQueue = nil
        self.puddleGeometryCache = nil
    end
    self._visualLayer = layer
    self._visualBasins, self._visualBasinAt = basins, basinAt
    if self.ready and self.startupPreview ~= nil then self:closeStartupPreview() end
    local camera = self:getWaterVisualCamera()
    if camera == nil then return end
    if self.waterFreezingEnabled and self.iceMaterial == nil then self:loadIceMaterial() end
    self.visuals = self.visuals or {}
    self.visualDiagnosticAt = self.visualDiagnosticAt or (g_time or 0) + 10000
    local distance = self:getVisualDistance()
    if self.appliedVisualDistance ~= distance then self:onVisualSettingsChanged() end
    local x, _, z, focusNode = self:getVisualFocus(camera)
    -- Alternate priority so sustained wheel traffic cannot starve the shoreline.
    local rutsFirst = self.waterFrame ~= nil and self.waterFrame % 2 == 0
    if rutsFirst and self:hasRutWaterEnabled() and self.updateRutWater ~= nil then
        self:updateRutWater(x, z, preview ~= nil)
    end
    local moved = self.visualFocusX == nil or (x - self.visualFocusX) ^ 2 + (z - self.visualFocusZ) ^ 2
        >= math.max(4, layer.cellMeters * 0.5) ^ 2
    if moved or self.visualFocusNode ~= focusNode then
        self.visualRefreshAt = 0
        if preview ~= nil then self.previewNearReady = false end
    end
    local refresh = self.visualRefreshJob
    if refresh ~= nil and (self.visualFocusNode ~= focusNode
        or (x - self.visualFocusX) ^ 2 + (z - self.visualFocusZ) ^ 2 > 32 ^ 2) then
        refresh = nil
        self.visualRefreshJob = nil
        self.visualQueue, self.visualSampling = nil, nil
    end
    if refresh == nil and (g_time or 0) >= (self.visualRefreshAt or 0) then
        local previous = self.visualSelection
        local unchangedDry = previous ~= nil and previous.empty and preview == nil
            and self.drainSurface == nil and (self.visualRefreshAt or 0) > 0
            and x == self.visualFocusX and z == self.visualFocusZ
            and previous.layer == layer and previous.basins == basins
            and previous.generation == self.generation and previous.revision == self.revision
            and previous.receivedRevision == self.receivedRevision
            and previous.receivedVersion == self.visualReceivedVersion
        self.visualRefreshAt = (g_time or 0) + 1000
        if not unchangedDry then
            self.visualFocusX, self.visualFocusZ, self.visualFocusNode = x, z, focusNode
            refresh = startVisualRefresh(self, layer, preview, distance, x, z)
            self.visualRefreshJob = refresh
        end
    end
    if refresh ~= nil and not self:waterBudgetSpent() and stepVisualRefresh(self, refresh) then self.visualRefreshJob = nil end
    -- One cell per frame bounds native geometry creation and terrain sampling.
    local sweeping = self.visualRefreshJob ~= nil and self.visualRefreshJob.sweeping
    local item = not sweeping and not self:waterBudgetSpent() and self.visualQueue ~= nil and self.visualQueue[self.visualCursor] or nil
    local existing = item ~= nil and self.visuals[item[1]] or nil
    if existing ~= nil and not item.wasVisible and existing.generation == self.generation
        and math.abs(existing.level - item[2]) <= 0.004 then
        self.visualSampling = nil
        self.visualCursor = self.visualCursor + 1
    elseif item ~= nil and preview == nil and existing == nil
        and restorePuddle(self, layer, item[1], item[2]) then
        self.visualSampling = nil
        self.visualCursor = self.visualCursor + 1
    elseif item ~= nil then
        local previous = existing
        local pending = self.visualSampling
        local samples = previous ~= nil and previous.generation == self.generation and previous.samples or nil
        if pending ~= nil and pending.index == item[1] then samples = pending.samples end
        local complete
        samples, complete = self:prepareMapWaterSamples(item[1], samples, item[3])
        if complete then
            self.visualSampling = nil
            self:createVisualCell(item[1], item[2], samples)
            if previous ~= nil then
                self:transferWaterContact(previous, self.visuals[item[1]])
                self:deleteVisualCell(previous)
            end
            self.visualCursor = self.visualCursor + 1
        else self.visualSampling = {index = item[1], samples = samples} end
    end
    if not rutsFirst and self:hasRutWaterEnabled() and self.updateRutWater ~= nil then self:updateRutWater(x, z, preview ~= nil) end
    self:updateWheelFoam()
    if not self.visualDiagnosticReported and (g_time or 0) >= self.visualDiagnosticAt and Logging ~= nil then
        self.visualDiagnosticReported = true
        local surfaces, simulated = 0, 0
        for _, entry in pairs(self.visuals) do for _, node in ipairs(entry.nodes) do
            surfaces = surfaces + 1
            if node.waves then simulated = simulated + 1 end
        end end
        Logging.info("[LocalPuddles] Visual status: ready=%s surfaces=%d waves=%d empty=%d native=%d failed=%d focus=%.1f,%.1f range=%.0fm",
            tostring(self.ready), surfaces, simulated, self.visualEmptyCells or 0, self.visualNativeSkipped or 0,
            self.visualShapeFailures or 0, x, z, distance)
    end
end

function LocalPuddleSystem:updateVisuals(dt)
    runWaterFrame(self, renderWater, dt)
end

function LocalPuddleSystem:updateIndependentRutVisuals()
    runWaterFrame(self, renderRuts)
end
