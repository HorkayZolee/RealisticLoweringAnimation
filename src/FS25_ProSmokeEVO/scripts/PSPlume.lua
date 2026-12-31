-- ProSmoke EVO: the smoke of one exhaust pipe. Five particle systems of effects/psSmoke.i3d:
--   thin / mid / dense   the soot in three densities. The density of a puff cannot be changed once it is in the air, so
--                        the load decides which of the three the engine feeds: every puff keeps the look it left with
--   veil                 large soft puffs that join the lumps of the plume
--   haze                 grey exhaust at idle, white smoke of a cold engine
-- The puffs live in world space: standing they pile up above the tractor, driving they form a trail.
PSPlume = {}
local P = PSPlume
local clamp, lerp, exists = PSUtil.clamp, PSUtil.lerp, PSUtil.exists

P.FILE = "effects/psSmoke.i3d"
P.SYSTEMS = {
    -- rate = puffs per second at full smoke, fileRate = the rate of the file, ref = speed (m/s) of the file,
    -- soft = soft edge against objects (m)
    {name = "psHaze",      id = "haze",  rate = 26,  fileRate = 80,  ref = 3.5, speed = 0.7, bounds = 14, soft = 0.15},
    {name = "psVeil",      id = "veil",  rate = 34,  fileRate = 90,  ref = 4.0, speed = 0.8, bounds = 16, soft = 0.25},
    {name = "psSootThin",  id = "thin",  rate = 130, fileRate = 300, ref = 5.0, speed = 1.0, bounds = 14, soft = 0.08},
    {name = "psSootMid",   id = "mid",   rate = 130, fileRate = 300, ref = 5.0, speed = 1.0, bounds = 14, soft = 0.08},
    {name = "psSootDense", id = "dense", rate = 130, fileRate = 300, ref = 5.0, speed = 1.0, bounds = 14, soft = 0.08}
}
P.DENSITY = {thin = 0.40, mid = 1.5, dense = 4.2, veil = 1.1, haze = 0.22}     -- as in the file
P.LEVELS = {0.18, 0.45, 1.0}        -- soot value at which only the thin / mid / dense puffs are fed
P.EXIT_IDLE, P.EXIT_GAIN = 1.5, 4.0 -- m/s, speed of the gas at the pipe
P.WOBBLE = 0.30                     -- the jet swings to the sides (part of its speed) ...
P.WOBBLE_HOLD = {0.06, 0.22}        -- s, ... into a new direction after this time
P.JITTER = 0.30                     -- every puff leaves a little beside the direction of the jet
P.CALM = 2.5                        -- m/s, driving: the wind of the drive holds the jet together
P.RISE = 0.38                       -- m/s, average rise of the warm smoke (the lift of the file)
P.EMITTER = 0.1                     -- m, size of the emitter plane in the file
P.STRETCH_FROM = 0.03               -- m per frame, from here on the puffs of a frame are spread along the driven path
P.MAX_STEP = 4                      -- m per frame, more is a reset of the vehicle
P.REBASE = 50000                    -- m, the drift with the wind starts again at 0
P.RESET_TIME = 9000                 -- ms, or after the pipe was off this long
P.QUALITY = {{count = 0.45, size = 1.22, density = 1.25}, {count = 0.70, size = 1.10, density = 1.12}, {count = 1, size = 1, density = 1}, {count = 1.45, size = 0.94, density = 0.90}}
P.MAX_PARTICLES = 1500
P.COLORS = {
    -- cool black .. warm brown (setting "tone")
    thick = {{0.0125, 0.0130, 0.0145}, {0.0185, 0.0140, 0.0110}},
    fine  = {{0.0580, 0.0600, 0.0660}, {0.0850, 0.0600, 0.0420}},
    haze  = {{0.130, 0.120, 0.110}, {0.220, 0.200, 0.180}},
    white = {{0.620, 0.640, 0.680}, {0.750, 0.770, 0.800}}
}
P.OFFSET = 0.10                     -- m, the smoke starts this far in front of the mouth of the pipe
P.LEAD = 0.6                        -- driving: the engine shows new puffs up to a frame late (part of the way of a frame)
P.CLASSES = {
    -- cars, pickups, quads and motorbikes: a small, thin and short smoke
    car  = {size = 0.50, speed = 0.55, life = 0.60, density = 0.45, count = 0.75, offset = 0.05},
    bike = {size = 0.32, speed = 0.45, life = 0.50, density = 0.35, count = 0.60, offset = 0.03},
    machine = {size = 1, speed = 1, life = 1, density = 1, count = 1, offset = P.OFFSET}
}
P.loadFailed = false

local function positive(v, fallback)
    if PSUtil.isNumber(v) and v > 0 then
        return v
    end
    return fallback
end

-- the driver sits below a pipe that ends beside the cab: the smoke is led past it
local function getCabin(vehicle, linkNode)
    local cam = nil
    local spec = vehicle.spec_enterable
    if spec ~= nil and spec.cameras ~= nil then
        for _, c in ipairs(spec.cameras) do
            if c.isInside and exists(c.cameraNode) then
                cam = c.cameraNode
                break
            end
        end
    end
    if cam == nil or not exists(vehicle.rootNode) then
        return nil
    end
    local tx, ty, tz = localToLocal(linkNode, vehicle.rootNode, 0, 0, 0)
    local cx, cy, cz = localToLocal(cam, vehicle.rootNode, 0, 0, 0)
    local below = cy + 0.85 - ty
    local dx, dz = tx - cx, tz - cz
    if below <= 0 or math.abs(dx) > 1.6 or dz < -1.6 or dz > 3 then
        return nil
    end
    return {side = dx > 0.25 and 1 or (dx < -0.25 and -1 or 0), strength = clamp(below / 0.8, 0.25, 1)}
end

function P.new(vehicle, effect, share, class)
    local filename = Utils.getFilename(P.FILE, PSUtil.MOD_DIR)
    local root, requestId = g_i3DManager:loadSharedI3DFile(filename, false, false)
    if root == nil or root == 0 then
        if requestId ~= nil then
            g_i3DManager:releaseSharedI3DFile(requestId)
        end
        if not P.loadFailed then
            P.loadFailed = true
            PSUtil.warning("'%s' could not be loaded, the exhaust effect of the game is used", filename)
        end
        return nil
    end
    local systems = {}
    local world = getRootNode()
    local anchor = createTransformGroup("psAnchor")
    link(effect.node, anchor)
    for _, cfg in ipairs(P.SYSTEMS) do
        local node = getChild(root, cfg.name)
        local geometry = exists(node) and getNumOfChildren(node) > 0 and getGeometry(node) or 0
        if geometry ~= nil and geometry ~= 0 then
            local shape = getChildAt(node, 0)
            setEmittingState(geometry, false)
            link(anchor, shape)
            setTranslation(shape, 0, 0, 0)
            setRotation(shape, 0, 0, 0)
            link(world, node)
            setTranslation(node, 0, 0, 0)
            setRotation(node, 0, 0, 0)
            -- the node stays at the origin of the map (plus the drift of the wind), so it must never be clipped by its distance
            setClipDistance(node, 60000)
            setEmitterShape(geometry, shape)
            systems[cfg.id] = {cfg = cfg, node = node, shape = shape, geometry = geometry, on = false, count = -1, speed = -1, base = {
                speed = positive(getParticleSystemSpeed(geometry), cfg.ref * 0.001),
                random = positive(getParticleSystemSpeedRandom(geometry), cfg.ref * 0.0005),
                scale = positive(getParticleSystemSpriteScaleX(geometry), 0.4),
                gain = positive(getParticleSystemSpriteScaleXGain(geometry), 0.0004),
                life = positive(getParticleSystemLifespan(geometry), 4000)
            }}
        end
    end
    delete(root)
    if systems.haze == nil or systems.dense == nil or systems.mid == nil or systems.thin == nil or systems.veil == nil then
        for _, s in pairs(systems) do
            delete(s.node)
        end
        delete(anchor)
        g_i3DManager:releaseSharedI3DFile(requestId)
        if not P.loadFailed then
            P.loadFailed = true
            PSUtil.warning("'%s' is not complete, the exhaust effect of the game is used", filename)
        end
        return nil
    end
    -- small tractor .. large machine: the size the author of the vehicle gave the effect of the game
    class = P.CLASSES[class] or P.CLASSES.machine
    local size = clamp(0.62 + 0.62 * (effect.maxRpmScale or 0.6), 0.75, 1.20)
    if class ~= P.CLASSES.machine then
        size = class.size
    end
    return {
        effect = effect, linkNode = effect.node, anchor = anchor, systems = systems, requestId = requestId, share = share or 1,
        size = size, class = class, cabin = getCabin(vehicle, effect.node), driftX = 0, driftY = 0, driftZ = 0,
        wx = 0, wz = 0, tx = 0, tz = 0, hold = 0, cold = 0, coldSet = -1, revision = -1, clip = -1, offTime = nil
    }
end

function P.delete(e)
    for _, s in pairs(e.systems) do
        if exists(s.node) then
            setEmittingState(s.geometry, false)
            delete(s.node)
        end
    end
    e.systems = {}
    if exists(e.anchor) then
        delete(e.anchor)
    end
    if e.requestId ~= nil then
        g_i3DManager:releaseSharedI3DFile(e.requestId)
        e.requestId = nil
    end
end

local function setOn(s, on)
    if s.on ~= on then
        s.on = on
        setEmittingState(s.geometry, on)
    end
end

-- no new smoke, the puffs in the air go on
function P.stop(e)
    for _, s in pairs(e.systems) do
        setOn(s, false)
    end
    e.lastX = nil
    if e.offTime == nil then
        e.offTime = g_time
    end
end

local function mix(c, t)
    return lerp(c[1][1], c[2][1], t), lerp(c[1][2], c[2][2], t), lerp(c[1][3], c[2][3], t)
end

-- values of the menu (they apply to the puffs in the air as well)
local function applySettings(e, v)
    local q = P.QUALITY[v.quality] or P.QUALITY[3]
    local size = e.size * v.size * q.size
    local class = e.class
    local duration = v.duration * class.life
    local r, g, b = mix(P.COLORS.thick, v.tone)
    local tr, tg, tb = mix(P.COLORS.fine, v.tone)
    for id, s in pairs(e.systems) do
        local base = s.base
        setParticleSystemSpriteScaleX(s.geometry, base.scale * size)
        setParticleSystemSpriteScaleY(s.geometry, base.scale * size)
        setParticleSystemSpriteScaleXGain(s.geometry, base.gain * size / math.max(duration, 0.25) ^ 0.5)
        setParticleSystemSpriteScaleYGain(s.geometry, base.gain * size / math.max(duration, 0.25) ^ 0.5)
        setParticleSystemLifespan(s.geometry, base.life * duration, false)
        setMaxNumOfParticles(s.geometry, math.min(P.MAX_PARTICLES, math.floor(s.cfg.rate * q.count * 2 * base.life * 0.001 * duration) + 20))
        if id ~= "haze" then
            setShaderParameter(s.node, "colorAlpha", r, g, b, P.DENSITY[id] * v.density * q.density * class.density, false)
            setShaderParameter(s.node, "thinColor", tr, tg, tb, 0.85, false)
        end
        s.count = -1
    end
    e.coldSet = -1
end

local function applyHaze(e, v, cold)
    local q = P.QUALITY[v.quality] or P.QUALITY[3]
    local c, w = P.COLORS.haze, P.COLORS.white
    local k = clamp(cold, 0, 1)
    local density = lerp(P.DENSITY.haze * (0.6 + 0.4 * v.idle), 1.0, k) * v.density * q.density * e.class.density
    local s = e.systems.haze
    setShaderParameter(s.node, "colorAlpha", lerp(c[1][1], w[1][1], k), lerp(c[1][2], w[1][2], k), lerp(c[1][3], w[1][3], k), density, false)
    setShaderParameter(s.node, "thinColor", lerp(c[2][1], w[2][1], k), lerp(c[2][2], w[2][2], k), lerp(c[2][3], w[2][3], k), 0.85, false)
end

-- direction of the smoke at the pipe and place of the emitter plane; returns the speed factor
local function updateAnchor(vehicle, e, v, dt, speed, exit, wind)
    local linkNode = e.linkNode
    local px, py, pz = getWorldTranslation(linkNode)
    local mx, my, mz, way = 0, 0, 0, 0
    if e.lastX ~= nil then
        mx, my, mz = px - e.lastX, py - e.lastY, pz - e.lastZ
        way = math.sqrt(mx * mx + my * my + mz * mz)
        if way > P.MAX_STEP then
            way = 0
        end
    end
    e.lastX, e.lastY, e.lastZ = px, py, pz
    e.x, e.y, e.z = px, py, pz

    local dx, dy, dz = localDirectionToWorld(linkNode, 0, 1, 0)
    if dy > 0.35 then
        -- hot gas rises: an upright pipe blows upwards whatever the cut of its tip
        local h = math.sqrt(dx * dx + dz * dz)
        local limit = dy * 0.27
        if h > limit then
            local k = lerp(1, limit / h, clamp((dy - 0.35) / 0.25, 0, 1))
            dx, dz = dx * k, dz * k
        end
    end
    local boost = 1
    local cabin = e.cabin
    if cabin ~= nil then
        local k = cabin.strength * (0.20 + 0.45 * clamp(speed / 12, 0, 1))
        boost = 1 + 0.35 * cabin.strength * clamp(speed / 12, 0, 1)
        if cabin.side ~= 0 then
            local sx, sy, sz = localDirectionToWorld(vehicle.rootNode, cabin.side, 0, 0)
            dx, dy, dz = dx + sx * k, dy + sy * k + 0.15 * cabin.strength, dz + sz * k
        else
            dy = dy + 0.9 * k
        end
    end
    -- a storm bends the jet over right at the pipe
    local lean = math.min(math.max(wind.speed * v.wind - 4, 0) * 0.5 / math.max(exit, 0.5), 0.85)
    dx, dz = dx + wind.x * lean, dz + wind.z * lean

    local calm = v.turbulence / (1 + speed / P.CALM)
    e.hold = e.hold - dt
    if e.hold <= 0 then
        e.hold = lerp(P.WOBBLE_HOLD[1], P.WOBBLE_HOLD[2], math.random())
        local a, r = math.random() * 2 * math.pi, P.WOBBLE * math.sqrt(math.random())
        e.tx, e.tz = math.cos(a) * r, math.sin(a) * r
    end
    local k = 1 - math.exp(-dt / 0.05)
    e.wx, e.wz = e.wx + (e.tx - e.wx) * k, e.wz + (e.tz - e.wz) * k
    dx, dz = dx + e.wx * calm, dz + e.wz * calm
    local l = math.sqrt(dx * dx + dy * dy + dz * dz)
    if l < 0.001 then
        dx, dy, dz, l = 0, 1, 0, 1
    end
    dx, dy, dz = dx / l, dy / l, dz / l

    local stretch = 1
    if way > P.STRETCH_FROM then
        mx, my, mz = mx / way, my / way, mz / way
        -- a pipe that points along the path is turned a little across it, so the plane can hold the path
        local dot = dx * mx + dy * my + dz * mz
        local across = clamp((math.abs(dot) - 0.6) / 0.3, 0, 1) * clamp((speed - 2) / 4, 0, 1)
        local nx, ny, nz = dx - (mx * dot + 0.25 * mx * my) * across, dy - (my * dot - 0.25 * (1 - my * my)) * across, dz - (mz * dot + 0.25 * mz * my) * across
        local nl = math.sqrt(nx * nx + ny * ny + nz * nz)
        if nl > 0.05 then
            nx, ny, nz = nx / nl, ny / nl, nz / nl
            local ux, uy, uz = ny * mz - nz * my, nz * mx - nx * mz, nx * my - ny * mx
            local ul = math.sqrt(ux * ux + uy * uy + uz * uz)
            if ul > 0.05 then
                stretch = (way * math.min(ul, 1) + P.EMITTER) / P.EMITTER
                local lnx, lny, lnz = worldDirectionToLocal(linkNode, nx, ny, nz)
                local lux, luy, luz = worldDirectionToLocal(linkNode, ux / ul, uy / ul, uz / ul)
                setDirection(e.anchor, lnx, lny, lnz, lux, luy, luz)
                local shift = (P.LEAD - 0.5) * way
                local sx, sy, sz = worldDirectionToLocal(linkNode, mx * shift, my * shift, mz * shift)
                setTranslation(e.anchor, sx, sy + e.class.offset, sz)
            end
        end
    end
    if stretch == 1 then
        local lx, ly, lz = worldDirectionToLocal(linkNode, dx, dy, dz)
        if math.abs(lz) < 0.9 then
            setDirection(e.anchor, lx, ly, lz, 0, 0, 1)
        else
            setDirection(e.anchor, lx, ly, lz, 1, 0, 0)
        end
        setTranslation(e.anchor, 0, e.class.offset, 0)
    end
    if stretch ~= e.stretch then
        e.stretch = stretch
        setScale(e.anchor, stretch, 1, 1)
    end
    local jitter = P.JITTER * calm
    for _, s in pairs(e.systems) do
        if s.on then
            local a, r = math.random() * 2 * math.pi, jitter * math.sqrt(math.random())
            setRotation(s.shape, math.cos(a) * r, math.sin(a) * r / stretch, 0)
        end
    end
    return boost
end

-- transparent objects are sorted by their bounding sphere: around the smoke, one behind the other seen from the camera
local function updateBounds(e, v, cx, cy, cz)
    local x, y, z = e.x, e.y + 2, e.z
    local vx, vy, vz = cx - x, cy - y, cz - z
    local l = math.max(math.sqrt(vx * vx + vy * vy + vz * vz), 0.1)
    vx, vy, vz = vx / l, vy / l, vz / l
    for i, cfg in ipairs(P.SYSTEMS) do
        local o = i * 0.4
        setShapeBoundingSphere(e.systems[cfg.id].node, x + vx * o - e.driftX, y + vy * o - e.driftY, z + vz * o - e.driftZ, cfg.bounds * math.max(v.size, 1) * math.max(v.duration, 1))
    end
end

local function feed(s, count, exit)
    if count < 0.004 then
        setOn(s, false)
        return
    end
    count = math.min(count, 1)
    if math.abs(count - s.count) > 0.008 then
        s.count = count
        setEmitCountScale(s.geometry, count)
    end
    local speed = exit * s.cfg.speed
    if math.abs(speed - s.speed) > 0.05 then
        s.speed = speed
        local f = speed / s.cfg.ref
        setParticleSystemSpeed(s.geometry, s.base.speed * f)
        setParticleSystemSpeedRandom(s.geometry, s.base.random * f)
    end
    setOn(s, true)
end

-- shares of the three densities: the stream stays closed at every load
function P.getLevels(soot)
    local a, b, c = unpack(P.LEVELS)
    if soot <= 0.02 then
        return 0, 0, 0
    elseif soot < a then
        return soot / a, 0, 0
    elseif soot < b then
        local k = (soot - a) / (b - a)
        return 1 - k, k, 0
    end
    local k = math.min((soot - b) / (c - b), 1)
    return 0, 1 - k, k
end

-- engine: state of PSEngine, strength of the vehicle (cars smoke less), dt in s
function P.update(vehicle, e, engine, v, strength, dt, speed, wind, camera)
    if not exists(e.linkNode) or not exists(e.anchor) then
        return
    end
    if not getEffectiveVisibility(e.linkNode) then
        P.stop(e)
        return
    end
    if e.revision ~= v.revision then
        e.revision = v.revision
        applySettings(e, v)
    end
    if e.offTime ~= nil then
        if g_time - e.offTime > P.RESET_TIME * math.max(v.duration, 1) then
            e.driftX, e.driftY, e.driftZ = 0, 0, 0
        end
        e.offTime = nil
    end

    -- the air carries the smoke away: the particle systems move with it
    local w = math.min(wind.speed * 0.9 * v.wind, 16) * dt
    e.driftX, e.driftY, e.driftZ = e.driftX + wind.x * w, e.driftY + (v.rise - 1) * P.RISE * dt, e.driftZ + wind.z * w
    if e.driftX * e.driftX + e.driftY * e.driftY + e.driftZ * e.driftZ > P.REBASE * P.REBASE then
        e.driftX, e.driftY, e.driftZ = 0, 0, 0
    end
    for _, s in pairs(e.systems) do
        setTranslation(s.node, e.driftX, e.driftY, e.driftZ)
    end

    local soot = engine.soot
    local exit = (P.EXIT_IDLE + P.EXIT_GAIN * engine.flow) * v.speed * lerp(0.9, 1.1, clamp((e.size - 0.75) / 0.45, 0, 1)) * e.class.speed + 0.06 * speed
    exit = exit * updateAnchor(vehicle, e, v, dt, speed, exit, wind)

    local q = P.QUALITY[v.quality] or P.QUALITY[3]
    -- driving stretches the plume: more puffs per second keep it closed
    local amount = q.count * e.share * (1 + math.min(speed / 9, 1) * 0.9) * camera.count * e.class.count
    local thin, mid, dense = P.getLevels(soot)
    local sys = e.systems
    for id, share in pairs({thin = thin, mid = mid, dense = dense, veil = clamp((soot - 0.15) / 0.4, 0, 1)}) do
        local cfg = sys[id].cfg
        feed(sys[id], share * amount * cfg.rate / cfg.fileRate, exit)
    end

    e.cold = e.cold + (engine.cold - e.cold) * (1 - math.exp(-dt / 0.8))
    if math.abs(e.cold - e.coldSet) > 0.02 then
        e.coldSet = e.cold
        applyHaze(e, v, e.cold)
    end
    local haze = (0.55 * v.idle * (1 - 0.4 * math.min(soot, 1)) + 1.3 * e.cold * (1 - 0.7 * math.min(soot, 1))) * strength * engine.fired
    feed(sys.haze, haze * amount * sys.haze.cfg.rate / sys.haze.cfg.fileRate, exit)

    if camera.clip ~= e.clip then
        e.clip = camera.clip
        for _, s in pairs(sys) do
            setShaderParameter(s.node, "viewClip", camera.clip, 0.7, s.cfg.soft, 1, false)
        end
    end
    updateBounds(e, v, camera.x, camera.y, camera.z)
end
