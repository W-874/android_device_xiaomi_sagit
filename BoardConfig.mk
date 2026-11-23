#
# Copyright (C) 2017 The LineageOS Project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

# Inherit from msm8998-common
include device/xiaomi/msm8998-common/BoardConfigCommon.mk

DEVICE_PATH := device/xiaomi/sagit

TARGET_KERNEL_CONFIG += vendor/xiaomi/sagit.config
ifneq ($(SKYWARD_SAGIT_RECOVERY),true)
TARGET_KERNEL_CONFIG += vendor/xiaomi/sagit-kernelsu.config
endif
TARGET_KERNEL_CLANG_VERSION := r596125
TARGET_KERNEL_ADDITIONAL_FLAGS += LLVM=1 LLVM_IAS=1
# Keep the Android vendor UAPI inputs unchanged when rebuilding the kernel.
UWU_PREEXPORTED_UAPI := true
BOARD_BOOT_HEADER_VERSION := 0
BOARD_RECOVERY_MKBOOTIMG_ARGS += --header_version 0

# SkyWard's host entry stages the compiled service in this dedicated output
# tree before Kati enumerates the recovery overlay and its dependencies.
ifeq ($(SKYWARD_SAGIT_RECOVERY),true)
ifneq ($(OUT_DIR),out-skyward-sagit)
$(error SkyWard recovery requires its own OUT_DIR=out-skyward-sagit)
endif
TARGET_RECOVERY_DEVICE_DIRS += $(DEVICE_PATH) $(OUT_DIR)/skyward-device
ifeq ($(wildcard $(OUT_DIR)/skyward-device/recovery/root/system/bin/recovery),)
$(error Run SkyWard's build-sagit-recovery.sh to compile and stage recovery first)
endif
endif

# Assert
TARGET_OTA_ASSERT_DEVICE := sagit

# Display
TARGET_SCREEN_DENSITY := 480

# Properties
TARGET_VENDOR_PROP += $(DEVICE_PATH)/vendor.prop

# SELinux
BOARD_VENDOR_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy

# Inherit from proprietary files
include vendor/xiaomi/sagit/BoardConfigVendor.mk
