#!/bin/bash
set -e
export PATH="$HOME/arm-tc/bin:$PATH"
cd /mnt/d/AP
echo "=== toolchain ==="
arm-none-eabi-gcc --version | head -1
echo "=== configure ==="
python3 ./waf configure --board Pixhawk6X
echo "=== build plane ==="
python3 ./waf plane
echo "=== result ==="
ls -la build/Pixhawk6X/bin/arduplane.apj
