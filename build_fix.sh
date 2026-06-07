#!/bin/bash
export PATH="/home/soumyadeep/arm-tc/bin:$PATH"
cd /mnt/d/AP || { echo "CD_FAILED"; exit 9; }
python3 waf plane
echo "WAF_EXIT=$?"
