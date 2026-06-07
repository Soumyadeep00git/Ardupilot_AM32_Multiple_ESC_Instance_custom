#!/bin/bash
for i in 1 2 3; do
    bash /mnt/d/esc_ctrl/AM32/build_am32.sh "$i"
done
echo "=== all hexes ==="
ls -la /mnt/d/esc_ctrl/AM32/obj/BOTDRIVE_id*.hex
