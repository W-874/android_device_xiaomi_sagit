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

## Device picture

![Xiaomi Mi 6](http://i8.mifile.cn/a1/pms_1492571518.47778002!560x560.jpg "Xiaomi Mi 6 in black")
