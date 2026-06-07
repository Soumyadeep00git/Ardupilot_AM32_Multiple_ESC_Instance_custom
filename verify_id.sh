#!/bin/bash
cd /mnt/d/esc_ctrl/AM32 || { echo CD_FAILED; exit 9; }
OBJDUMP=tools/linux/xpack-arm-none-eabi-gcc-10.3.1-2.3/bin/arm-none-eabi-objdump
for ID in 0 1 2 3; do
    make clean >/dev/null 2>&1
    make BOTDRIVE_F421 EXTRA_DEFINES="-DTELEM_ID=$ID" >/dev/null 2>&1
    echo "===================== built with TELEM_ID=$ID ====================="
    "$OBJDUMP" -d obj/AM32_BOTDRIVE_F421_2.20.elf | sed -n '/<makeTelemPackage>:/,/^$/p' | head -18
done
