# SAGIT Renaissance integration inputs

Branch: `renaissance/main` in each participating checkout. The workspace root is not a Git repository. Do not `repo sync` over it: `.repo/local_manifests/local_manifest.xml` includes standalone checkouts and private device dependencies. The local branches have not been published. These are starting commits, **not** an image manifest or evidence of a successful build.

| Project path relative to Android root | Starting commit |
|---|---|
| `.repo/manifests` | `d3bdee7d678bbf7056b8c64bc4242c0943d48331` |
| `kernel/xiaomi/msm8998` | `1abe21886a94c90d997c08f3cebc9470e5525083` |
| `device/xiaomi/sagit` | `fc37cdfb85468bfdb792c69d1b6be595eff17416` |
| `device/xiaomi/msm8998-common` | `361af1d4d7ca770db02f774cd5e5f2876267770e` |
| `frameworks/base` | `79871d246e8ac03582d70788b123f74f5f815097` |
| `frameworks/native` | `4e015ee5dfdb05e98ed0caa92af2ac61c2823d8f` |

## Cross-subsystem contracts

| Contract | Primary owner | Consumers and integration gate |
|---|---|---|
| CPU capacity, utilization and task placement | Scheduler | EAS and schedutil must agree on capacity units; device policy must not apply schedtune and uclamp twice. Thermal limits remain authoritative. |
| Task and memcg lifetime hooks for LRU generation | MM | Merge scheduler, ARM64 page table, memcg and filesystem hooks with reclaim as one series. Candidate SDM660 range: `crdroidandroid/android_kernel_xiaomi_sdm660`, `27d9679ddb37..8bebdb400f73`; not assumed compatible. |
| Folio, maple tree, VMA iteration and synchronization | MM | Per-VMA locking depends on the VMA conversion, including driver mmap/fault paths; large anonymous folios require reclaim/swap/split support. |
| Control group hierarchy and freezer events | Cgroup | Binder/freezer and task profiles must retain existing v1 interfaces. Binder notifications require matching libbinder UAPI. |
| Compression API | Compression | Migrate crypto, Btrfs, F2FS and SquashFS consumers with ZSTD; no parallel copy in ZRAM. |
| ZRAM slot lifetime, sysfs and setup | ZRAM/mmd | Exactly one initializer. Do not transfer ownership to mmd until the daemon, permissions, policy and driver interfaces match. Writeback must not create a backing device by default. |
| DMA-BUF, fences and GPU UAPI | Graphics kernel | KGSL, ION, gralloc, HWC, camera and media share buffer ownership; preserve ARM and ARM64 userspace layouts. |
| RenderEngine filter/backend | Android graphics | Axion SDK reference `7f12002f4b24fb6f6cfd02b6b73a11f5e118b897`; device-specific selection, capability checks and a functioning legacy backend are required. |
| Scene leases and resource restoration | Axion | Set device bounds once; scene end and client death must remove only the expiring request. Do not override thermal or persist boosts. |

## Controlled DAMON VA sessions

Sagit enables the virtual-address subset of upstream DAMON's sysfs interface.
Boot creates no context or scheme. On userdebug/eng, use the existing Android
`su` domain from a debug shell (for example, `su 0 /system/bin/sagit-damon status`).
No changes to SELinux enforcing, debugfs, init services or app permissions are
needed. The command is not installed on `user` builds.

Use `sagit-damon monitor PID` to count matching VA regions and attempted bytes
without reclaim, `sagit-damon status` for the current state and scheme counters,
and `sagit-damon stop` to stop and retain the final counters. `pageout PID` is a
separate explicit experiment, never a fallback or a boot policy. Use a known
test process with private anonymous memory. Both modes expire after ten seconds
and the kernel rejects configuration changes during the run. Every new start
replaces the prior configuration and counters.

PAGEOUT samples one process and is limited to 1 MiB attempted per second and
5 ms measured action time per quota window, with at most one in-flight chunk
of overshoot on the time budget. No Android pressure or background-job triggers
are registered. LMKD continues to handle pressure and mmd owns ZRAM setup and
maintenance. This experiment does not add a second automatic reclaimer.

Device validation is separate: verify command access with SELinux enforcing,
monitor/stop/expiry and rejected configuration writes, then compare PAGEOUT
attempted/applied bytes and refaults on an idle and a hot test mapping. ZRAM/mmd
still needs boot-time ownership and swap/compression readback, sustained idle
recompression and pressure/restart evidence. Flash writeback stays disabled;
per-process compressed writeback is not enabled by DAMON and is separate work.

## Interpreting validation

`tools/interaction-trace.sh` records on the device. Use `external/perfetto/tools/trace_processor TRACE -q device/xiaomi/sagit/tools/interaction-frames.sql` for presented frames; use `interaction-residency.sql` for main-thread doFrame running/runnable intervals. The latter includes all complete slices that start within the marked QS window, irrespective of presentation. CPU 0-3 / 4-7 is specific to sagit. Nonzero `state_gap_ms` means scheduler coverage is incomplete.

Keep the trace with the running build fingerprint, kernel release, boot image digest and capture conditions. A source commit, a built image and the image actually running are separate evidence. Historical traces and archived boot images are prior baselines, not Renaissance artifacts.
