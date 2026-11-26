#!/usr/bin/env python3
"""Compare the Sagit device KGSL ABI to the msm8998 kernel UAPI, without a device.

Run: python3 device/xiaomi/sagit/tools/check-kgsl-abi.py
Kernel-only ioctl additions are informational; lost or changed legacy ABI fails.
Neither header is regenerated. No target binaries are linked or executed.
"""

import os
from pathlib import Path
import re
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory


SAGIT = Path(__file__).resolve().parents[1]
ROOT = SAGIT.parents[2]
DEVICE = SAGIT / "kernel-headers/linux/msm_kgsl.h"
KERNEL = ROOT / "kernel/xiaomi/msm8998/include/uapi/linux/msm_kgsl.h"
UAPI = ROOT / "bionic/libc/kernel/uapi"
BIN = ROOT / "prebuilts/clang/host/linux-x86/clang-r584948/bin"
TARGETS = (("armv7a-linux-androideabi", "arm", 4), ("aarch64-linux-android", "arm64", 8))

# ioctl sizes alone don't cover the layout of a payload or its pointed-to lists.
COMMAND_FIELDS = {
    "kgsl_ringbuffer_issueibcmds": "drawctxt_id ibdesc_addr numibs timestamp flags",
    "kgsl_ibdesc": "gpuaddr __pad sizedwords ctrl",
    "kgsl_submit_commands": "context_id flags cmdlist numcmds synclist numsyncs timestamp __pad",
    "kgsl_cmd_syncpoint": "type priv size",
    "kgsl_gpu_command": "flags cmdlist cmdsize numcmds objlist objsize numobjs synclist syncsize numsyncs context_id timestamp",
    "kgsl_command_object": "offset gpuaddr size flags id",
    "kgsl_command_syncpoint": "priv size type",
}


def ioctls(cc, header):
    macros = subprocess.check_output([*cc, "-include", header, "-dM", "-E", "-"], input="", text=True)
    names = set(re.findall(r"^#define (IOCTL_KGSL_\w+)\s", macros, re.MULTILINE))
    if not names:
        raise ValueError(f"no exported KGSL ioctls found in {header}")
    return names


def measure(cc, header, expressions, width, tmp):
    # One constant array has no inter-symbol alignment or ordering dependencies.
    # Decode the dedicated ELF section on the host; both Android ABIs are LE.
    source = f'''_Static_assert(sizeof(void *) == {width}, "wrong target pointer width");
const uint32_t values[] __attribute__((section(".kgsl_abi"))) = {{
''' + ",\n".join(expressions) + "\n};\n"
    obj = tmp / "probe.o"
    raw = tmp / "probe.bin"
    subprocess.run([*cc, "-include", header, "-c", "-o", obj, "-"], input=source, text=True, check=True)
    subprocess.run([BIN / "llvm-objcopy", f"--dump-section=.kgsl_abi={raw}", obj], check=True)
    return struct.unpack(f"<{len(expressions)}I", raw.read_bytes())


def compare(resource, target, arch, width, tmp):
    cc = [BIN / "clang", "-target", target, "-x", "c", "-std=c11", "-ffreestanding", "-nostdinc",
          "-isystem", resource / "include", "-isystem", UAPI / f"asm-{arch}", "-isystem", UAPI,
          "-include", "stddef.h", "-include", "stdint.h", "-D__user="]
    legacy, kernel = (ioctls(cc, header) for header in (DEVICE, KERNEL))
    for name in sorted(kernel - legacy):
        print(f"{target}: {name}: kernel addition")
    for name in sorted(legacy - kernel):
        print(f"{target}: {name}: missing from kernel")

    expressions = sorted(legacy & kernel)
    for name, members in COMMAND_FIELDS.items():
        expressions.append(f"sizeof(struct {name})")
        expressions.append(f"_Alignof(struct {name})")
        expressions.extend(f"offsetof(struct {name}, {field})" for field in members.split())
    device_values, kernel_values = (measure(cc, h, expressions, width, tmp) for h in (DEVICE, KERNEL))
    differences = len(legacy - kernel)
    for expr, device, actual in zip(expressions, device_values, kernel_values):
        if device != actual:
            fmt = "#010x" if expr in legacy else "d"
            print(f"{target}: {expr}: device={device:{fmt}} kernel={actual:{fmt}}")
            differences += 1
    print(f"{target}: {len(legacy)} legacy ioctls, {len(COMMAND_FIELDS)} command layouts, "
          f"{differences} differences")
    return differences


def main():
    # Do not let host headers enter through environment-supplied search paths.
    for key in ("CPATH", "C_INCLUDE_PATH"):
        os.environ.pop(key, None)
    resource = Path(subprocess.check_output([BIN / "clang", "-print-resource-dir"], text=True).strip())
    with TemporaryDirectory(prefix="sagit-kgsl-") as tmp:
        differences = sum(compare(resource, *target, Path(tmp)) for target in TARGETS)
    return int(differences != 0)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, struct.error, subprocess.CalledProcessError) as error:
        sys.exit(f"KGSL ABI probe failed: {error}")
