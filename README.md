Copyright (C) 2017 The LineageOS Project

Device configuration for Xiaomi Mi 6
=========================================

The Xiaomi Mi 6 (codenamed _"Sagit"_) is a high-end smartphone from Xiaomi.

It was announced in April 2017. Release date was April 2017.

## Device specifications

Basic   | Spec Sheet
-------:|:-------------------------
CPU     | Quad-core 2.45 GHz Kryo 280 & Quad-core 1.9 GHz Kryo 280
Chipset | Qualcomm MSM8998 Snapdragon 835
GPU     | Adreno 540
Memory  | 6 GB RAM
Shipped Android Version | 7.1.1
Storage | 64/128 GB (UFS Flash)
Battery | Non-removable Li-Po 3350 mAh (QC 3.0)
Display | 1080 x 1920 pixels, 5.15 inches (~428 ppi pixel density)
Camera  | Dual 12 MP, f/1.8, phase detection autofocus, dual-LED (dual tone) flash

## Wi-Fi concurrency

The device overlay enables local-only STA+STA so a Quick Share hotspot can use
a second Wi-Fi client interface when the HAL can allocate one. Validate by
completing a hotspot-mode transfer while the primary interface stays associated
with the original access point.

## Kernel sources

Boot and recovery build `Image.gz-dtb` from `kernel/xiaomi/msm8998`.
The workspace manifest selects the maintainer's MSM8998 kernel. It vendors the
[backslashxx KernelSU driver snapshot](https://github.com/W-874/KernelSU-backslashxx/tree/527c5665dc146016f80d834ca8543e63b97ad490/kernel)
from original commit `9a02a5c1e552fb21cdb505c3c0428901eca43848`.
No KernelSU submodule, setup script or network fetch is needed to build sagit.
The normal `uwu_sagit` build adds `vendor/xiaomi/sagit-kernelsu.config`,
so full OTAs include KernelSU in `boot.img`. KernelSU ADB root and
unconditional shell `su` are disabled; the Manager app is not bundled.
The standalone SkyWard Recovery build does not add the KernelSU fragment.
Keep the device UAPI headers in use for Android vendor builds.

`prebuilt/Image.gz-dtb` is a backup only; neither boot nor recovery builds
use it. It contains the equivalent A540 fix on the original donor binary.

Backup SHA-256: `613fa9fe8dd99c6096c6f7da768938e5378afb5caebfce9e840d73cea1f124e0`.

## Compressed swap

On `uwu_sagit-cp2a`, AOSP mmd is the only swap setup and maintenance
service. It configures one 6 GiB logical ZRAM device with LZ4 and uses
Zstandard to recompress cold pages in the idle maintenance job. The 6 GiB
capacity is not preallocated physical memory. Flash writeback has no
backing device by default. Other msm8998 products still package the legacy
swap init action.

The driver adapts the [Linux v6.12 ZRAM algorithms and sysfs ABI](https://github.com/torvalds/linux/blob/v6.12/drivers/block/zram/zram_drv.c)
to the 4.19 crypto, block and zsmalloc interfaces. Each replacement must save
a zsmalloc size class; if it cannot allocate, the original object remains
readable. Vendor deduplication remains available on devices without a
secondary compressor. Software LZ4/LZ4HC, LZO/LZO-RLE and Zstandard use the
kernel's existing crypto backends. The local AOSP mmd ABI is from
`platform/system/memory/mmd` commit `cf66bc31a4002e6f786da7c5a45e4088d19530ed`.
Periodic uncompressed writeback is available when explicitly configured;
Android's optional per-process compressed-writeback ioctl is not exposed.

## Axion scene performance

The Sagit product installs `configs/ax_dragonite.xml`. The adaptation follows
the [Axion manifest](https://github.com/AxionAOSP/android/blob/6c9511920c8ca6202f4354c6eb9af1ee73ad9184/snippets/axion.xml),
[SDK](https://github.com/AxionAOSP/android_axion_sdk/tree/7f12002f4b24fb6f6cfd02b6b73a11f5e118b897)
(`ax_dragonite`, `ax_km_server`, `ax_dexopt_server`) and
[framework integration](https://github.com/AxionAOSP/android_frameworks_base/tree/2e6f9ee715d68fe1ba428c9f42417cfa2191458f)
from `lineage-23.2`. It transfers the timed scene model and adopts the existing
Android 17 lifecycle hooks rather than replacing the upstream UI classes.

The SystemServer worker coalesces overlapping leases by strength and resumes
the weaker lease when the stronger one ends. Only MSM8998 libperfmgr writes the
shared uclamp and frequency nodes. Dragonite's light and heavy votes use existing
1.1328 and 1.4976 GHz big-cluster floors; base clock ceilings, sustained mode,
thermal limits and the existing DDR policy are retained. The read-only
`/system_ext/etc/ax_kernel_manager.xml` adopts Axion's `kernel-manager` CPU
configuration, with `uiPlacement="true"` selecting Sagit's performance policy.
The framework reads its `related_cpus` mask. If the policy or sysfs node is
unavailable, boosts still work and Android keeps control of thread placement.
Neither the XML nor the framework changes a governor or writes to sysfs.
Ordinary app processes are not pinned by a launch request. ART's existing batch
callback defers background dexopt during phone calls without adding another job.

Sagit opts specific UI scenes into `gpuProfile="rendering"`. The same worker
votes a 414 MHz GPU floor through MSM8998 libperfmgr's existing `GPUMinFreq`
node for the longest remaining rendering lease, independently of the CPU
vote. The HAL arbitrates this against existing GPU hints; releasing it falls
back to the other active hint or the normal 257 MHz floor. Sustained mode
cancels and masks this rendering hint. No ceiling, thermal control, governor,
or force-on setting is changed. A HAL without the rendering hint still gets
the CPU votes.

A client Binder death releases its outstanding scene leases. Releasing the
longest of several same-strength leases shortens the HAL vote rather than
extending it: libperfmgr only extends a repeated hint, so Dragonite cancels that
hint before reissuing it with the remaining deadline.

Inspect active leases and HAL votes with `adb shell dumpsys activity axdragonite`. Global
settings `ax_dragonite_enabled`, `ax_dragonite_affinity`, and
`ax_dexopt_guard_enabled` default to 1; a value of 0 disables the named feature.
`ax_dragonite_realtime` defaults to 0. Setting it to 1 permits one 48 ms priority-1
SCHED_RR request on the main thread per overlapping heavy UI lease window;
leave it off until device testing confirms restore and RT behavior. Capture
`AxDragonite level` and `AxDragonite leases` with the Perfetto `power` category.

Cold launch, shade and unlock vote to narrow the camera-daemon cpuset for the
remaining scene while the camera is idle. CAMERA_LAUNCH and CAMERA_STREAMING
outrank that vote on the same libperfmgr node. The little cluster's first two
CPUs are the SDK's 4+4 little-min policy and already form Sagit's background
cpuset. No service moves camera processes between cgroups.

During a performance-mode game's authenticated loading lease, Dragonite
places named render threads on the configured big policy and named workers on
the little policy, within each thread's allowed CPUs. UI placement wins if both
request the same process. Dragonite discovers newly started named threads only
during the lease and restores the original masks as it releases them.

The pinned SDK's cold-launch background mask would widen Sagit's existing
background cpuset. Its top-app mask would move every top-app task to the little
cluster, including threads with active big-core UI placement here. Neither group
is rewritten. The SDK declares CPU share and private compositor transactions but
does not request them from its scene table. This port does not import a private
SurfaceFlinger transaction, a second raw GPU/governor writer, an alternate
freezer, Axion memory reclamation, or platform UI features.

## Device picture

![Xiaomi Mi 6](http://i8.mifile.cn/a1/pms_1492571518.47778002!560x560.jpg "Xiaomi Mi 6 in black")
