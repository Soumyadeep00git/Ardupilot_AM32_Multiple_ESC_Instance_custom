-- esc_profile.lua  -- standalone ESC bench throttle profile (no GCS needed)
-- PROPS OFF. Battery connected. Safety off (BRD_SAFETY_DEFLT=0). SCR_ENABLE=1.
-- Drives the listed outputs through a throttle-vs-time profile so you can watch
-- ESC telemetry under load with nothing but the flight controller powered.

-- ================= EDIT THESE =================
local MOTOR_CHANNELS = {1, 2, 3, 4}  -- physical SERVO output numbers (1-based) your 4-in-1 is wired to
local PWM_MIN        = 1000          -- us at 0%  (match your ESC / MOT_PWM_MIN)
local PWM_MAX        = 2000          -- us at 100%
local START_DELAY_S  = 5             -- idle grace period after boot before it spins

-- profile: each row = { throttle_percent, hold_seconds }
local PROFILE = {
  {  0,  3 },
  { 15, 10 },
  { 30, 10 },
  { 50, 10 },
  { 15,  5 },
  {  0,  2 },
}
-- =============================================

local TICK_MS = 100
local step, step_end_ms, started = 0, 0, false
local boot_ms = millis():toint()

local function pct_to_pwm(p)
  if p <= 0   then return PWM_MIN end
  if p >= 100 then return PWM_MAX end
  return math.floor(PWM_MIN + (PWM_MAX - PWM_MIN) * p / 100)
end

local function drive(pwm)
  for _, ch in ipairs(MOTOR_CHANNELS) do
    -- timeout = 3 ticks: auto-reverts to idle if this script ever stalls/stops
    SRV_Channels:set_output_pwm_chan_timeout(ch - 1, pwm, TICK_MS * 3)
  end
end

function update()
  local now = millis():toint()

  if not started then
    drive(PWM_MIN)                                   -- hold idle during grace period
    if now - boot_ms < START_DELAY_S * 1000 then return update, TICK_MS end
    started, step = true, 1
    step_end_ms = now + PROFILE[1][2] * 1000
    gcs:send_text(6, string.format("ESC test: step 1  %d%%", PROFILE[1][1]))
  end

  if step > #PROFILE then drive(PWM_MIN); return update, TICK_MS end  -- done, hold idle

  if now >= step_end_ms then
    step = step + 1
    if step > #PROFILE then
      drive(PWM_MIN); gcs:send_text(6, "ESC test: done"); return update, TICK_MS
    end
    step_end_ms = now + PROFILE[step][2] * 1000
    gcs:send_text(6, string.format("ESC test: step %d  %d%%", step, PROFILE[step][1]))
  end

  drive(pct_to_pwm(PROFILE[step][1]))
  return update, TICK_MS
end

return update, 1000
