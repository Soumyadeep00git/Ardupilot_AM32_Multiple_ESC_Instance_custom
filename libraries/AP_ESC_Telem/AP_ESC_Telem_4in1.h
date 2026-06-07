/*
   AM32 (custom BotDrive build) ESC telemetry over multiple UARTs, one UART per
   4-in-1 ESC. Each 4-in-1 shares one telemetry wire; the four ESCs run a custom
   AM32 firmware that stamps a motor-id byte into every KISS frame, so identity
   is read directly - no gap timing, no slot inference.

   11-byte frame:
     [0]   motor id (0..3 within this 4-in-1)
     [1]   temperature degC
     [2-3] voltage   centi-volts (big-endian)
     [4-5] current   centi-amps  (big-endian)
     [6-7] consumption mAh       (big-endian)
     [8-9] eRPM / 100            (big-endian)
     [10]  CRC8 (poly 0x07, init 0) over bytes 0..9

   esc_index = uart_instance * 4 + id. Runs in the vehicle loop; the UART RX
   buffer holds bytes between reads so the loop rate is irrelevant.
 */
#pragma once

#include "AP_ESC_Telem_config.h"

#if AP_ESC_TELEM_4IN1_ENABLED

#include "AP_ESC_Telem_Backend.h"
#include <AP_HAL/AP_HAL.h>

// When 1, emit a per-UART parse summary to the GCS once per second.
#ifndef AP_ESC_TELEM_4IN1_DEBUG
#define AP_ESC_TELEM_4IN1_DEBUG 1
#endif

class AP_ESC_Telem_4in1 : public AP_ESC_Telem_Backend {
public:
    AP_ESC_Telem_4in1();

    void update();   // vehicle loop: init + read + parse + publish

    static constexpr uint8_t MAX_4IN1_ESCS     = 6;    // up to 6 4-in-1s -> 24 esc indices
    static constexpr uint8_t MOTORS_PER_4IN1   = 4;
    static constexpr uint8_t TELEM_PACKET_SIZE = 11;   // id + 9 payload + crc
    static constexpr uint8_t BUF_CAPACITY      = 80;
    static constexpr uint8_t MOTOR_POLES       = 14;   // eRPM/100 -> mech RPM = erpm100*200/poles

private:
    struct Instance {
        AP_HAL::UARTDriver *uart;
        uint8_t  buf[BUF_CAPACITY];
        uint8_t  buflen;
#if AP_ESC_TELEM_4IN1_DEBUG
        uint16_t dbg_frames;   // CRC-valid frames since last report
        uint16_t dbg_crcerr;   // byte-shift events since last report
        uint8_t  dbg_idmask;   // bitmask of motor ids seen since last report
#endif
    } instances[MAX_4IN1_ESCS];

    uint8_t num_instances;
    bool    initialised;
#if AP_ESC_TELEM_4IN1_DEBUG
    uint32_t dbg_last_ms;
#endif

    void init();
    void process_instance(uint8_t idx);
    void publish_frame(uint8_t idx, const uint8_t *frame);
};

#endif // AP_ESC_TELEM_4IN1_ENABLED
