#include "AP_ESC_Telem_4in1.h"

#if AP_ESC_TELEM_4IN1_ENABLED

#include <AP_SerialManager/AP_SerialManager.h>
#include <AP_Math/crc.h>
#include <AP_HAL/AP_HAL.h>
#include <string.h>
#if AP_ESC_TELEM_4IN1_DEBUG
#include <GCS_MAVLink/GCS.h>
#endif

extern const AP_HAL::HAL& hal;

AP_ESC_Telem_4in1::AP_ESC_Telem_4in1() :
    AP_ESC_Telem_Backend(),
    num_instances(0),
    initialised(false)
{
    memset(instances, 0, sizeof(instances));
}

void AP_ESC_Telem_4in1::init()
{
    const AP_SerialManager *sm = AP_SerialManager::get_singleton();
    if (sm == nullptr) {
        return;  // retry next update() until SerialManager exists
    }
    for (uint8_t i = 0; i < MAX_4IN1_ESCS; i++) {
        AP_HAL::UARTDriver *uart = sm->find_serial(AP_SerialManager::SerialProtocol_ESCTelemetry4in1, i);
        if (uart == nullptr) {
            break;  // instances are contiguous from 0
        }
        instances[i].uart = uart;
        num_instances++;
    }
    initialised = true;
}

void AP_ESC_Telem_4in1::update()
{
    if (!initialised) {
        init();
    }
    for (uint8_t i = 0; i < num_instances; i++) {
        process_instance(i);
    }

#if AP_ESC_TELEM_4IN1_DEBUG
    if (num_instances == 0) {
        return;
    }
    const uint32_t now_ms = AP_HAL::millis();
    if (now_ms - dbg_last_ms >= 1000) {
        dbg_last_ms = now_ms;
        for (uint8_t i = 0; i < num_instances; i++) {
            Instance &ins = instances[i];
            GCS_SEND_TEXT(MAV_SEVERITY_INFO, "4in1[%u] ok=%u crc=%u ids=0x%X",
                          (unsigned)i, (unsigned)ins.dbg_frames,
                          (unsigned)ins.dbg_crcerr, (unsigned)ins.dbg_idmask);
            ins.dbg_frames = 0;
            ins.dbg_crcerr = 0;
            ins.dbg_idmask = 0;
        }
    }
#endif
}

void AP_ESC_Telem_4in1::process_instance(uint8_t idx)
{
    Instance &ins = instances[idx];
    if (ins.uart == nullptr) {
        return;
    }

    // Drain the UART (its RX buffer holds bytes between our reads).
    uint32_t avail = ins.uart->available();
    while (avail > 0 && ins.buflen < BUF_CAPACITY) {
        const uint32_t space = BUF_CAPACITY - ins.buflen;
        const uint32_t want = (avail < space) ? avail : space;
        const ssize_t n = ins.uart->read(&ins.buf[ins.buflen], want);
        if (n <= 0) {
            break;
        }
        ins.buflen += (uint8_t)n;
        avail = ins.uart->available();
    }

    // Extract complete, CRC-valid frames. Identity is the id byte at [0];
    // a CRC failure means we're byte-misaligned, so slide one and retry.
    while (ins.buflen >= TELEM_PACKET_SIZE) {
        uint8_t crc = 0;
        for (uint8_t i = 0; i < TELEM_PACKET_SIZE - 1; i++) {
            crc = crc8_dvb(ins.buf[i], crc, 0x07);
        }

        if (crc == ins.buf[TELEM_PACKET_SIZE - 1]) {
            const uint8_t id = ins.buf[0];
            if (id < MOTORS_PER_4IN1) {
                publish_frame(idx, ins.buf);
#if AP_ESC_TELEM_4IN1_DEBUG
                ins.dbg_frames++;
                ins.dbg_idmask |= (1U << id);
#endif
            }
            const uint8_t rem = ins.buflen - TELEM_PACKET_SIZE;
            if (rem > 0) {
                memmove(&ins.buf[0], &ins.buf[TELEM_PACKET_SIZE], rem);
            }
            ins.buflen = rem;
        } else {
#if AP_ESC_TELEM_4IN1_DEBUG
            ins.dbg_crcerr++;
#endif
            if (ins.buflen > 1) {
                memmove(&ins.buf[0], &ins.buf[1], ins.buflen - 1);
            }
            ins.buflen -= 1;
        }
    }
}

void AP_ESC_Telem_4in1::publish_frame(uint8_t idx, const uint8_t *f)
{
    // f[0] = id (already validated < MOTORS_PER_4IN1 by caller)
    const uint8_t  temp_c   = f[1];
    const uint16_t volt_cv  = (uint16_t(f[2]) << 8) | f[3];
    const uint16_t curr_ca  = (uint16_t(f[4]) << 8) | f[5];
    const uint16_t cons_mah = (uint16_t(f[6]) << 8) | f[7];
    const uint16_t erpm100  = (uint16_t(f[8]) << 8) | f[9];

    const uint8_t esc_index = idx * MOTORS_PER_4IN1 + f[0];

    const float mech_rpm = (float(erpm100) * 200.0f) / float(MOTOR_POLES);
    update_rpm(esc_index, mech_rpm, 0.0f);

    TelemetryData td {};
    td.temperature_cdeg = int16_t(temp_c * 100);
    td.voltage          = float(volt_cv) * 0.01f;
    td.current          = float(curr_ca) * 0.01f;
    td.consumption_mah  = float(cons_mah);
    update_telem_data(esc_index, td,
                      AP_ESC_Telem_Backend::TelemetryType::TEMPERATURE
                      | AP_ESC_Telem_Backend::TelemetryType::VOLTAGE
                      | AP_ESC_Telem_Backend::TelemetryType::CURRENT
                      | AP_ESC_Telem_Backend::TelemetryType::CONSUMPTION);
}

#endif // AP_ESC_TELEM_4IN1_ENABLED
