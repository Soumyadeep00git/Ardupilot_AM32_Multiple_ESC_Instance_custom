# ArduPilot — custom fork with AM32 4‑in‑1 ESC telemetry

This is a **fork of [ArduPilot](https://github.com/ArduPilot/ardupilot)** (branch `master`).
It is the stock firmware **plus one added feature**: a serial telemetry driver that reads
**AM32 "4‑in‑1" ESCs** which stream a custom, self‑labeled telemetry frame.

> Upstream project and its original README: <https://github.com/ArduPilot/ardupilot>
> (preserved here as [`README_ArduPilot_upstream.md`](README_ArduPilot_upstream.md)).
> ArduPilot is licensed **GPLv3**; this fork inherits that license.

---

## 1. Which parameter file to load

Two HITL parameter files are provided in [`custom/`](custom/). **They are not interchangeable —
the right one depends on which firmware is flashed.**

| You flashed… | Load this file | ESC telemetry on serials | GCS telem radio goes to |
|---|---|---|---|
| **This custom fork** | [`custom/MP_param_HITL_custom.param`](custom/MP_param_HITL_custom.param) | `SERIAL1/2/4 = 51` → motors 1‑3 / 5‑7 / 9‑11 | **GPS1 port (SERIAL3)** |
| **Stock ArduPlane** (what Mission Planner flashes) | [`custom/MP_param_HITL_stock.param`](custom/MP_param_HITL_stock.param) | none (protocol 51 doesn't exist on stock) | **TELEM1 (SERIAL1)** |

Each file carries a header banner identifying its firmware and where the telemetry radio plugs in.
Load in Mission Planner via **Full Parameter List → Load from file → Write Params**, then power‑cycle.

---

## 2. What we generalized (the actual change)

Stock ArduPilot's ESC telemetry (`SERIALx_PROTOCOL = 16`, handled by `AP_BLHeli`) assumes a
**DShot request‑reply** model: it polls **one** motor per DShot frame, reads **one** fixed
**10‑byte** reply on a **single** telemetry UART, and figures out which motor it came from by
remembering *which motor it just polled* (identity by timing). It only even opens the port if
DShot motors are configured (`num_motors > 0`).

Our 4‑in‑1 ESCs don't fit that model. They run a custom AM32 build that **continuously streams**
all four motors' telemetry on one wire, round‑robined, with a **motor‑id byte stamped into every
frame** — so identity is *read*, not inferred. This fork generalizes ESC telemetry to that wire:

- **New protocol** `SerialProtocol_ESCTelemetry4in1 = 51`.
- **New backend** `AP_ESC_Telem_4in1` that:
  - claims **every** serial port set to `51` (instances 0,1,2… → motors 1‑3, 5‑7, 9‑11…),
    independent of DShot, motor masks, or arming — it just opens the UART and reads;
  - parses **11‑byte** frames `[id, temp, V(2), A(2), mAh(2), eRPM/100(2), CRC8]`
    (CRC8 poly `0x07`), with **byte‑slide re‑sync** so it locks onto a continuous stream;
  - maps `esc_index = uart_instance*4 + id` and publishes through the standard
    `AP_ESC_Telem` path, so the data shows up in Mission Planner like any ESC telemetry.

**Files changed vs. stock** (the entire delta — ~40 lines + the driver):

| File | What |
|---|---|
| `libraries/AP_SerialManager/AP_SerialManager.h` | enum `SerialProtocol_ESCTelemetry4in1 = 51` |
| `libraries/AP_SerialManager/AP_SerialManager.cpp` | `init()` case: open the port @115200, RX‑only, flow control off |
| `libraries/AP_ESC_Telem/AP_ESC_Telem_4in1.{h,cpp}` | **new** — the driver (drain → frame → CRC → publish) |
| `libraries/AP_ESC_Telem/AP_ESC_Telem_config.h` | `AP_ESC_TELEM_4IN1_ENABLED` feature gate |
| `libraries/AP_ESC_Telem/AP_ESC_Telem.{h,cpp}` | `_backend_4in1` member + per‑loop `update()` hook |
| `libraries/AP_OSD/AP_OSD_ParamSetting.cpp` | adds the `"ESC_TLM4"` label so the protocol‑count `static_assert` still passes |
| `libraries/AP_HAL_ChibiOS/hwdef/common/chibios_board.mk` | build fix (see §4) |

See the full diff with `git diff master`.

---

## 3. What you lose / trade‑offs (read before flashing stock)

- **The ESC telemetry only exists in this fork.** If you flash **stock ArduPlane**, you lose all
  per‑motor RPM / voltage / current / temperature from these 4‑in‑1 ESCs. There is no stock path
  that reads this wire — `SERIALx_PROTOCOL = 16` is DShot‑polled, single‑UART, 10‑byte, and cannot
  decode our continuous 11‑byte id‑stamped stream.
- **Protocol 51 is dead on stock.** On stock firmware `51` is just `NumProtocols` (a non‑value), so
  ports set to `51` go silent. **You must switch param files** when you switch firmware (see §1) —
  using `MP_param_HITL_custom.param` on stock leaves SERIAL1/2/4 doing nothing.
- **The GCS telemetry port moves.** On this fork, TELEM1/TELEM2 carry ESC telemetry, so the GCS
  radio lives on the **GPS1 port (SERIAL3)**. On stock it's the conventional **TELEM1**.
- **ESC‑firmware dependency.** This driver expects the **custom AM32 build that stamps the motor‑id
  byte**. Off‑the‑shelf AM32/BLHeli ESCs produce the standard 10‑byte KISS frame and will **not**
  be decoded by protocol 51 (use stock's protocol 16 / DShot path for those).
- **Not maintained against upstream.** This is pinned to a specific `master` commit. Rebasing onto a
  newer ArduPilot may require re‑applying the enum/`static_assert`/init‑case edits.

---

## 4. Building

Standard ArduPilot build. For **CubeOrange+ (BRD_TYPE=3)** / **Pixhawk6X (v6x)**:

```bash
./waf configure --board Pixhawk6X      # or CubeOrangePlus
./waf plane
```

**v6x build caveat:** GCC‑14 flags an `-Werror=address` warning in the Ethernet driver.
`libraries/AP_HAL_ChibiOS/hwdef/common/chibios_board.mk` is patched with
`-Wno-error=address` to let the v6x board build. Helper scripts `build_v6x.sh` / `build_fix.sh`
capture the exact invocation used.

---

## 5. Provenance

Forked from ArduPilot `master`. The only firmware‑logic addition is the protocol‑51 ESC‑telemetry
driver described in §2; everything else is unmodified upstream ArduPilot. Build‑enabling edits
(the `chibios_board.mk` warning suppression) do not change flight behaviour.
