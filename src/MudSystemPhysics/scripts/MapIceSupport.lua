-- Bounded solid supports beneath the existing ice surface. Source water
-- contours remain the boundary test, including at banks and small islands.
local modDirectory = g_currentModDirectory or ""
local tileSize, loadRadius, retainRadius = 1, 16, 24
local corners = {{-0.5,-0.5},{0.5,-0.5},{0.5,0.5},{-0.5,0.5}}

function MapWaterIce:removeSolidSupport(tile)
    self.solidNodes[tile.node] = nil
    self.supportNodes[tile.node] = nil
    removeFromPhysics(tile.node)
    delete(tile.node)
    for _, key in ipairs(tile.keys) do self.supportTiles[key] = nil end
    self.supportMeshes[tile.node] = nil
    self.supportTileCount = self.supportTileCount - 1
end

function MapWaterIce:clearSolidSupports()
    for _, tile in pairs(self.supportMeshes or {}) do self:removeSolidSupport(tile) end
    self.supportTiles, self.supportQueue, self.supportOrigins = nil, nil, nil
    self.supportBuild, self.supportRetryAt = nil, nil
    self.supportMeshes = nil
    self.supportNodes = nil
    self.supportRejected = nil
    self.supportTileCount = 0
    self.supportRefreshAt = 0
end

function MapWaterIce:spawnSolidSupport(x, z, level, size, keys)
    local node = clone(self.supportTemplate, false, false, false)
    if node == nil or node == 0 then return nil end
    removeFromPhysics(node)
    link(getRootNode(), node)
    -- A small overlap covers cooking/contact margins at cell boundaries.
    local sx, sz = self.supportScaleX * (size + 0.02), self.supportScaleZ * (size + 0.02)
    setScale(node, sx, 1, sz)
    setWorldTranslation(node, x - self.supportCenterX * sx,
        level - self.supportTopY, z - self.supportCenterZ * sz)
    setCollisionFilter(node, CollisionFlag.STATIC_OBJECT, CollisionPreset.STATIC_OBJECT.mask)
    setVisibility(node, true)
    setIsNonRenderable(node, true)
    addToPhysics(node)
    self.solidNodes[node] = true
    self.supportNodes = self.supportNodes or {}
    self.supportNodes[node] = true
    local tile = {node = node, x = x, z = z, level = level, size = size, keys = keys}
    self.supportMeshes = self.supportMeshes or {}
    self.supportMeshes[node] = tile
    for _, key in ipairs(keys) do self.supportTiles[key] = tile end
    self.supportTileCount = (self.supportTileCount or 0) + 1
    return tile
end

function MapWaterIce:mergeSolidSupports(gx, gz)
    local x0, z0 = math.floor(gx / 4) * 4, math.floor(gz / 4) * 4
    local tiles, keys, minimum, maximum = {}, {}, math.huge, -math.huge
    for dz = 0, 3 do for dx = 0, 3 do
        local key = (x0 + dx) .. ":" .. (z0 + dz)
        local tile = self.supportTiles[key]
        if tile == nil or tile.size ~= 1 then return end
        minimum, maximum = math.min(minimum, tile.level), math.max(maximum, tile.level)
        tiles[#tiles + 1], keys[#keys + 1] = tile, key
    end end
    if maximum - minimum > 0.02 then return end
    -- Create first so a clone failure leaves every existing support intact.
    local merged = self:spawnSolidSupport(x0 + 2, z0 + 2, maximum, 4, keys)
    if merged == nil then return end
    for _, tile in ipairs(tiles) do self:removeSolidSupport(tile) end
    for _, key in ipairs(keys) do self.supportTiles[key] = merged end
end

function MapWaterIce:onSolidSupportProbe(node, _, y)
    if node == 0 or (self.supportNodes ~= nil and self.supportNodes[node]) then return false end
    if self.supportProbeHeight == nil or y > self.supportProbeHeight then
        self.supportProbeHeight = y
        self.supportProbeIsIce = self.solidNodes[node] == true
        self.supportProbeIsTerrain = node == g_terrainNode
            or CollisionFlag.getHasGroupFlagSet(node, CollisionFlag.TERRAIN)
            or CollisionFlag.getHasGroupFlagSet(node, CollisionFlag.TERRAIN_DELTA)
    end
    return false
end

function MapWaterIce:probeSolidSupport(x, y, z)
    self.supportProbeHeight = nil
    self.supportProbeIsIce = false
    self.supportProbeIsTerrain = false
    raycastAll(x, y + 4, z, 0, -1, 0, 8, "onSolidSupportProbe", self,
        bit32.bor(CollisionFlag.STATIC_OBJECT, CollisionFlag.TERRAIN, CollisionFlag.TERRAIN_DELTA))
    return self.supportProbeHeight, self.supportProbeIsIce, self.supportProbeIsTerrain
end

function MapWaterIce:createSolidSupport(item)
    if (self.supportTileCount or 0) >= 4096 then return end
    local x, z = (item.x + 0.5) * tileSize, (item.z + 0.5) * tileSize
    local minimum, maximum
    local function sample(px, pz)
        local height, ice, terrain = self:probeSolidSupport(px, item.y, pz)
        if height == nil then return true end
        if not (ice or terrain) then return false end
        if ice then
            minimum = math.min(minimum or height, height)
            maximum = math.max(maximum or height, height)
        end
        return true
    end
    if not sample(x, z) then return end
    for _, offset in ipairs(corners) do
        if not sample(x + offset[1], z + offset[2]) then return end
    end
    -- One shoreline row may extend under terrain. At least one point in this
    -- meter cell must still touch the original ice, so it cannot grow inland.
    if minimum == nil then return end
    -- Sloping water geometry keeps the original support. Do not build steps.
    if maximum - minimum > 0.02 then return end
    if self:spawnSolidSupport(x, z, maximum + 0.005, 1, {item.key}) == nil then return end
    self:mergeSolidSupports(item.x, item.z)
    return true
end

local function addSupportOrigin(ice, origins, x, y, z)
    if ice.mayIntersectIce == nil or ice:mayIntersectIce(x, z, retainRadius + 4) then
        origins[#origins + 1] = {x = x, y = y, z = z}
    end
end

local function sameOrigins(a, b)
    if a == nil or #a ~= #b then return false end
    for index, origin in ipairs(b) do
        local previous = a[index]
        if previous.x ~= origin.x or previous.y ~= origin.y or previous.z ~= origin.z then return false end
    end
    return true
end

local function stepSupportQueue(ice, job, deadline)
    local radius = math.ceil(loadRadius / tileSize)
    for work = 1, 512 do
        local ring = job.ring
        local origin = job.origins[job.origin]
        if origin == nil then
            table.sort(job.queue, function(a, b)
                return a.distance < b.distance or (a.distance == b.distance and a.key < b.key)
            end)
            if ring == radius or #job.origins == 0 then
                ice.supportBuild = nil
                ice.supportRejected, ice.supportRetryAt = job.rejected, job.retryAt
            else
                job.ring, job.origin, job.offset = ring + 1, 1, 0
            end
            if #job.queue > 0 or ice.supportBuild == nil then
                ice.supportQueue, ice.supportCursor = job.queue, 1
                job.queue = {}
                return
            end
        else
            local dx, dz = 0, 0
            if ring > 0 then
                local side = math.floor(job.offset / (2 * ring))
                local offset = job.offset % (2 * ring)
                if side == 0 then dx, dz = -ring + offset, -ring
                elseif side == 1 then dx, dz = ring, -ring + offset
                elseif side == 2 then dx, dz = ring - offset, ring
                else dx, dz = -ring, ring - offset end
            end
            local gx = math.floor(origin.x / tileSize) + dx
            local gz = math.floor(origin.z / tileSize) + dz
            local x, z = (gx + 0.5)*tileSize, (gz + 0.5)*tileSize
            local d2 = (x - origin.x)^2 + (z - origin.z)^2
            if d2 <= loadRadius^2 and (ice.mayIntersectIce == nil or ice:mayIntersectIce(x, z, tileSize)) then
                local key = gx .. ":" .. gz
                if ice.supportTiles[key] == nil then
                    local retryAt = ice.supportRejected[key]
                    local item = job.byKey[key]
                    if retryAt ~= nil and retryAt > job.now then
                        job.rejected[key] = retryAt
                        job.retryAt = math.min(job.retryAt or retryAt, retryAt)
                    elseif item == nil then
                        item = {key=key, x=gx, z=gz, y=origin.y, distance=d2, ring=ring}
                        job.byKey[key] = item
                        job.queue[#job.queue + 1] = item
                    elseif item.ring == ring and d2 < item.distance then
                        item.y, item.distance = origin.y, d2
                    end
                end
            end
            job.offset = job.offset + 1
            if job.offset >= math.max(1, 8 * ring) then
                job.origin, job.offset = job.origin + 1, 0
            end
        end
        if work % 16 == 0 and deadline ~= nil and getTimeSec() >= deadline then break end
    end
end

function MapWaterIce:updateSolidSupports()
    if self.supportUnavailable or next(self.solidNodes or {}) == nil then return end
    if self.supportHolder == nil then
        local holder = loadI3DFile(modDirectory .. "assets/mapIceSupport.i3d", false, false, false)
        if holder == nil or holder == 0 then
            self.supportUnavailable = true
            Logging.warning("[MapWaterIce] Solid ice support asset failed to load")
            return
        end
        local template = getChildAt(holder, 0)
        if template == nil or template == 0 then
            delete(holder)
            self.supportUnavailable = true
            Logging.warning("[MapWaterIce] Solid ice support asset has no shape")
            return
        end
        link(getRootNode(), holder)
        setVisibility(holder, false)
        -- Keep a harmless template actor in the scene until the physics
        -- broadphase exposes its bounds. The result can be nil this frame.
        setCollisionFilter(template, 0, 0)
        self.supportHolder, self.supportTemplate = holder, template
        self.supportScaleX, self.supportScaleZ = nil, nil
        self.supportMeasureStarted = g_time or 0
        self.supportMeasureWarned = nil
        addToPhysics(template)
    end
    if self.supportScaleX == nil then
        local template = self.supportTemplate
        -- Measure the actual authored collision asset, including its pivot.
        -- Never assume its width matches the grid spacing.
        local minX, maxX, minY, maxY, minZ, maxZ = getRigidBodyAABB(template)
        if minX == nil then
            if not self.supportMeasureWarned and (g_time or 0) - self.supportMeasureStarted >= 2000 then
                self.supportMeasureWarned = true
                Logging.warning("[MapWaterIce] Waiting for solid ice support physics bounds; initialization will retry")
            end
            return
        end
        removeFromPhysics(template)
        if maxX <= minX or maxZ <= minZ then
            self.supportUnavailable = true
            Logging.warning("[MapWaterIce] Solid ice support has invalid dimensions: %.3f %.3f",
                maxX - minX, maxZ - minZ)
            return
        end
        self.supportScaleX, self.supportScaleZ = tileSize / (maxX - minX), tileSize / (maxZ - minZ)
        self.supportCenterX, self.supportCenterZ, self.supportTopY = (minX + maxX) / 2, (minZ + maxZ) / 2, maxY
        Logging.info("[MapWaterIce] Solid ice supports ready: merged 4m supports, 1m shore grid, source size=%.3f %.3f %.3f",
            maxX - minX, maxY - minY, maxZ - minZ)
    end
    local now = g_time or 0
    self.supportTiles = self.supportTiles or {}
    self.supportRejected = self.supportRejected or {}
    local deadline = getTimeSec ~= nil and getTimeSec() + 0.002 or nil
    if now >= (self.supportRefreshAt or 0) then
        self.supportRefreshAt = now + 1000
        local origins = {}
        local mission = g_currentMission
        for _, vehicle in ipairs(mission.vehicles or {}) do
            if vehicle.rootNode ~= nil and vehicle.rootNode ~= 0 and vehicle.isAddedToPhysics ~= false then
                local x, y, z = getWorldTranslation(vehicle.rootNode)
                addSupportOrigin(self, origins, x, y, z)
            end
        end
        local players = mission.playerSystem ~= nil and mission.playerSystem.players or {}
        local localPlayerListed = false
        for _, player in pairs(players) do
            if player == g_localPlayer then localPlayerListed = true end
            if player.getPosition ~= nil then
                local x, y, z = player:getPosition()
                addSupportOrigin(self, origins, x, y, z)
            end
        end
        if not localPlayerListed and g_localPlayer ~= nil and g_localPlayer.getPosition ~= nil then
            local x, y, z = g_localPlayer:getPosition()
                addSupportOrigin(self, origins, x, y, z)
        end
        local changed = not sameOrigins(self.supportOrigins, origins)
        if changed or ((self.supportRetryAt or math.huge) <= now and self.supportBuild == nil) then
            self.supportBuild = {origins=origins, origin=1, ring=0, offset=0, now=now,
                queue={}, byKey={}, rejected={}}
            if changed then self.supportQueue, self.supportCursor = nil, 1 end
        end
        for _, tile in pairs(self.supportMeshes or {}) do
            local retain = false
            for _, origin in ipairs(origins) do
                if (tile.x - origin.x)^2 + (tile.z - origin.z)^2 <= retainRadius^2 then
                    retain = true
                    break
                end
            end
            if not retain then
                self:removeSolidSupport(tile)
            end
        end
        self.supportOrigins = origins
    end
    if self.supportBuild ~= nil
        and (self.supportQueue == nil or self.supportQueue[self.supportCursor] == nil) then
        stepSupportQueue(self, self.supportBuild, deadline)
    end
    if deadline ~= nil and getTimeSec() >= deadline then return end
    -- Each item may do five native rays plus collider cooking. Keep the count
    -- limit, and yield after a slow item rather than doing eight slow items.
    for work = 1, 8 do
        local item = self.supportQueue ~= nil and self.supportQueue[self.supportCursor] or nil
        if item == nil then break end
        self.supportCursor = self.supportCursor + 1
        if self.supportTiles[item.key] == nil and not self:createSolidSupport(item) then
            local retryAt = now + 5000
            self.supportRejected[item.key] = retryAt
            self.supportRetryAt = math.min(self.supportRetryAt or retryAt, retryAt)
            local job = self.supportBuild
            if job ~= nil then
                job.rejected[item.key] = retryAt
                job.retryAt = math.min(job.retryAt or retryAt, retryAt)
            end
        end
        if deadline ~= nil and getTimeSec() >= deadline then break end
    end
end
