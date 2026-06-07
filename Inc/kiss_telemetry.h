#include "main.h"

#ifndef KISS_TELEMETRY_H_
#define KISS_TELEMETRY_H_

// Motor identifier stamped into each telemetry frame so a flight controller can
// tell which of the four ESCs on a shared 4-in-1 telem line sent it. Set per
// ESC at build time: make BOTDRIVE_F421 EXTRA_DEFINES=-DTELEM_ID=0  (0..3).
#ifndef TELEM_ID
#define TELEM_ID 0
#endif

typedef struct __attribute__((packed))
{
    uint8_t id; // motor identifier within the 4-in-1 (TELEM_ID, 0..3)
    int8_t temperature; // temperature in Celcius
    uint8_t voltage_h; // voltage in centivolts
    uint8_t voltage_l;
    uint8_t current_h; // current in centiamps
    uint8_t current_l;
    uint8_t consumption_h; // accumulated current consumption in mAH
    uint8_t consumption_l;
    uint8_t erpm_h; // eRPM * 100, so 1 in the packet means 100 eRPM
    uint8_t erpm_l;
    uint8_t crc;
}
kiss_telem_pkt_t; // sizeof(kiss_telem_pkt_t) = 11 (1 id + 9 payload + 1 crc)

extern uint8_t aTxBuffer[49] __attribute__((aligned(4)));

void makeTelemPackage(int8_t temp, uint16_t voltage, uint16_t current, uint16_t consumption, uint16_t e_rpm);
void makeInfoPacket(void);

#endif