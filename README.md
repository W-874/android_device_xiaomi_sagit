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

## Prebuilt kernel

`prebuilt/Image.gz-dtb` is based on `4.19.325-cip136-st20-perf-g1688d2a5a534`.
It carries a five-instruction fix in A540's `a5xx_read_throttling_counters`
(uncompressed offset `0x774de4`): clamp a negative `crc_more50 - idle_10`
to zero before multiplying by three. This prevents a 32-bit wrap from
inflating the reported GPU busy time. The tracepoint and all three DTBs are
unchanged. When updating the prebuilt, retain the fix or use a kernel that
widens the subtraction before clamping it.

Patched SHA-256: `613fa9fe8dd99c6096c6f7da768938e5378afb5caebfce9e840d73cea1f124e0`.

## Device picture

![Xiaomi Mi 6](http://i8.mifile.cn/a1/pms_1492571518.47778002!560x560.jpg "Xiaomi Mi 6 in black")
