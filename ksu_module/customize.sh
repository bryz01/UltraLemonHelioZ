#!/system/bin/sh
# KernelSU install-time script.
# Patches the bundled UNPATCHED oc_mt6789.ko exactly once, using CRC values
# harvested from the device it is being flashed on.

DEVICE_PROFILE="$MODPATH/config/device_profile.sh"

# Defaults; overridable by config/device_profile.sh.
EXPECTED_MODELS=""
EXPECTED_ONEUI_MAJOR="9"
REQUIRE_ONEUI=1
REQUIRE_MT6789=1

[ -f "$DEVICE_PROFILE" ] && . "$DEVICE_PROFILE"

# Back-compat: a profile defining only the legacy single-pattern variable.
if [ -z "$EXPECTED_MODELS" ]; then
    EXPECTED_MODELS="${EXPECTED_MODEL:-SM-A155* SM-A075*}"
fi

getprop_first() {
    for _p in "$@"; do
        _v="$(getprop "$_p" 2>/dev/null)"
        if [ -n "$_v" ]; then
            echo "$_v"
            return 0
        fi
    done
    return 1
}

# The module writes fixed MT6789 MMIO addresses; never let a different SoC
# past the gate even if the model pattern matches (e.g. future variants).
check_soc() {
    if [ "${REQUIRE_MT6789:-1}" != "1" ]; then
        return 0
    fi
    SOC="$(getprop ro.board.platform 2>/dev/null) $(getprop ro.hardware 2>/dev/null)"
    case "$SOC" in
        *mt6789*|*MT6789*) return 0 ;;
    esac
    if grep -aq 'mt6789' /proc/device-tree/compatible 2>/dev/null; then
        return 0
    fi
    ui_print "- SoC is not MT6789 (ro.board.platform/ro.hardware: ${SOC:-unknown})"
    return 1
}

check_target() {
    MODEL="$(getprop_first ro.product.model ro.vendor.product.model ro.product.system.model)"
    if [ -z "$MODEL" ]; then
        ui_print "- Device model property is empty"
        return 1
    fi

    MODEL_MATCHED=0
    for PAT in $EXPECTED_MODELS; do
        case "$MODEL" in
            $PAT) MODEL_MATCHED=1; break ;;
        esac
    done
    if [ "$MODEL_MATCHED" != "1" ]; then
        ui_print "- Unsupported device: $MODEL (supported: $EXPECTED_MODELS)"
        return 1
    fi

    if ! check_soc; then
        return 1
    fi

    if [ "$REQUIRE_ONEUI" = "1" ]; then
        ONEUI="$(getprop_first \
            ro.build.version.oneui.release \
            ro.build.version.oneui \
            ro.system.build.version.oneui.release \
            ro.system.build.version.oneui)"
        if [ -z "$ONEUI" ]; then
            ui_print "- One UI version property not found"
            return 1
        fi
        case "$ONEUI" in
            "$EXPECTED_ONEUI_MAJOR"*) ;;
            *) ui_print "- Unsupported One UI: $ONEUI (expected major $EXPECTED_ONEUI_MAJOR)"; return 1 ;;
        esac
    else
        ui_print "- One UI version check disabled by config"
    fi

    return 0
}

ui_print "- OC MT6789 install-time CRC patch"

if ! check_target; then
    abort "Unsupported device or One UI version"
fi

if [ ! -f "$MODPATH/oc_mt6789.ko" ]; then
    abort "Missing unpatched oc_mt6789.ko"
fi

if [ ! -f "$MODPATH/bin/kopatch" ]; then
    abort "Missing bin/kopatch"
fi

chmod 0755 "$MODPATH/bin/kopatch"

if [ ! -x "$MODPATH/bin/kopatch" ]; then
    abort "bin/kopatch could not be made executable"
fi

ui_print "- Model: $(getprop ro.product.model)"
ui_print "- One UI: $(getprop ro.build.version.oneui.release || getprop ro.build.version.oneui)"
ui_print "- Kernel: $(uname -r)"
ui_print "- Harvesting CRCs from device modules"

"$MODPATH/bin/kopatch" patch "$MODPATH/oc_mt6789.ko" \
    --module-dir /vendor/lib/modules \
    --module-dir /vendor_dlkm/lib/modules \
    --extra-crcs "$MODPATH/config/extra_crcs.txt" \
    --output "$MODPATH/oc_mt6789.ko.patched" \
    --strict || abort "CRC patch failed; module was not installed"

mv -f "$MODPATH/oc_mt6789.ko.patched" "$MODPATH/oc_mt6789.ko"
chmod 0644 "$MODPATH/oc_mt6789.ko"

printf '%s\n' "$(uname -r)" > "$MODPATH/flashed_kernel"

ui_print "- CRC patch complete"
ui_print "- Patched kernel: $(cat "$MODPATH/flashed_kernel")"
ui_print "- Re-patch on boot if kernel changes"
