-- ProSmoke EVO: what the diesel engine burns. Black smoke appears while there is more fuel than air: right after the
-- throttle opens the turbo still has to build up its boost, later only under heavy load. A cold engine smokes white.
PSEngine = {}
local E = PSEngine
local clamp, lerp = PSUtil.clamp, PSUtil.lerp

E.IDLE_LOAD = 0.15          -- load the engine reports without work
E.SPOOL_UP = 1.5            -- s, build-up of the boost (faster at high rpm)
E.SPOOL_DOWN = 0.45
E.CLEAN = 0.10              -- mismatch of fuel and air that still burns clean
E.LAG_GAIN = 1.9            -- black smoke of the turbo lag
E.RPM_GAIN = 0.85           -- black smoke while the revs rise (1/s of the rpm range)
E.STEADY_LOW, E.STEADY_HIGH = 0.26, 0.22   -- under constant load: at low revs, additionally at high revs
E.ATTACK, E.RELEASE = 0.07, 0.24
E.START_CRANK = 0.10                       -- s after the key: first dark puffs while the starter turns the engine ...
E.START_FIRE = {0.15, 0.20, 0.50}          -- ... it fires after this part of the start (at least / at most s): black cloud
E.START_DECAY = 1.25                       -- s, the cloud gets thinner while the engine finds its idle speed
E.COLD_FROM, E.COLD_TO = 62, 25            -- deg C, white smoke of a cold engine
E.COLD_TAIL, E.COLD_DECAY = 0.12, 10       -- part of it that stays until the engine is warm, s until the rest has gone
E.air = 1                                  -- cold air makes more of it (set by the main script)
E.WEAR_GAIN = 0.8
E.TEST = {0.12, 0.95, 1.75, 2.60, 3.20}    -- s, two blips of the test button: open, close, open, close, end

function E.new()
    return {running = false, isNew = true, fired = 0, soot = 0, boost = 0, load = 0, rpm = 0, rpmPct = 0, rpmRate = 0, lastRpmPct = nil, cough = 0, startTime = 0, flow = 0, cold = 0, test = nil}
end

function E.stop(s)
    s.running = false
    s.soot, s.boost, s.load, s.rpmRate, s.cough, s.flow = 0, 0, 0, 0, 0, 0
    s.rpm, s.rpmPct, s.fired = 0, 0, 0
    s.lastRpmPct = nil
    s.test = nil
end

local function approach(v, target, dt, tau)
    return v + (target - v) * (1 - math.exp(-dt / tau))
end

-- amount: strength of this vehicle; v: values of the settings; dt in s
function E.update(s, vehicle, spec, v, amount, dt)
    local motor = spec.motor
    local minRpm, maxRpm = motor:getMinRpm(), motor:getMaxRpm()
    local rpm = motor:getLastModulatedMotorRpm()
    local rpmPct = clamp((rpm - minRpm) / math.max(maxRpm - minRpm, 1), 0, 1)
    if not s.running then
        E.stop(s)
        s.running = true
        s.startTime = 0
        s.coughDone = false
    end
    local cranking = vehicle:getMotorState() == MotorState.STARTING
    if s.isNew then
        s.isNew = false
        if not cranking then
            -- it was running before this player saw it
            s.startTime, s.coughDone = 60, true
        end
    end
    s.startTime = s.startTime + dt
    s.fired = approach(s.fired, cranking and 0.5 or 1, dt, 0.15)

    local load = clamp(((spec.smoothedLoadPercentage or 0) - E.IDLE_LOAD) / (1 - E.IDLE_LOAD), 0, 1)
    s.load = load
    s.rpm, s.rpmPct = rpm, rpmPct

    -- the boost follows the load with a delay
    local tau = load > s.boost and E.SPOOL_UP / (0.6 + 0.8 * rpmPct) or E.SPOOL_DOWN
    s.boost = approach(s.boost, load, dt, tau)
    local lag = math.max(load - s.boost - E.CLEAN, 0)

    local rate = clamp((rpmPct - (s.lastRpmPct or rpmPct)) / math.max(dt, 0.001), -3, 3)
    s.lastRpmPct = rpmPct
    s.rpmRate = approach(s.rpmRate, rate, dt, 0.13)

    -- the start: puffs of the starter, then the black cloud of the first ignitions
    local temperature = spec.motorTemperature ~= nil and spec.motorTemperature.value or 90
    local cold = clamp((E.COLD_FROM - temperature) / (E.COLD_FROM - E.COLD_TO), 0, 1)
    if not s.coughDone then
        local fire = clamp(E.START_FIRE[1] * (spec.motorStartDuration or 0) * 0.001, E.START_FIRE[2], E.START_FIRE[3])
        if s.startTime >= fire then
            s.coughDone = true
            s.cough = 0.80 + 0.35 * cold
        elseif s.startTime >= E.START_CRANK then
            s.cough = 0.30
        end
    end
    if s.coughDone then
        s.cough = s.cough * math.exp(-dt / E.START_DECAY)
    end

    local transient = cranking and 0 or clamp(E.LAG_GAIN * lag + E.RPM_GAIN * math.max(s.rpmRate, 0), 0, 1.2)
    local steady = cranking and 0 or load ^ 1.6 * (E.STEADY_LOW + E.STEADY_HIGH * rpmPct)
    local target = transient * v.throttle + steady * v.load + s.cough * v.cold * 0.9
    local damage = vehicle.getDamageAmount ~= nil and clamp(vehicle:getDamageAmount() or 0, 0, 1) or 0
    target = target * (1 + E.WEAR_GAIN * damage * v.wear)

    -- clutch pedal down (ProDrive EVO): the engine revs free
    local pd = motor.proDrive
    if type(pd) == "table" and math.max(tonumber(pd.virtualClutch) or 0, tonumber(pd.gameClutch) or 0) > 0.5 then
        target = target * 1.4
    end
    target = clamp(target * v.black * amount, 0, 1.25)

    local flow = clamp(rpm / math.max(maxRpm, 1), 0, 1.1) * (0.42 + 0.34 * s.boost + 0.24 * load)
    flow = math.max(flow, 0.45 * math.min(s.cough, 1))

    -- test button of the menu: two blips of the throttle
    if s.test ~= nil then
        s.test = s.test + dt
        local T, t = E.TEST, s.test
        if t > T[5] then
            s.test = nil
        elseif (t > T[1] and t < T[2]) or (t > T[3] and t < T[4]) then
            target = math.max(target, clamp(1.05 * v.black * amount, 0, 1.25))
            flow = 1
        end
    end

    s.soot = approach(s.soot, target, dt, target > s.soot and E.ATTACK or E.RELEASE)
    -- a quick rise of the gas flow blows the smoke out faster
    s.flow = approach(s.flow, flow, dt, flow > s.flow and 0.06 or 0.25)
    -- white smoke: unburnt fuel, most of it right after the start
    s.cold = cold * v.cold * E.air * (E.COLD_TAIL + (1 - E.COLD_TAIL) * math.exp(-s.startTime / E.COLD_DECAY)) * (1 - 0.6 * load)
    return s.soot
end
