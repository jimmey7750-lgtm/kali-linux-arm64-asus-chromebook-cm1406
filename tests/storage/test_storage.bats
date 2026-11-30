#!/usr/bin/env bats
# tests/storage/test_storage.bats — external-disk safety rules (mocked sysfs/proc).
# The internal eMMC and the ChromeOS system disk must ALWAYS be refused.

load ../test_helper

setup() {
  setup_kt_env
  load_libs
}

teardown() {
  rm -rf "${TEST_TMP:-/tmp/kt-gone}"
}

@test "USB whole disk is accepted" {
  run tarkin_is_safe_usb_disk /dev/sda
  [ "$status" -eq 0 ]
}

@test "internal eMMC is refused (mmcblk pattern)" {
  run tarkin_is_safe_usb_disk /dev/mmcblk0
  [ "$status" -ne 0 ]
  [[ "$output" == *"eMMC"* ]]
}

@test "non-USB disk is refused even if whole" {
  # sdb exists as a whole disk but has no USB path
  mkdir -p "$TARKIN_SYS/block/sdb"
  echo "8:16" > "$TARKIN_SYS/block/sdb/dev"
  ln -sfn "$TARKIN_SYS/block/sdb" "$TARKIN_SYS/class/block/sdb"
  run tarkin_is_safe_usb_disk /dev/sdb
  [ "$status" -ne 0 ]
  [[ "$output" == *"not a USB"* ]]
}

@test "partitions are refused (not whole disks)" {
  run tarkin_is_safe_usb_disk /dev/sda1
  [ "$status" -ne 0 ]
}

@test "the disk ChromeOS runs from is refused (rootdev)" {
  export MOCK_ROOTDEV_D="/dev/sda"
  run tarkin_is_safe_usb_disk /dev/sda
  [ "$status" -ne 0 ]
  [[ "$output" == *"runs from"* ]]
}

@test "a disk hosting ChromeOS system folders is refused" {
  # mountinfo: sda1 (8:1) mounted on /
  echo "25 1 8:1 / / rw - ext4 /dev/sda1 rw" > "$TARKIN_PROC/1/mountinfo"
  run tarkin_is_safe_usb_disk /dev/sda
  [ "$status" -ne 0 ]
  [[ "$output" == *"system folder"* ]]
}

@test "in-use blockers are reported (mount on the stick)" {
  echo "25 1 8:1 / /mnt/usb rw - ext4 /dev/sda1 rw" > "$TARKIN_PROC/1/mountinfo"
  run tarkin_stick_blockers /dev/sda
  [ "$status" -eq 0 ]
  [[ "$output" == *"mount"* ]]
}

@test "tarkin stick layout is recognised (KERN-A + KALI)" {
  run tarkin_is_tarkin_stick /dev/sda
  [ "$status" -eq 0 ]
}

@test "discovery only lists USB disks" {
  run kt_discover_usb_disks
  [ "$status" -eq 0 ]
  # mock lsblk may not exist for sda in the fake tree — output must not contain eMMC
  [[ "$output" != *"/dev/mmcblk0"* ]]
}
