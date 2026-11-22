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

## Device picture

![Xiaomi Mi 6](http://i8.mifile.cn/a1/pms_1492571518.47778002!560x560.jpg "Xiaomi Mi 6 in black")

## Building uwuAOSP for sagit

Use `lunch uwu_sagit-cp2a-userdebug` in an Android 17 uwuAOSP checkout with
the matching `device/xiaomi/msm8998-common` branch. The tree retains the
proprietary vendor makefile dependencies for `vendor/xiaomi/sagit` and
`vendor/xiaomi/msm8998-common`; obtain these separately from an authorized
source. The local build used vendor revisions
`fe1359dbefa24d229d35fdd5102dc2dc69559a46` and
`558ec93140e6d693922ba6715d30a13687f4c09e`, respectively.

Two other inputs must be supplied locally before building:

| Path relative to this tree | SHA-256 |
| --- | --- |
| `prebuilt/Image.gz-dtb` | `d839ce6424abe3cb5a6d5609e011db9dc53d8a9afa07bf73dd58fa2c3feb783e` |
| `kernel-headers/drm/msm_drm.h` | `36923cee98315fd336264491fde237ef4c1b3c8c913af69615bfef9fe21e34bf` |

The kernel is the `kernel` output of `unpack_bootimg.py` on `boot.img` from
`lineage-24.0-20261115-UNOFFICIAL-sagit-signed.zip` (ZIP SHA-256
`019e7504a34fe42c7e3fef8f1f36ff1c2e8a308606bfcfcc555a9c52ec2aa19f`).
Keep its three appended DTBs intact. It reports
`4.19.325-cip136-st20-perf-g1688d2a5a534`; its exact corresponding kernel
source has not been verified, so this tree does not redistribute the image.
The matching DRM header is `./include/uapi/drm/msm_drm.h` in the kernel's
embedded kheaders archive (archive SHA-256
`ed7a94825111a9ced292734a052246b4d1a42aa1f9747371cc1635e943c9ca15`).
The archived copy lacks a copyright and permission notice, so it is not
redistributed here either. An unrelated MSM8998 DRM header is not a drop-in
replacement for the donor ABI.

The shipped UAPI headers are from that embedded archive or the public
[MSM8998 4.19 reference source](https://github.com/ederevx/android_kernel_qcom_msm8998-4-19/tree/ee975d00b0d65128fa9ace02f6b401ee903fc48f).
The latter provides the ION, V4L2 and six audio techpack headers; it is not
asserted to be the source used to build the donor image. The other shipped
headers are from the embedded archive, with userspace compatibility edits
where needed. Their license texts are under `kernel-headers/LICENSES`.
