#!/bin/bash
# Build BOTDRIVE_F421 AM32 firmware with a given TELEM_ID (0..3) using AM32's
# pinned GCC 10.3.1 toolchain. Usage: build_am32.sh <id>
cd /mnt/d/esc_ctrl/AM32 || { echo "CD_FAILED"; exit 9; }
ID="$1"

TC=tools/linux/xpack-arm-none-eabi-gcc-10.3.1-2.3/bin/arm-none-eabi-gcc
if [ ! -x "$TC" ]; then
    echo "=== installing AM32 toolchain (gcc 10.3.1) ==="
    make arm_sdk_install
fi
if [ ! -x "$TC" ]; then
    echo "TOOLCHAIN_INSTALL_FAILED"; exit 8
fi

echo "=== building BOTDRIVE_F421 TELEM_ID=$ID ==="
make clean >/dev/null 2>&1
make BOTDRIVE_F421 EXTRA_DEFINES="-DTELEM_ID=$ID"
echo "MAKE_EXIT=$?"
cp obj/AM32_BOTDRIVE_F421_*.hex "obj/BOTDRIVE_id$ID.hex" 2>/dev/null && echo "SAVED obj/BOTDRIVE_id$ID.hex"
ls -la obj/AM32_BOTDRIVE_F421_*.hex obj/BOTDRIVE_id$ID.hex 2>/dev/null
