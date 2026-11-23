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
