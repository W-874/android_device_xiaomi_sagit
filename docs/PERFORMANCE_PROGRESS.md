# Sagit performance progress

## Controlled scheduler series

See [scheduler and donor ledger](SAGIT_SCHEDULER_RESEARCH.md) and [previous trials](../tools/INTERACTION-EVIDENCE.md). Artifacts below are in workspace `deliver/sagit-interaction/`. Phone serial `7cb9cbea`; single-slot 64 MiB boot. No change to thermal, animations, blur or CPU affinity outside benchmark-only `taskset`.

| Arm | Kernel source | Boot SHA-256 | State |
|---|---|---|---|
| Original phone | `283dfd176911` | `f34d364fb5ba10e30a6f3682b6068a690ea650ee2c37cd260e5f9b2216290e4f` (full partition) | Running, previous restored image. Not identical to A. |
| A | `e7195afb1d21` | `71c853bf80a64d3d740885aa17f25e76ffae334f198eb07a8749b0ee5f3e0731` | `controlled-A-boot.img`; limited build passed. |
| B | original 6 patches, `b2d88022b9c7` | `bc7cd1d91faf6c438da03f16692a4301644cca8bdb5fe2e70c1f3c383d048c64` | Preserved previous boot and partial trace. Hot, early boot; inadmissible for steady comparison. |
| C | `e93ffa976a` + `2689e07942` on A, branch `perf/sagit-scheduler-controlled` | `331435a089777483ce6562fc3caeef4db347adfb156fbb3ca3126a0a0c6602fd` | `controlled-C-boot.img`; limited build passed. |
| D | `e93ffa976a` on A, branch `perf/sagit-uclamp-control` | `2d5a4ce7258c84a2ab9fe63883a2f01b57d1c0e6a75b9db491b6abee3d520f97` | `controlled-D-boot.img`; uclamp only. Limited build passed; not deployed. |

A/C/D used the production kernel recipe, four jobs, cgroup memory high/max 11/14 GiB, 256 MiB swap. Header v0 uses original boot parameters; kernel and original ramdisk compared byte-for-byte after unpacking each image. C and D do not include the six old trial commits. A versus D isolates uclamp; D versus C isolates the incremental EAS correction. Never substitute a kernel checkout for full-partition rollback media.

## Evidence and acceptance

* At the 28.731 ms frame in `stock-return.pftrace`, LITTLE policy was already at 1824000 kHz 9.058 ms before doFrame. Big policy last reported 300000 kHz 127.438 ms before doFrame, changed to 2323200 at +22.837 ms. This is **not** the time from a governor request to a hardware transition. There is no causal request ID in this capture. Four big CPUs were idle at the start of the longest ready interval (+5.369 ms). Dozing `restricted` and awake `top-app` are different operating states.
* DDR policy `0619011` is present in source, absent from the running vendor. `ls -lZL` on CPU BW min_freq: system:system, 0664, generic sysfs. With enforcing **still enabled**, temporarily relabelled only that inode to sysfs_devfreq. In stock governor, real Settings launch changed the minimum 762 (uptime 2148.91 s) to 13763 (2149.09 through 2149.60 s), then 762 (2149.79 s). Restored original label and minimum, verified both. Sampling bounds onset/expiry; no firmware clock readback or energy inference. A previous screenshot or HAL bookkeeping alone is not equivalent to this test.
* `tools/interaction-steady.sh`: wait for >=15 min uptime and >=120 s consecutive qualifying foreground/CPU/PSI/power/temperature samples before admission. Require the same target temperature, brightness, power source, UI, and governor limits on all arms. Include cold/warm Settings, home/drawer, first/repeated QS, controlled contention, and idle return; reject an interrupted block instead of pooling fragments. Reboot count or ADB reconnect does not by itself identify a panic.
* `tools/sagit-memprobe.c`: compiled with NDK r29 Clang, `-O2 -std=c11 -pthread -Wall -Wextra -Werror`, exercised on the original phone. 32 MiB pointer chase on little-cluster mask `0f` returned 164.40–170.10 ns/load over six reps. This is a functional smoke test, not an A/C comparison. Copy reports payload MiB/s, not read+write bus traffic. Toybox taskset accepts plain hex (e.g. `f0`).
* **Deployment safety:** both previous intentional ADB reboots triggered GSI BUG during modem shutdown, after 1.922 s on original and 1.403 s on B, before Android logged clean unmount completion. The boot/recovery partition backups protect those partitions, not user data lost across an unclean shutdown. Do not loop A/B/C reboots on this daily-use device until a verified safe shutdown path or a recoverable spare is available. No new kernel or vendor partition has been flashed in this series. Do not bypass init/thermal or suppress the GSI assertion to pass testing.
  At 8.355 s in `recovery.adkf5z/after-rollback-console-ramoops-0`, ext4 reports six orphan inodes deleted and recovery complete on sda17. At 10.578 s init mounts userdata as `/data`. This supports an unclean shutdown; it does not establish the loss of any user file.
  Existing MSM8998 workaround `37cf293095d2` handles a cached NOT_ALLOCATED state at stop/reset/dealloc entry; `e6dedefdaf5d` cleans up that deallocation path. The captured fault is later, in the stop-completion wait. The console does not establish the channel's terminal hardware state. Neither existing patch justifies treating that timeout as a successful stop.

## DDR experiments on the original phone

`controlled-ddr-mem-abba.log`: within one boot, CPU BW governor only: performance / bw_hwmon / bw_hwmon / performance. Minimum 762, polling 50 ms, four other governors unchanged; battery 35 C at every arm boundary. Ten observations per cell per governor (two blocks of five). Mask `01` = CPU0, `10` = CPU4. `chase` is randomized dependent loads in 32 MiB; `copy` is payload throughput copying 32 MiB between two buffers. Workers, when specified, compete on the same core. These are exploratory within-boot medians; not measurements of the C kernel, nor of all five board governors enabled together.

| Workload | performance | bw_hwmon |
|---|---:|---:|
| CPU0 chase, ns/load | 168.08 | 362.92 |
| CPU4 chase, ns/load | 149.87 | 250.47 |
| CPU0 copy, MiB/s | 2361.15 | 2266.18 |
| CPU4 copy, MiB/s | 8464.72 | 5004.36 |
| CPU0 chase + two workers, ns/load | 504.02 | 1501.80 |
| CPU4 chase + two workers, ns/load | 445.28 | 1015.68 |

Single-thread chase nearest-rank P95 (10 repetitions thus maximum) on CPU0: 174.92 vs 471.44 ns/load; CPU4: 151.69 vs 258.89. These are tails across runs, not individual accesses. Performance vote stayed 13763; monitor ranged 762–13763 under load. Monitor-only regression is evidence against enabling it alone, not against the permission repair. The AP vote is not the measured DRAM clock.

`controlled-ddr-launch-abba.log`: Settings `am start -W` reports COLD/HOT, TotalTime ms in temporal order: A1 512/55, B1 512/73, B2 493/100, A2 452/55. Each block then overlapped 32 MiB chase plus two compute workers with real QS gestures: KGSL busy counters nonzero on both arms; sampled CPU BW vote 11863–13763 with the monitor, 13763 without. Two app launches per condition are insufficient to estimate a launch P99. Both crossovers restored performance/762. No policy or thermal override left on the phone.

Earlier `ddr-abba.tsv` mean USB input power (A1/B1/B2/A2): 2.373/2.374/2.372/2.360 W, while charging, battery 37 C. These are input samples, not DDR rail power or whole-phone energy at equal state of charge. No kernel A/C power comparison. The controlled stock UI admission log `settled-stock-gate.log` rejected the entire 5 minute block: 25 busy, 4 non-launcher, 1 initial counter baseline. No valid UI sequence produced; do not relax thresholds retroactively.

DDR deployables `controlled-ddr-policy/vendor_sepolicy.cil` (`64641e9a7121f56d50b7b64ab831d8cde9a2e0b8893056800b039ce634f8e6f8`) and `precompiled_sepolicy` (`03860f78b8b40802d0abc86365c418021eaecb44b3688641a3581767ef0bed40`). Aggregate ninja invocation timed out before completing. Extracted the configured Sagit vendor m4/checkpolicy/version_policy/secilc recipes, redirected just their intermediates/output to the artifact directory and compiled against the existing product CIL inputs. Five resolved `genfscon` prefixes checked in the resulting CIL; precompiled user policy linked. Not a vendor image or an on-boot validation. Do not replace the entire running vendor for this microbenchmark.

## Shutdown repair: production kernel only

`fix/sagit-gsi1-stop` commit `405d367368` is based on the actual running `283dfd176911`, without scheduler changes. The GSI 1.0 STOP path now handles a missed completion separately from START and newer GSI hardware. See [Qualcomm dataipa 953369c4](https://github.com/LineageOS/android_vendor_qcom_opensource_dataipa/commit/953369c4de5fbcc6269d7ad860ef79f695ee31af) for the missing-interrupt erratum and [Wahoo 4.4 gsi_stop_channel](https://android.googlesource.com/kernel/msm/+/refs/heads/android-msm-wahoo-4.4-android10/drivers/platform/msm/gsi/gsi.c) for the same-platform readback contract. Local `3ed62916e128` unconditionally asserts at expiry even after a final hardware-state read, preventing IPA's bounded one-byte DMA flush and retry.

Both saved images match their own five-instruction pstore fault signatures uniquely at `gsi_channel_state_change_wait+0x500`. The teardown is last modem reference release -> `SUBSYS_BEFORE_SHUTDOWN` -> IPA WWAN driver removal -> downlink pipe teardown -> `ipa3_stop_gsi_channel` -> normal GSI STOP. At the assert `x22=8` is the channel argument, `w20=5` is the poll count, `w23=w28=0` are the final IRQ type and pending bitmap. Five 200 ms waits expired. **Not established:** final `CNTXT_0.CHSTATE`. The compiler passed that value to an IPC logging call in caller-saved `w4`; `w27=0` is the IRQ-gated in-loop value, not the final direct MMIO read. Neither proves that firmware had deallocated the channel or that it was in FLOW_CONTROL. No `/proc/last_kmsg` or preserved GSI RAM dump was found. Do not reproduce this panic to recover that datum.

Normal completion still goes through the existing state validation. On timeout only an actual STOPPED readback (3) confirms that STOP finished. STOP_IN_PROC (4) reports AGAIN; STARTED (2) or FLOW_CONTROL (5) reports TIMED_OUT. IPA can now submit its existing flush and retry under its existing budget. Other readbacks return failure, not permission to release DMA memory. The poller does not clear a shared IRQ bitmap. Timeout failures report channel, hardware state and ring pointers. Workqueue drains, RX cancellation, reset and ring deallocation remain owned by the original teardown code.

`git diff --check` passed. A host harness compiled the actual fallback helper against instrumented wait/MMIO interfaces: all 16 CHSTATE encodings without IRQ and one completed-IRQ path passed. It checks returned results and MMIO-read behavior, not firmware, late IRQ races or end-to-end cleanup. Full limited `Image.gz-dtb` build succeeded (`gsi-stop-build.log`); release `4.19.325-cip136-st20-perf-g405d367368fb`. Repacked and compared kernel and original ramdisk after unpacking `controlled-GSI-boot.img`, SHA-256 `8d35f7465bc33f41ff8e952d64c50963b0f84f8bddf39b413aa84ba76dae7de2`.

After the owner confirmed an external backup, the phone's original boot and recovery hashes matched the archived partitions. Wrote only `boot`; the entire 22228992-byte GSI image read back with the SHA above. The transition from original to fixed kernel used Android's power service and booted as `reboot,`; that first shutdown ran the original kernel and is not counted as a fix pass.

| Shutdown executed by `405d367368` | Next boot ID | Result |
|---|---|---|
| Android power-service normal reboot | `376f4df5-0cdd-4551-a238-977a3b67c203` | `reboot,`; boot complete, root pstore empty, sda17 mounted with no recovery/orphan message. |
| Normal power-off and owner-assisted cold start | `d95f5a67-f21f-4c3d-94cf-5b78dc5d7be2` | `shutdown,`; boot complete, pstore empty, no sda17 recovery/orphan message. |
| ADB reboot, same entry as the two original failures | `77ca9d52-8a0b-4690-b193-a4d54547e1be` | `reboot,shell`; boot complete, pstore empty, no sda17 recovery/orphan message. Raw result: `gsi-adb-reboot-result.log`. |

LTE registration, loaded SIM and a global IPv6 address on `rmnet_data1` returned after the normal reboot and cold start. Mobile data was disabled before the test; the owner authorized power cycling but not enabling mobile data, so a payload transfer was not tested. These are bounded shutdown passes, not proof of radio data-plane correctness or indefinite stability. Resume scheduling comparisons only with this GSI patch common to all arms; the original unpatched comparison images above remain historical artifacts.

### Comparators with identical GSI handling

The previously built A/B/C images do not contain the shutdown fix. Use `controlled-protected-{A,B,C}-boot.img` for subsequent comparisons. Each branch adds the same GSI source change to its unmodified comparator and uses the same build and ramdisk verification procedure.

| Arm | Kernel commit | Boot SHA-256 |
|---|---|---|
| A: source control + GSI | `2e4de8a998` | `eb433da85016fde019e0cfc6c8a56ecac9321c5877796277c987934e65bdd25e` |
| B: six candidates + GSI | `e571b81158` | `45e1d668f8ea06b755900be2e07d5b6a7c28b1f68869b6f59028d88ee9a6a8cf` |
| C: uclamp and EAS corrections + GSI | `77eabf6922` | `f77f53bcbd881682b2c2fbc304c529502f57aed23d28c210207fdb6a0efd79ce` |

A was written and read back, then booted (`reboot,`, boot ID `ab203798-76f6-4d49-b22d-6d667c65b455`). Its initial admission session lost ADB before uptime reached 90 s. Reconnection returned the same boot ID. Keep `protected-A-gate.log` as an interrupted attempt; do not count it as either a kernel panic or a performance sample.

### B boot warnings (testing paused)

The last confirmed running B kernel was `4.19.325-cip136-st20-perf-ge571b81158b8`. In boot `ca0957c5-4f97-4e3a-87fd-6cfef2766399` the boot animation finished at 36.799 s; the uclamp warning at 42.935 s and memcg LRU warning at 60.373 s both followed it. These timestamps do not diagnose the earlier first-screen delay. No steady A/B/C performance result follows from this boot.

Branch `fix/sagit-B-boot-warnings` keeps the GSI fix and the six original B candidates. `ca701a785e` carries the upstream uclamp reaccounting correction from C without importing its EAS change. `64834cbc13` restores the anonymous userfaultfd page charge before LRU insertion and PTE publication; shmem keeps its existing charge path. The negative active-anon count was detected at page release, so the stack alone cannot identify how that particular page was inserted. Both warnings remain enabled.

Combined build passed. `controlled-B-warnings-boot.img` contains kernel `4.19.325-cip136-st20-perf-g64834cbc1342`, SHA-256 `638178ba25064a21c55f65fc5dc8cd8c671389e3f0e63c1cec5983e1d40cb590`. Kernel and original ramdisk matched after unpacking. This image was **not deployed**. A reboot of unmodified B cannot validate either fix. The GSI-only restart and cold-start results above remain valid; a cellular payload transfer was not authorized or tested. Scheduler comparisons resumed on protected A and were paused on B; C has no comparable device result.

### B deployed; patched C ready for comparison

After owner authorization, backed up the entire running 64 MiB B boot partition to `pre-B-warnings.FvAD9J/boot.img` (SHA-256 `213621d0a942e67336117dd49181da3ab66dd32efc2fba50a02a5f7d8cdf221a`). Its prefix matched the known B image, and the recovery partition still matched the archived recovery. Wrote only boot and read back all 22228992 image bytes with the expected B-warnings hash above.

Normal reboot reached an unlocked Quickstep home on `g64834cbc1342`, boot ID `4045df41-9a5b-45fe-b467-a339b7afaf6e`. The saved kernel log spans 0 to 145.727 s without either previous warning; pstore was empty. FrameTimeline was available and the battery measured 31.0 C. This is a single startup check, not a frame or power comparison. Evidence: `pre-B-warnings.FvAD9J/{write-result.log,B-boot-result.log,B-after-boot-dmesg.log}`.

C already carried uclamp fix `e93ffa976ae7`; its userfaultfd source matched pre-fix B. Branch `fix/sagit-C-boot-warnings`, commit `1914633feac4`, adds only the matching memcg correction. Built `controlled-C-warnings-boot.img` (SHA-256 `e4b7aa5283be033408117971e3dc38b30b250066d50b390441bad778324fa50f`) and verified the repacked kernel and original ramdisk. C was not flashed; the handset remains on repaired B.

### Passive investigation on repaired C

Wireless ADB, PD charger, screen allowed to sleep; kernel `1914633feac4`, boot `b864036c-63ed-4e4a-8fd1-60a68f22fdde`. No input, unplug, reboot, tracing session or policy write. Evidence paths below are relative to `deliver/sagit-interaction/passive.mIBbcM/`.

* **Big cluster:** `limits.log`, `state.log`, `end.log`. PMIC `vbat` at 3500 mV and `soc` at 10% both bind the CPU4 cooling devices. At or below 3500 mV the `low_limits_cap` governor requests state 30 (300 MHz); recovery is at 3600 mV. The BCL voltage input is a latched PMIC minimum, not the Health voltage. Cdev1 (cpufreq) and cdev7 both recorded 316495 ms in state 30, 28 transitions, no residence in states 1-29. This proves a real cap, not which zone set it. Earlier battery history includes 3416-3484 mV above 10% SOC. The live charged sample had cdev state zero, big ceiling 2323200 kHz and idle frequency 300000 kHz. No active Uperf module or service found; Scene is a separate live process. Do not reduce the BCL threshold. No synchronized unplugged CPU frame trace or cell impedance measurement.
* **Gauge:** `history-levels.tsv` reconstructs framework level/voltage/temp/charge/plug/status changes; unchanged fields carry forward. On Nov 24 from 13:27:14.480 to 13:28:31.406 the gauge-derived charge count rose 997 to 3014 mAh (33% to 100%); about 94 A would have been needed physically. The ~39 mAh steps and 77 s duration match the Gen3 high-temperature charging slope for this profile. This identifies the rate of correction, not the trigger for the high target. BMS raw MSOC 255, real capacity 100 and SMB2 Taper, charge_done=0 are compatible. BMS shadow was 2817087 uAh. ATL ID 66 kOhm matches the 68 kOhm profile; design 3349 mAh, learned 3014 mAh. Reported resistance includes ESR and Rslow; never equate it with measured cell DC resistance. No FCC reset, profile change or forced discharge.
* **Sleep:** `sleep-start.log`, `history.log`, `end.log`. Kernel success/fail went from 1059/395 to 1195/455 in the same boot. CPU0/4 both entered C2. SystemSuspend reported 1932.310 s total suspended at the end. RPM `vmin` entry count increased 10473 to 11878; `vlow` stayed zero. `WLAN_CE_2`, short-deadline alarmtimer aborts and icnss noirq aborts contributed to fragmented sleep; the wireless diagnostic link is a confounder. `rpm_stats.c` renders accumulated time as `actual last sleep`, and used to drop fractional seconds in both millisecond fields. `fix/sagit-rpm-residency-ms` / `aee9466db9` corrects the conversion only. Recompiled the ARM64 LTO driver object using its recorded build command; tested eight tick values including 500 ms and UINT64_MAX. No boot image built or deployed for this diagnostic.
* **Wake gestures:** `history.log`, `end.log`. Of the retained display-on records five had `WAKE_REASON_LID` (14:12:44 to 14:21:12), two `WAKE_REASON_WAKE_KEY`; no timestamps label walking vs table lifts. Sagit Hall GPIO124 is `EV_SW/SW_LID`, debounce 15 ms. QTI pickup (type 25, handle 0x1b) is separate. The captured SystemUI pickup registration was for face authentication, not proof of screen wake. Doze pickup was off. When enabled, the existing post-trigger tilt check requires two inclined samples within 500 ms, not a change from an initial flat pose. Keep existing stationary protection; disambiguate Hall/Doze/face events before tuning.

**Next discriminators, not unattended monitors:** At the next natural low-voltage episode, correlate BCL `vbat`/`soc` trip edges, policy4 frequency-limit edges, `lmh_freq_limit`, charging current and cdev state deltas. At a future natural charge ramp sample raw MSOC, BATT_SOC-derived shadow, raw charge estimate, charge_done/status, terminal voltage/current and input presence together for a bounded interval. No need to unplug a nearly full pack or leave a 1 Hz logger running during suspend. Neither user participation nor a flash is needed for the present findings.
