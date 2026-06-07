#!/bin/bash
# Build all four BOTDRIVE_F421 hexes (TELEM_ID 0..3) into firmware_out/, which
# survives 'make clean' (unlike obj/).
cd /mnt/d/esc_ctrl/AM32 || { echo "CD_FAILED"; exit 9; }
OUT=/mnt/d/esc_ctrl/AM32/firmware_out
mkdir -p "$OUT"
for ID in 0 1 2 3; do
    echo "=== building TELEM_ID=$ID ==="
    make clean >/dev/null 2>&1
    make BOTDRIVE_F421 EXTRA_DEFINES="-DTELEM_ID=$ID" 2>&1 | grep -E "FLASH:|Error|error:"
    rc=${PIPESTATUS[0]}
    if [ "$rc" -ne 0 ]; then echo "BUILD FAILED id=$ID rc=$rc"; continue; fi
    cp obj/AM32_BOTDRIVE_F421_*.hex "$OUT/BOTDRIVE_id$ID.hex" && echo "SAVED BOTDRIVE_id$ID.hex"
done
echo "=== final hexes in firmware_out ==="
ls -la "$OUT"/*.hex
md5sum "$OUT"/*.hex
