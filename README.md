<div align="center">

# overclock_mt6789

**GPU/CPU overclock for the Samsung Galaxy A15 (SM-A155F), MediaTek MT6789 (Helio G99) — kernel module + KernelSU package.**

[![Kernel](https://img.shields.io/badge/kernel-6.12-informational?style=for-the-badge&logoColor=white&labelColor=222)](#runtime-dependencies)
[![Platform](https://img.shields.io/badge/platform-MT6789-informational?style=for-the-badge&logoColor=white&labelColor=222)](#scope)
[![License](https://img.shields.io/badge/license-GPL--2.0-informational?style=for-the-badge&logo=gnu&logoColor=white&labelColor=222)](LICENSE)

</div>

`overclock_mt6789` patches the stock GPU OPP table and the CPU cpufreq-hw top entry at runtime. It stays inert until an explicit apply parameter is written, and every write is validated against the limits below before it touches hardware. `ksu_module/` packages it as a flashable KernelSU module for the SM-A155F running One UI 9 (Linux 6.12): the `.ko` is patched for the device's exact kernel at install/boot time, then an optional conservative profile auto-applies.

This started as a 5.10 build for the Xiaomi POCO M5 (`rock`); the version here is a 6.12 port verified against Samsung's actual SM-A155F kernel source.

## Why a kernel module instead of a userspace tool?

Neither table this module touches is exposed anywhere userspace can reach. The CPU OPP table is eFuse-burned into hardware registers at boot, not read from a software partition, and the OC path bypasses the cpufreq governor entirely through an MCUPM IPI call — `scaling_available_frequencies` and `time_in_state` never reflect it. The GPU OPP table lives as a 45-to-65-entry array inside the vendor `.ko`'s `.data` section. Reaching either one means resolving vendor symbols and writing kernel memory directly, which only a kernel module can do.

## Scope

### GPU

- Patches GPU OPP index 0 in `gpufreq`'s working table.
- Patches the signed table when its symbol is available.
- Resynchronizes GED's cached working table when `g_working_table` is resolvable.
- Updates the MFG PLL through `mtk_fh_set_rate()` and the required POSDIV ordering.
- Defers the PLL transition to a workqueue triggered by the `gpufreq_commit()` return probe.

GPU frequency is limited to `1750000 KHz`. GPU voltage and VSRAM are limited to `50000..100000` in mV×100 units. `gpu_target_vsram=0` uses the target GPU voltage.

### CPU

The CPU path targets the top cpufreq entry (`idx0`) for two domains:

- Little cluster: representative CPU `0`
- Big cluster: representative CPU `6`

For each domain the module updates:

- vendor `REG_FREQ_LUT_TABLE` entry 0 (frequency bits only by default — see **CPU LUT voltage write** below);
- `policy->freq_table[0].frequency`;
- `policy->cpuinfo.max_freq`;
- `policy->max`;
- Energy Model top performance-state frequency.

Before modifying a live LUT row, the module temporarily caps the policy to the next frequency entry and waits for the hardware performance state to leave idx0. The timeout is 50 ms.

CPU targets are validated at every apply against two runtime-tunable caps (both are module parameters, so the old hard limit can be bypassed):

```text
stock_idx0 + cpu_oc_max_percent %     (default: +80%)
min(..., cpu_oc_abs_max_khz)          (default: 0 = NO absolute cap)
```

`cpu_oc_abs_max_khz=0` — the default — **bypasses the old hard-coded 2.6/2.7 GHz ceiling entirely**; only the percent cap applies. Set it back to e.g. `2704000` to restore the old behavior. The percent cap alone still bounds the target (stock +80% = 3.6 GHz little / 3.96 GHz big).

⚠️ This is a bypass of a real observed limit: **frequencies at or above ~2610000 KHz are reported to hang this hardware**, and a hang requires a full power-cycle to recover. Raise targets in small steps and stress-test between each, and keep a known-good boot image. A target of `0` restores the saved stock idx0 frequency.

## Parameters

All parameters are exposed under:

```text
/sys/module/overclock_mt6789/parameters/
```

### GPU

| Parameter | Mode | Meaning |
|---|---|---|
| `gpu_target_khz` | RW | Target frequency in KHz. `0` disables the requested OC target. Maximum `1750000`. |
| `gpu_target_volt` | RW | Target voltage in mV×100. Maximum `100000` (1000 mV). |
| `gpu_target_vsram` | RW | Target VSRAM in mV×100. `0` uses `gpu_target_volt`. Maximum `100000` (1000 mV). |
| `gpu_oc_apply` | RW | Write `1` to apply the GPU target values. |
| `gpu_oc_result` | RO | Result of the last GPU apply operation. |
| `gpu_opp_table` | RO | Live GPU OPP table, recomputed on every read. |

Example:

```bash
P=/sys/module/overclock_mt6789/parameters

echo 1000000 > $P/gpu_target_khz
echo 90000   > $P/gpu_target_volt
echo 0       > $P/gpu_target_vsram
echo 1       > $P/gpu_oc_apply
cat $P/gpu_oc_result
cat $P/gpu_opp_table
```

Restore the original GPU OPP entry:

```bash
P=/sys/module/overclock_mt6789/parameters

echo 0 > $P/gpu_target_khz
echo 1 > $P/gpu_oc_apply
```

### CPU

| Parameter | Mode | Meaning |
|---|---|---|
| `cpu_ll_target_khz` | RW | Little-cluster idx0 target. `0` restores stock. |
| `cpu_b_target_khz` | RW | Big-cluster idx0 target. `0` restores stock. |
| `cpu_oc_apply` | RW | Write `1` to apply both CPU targets. |
| `cpu_oc_result` | RO | Result of the last CPU apply operation. |
| `cpu_oc_max_percent` | RW | Percent-over-stock cap (default `80`). |
| `cpu_oc_abs_max_khz` | RW | Absolute idx0 ceiling in KHz. Default `0` = **no absolute cap** (old 2.6 GHz limit bypassed). Set `2704000` to restore the old ceiling. |
| `cpu_ll_rep_cpu` | RO | Little-cluster representative CPU. Default `0`. |
| `cpu_b_rep_cpu` | RO | Big-cluster representative CPU. Default `6`. |
| `cpu_ll_min_khz` | RW | Sets `policy->min` directly for the little cluster. |
| `cpu_b_min_khz` | RW | Sets `policy->min` directly for the big cluster. |
| `cpu_lut_table` | RO | Compares the RAM cpufreq table with the vendor MMIO LUT. |
| `cpu_stats_refresh` | RW | Write `1` for little or `2` for big to rebuild `time_in_state`. |

CPU target example:

```bash
P=/sys/module/overclock_mt6789/parameters

echo 2100000 > $P/cpu_ll_target_khz
echo 2300000 > $P/cpu_b_target_khz
echo 1       > $P/cpu_oc_apply
cat $P/cpu_oc_result
cat $P/cpu_lut_table
```

Restore stock CPU top entries:

```bash
P=/sys/module/overclock_mt6789/parameters

echo 0 > $P/cpu_ll_target_khz
echo 0 > $P/cpu_b_target_khz
echo 1 > $P/cpu_oc_apply
```

## CPU minimum frequency

`cpu_ll_min_khz` and `cpu_b_min_khz` write directly to the corresponding `struct cpufreq_policy::min` value. This is separate from the userspace `scaling_min_freq` file and is intended for kernels where that sysfs node is not writable.

The requested value is clamped to:

```text
cpuinfo.min_freq <= policy->min <= policy->max
```

The parameter rejects `0`. Read the same parameter to obtain the current policy minimum.

```bash
P=/sys/module/overclock_mt6789/parameters

echo 2000000 > $P/cpu_ll_min_khz
echo 2000000 > $P/cpu_b_min_khz
cat $P/cpu_ll_min_khz
cat $P/cpu_b_min_khz
```

When a CPU OC target is applied, the module also updates `policy->min` when the previous minimum is above the new top frequency or was tracking the previous `policy->max`.

## `time_in_state`

The CPU OC path changes the frequency table after `cpufreq_stats` may already have created its bucket table. `cpu_stats_refresh` explicitly rebuilds that table.

```bash
P=/sys/module/overclock_mt6789/parameters

echo 2 > $P/cpu_stats_refresh
cat $P/cpu_stats_refresh
cat /sys/devices/system/cpu/cpu6/cpufreq/stats/time_in_state

echo 1 > $P/cpu_stats_refresh
cat /sys/module/overclock_mt6789/parameters/cpu_stats_refresh
```

Run one domain at a time. The big cluster is the lower-risk first check because the little-cluster representative is CPU 0.

## Keeping the OC across reboots

Module parameters do not persist across reboots — a freshly loaded module always starts at stock values, and the OC only comes back if something re-applies it at boot. Two mechanisms cover that:

1. **KernelSU auto-apply (recommended).** `service.sh` loads the patched `.ko` at every boot and `apply_oc.sh` re-applies the profile from `config.sh` (`AUTO_APPLY=1`, default). Edit `config.sh`, reboot, and the new values — targets, voltage settings, and the `CPU_OC_ABS_MAX_KHZ` / `CPU_OC_MAX_PERCENT` caps — are applied automatically.
2. **In-session reassertion.** Once applied, the 50 ms guardian thread reasserts the LUT frequency, `freq_table[0]`, policy limits, the Energy Model top state, and the LUT voltage against vendor-driver/suspend-resume reverts, so an applied OC no longer silently drops back to stock within a boot session.

If the clocks still come back stock after a reboot, check the boot log before changing anything:

```sh
su -c "tail -n 80 /data/adb/modules/oc_mt6789_a155f/load.log"
```

Common causes, all logged there: the device/One UI gate failed, the bootloop guard tripped (`boot_attempts >= 2` — delete that file to retry), the kernel changed and re-patching failed, or `AUTO_APPLY=0`. A manual `insmod` without the KernelSU module will always revert on reboot by design.

## CPU LUT voltage write (enabled by default)

Branch history added a candidate voltage-field write (`LUT_VOLT`, bits 28:12 of the CPU LUT row) alongside the frequency write. **Live testing confirmed this can corrupt CPU LUT row 0** in a way that survived a warm reboot and only cleared with a full power-off/power-on — not a struct bug, a real hardware-state problem. Samsung's actual driver never reads or writes these bits at all; what they really control on this firmware is unconfirmed.

As of this version, voltage is **written to hardware by default** (`cpu_volt_write_enable=1`), on both the one-time apply and the background 50 ms reassertion thread:

| Parameter | Default | Meaning |
| --- | --- | --- |
| `cpu_volt_write_enable` | `1` | Writes the computed/override voltage into LUT bits 28:12. Set `0` for frequency-only OC. **Risk:** the corruption above was observed with voltage writes enabled — keep the delta/absolute ceilings below in place, change one thing at a time, and know that recovery from a corrupted LUT row may need a full power-off/power-on. |
| `cpu_volt_follow` | `1` | Derive a candidate idx0 LUT voltage when the target exceeds stock. Only reaches hardware if `cpu_volt_write_enable=1`. |
| `cpu_ll_volt_raw` / `cpu_b_volt_raw` | `0` | Optional explicit per-cluster idx0 voltage override; `0` uses the slope derived from LUT rows 1 and 3. |
| `cpu_volt_max_delta_raw` | `20000` | Maximum increase over the captured stock idx0 value (raw units, 100 = 1 mV). |
| `cpu_volt_abs_max_raw` | `112000` | Final candidate ceiling, hard-clamped at `115000`. |
| `cpu_volt_reassert` | `1` | Guardian thread checks the idx0 LUT voltage every 50 ms and rewrites it if changed — only actually writes when `cpu_volt_write_enable=1` too. |

**If you ever set `cpu_volt_write_enable=1` and the CPU frequency table comes back empty/truncated (`nr_opp` near 0 in `cpu_lut_table`) on a later boot: a full power-off/power-on cleared it in testing, a warm reboot alone did not.** Change one thing at a time and don't combine it with other untested changes.

## Warning ⚠️

The module writes live kernel data structures and hardware registers directly, and refuses apply operations while the device is entering suspend or hibernation.

### CFI on this module

This kernel enforces `CONFIG_CFI_CLANG`. Every function reached through a `kallsyms_lookup_name()`-resolved pointer needs `__nocfi`, and the module must build with the exact same Clang as the target kernel. Get either wrong and the device reboots instantly with no panic log — there's nothing to read afterward to tell you why.

### What the module already checks

The CPU path validates the target against the stock-frequency-derived percent cap and the runtime absolute ceiling (`cpu_oc_abs_max_khz`, default off/bypassed), and verifies that the cluster leaves idx0 before modifying the live LUT row. While an OC target is active, a 50 ms guardian thread reasserts the LUT frequency, `freq_table[0]`, policy limits, the Energy Model top state, and (if enabled) the LUT voltage, so a vendor-driver or suspend/resume revert is undone within one guardian period. The GPU PLL path uses the MediaTek frequency-hopping function for the PCW transition and never writes the PLL target synchronously from the apply parameter handler.

None of that makes a wrong target, an incompatible kernel tree, or a vendor-driver change safe to try blind. Test changes incrementally and keep a known-good boot image.

## Known limitations

- GED synchronization is best-effort. If `g_working_table` cannot be resolved, the hardware OPP change can still be applied while GED's cached frequency may remain unchanged.
- Signed GPU table patching is optional and depends on `gpufreq_get_signed_table` being available.
- The vendor `cpufreq_mtk_mirror` layout is platform-specific (verified against Samsung's real SM-A155F 6.12 source — see commit history — but a vendor kernel change can invalidate these offsets again).
- `cpu_stats_refresh` is manual and should be used only after confirming the normal OC path is stable.
- CPU LUT voltage writing is **enabled** by default; see the section above. Set `cpu_volt_write_enable=0` (or `CPU_VOLT_WRITE_ENABLE=0` in `config.sh`) for frequency-only OC.

---

# KernelSU packaging (`ksu_module/`)

This bundles an **unpatched** `overclock_mt6789.ko`. During KernelSU installation, `customize.sh` patches its symbol-version CRCs using CRCs harvested from the device itself. After that, it auto-applies a conservative overclock profile.

## Supported target

- Device models (space-separated globs):
  - `SM-A155*` — Galaxy A15 4G (`SM-A155F`, `SM-A155F/DS` and regional variants; excludes the 5G `A156*` models)
  - `SM-A075*` — Galaxy A07 4G (`SM-A075B` / `SM-A075F` / `SM-A075M` and `/DS` variants)
- SoC: **MT6789 (Helio G99) only** — verified at install time and every boot (`REQUIRE_MT6789=1`). This also excludes the Galaxy A07 **5G** (`SM-A076*`, Dimensity 6300), which has different hardware.
- One UI major: `9`

The A07 4G is the same SoC as the A15 4G and, on One UI 9 (rolled out October 2026), the same 6.12.69 kernel generation, so the module's MT6789 assumptions apply unchanged. It has **not** been independently hardware-verified the way the A15 has — test incrementally and keep a known-good boot image. The rebranded A07 4G units (Galaxy M07 `SM-M075*`, Galaxy F07 `SM-E075*`) are the same hardware and can be appended to the model list if you want to cover them.

The gate is **device model + SoC + One UI generation**, not a specific region or kernel build, so it works across regional kernels of the same device/firmware generation. Edit `ksu_module/config/device_profile.sh` to change:

```sh
EXPECTED_MODELS="SM-A155* SM-A075*"
EXPECTED_ONEUI_MAJOR="9"
REQUIRE_ONEUI=1
REQUIRE_MT6789=1
```

> **A07 note — vermagic:** CI stamps the `.ko` with the A15's `uname -r`. Symbol CRCs are re-harvested from the device on every kernel change, and with modversions present the kernel only compares the vermagic *flags*, so the standard zip normally loads on an A07 4G running the same 6.12.69 One UI 9 generation. If `insmod` ever fails with a `version magic` error in `load.log`, rebuild with your A07's exact `uname -r` via the workflow's `kernel_release` input (see Build below).

## What happens

### At flash/install time

`customize.sh` runs as root:

1. Checks device model and One UI version.
2. Runs `bin/kopatch` on the bundled unpatched `.ko`.
3. Harvests CRCs from:
   - `/vendor/lib/modules/*.ko`
   - `/vendor_dlkm/lib/modules/*.ko`
   - `config/crcs.txt` as fallback
   - `config/extra_crcs.txt` as highest-priority overrides
4. Writes the patched `.ko` into the installed module directory.
5. Writes the current `uname -r` to `flashed_kernel`.

### At every boot

`service.sh`:

1. Checks device model and One UI version.
2. If `uname -r` differs from `flashed_kernel`, re-patches the `.ko` from the current device modules and updates `flashed_kernel`.
3. Waits for Android boot completion and `gpufreqv2`.
4. Loads the patched `.ko`.
5. Applies the profile from `config.sh`.

## Default profile

- GPU: `1100000 kHz @ 76250` raw (top vendor-signed OPP)
- CPU: `2100000 kHz little / 2300000 kHz big`, with LUT voltage write **enabled** (delta/absolute ceilings still apply — see above)

Edit `ksu_module/config.sh` and reboot to change it. Set `AUTO_APPLY=0` to load the module but leave clocks stock.

## Verify

```sh
su -c "sh /data/adb/modules/oc_mt6789_a155f/verify.sh"
su -c "tail -n 80 /data/adb/modules/oc_mt6789_a155f/load.log"
```

Expected after a successful boot:

```text
module: loaded
gpu_oc_result=OK: idx0 freq=1100000 ...
cpu_oc_result=OK: little=2100000KHz big=2300000KHz ...
[ 0]* 1100000 KHz ...
policy0=2100000
policy6=2300000
```

`gpu_oc_apply` and `cpu_oc_apply` always read back `0` by design. Use the result strings and OPP/LUT tables instead.

## Restore stock clocks for this boot

```sh
su -c "sh /data/adb/modules/oc_mt6789_a155f/restore_oc.sh"
```

## Remove

The loaded module is `[permanent]` and cannot be unloaded with `rmmod`. Reboot to remove it from memory. Disable/remove the module in KernelSU Manager to stop it loading again.

## Warning

This is a force-loaded module with rewritten symbol CRCs. CRC patching does not prove that kernel ABI/struct layouts are compatible. It can crash, panic, or cause instability. The bootloop guard stops after two failed attempts; delete `boot_attempts` in the module directory to retry after fixing the problem.

## Build

CI builds against the GKI `android16-6.12` manifest plus the device's own `/proc/config.gz` and forces the module's version string to match the exact `uname -r` of the SM-A155F running One UI 9 (`6.12.69-android16-6-abA155FXXUCFZJ4-4k`). Push to any branch to trigger it; it produces two artifacts: the raw `overclock_mt6789.ko`, and a ready-to-flash `oc_mt6789_a155f-ksu-module` zip.

To build locally against a prepared GKI tree:

```bash
make KDIR=~/OSS/common WORKSPACE=~/OSS
make check-clang
```

`KDIR` must point at a completed kernel build tree for the target device — the module needs the vendor symbols and headers from that exact build, not a generic MT6789 tree.

Install/remove for development:

```bash
make install
make uninstall
```

## License

GPL-2.0. See [`LICENSE`](LICENSE).
