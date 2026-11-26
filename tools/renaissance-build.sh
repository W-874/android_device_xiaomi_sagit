#!/usr/bin/env bash
# Build from a populated uwuAOSP checkout. Do not source this script.

usage() {
    cat <<'USAGE'
Usage: bash device/xiaomi/sagit/tools/renaissance-build.sh {kernel|boot|rom} [slot]
  kernel   Build the product's source kernel (Image.gz-dtb); no partition image.
  boot     Package that kernel and the product ramdisk into boot.img.
  rom      Build boot.img, otatools, target-files ZIP and development full OTA.

Requires Linux x86_64, Bash, Python 3, GNU coreutils, a synced Android build
host/tree including vendor blobs, kernel and bundled Clang r596125. Use a
fresh shell and run only one Android build at a time. JOBS defaults to 4.
Outputs: out-renaissance-sagit[-slot]/target/product/sagit/. Repeat a slot for
incremental builds, or choose a fresh slot to keep a milestone untouched.
Monitor disk while building; stop below 100 GiB free. Full ROM preflight
requires 250 GiB free; these floors do not guarantee a cold build will fit.
Does not publish or use the archived release-signing workflow. Prior out/,
.out-history-sagit/ and Sign.Out/ artifacts are not inputs or destinations.
USAGE
}

die() { printf '%s\n' "$*" >&2; exit 1; }

case ${1:-} in
    -h|--help) usage; exit 0 ;;
    kernel) goals=(kernel); artifacts=(kernel) ;;
    boot) goals=(bootimage); artifacts=(boot.img) ;;
    rom) goals=(bootimage otatools target-files-package otapackage)
         artifacts=(boot.img obj/PACKAGING/target_files_intermediates/uwu_sagit-target_files.zip uwu_sagit-ota.zip) ;;
    *) usage >&2; exit 2 ;;
esac
[[ $# -le 2 && ( $# -eq 1 || $2 =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ) ]] || die 'Invalid output slot.'
jobs=${JOBS:-4}
[[ $jobs =~ ^[1-9][0-9]*$ ]] || die 'JOBS must be a positive integer.'

cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/../../../.." || exit 1
[[ $(uname -s -m) == 'Linux x86_64' ]] || die 'This checkout needs a Linux x86_64 build host.'
for path in build/envsetup.sh kernel/xiaomi/msm8998/Makefile vendor/xiaomi/sagit/BoardConfigVendor.mk \
            prebuilts/clang/host/linux-x86/clang-r596125/bin/clang; do
    [[ -r $path ]] || die "Missing build input: $path"
done

# Keep envsetup and lunch away from previous products, recovery and dist trees.
unset TOP ANDROID_BUILD_TOP OUT_DIR_COMMON_BASE SOONG_OUT_DIR DIST_DIR LOG_DIR SKYWARD_SAGIT_RECOVERY USE_LEFTOVERS
export OUT_DIR="out-renaissance-sagit${2:+-$2}"
[[ ! -L $OUT_DIR ]] || die "Refusing symlinked output: $OUT_DIR"
marker=$OUT_DIR/.renaissance-sagit-output
if [[ -e $OUT_DIR ]]; then
    [[ -f $marker ]] || die "Refusing to reuse an unmarked output: $OUT_DIR"
else
    mkdir -- "$OUT_DIR" && touch -- "$marker" || exit 1
fi
min_gib=100
[[ $1 != rom ]] || min_gib=250
df -B1 --output=avail "$OUT_DIR" | awk -v gib="$min_gib" 'NR == 2 && $1 >= gib * 1024^3 { ok=1 } END { exit !ok }' ||
    die "Need at least $min_gib GiB free on the output filesystem."

expected=$PWD/$OUT_DIR/target/product/sagit
# AOSP's interactive envsetup routines use unset variables and probe commands.
source build/envsetup.sh || exit 1
lunch uwu_sagit-cp2a-userdebug || exit 1
[[ $ANDROID_PRODUCT_OUT == "$expected" ]] || die 'lunch selected an unexpected product output.'
m "-j$jobs" "${goals[@]}" || exit 1

for artifact in "${artifacts[@]}"; do
    [[ -s $expected/$artifact ]] || die "Missing product artifact: $expected/$artifact"
    printf '%s\n' "$expected/$artifact"
done
