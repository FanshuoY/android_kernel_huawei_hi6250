### AnyKernel3 Ramdisk Mod Script
## HiSilicon Kirin 659 (Hi6250) - Phenix KernelSU
## Created by Antigravity & Q.S@RDOR

properties() { '
kernel.string=Phenix KernelSU-Next v3.4.2 (Huawei Kirin 659 / Hi6250)
do.devicecheck=1
do.modules=0
do.systemless=1
do.cleanup=1
do.cleanuponabort=0
device.name1=hi6250
device.name2=anne
device.name3=alps
device.name4=leland
device.name5=berlin
device.name6=figo
device.name7=prague
device.name8=rhone
device.name9=bond
device.name10=warsaw
supported.versions=8 - 14
'; }

# Kirin 659 kernel partition mapping
BLOCK=/dev/block/bootdevice/by-name/kernel;
IS_SLOT_DEVICE=0;
RAMDISK_COMPRESSION=none;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

# Kirin 659 kernel partition holds the kernel binary without ramdisk
split_boot;

flash_boot;
