#pragma once

#include <AP_HAL/AP_HAL_Boards.h>
#include <SRV_Channel/SRV_Channel_config.h>

#ifndef HAL_WITH_ESC_TELEM
#define HAL_WITH_ESC_TELEM ((NUM_SERVO_CHANNELS > 0) && ((HAL_SUPPORT_RCOUT_SERIAL || HAL_MAX_CAN_PROTOCOL_DRIVERS)))
#endif

#ifndef AP_EXTENDED_ESC_TELEM_ENABLED
#define AP_EXTENDED_ESC_TELEM_ENABLED HAL_ENABLE_DRONECAN_DRIVERS
#endif

#if AP_EXTENDED_ESC_TELEM_ENABLED && !HAL_WITH_ESC_TELEM
    #error "AP_EXTENDED_ESC_TELEM_ENABLED requires HAL_WITH_ESC_TELEM"
#endif

// AM32/KISS 4-in-1 ESC telemetry over multiple UARTs. Each UART carries the
// 10-byte KISS frames of 4 motors round-robined by a timer inside the ESC,
// with a long inter-round gap that we use to resync the slot counter to motor 0.
#ifndef AP_ESC_TELEM_4IN1_ENABLED
#define AP_ESC_TELEM_4IN1_ENABLED HAL_WITH_ESC_TELEM
#endif
