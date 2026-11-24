# Sagit system interaction: evidence and handoff

Resume here before running anything. Append each completed observation here in the same turn: raw artifact, reproduction or query, result, decision and on-device state. Do not repeat a baseline just because the chat was compacted. Raw artifact names below are relative to the workspace's `deliver/sagit-interaction/`. The capture and interval query are `interaction-trace.sh` and `interaction-frames.sql` in this directory (device commit `c7be1ab`).

## 2026-11-24: stock Android 17, kernel 283dfd176911

60 Hz, 1080x1920, Skia GL, actual background blur; USB charging. CPU capacities 527/1024, shared cpufreq policies, PELT/EAS, uclamp, schedutil; WALT disabled. Preserve blur, animations, thermal protection and CPU affinity. No SystemUI replacement or partition flash.

### Where CPU time was lost

`stock-return.pftrace`, real gestures. Match `actual_frame_timeline_slice.surface_frame_token` to SystemUI main-thread `Choreographer#doFrame <token>`; sum intersections with `thread_state` for that thread only. `R` and `R+` are runnable but not running; split `Running` by CPUs 0-3 vs 4-7. Join the display frame on `display_frame_token`, `layer_name IS NULL`.

| Gesture | App token | Display token | doFrame ms | Ready ms | Running LITTLE ms | Running big ms | App / display jank |
|---|---:|---:|---:|---:|---:|---:|---|
| Expand after app return | 1089940 | 1089984 | 28.73 | 6.50 | 20.64 | 0.07 | App Deadline Missed / None |
| Repeated collapse | 1084575 | 1084619 | 29.22 | 5.12 | 23.35 | 0.07 | App Deadline Missed / None |
| First expansion | 1081617 | 1081660 | 26.44 | 3.24 | 18.87 | 0.00 | App Deadline Missed / None |

These are app-side misses with measurable scheduler delay and significant main-thread work on LITTLE. They do not establish that a big CPU was eligible and idle at every wakeup, or that all misses share that cause. Across this trace, QS main-thread ready intervals: P99 1.53 ms, max 5.52 ms; QS RenderThread: P99 1.44 ms, max 5.71 ms. The 6.50 ms above is the sum of waits **within one frame**. Single longest drawer main-thread ready interval 7.70 ms.

### Crossover decisions

* `ipi-{A1,B1,B2,A2}.{pftrace,csv,log}`: IPI idle prediction on/off/off/on. A startup failure before B1 did not change the node; completed B trials had `N` at both ends and restored `Y`. Aggregate the per-gesture presentation intervals from the two arms, exclude NULL, nearest rank. QS on/off: n=852/881, mean 19.16/18.55, P95 33.06/33.00, P99 65.98/65.94 ms, >16.667 ms 13.62/11.24%, >25 ms 88/73. First QS sequence >25 ms: 16/8. Drawer P95 worsened from 33.14 to 82.53 ms. Do not disable IPI prediction. Launcher windows include pauses between distinct bursts; these are not continuous-animation FPS. Sustained power benefit not measured.
* `board-control.log`, `board-{1,2}.{pftrace,csv,log}`, `ddr-abba.tsv`: stock governor `performance`, four latency/floor governors `powersave`; Power HAL `min_freq` writes to generic `sysfs` denied in enforcing mode. Matching the five 4.19 paths to the existing devfreq type restores the control path. Active board profile was exercised and reversed. DDR vote at A1 was 13763 vs 1144-3143 in B1, **not** a physical DDR clock or a rail-power measurement. No consistent QS P99 improvement. Source: common device `0619011`, integration branch `perf/sagit-system-integration`; phone back at stock governors.
* Other retained trials: `early-*` (early GPU), `blur-*`, `light-*`, `bw-*`, `idle-*`, `nice-*`, `baseline-*`, `qqs-A1.*`; `kgsl.txt` is the raw GPU event timeline. Do not treat GPU low utilization as proof of late promotion. `stock-return.log` and per-run logs contain PSI, swap, reclaim, battery, thermal and HAL snapshots. Frequency/DDR votes and instantaneous battery current are not whole-device energy measurements.
* QQS source-only experiment: frameworks/base `914424c7f9`, `perf/sagit-qqs-recomposition-20261124`. A test APK exists but no on-device comparison. ABI-matched rebuild hit a host OOM; do not repeat an unrestricted platform build. Keep it off the phone and out of the kernel comparison.

### Kernel implementation checkpoint

Reference: [Scarlet-X v11](https://github.com/Atom-X-Devs/scarlet_xiaomi_sdm660/tree/31b2e1c871256a824d5053ed6464cc7b69a4e14c). `UTIL_EST_FASTUP`, stale shared-policy protection and frequency limit synchronization already exist locally. Scarlet CASS `96c1b8cd8699` replaces fair wakeup selection rather than preserving Android EAS/uclamp placement; not selected. OnePlus reference is 4.4.196, not a drop-in 4.19 tree. A540 idle delay and gpubw busy/stall accounting are already present. Decision: retain EAS/uclamp; port blocked PELT work elimination (`3541b6a8cab0`) separately from a **candidate** 16-period PELT response (`ef7312da74f4`). The former preserves estimator outputs; only the latter changes CPU placement/frequency inputs. Neither is a measured frame-time improvement until run on sagit. Kernel branch `perf/sagit-pelt-20261124`; no boot image written to device.

### Implementation and recovery checkpoint

The checkout base is `e7195afb1d21`, the user's upstream update. Its difference against the running `283dfd176911` is seven files, none under `kernel/sched`; do not count those changes as optimization results. Kernel trial commits in order: `de00368c09` blocked PELT work elimination; `0a8e3f6da4` 16-period half-life; `efa3967800` update blocked RT/DL/IRQ averages before CFS notifies schedutil (Scarlet `471c7fa22151`); `e1f0308d1e` wake remote idle CPUs only when their individual latency ceiling tightens; `819973db57` skip recompression of raw zram pages after a sleeping allocation (Linux `641608f36244`). The latter applies to a real swap device (`baseline-1.log`: +4855 pages in, +22323 out); its path hit rate is unmeasured. Kernel image build log: `kernel-pelt-build.log`; build requested with four jobs in a 14 GiB hard-limited scope. No on-device result for these commits yet.

Live CPU cpuset and CPU controller both place SystemUI in `/top-app`, affinity 0-7; idle readback of Power HAL's top-app minimum and latency-sensitive nodes was zero. This is not a historical per-wakeup clamp measurement. Single-slot `boot` and `recovery` (64 MiB each) copied read-only to `recovery.adkf5z/{boot,recovery}.img`; SHA-256 matched both live block devices. Boot properties report locked/green but the kernel command line says orange; do not infer bootloader permissions from either alone. No reboot, unlock or flash performed at this checkpoint. Any transient boot hang requiring physical reset needs user coordination first.

### First kernel trial, ADB boot write

`kgsl.txt`: 427 matched queued/submitted/retired batches (context plus timestamp). While ACTIVE, 415 same-task submissions had queue-to-submit median 26 us and P95 33 us. The three SLUMBER submissions took 3.58-5.96 ms, of which only 70-98 us followed ACTIVE. Submit-to-retire median across all batches: 3.51 ms. Small-buffer staging backport `b2d88022b9` (Scarlet `3df81d3d454a`) removes a heap allocation, not the cold wake delay. It was in the working tree during the build; the log includes `CC drivers/gpu/msm/adreno_ringbuffer.o`, but the release string was generated at `819973db57f5`.

Image build exited 0. Repacked header v0 with the original kernel addresses, cmdline, OS version and byte-identical ramdisk. On explicit request, flashed only `boot` via root ADB, without fastboot. Before write, the full original partition matched `f34d364fb5ba10e30a6f3682b6068a690ea650ee2c37cd260e5f9b2216290e4f`; after fsync the entire 22228992-byte trial image read back as `bc7cd1d91faf6c438da03f16692a4301644cca8bdb5fe2e70c1f3c383d048c64`. Original partition dump: `recovery.adkf5z/boot.img`; trial: `recovery.adkf5z/trial-boot.img`. For Android-root rollback, push the original dump, verify its SHA-256, write it back to `/dev/block/bootdevice/by-name/boot`, fsync, and verify the full partition hash before reboot. If Android is unreachable, use the user's known recovery package. Independent recovery was not written.

### Partial trial result and corrected failure attribution

Trial boot completed, KernelSU root, SurfaceFlinger and SystemUI present. Partial trace recovered as `kernel-trial-1-partial.pftrace`; take only the nine full 650 ms `first-*`, `repeat1-*`, `repeat2-*` windows and use the same subset of `baseline-{1,2}.csv`. No completed drawer, post-app, loaded or second sequence. Nearest-rank intervals between presentations (not CPU render time):

| Sample | Intervals | Mean ms | P95 ms | P99 ms | >16.667 ms |
|---|---:|---:|---:|---:|---:|
| Original, two sequences | 515 | 18.22 | 32.98 | 49.39 | 11.46% |
| Combined kernel, one partial sequence | 77 | 48.77 | 148.11 | 197.52 | 75.32% |

This run was worse; not a matched-temperature or same-uptime estimate of the patch effect. Gestures began 84.54 s after boot; trial battery 42 C before capture, 44 C near disconnect vs baseline 35-36 C. No energy comparison. The root cause of this performance difference is not established.

`after-rollback-console-ramoops-0` at 99.771 s records adbd exit status 0, followed by cleanup of the shell and Perfetto and USB re-enumeration. Same trial kernel was still running at 160.637 s when the explicit rollback reboot was requested. The recorded GSI BUG at 162.040 s belongs to that requested reboot, not the gestures. The previous boot on the original kernel **also** panicked in `gsi_channel_state_change_wait` after an explicit shell reboot (`trial-console-ramoops-0`, uptime 12442.607 / 12444.529 s); IPA/WWAN teardown timed out stopping a GSI channel. Rollback had been performed before matching the reboot reason to its kernel version; the earlier claim of a spontaneous trial-kernel panic was incorrect. Original full boot restored, original SHA-256 verified, boot completed with `g283dfd176911`. Keep this sample; do not promote the combined kernel or attribute the regression to an individual commit.

### Repaired B: two observational sequences on 64834cbc1342

`B-fixed-30C.5XWdMe/gate-1.log`: the 30 C admission attempt timed out after 1250 s. Once uptime reached 900 s, 63 samples passed and 16 exceeded 5% quiet CPU busy; the longest uninterrupted streak was 70.79 s, short of 120 s. No admitted B sample. Ran the same real-gesture observational workload used for `A-observed.FVz6d9` twice, without changing blur, frequency limits or thermal settings. `observed-{1,2}.{pftrace,csv,log}` retain both runs; regenerate CSV with `interaction-frames.sql`. Both traces have all 19 gesture markers and no nonzero Perfetto data-loss stats. The target layer supplied no presented frames in `repeat1-shade` (B1) or `repeat2-shade` (B2); these windows have no measurable interval, not zero latency.

| B sequence | QS intervals | Mean ms | P95 ms | P99 ms | >16.667 ms | >25 ms | First QS sequence >25 ms | Max ms |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 469 | 17.53 | 16.67 | 49.36 | 4.90% | 20 | 5 | 82.20 |
| 2 | 471 | 17.39 | 16.64 | 49.49 | 4.03% | 17 | 4 | 82.26 |

SystemUI app deadline misses on presented QS frames: 11/483 and 12/485; no matched display frame flagged a deadline miss. B1 frame 58882 spent 18.81 ms running on LITTLE, 0.21 ms on big and 0.52 ms ready during a 21.22 ms main-thread doFrame. This is one app-side miss, not an explanation for every presentation gap. Cold-process drawer P95 was 33.04/33.07 ms and P99 was 49.33/49.29 ms. Only two intervals matched the warm drawer in B2; do not interpret sparse one-second launcher gaps as continuous animation stalls.

USB charging; battery 29->29 and 29->30 C. Big-policy ceiling at both ends of each run: 2323200 kHz. System-wide direct scan and normal allocstall counters did not increase. Expensive-rendering hint counts increased by 13 and 10. Sustained energy and GPU promotion latency not measured. Neither prior B warning was present in `post-test-dmesg.log`. By contrast, observed A1 ended with a 300000 kHz big ceiling, and A2 began with that ceiling and memory PSI some avg10 18.31%. Neither A nor B passed the matched gate; the observed A/B difference is not an estimate of scheduler benefit. Handset remains on repaired B; C not deployed.
