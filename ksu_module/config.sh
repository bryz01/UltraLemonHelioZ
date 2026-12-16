# OC MT6789 auto-apply configuration.
#
# This file is sourced by apply_oc.sh as root.
# Edit it at:
#   /data/adb/modules/oc_mt6789_a155f/config.sh
# then reboot.
#
# AUTO_APPLY=0 loads the kernel module but leaves all clocks stock.
AUTO_APPLY=1

# GPU profile.
# 1100000 kHz / 76250 raw (762.5 mV) is the top entry in this phone's
# vendor-signed GPU OPP table.  It is the safest real overclock.
AUTO_GPU=1
GPU_TARGET_KHZ=1100000
GPU_TARGET_VOLT=76250
GPU_TARGET_VSRAM=76250

# CPU profile.
# Stock is 2000000 kHz little / 2200000 kHz big on both supported devices
# (Galaxy A15 4G and Galaxy A07 4G are both Helio G99).
# This profile is a mild +5% / +4.5%.
# Set AUTO_CPU=0 for GPU-only.
AUTO_CPU=1
CPU_LITTLE_TARGET_KHZ=2100000
CPU_BIG_TARGET_KHZ=2300000
CPU_VOLT_FOLLOW=1
CPU_VOLT_MAX_DELTA_RAW=20000
CPU_VOLT_ABS_MAX_RAW=112000
CPU_VOLT_REASSERT=1
CPU_STATS_REFRESH=1

# CPU OC caps, applied before every CPU apply.
# CPU_OC_ABS_MAX_KHZ: absolute idx0 ceiling in kHz. 0 = NO absolute cap,
# i.e. the old hard-coded 2.6/2.7 GHz limit is BYPASSED (default).
# Frequencies >= ~2610000 kHz are reported to hang on this hardware --
# raise targets in small steps and stress-test between each.
CPU_OC_ABS_MAX_KHZ=0
# Percent-over-stock cap (always applies; default 80).
CPU_OC_MAX_PERCENT=80

# CPU LUT voltage write. ENABLED (1) as of this version: the computed
# candidate voltage is written into LUT bits 28:12 on apply, and the
# 50ms guardian thread reasserts it (with the voltage) against EEM/SVS
# overwrites. Set to 0 for frequency-only OC.
# WARNING: live testing on one device showed voltage-field writes can
# corrupt CPU LUT row 0 until a full power-off/power-on (not a warm
# reboot). The delta/absolute ceilings above still apply. Change one
# thing at a time and keep a known-good boot image.
CPU_VOLT_WRITE_ENABLE=1
