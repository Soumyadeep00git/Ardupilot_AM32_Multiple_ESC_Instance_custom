# AM32 — custom fork with 4‑in‑1 shared‑line motor ID telemetry

This is a **fork of [AM32](https://github.com/am32-firmware/AM32)** ESC firmware (target
**`BOTDRIVE_F421`**). It adds **one feature**: a motor‑identifier byte stamped into every
KISS telemetry frame, so four ESCs sharing a single 4‑in‑1 telemetry wire can each be
identified by the flight controller.

> Upstream project + its original README: <https://github.com/am32-firmware/AM32>
> (preserved here as [`README_AM32_upstream.md`](README_AM32_upstream.md)).
> This fork inherits AM32's license (see [`LICENSE`](LICENSE)).

**This is the ESC‑side half of a two‑part system.** The flight‑controller side that *reads*
these frames is the custom ArduPilot fork (`SERIALx_PROTOCOL = 51`, the `AP_ESC_Telem_4in1`
driver): <https://github.com/Soumyadeep00git/Ardupilot_AM32_Multiple_ESC_Instance_custom>
Neither half works without the other.

---

## What we changed (vs. stock AM32)

Stock AM32 sends a **10‑byte** KISS telemetry frame with **no identity** — fine for a single
ESC on its own wire, because the FC knows who it polled. On a 4‑in‑1 with all four ESCs sharing
one telem line, the FC can't tell the frames apart. So we add an explicit id:

| File | Change |
|---|---|
| `Inc/kiss_telemetry.h` | add `uint8_t id` as the **first** field of `kiss_telem_pkt_t` (frame 10 → **11** bytes); add the `TELEM_ID` build‑time define (0..3, default 0) |
| `Src/kiss_telemetry.c` | stamp `telem_pkt->id = TELEM_ID` into every frame |
| `Src/main.c` | send `sizeof(kiss_telem_pkt_t)` (=11) instead of the hardcoded `10` |
| `Makefile` | add `CFLAGS_COMMON += $(EXTRA_DEFINES)` so `TELEM_ID` can be set on the build command line |

Resulting 11‑byte frame (big‑endian multibyte, CRC8 poly `0x07` over bytes 0..9):

```
[0] id (0..3)   [1] temp °C   [2-3] voltage cV   [4-5] current cA
[6-7] mAh       [8-9] eRPM/100                    [10] CRC8
```

Total custom delta: **4 files, 14 insertions, 2 deletions.** Everything else is unmodified AM32.

---

## Building — one flash per ESC, each with a different ID

Each ESC on a 4‑in‑1 must be flashed with its **own** `TELEM_ID` so the FC can tell them apart.
Uses AM32's pinned GCC 10.3.1 toolchain (`make arm_sdk_install` fetches it).

```bash
# manual: build one ESC's firmware with id N (0..3)
make BOTDRIVE_F421 EXTRA_DEFINES="-DTELEM_ID=0"     # -> the ESC in position 0
make BOTDRIVE_F421 EXTRA_DEFINES="-DTELEM_ID=1"     # position 1, etc.

# helper script (builds id N, saves obj/BOTDRIVE_id<N>.hex):
./build_am32.sh 0
./build_am32.sh 1
./build_am32.sh 2
./build_am32.sh 3
```

**Prebuilt, ready to flash:** the four binaries are committed in [`firmware_out/`](firmware_out/) —
`BOTDRIVE_id0.hex` … `BOTDRIVE_id3.hex`. Flash each to its corresponding ESC, no build needed.
(If you rebuild instead, the helper script writes `obj/BOTDRIVE_id<N>.hex`.)

The flight controller maps each ESC as `esc_index = uart_instance*4 + id` (one UART per 4‑in‑1),
so **the id you flash onto an ESC must match its physical position** or telemetry ids will collide.

---

## Flashing the hex onto the ESCs

Both methods flash the same `firmware_out/BOTDRIVE_id<N>.hex` files. The ESC must already have the
**AM32 bootloader** (AM32 ESCs ship with it). **Props off**, and the ESCs must be **powered from the
battery** while flashing — the ESC MCU draws its power from the pack, not from the signal/USB line.

### A) Through the flight controller — am32.ca + ArduPilot pass‑through  *(recommended for a 4‑in‑1)*

Flash all four ESCs over the FC's USB cable, no soldering to ESC pads. The configurator talks to the
FC over MAVLink; ArduPilot bridges to the ESC signal lines using the BLHeli **"4‑way" interface**.

1. **Enable pass‑through in ArduPilot** (Mission Planner → Full Parameter List):
   - `SERVO_BLH_MASK` = bitmask of your ESC output channels (outputs 1‑4 → `15`, 1‑8 → `255`,
     1‑9 → `511`), **or** set `SERVO_BLH_AUTO = 1` to auto‑include all motor channels.
   - Write params, reboot the FC.
2. **Power the ESCs** (battery) and connect the **FC to the PC by USB**. Vehicle **disarmed**, and
   **disconnect Mission Planner** so the COM port is free.
3. Open **https://am32.ca** in Chrome/Edge (it uses WebSerial). Click **Connect**, pick the **FC's
   COM port**. The configurator starts ArduPilot pass‑through and enumerates the ESCs on the motor
   outputs (ESC 1, 2, 3, 4 …).
4. For **each ESC**: select it → **Flash firmware** → **Select local file** → choose the matching
   `firmware_out/BOTDRIVE_id<N>.hex` → **Flash**.
   - Keep id ↔ position consistent, e.g. within one 4‑in‑1: motor‑output 1 → `id0`, 2 → `id1`,
     3 → `id2`, 4 → `id3`.
5. Repeat for each 4‑in‑1 board (the next group of motor outputs).
6. Reconnect the **telemetry wire(s)**, reconnect Mission Planner, and confirm per‑motor RPM/voltage.
   With `AP_ESC_TELEM_4IN1_DEBUG` on, the FC also prints once a second:
   `4in1[0] ok=.. crc=.. ids=0x..`.

**If the ESCs don't enumerate:** confirm `SERVO_BLH_MASK` includes those channels, the ESCs are
powered, the FC is disarmed, and no other app is holding the COM port.

### B) Direct USB‑serial linker (no FC) — one ESC at a time

Connect an **AM32 USB linker** (or any 3.3 V USB‑UART) to the ESC's **signal + GND** pads. Open
**https://am32.ca** → **Connect** (serial) → **Flash firmware** → **Select local file** →
`BOTDRIVE_id<N>.hex`. Handy for bench‑flashing or recovering a single ESC.

---

## What you lose / trade‑offs

- **Non‑standard frame.** The 11‑byte id‑stamped frame is **not** what stock AM32/BLHeli
  telemetry readers expect (they read 10 bytes). Standard ESC‑telem consumers (e.g. ArduPilot
  `SERIALx_PROTOCOL = 16` / BLHeli) will **mis‑parse** it. This firmware only works with the
  matching protocol‑51 driver in the paired ArduPilot fork.
- **Per‑ESC build.** You can't flash the same binary to all four ESCs — each needs its own
  `TELEM_ID`. Four builds, four flashes per 4‑in‑1.
- **Tied to `BOTDRIVE_F421`.** Other AM32 targets would need the same edits applied; only this
  target is set up here.
- **Not maintained against upstream AM32.** Pinned to a specific commit; rebasing onto newer
  AM32 means re‑applying the 4‑file change.
