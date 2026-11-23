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
