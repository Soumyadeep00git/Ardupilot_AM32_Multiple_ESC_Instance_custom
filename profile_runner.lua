-- profile_runner.lua : execute per-channel, multi-segment throttle-waveform
-- profiles that Mission Planner pushes to APM/scripts/profile.csv via MAVFtp.
--
--   profile.csv, one line per SEGMENT:
--     chan,type,amp,offset,period,duty,dur
--     type : const | square | sine | ramp
--     amp/offset/duty = percent,  period/dur = seconds
--
--   Multiple lines with the SAME chan run in file order as sequential segments,
--   e.g. spin 30% for 10s, then a 5Hz square for 10s, then ramp down:
--     1,const, 30, 0,  0,  0, 10
--     1,square,40, 0,  0.2,50,10
--     1,ramp,  0, 30, 10,  0, 10
--
-- Run control: SCR_USER1  (1 = run, 0 = idle). MP sets it to start/stop.
--
-- SAFETY: PROPS OFF, battery in, BRD_SAFETY_DEFLT=0,
--         test outputs SERVOx_FUNCTION = 94.. (Script) so the mixer leaves them alone.

local PWM_MIN = 1000          -- us at 0%   (match your ESC / MOT_PWM_MIN)
local PWM_MAX = 2000          -- us at 100%
local TICK_MS = 50            -- 20 Hz update -> smooth waveforms
local PI      = 3.1415926

-- io.open path is filesystem-relative; try common candidates so it works
-- regardless of how your board maps the scripts dir.
local CANDIDATES = { "profile.csv", "scripts/profile.csv", "APM/scripts/profile.csv" }

local chans    = {}           -- list of { chan=N, segs={ seg, ... } }
local running  = false
local start_ms = 0

local function pwm_of(pct)
  if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end
  return math.floor(PWM_MIN + (PWM_MAX - PWM_MIN) * pct / 100)
end

local function split(line)
  local t = {}
  for f in string.gmatch(line, "([^,]+)") do
    t[#t + 1] = f:match("^%s*(.-)%s*$")
  end
  return t
end

local function open_profile()
  for _, path in ipairs(CANDIDATES) do
    local f = io.open(path, "r")
    if f then return f, path end
  end
  return nil
end

local function load_profile()
  chans = {}
  local f, path = open_profile()
  if not f then
    gcs:send_text(3, "profile: file not found")
    return false
  end
  local bychan, order = {}, {}
  for line in f:lines() do
    if line:sub(1, 1) ~= "#" and #line > 2 then
      local c = split(line)
      if #c >= 7 then
        local cn = tonumber(c[1])
        if cn then
          local entry = bychan[cn]
          if not entry then
            entry = { chan = cn, segs = {} }
            bychan[cn] = entry
            order[#order + 1] = cn
          end
          entry.segs[#entry.segs + 1] = {
            kind = c[2], amp = tonumber(c[3]) or 0, offset = tonumber(c[4]) or 0,
            period = tonumber(c[5]) or 0, duty = tonumber(c[6]) or 50, dur = tonumber(c[7]) or 0,
          }
        end
      end
    end
  end
  f:close()
  for _, cn in ipairs(order) do chans[#chans + 1] = bychan[cn] end
  gcs:send_text(6, string.format("profile: %d channels (%s)", #chans, path))
  return #chans > 0
end

-- waveform value (percent) for one segment at segment-local time lt
local function synth(seg, lt)
  local lo, hi = seg.offset, seg.offset + seg.amp
  local ph = 0
  if seg.period and seg.period > 0 then ph = (lt % seg.period) / seg.period end
  if seg.kind == "const"  then return hi end
  if seg.kind == "square" then if ph < seg.duty / 100 then return hi else return lo end end
  if seg.kind == "sine"   then return lo + seg.amp * (0.5 - 0.5 * math.cos(2 * PI * ph)) end
  if seg.kind == "ramp"   then return lo + seg.amp * ph end
  return lo
end

-- walk the channel's segment timeline; return percent, or nil when finished
local function value(ch, t)
  local acc = 0
  for _, seg in ipairs(ch.segs) do
    if t < acc + seg.dur then return synth(seg, t - acc) end
    acc = acc + seg.dur
  end
  return nil
end

local function idle_all()
  for _, ch in ipairs(chans) do
    SRV_Channels:set_output_pwm_chan_timeout(ch.chan - 1, PWM_MIN, TICK_MS * 3)
  end
end

function update()
  local run = (param:get('SCR_USER1') or 0) >= 0.5

  if run and not running then
    if load_profile() then
      running, start_ms = true, millis():toint()
      gcs:send_text(6, "profile: RUN")
    else
      param:set('SCR_USER1', 0)        -- bad/missing file: clear flag, don't spin
    end
  elseif not run and running then
    running = false
    idle_all()
    gcs:send_text(6, "profile: STOP")
  end

  if running then
    local t = (millis():toint() - start_ms) / 1000.0
    local any = false
    for _, ch in ipairs(chans) do
      local v = value(ch, t)
      if v ~= nil then any = true end
      SRV_Channels:set_output_pwm_chan_timeout(ch.chan - 1, pwm_of(v or 0), TICK_MS * 3)
    end
    if not any then                    -- every channel reached the end of its timeline
      running = false
      param:set('SCR_USER1', 0)
      idle_all()
      gcs:send_text(6, "profile: DONE")
    end
  end

  return update, TICK_MS
end

return update, 1000
