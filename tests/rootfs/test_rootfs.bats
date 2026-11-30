#!/usr/bin/env bats
# tests/rootfs/test_rootfs.bats — Kali rootfs integrity rules:
# checksums, APT kernel hold config, no-pacman policy, YAML config reader.

load ../test_helper

setup() {
  setup_kt_env
  load_libs
}

teardown() {
  rm -rf "${TEST_TMP:-/tmp/kt-gone}"
}

@test "sha256 verify accepts the right hash and rejects a wrong one" {
  echo "content" > "$TEST_TMP/f.bin"
  good="$(sha256sum "$TEST_TMP/f.bin" | awk '{print $1}')"
  kt_sha256_verify "$TEST_TMP/f.bin" "$good"
  run kt_sha256_verify "$TEST_TMP/f.bin" "0000000000000000000000000000000000000000000000000000000000000000"
  [ "$status" -ne 0 ]
}

@test "packages.yaml pins the kernel (hold_packages present)" {
  run grep -A3 'kernel_policy:' config/packages.yaml
  [ "$status" -eq 0 ]
  [[ "$output" == *"linux-image-*"* ]]
  [[ "$output" == *"pin_priority: -1"* ]]
}

@test "packages.yaml forbids pacman/Arch packages" {
  run grep -i 'pacman' config/packages.yaml
  [[ "$output" == *"FORBIDDEN"* ]] || [ "$status" -ne 0 ]
}

@test "cm1406.yaml carries the kernel GUID and the root cmdline" {
  run grep 'kernel_type_guid' config/cm1406.yaml
  [ "$status" -eq 0 ]
  [[ "$output" == *"fe3a2a5d-4f32-41a7-b725-accc3285a309"* ]]
  run grep 'PARTUUID=%U/PARTNROFF=1' config/cm1406.yaml
  [ "$status" -eq 0 ]
}

@test "storage.yaml forbids eMMC targets" {
  run grep -A2 'forbidden_patterns' config/storage.yaml
  [[ "$output" == *"mmcblk"* ]]
}

@test "yaml reader: nested key" {
  v="$(kt_yaml_get config/storage.yaml targets_min_recommended_gib)"
  [ "$v" == "32" ]
}

@test "yaml reader: missing key returns non-zero" {
  run kt_yaml_get config/storage.yaml no_such_key
  [ "$status" -ne 0 ]
}

@test "apt integrity assertion passes on a clean system" {
  run kt_assert_apt_secure
  [ "$status" -eq 0 ]
}

@test "rootfs.sh defaults use kali-rolling and https" {
  run grep -E 'KALI_(SUITE|MIRROR)=' install/rootfs.sh
  [ "$status" -eq 0 ]
  [[ "$output" == *"kali-rolling"* ]]
  [[ "$output" == *"https://kali.download"* ]]
}
