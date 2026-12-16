# Target-device gate for the KernelSU module.
# Sourced by customize.sh (install time) and service.sh (boot time).

# Supported models: space-separated shell glob patterns, all must be
# Samsung MT6789 (Helio G99) 4G devices:
#
#   SM-A155*  - Galaxy A15 4G (SM-A155F, SM-A155F/DS and regional variants;
#               the wildcard still excludes the 5G A156 models).
#   SM-A075*  - Galaxy A07 4G (SM-A075B / SM-A075F / SM-A075M and their /DS
#               variants). Same SoC (Helio G99 / MT6789) as the A15 4G and,
#               once on One UI 9, the same 6.12.69 kernel generation, so the
#               module's MT6789 assumptions (APMIXED/MFGPLL addresses, LUT
#               layout, gpufreqv2 symbols) apply as-is.
#
# Deliberately NOT matched:
#   SM-A076*  - Galaxy A07 5G (MediaTek Dimensity 6300): different SoC, the
#               module's fixed MMIO addresses would be wrong. The SoC check
#               below (REQUIRE_MT6789) rejects it even if this pattern is
#               widened by mistake.
#
# The rebranded A07 4G units (Galaxy M07 = SM-M075*, Galaxy F07 = SM-E075*)
# are the same hardware and can be appended here, but are untested.
EXPECTED_MODELS="SM-A155* SM-A075*"

# Legacy single-pattern variable (older scripts only). Leave unset; the
# scripts fall back to EXPECTED_MODELS.
# EXPECTED_MODEL="SM-A155*"

# Refuse to install/load unless the device really is an MT6789. This is the
# hard safety net behind the model patterns: the module writes fixed MT6789
# MMIO addresses (APPMIXED/MFGPLL) and resolves MT6789 vendor symbols.
# Set to 0 only if you know exactly what you are doing.
REQUIRE_MT6789=1

# One UI major generation. "9" matches both "9.0" and numeric values such as
# 90000 / 90100 from ro.build.version.oneui. The A15 4G and A07 4G both run
# One UI 9 (Android 17) on the 6.12.69 kernel this module is built for.
# The A07 4G shipped on One UI 7 and was updated to One UI 9 in October 2026;
# units still on One UI 8 will be rejected here. Set REQUIRE_ONEUI=0 to try
# an older One UI at your own risk (kernel generation not verified).
EXPECTED_ONEUI_MAJOR="9"

# Set to 0 to skip the One UI check and rely on the model check only.
REQUIRE_ONEUI=1
