#!/usr/bin/env bats
# tests/boot/test_boot.bats — cmdline construction, kernel size, safe extraction.

load ../test_helper

setup() {
  setup_kt_env
  load_libs
}

teardown() {
  rm -rf "${TEST_TMP:-/tmp/kt-gone}"
}

@test "normal cmdline keeps PARTUUID root and rootwait" {
  cmd="$(kt_build_cmdline normal)"
  [[ "$cmd" == *"root=PARTUUID=%U/PARTNROFF=1"* ]]
  [[ "$cmd" == *"rootwait"* ]]
  [[ "$cmd" == *"init=/sbin/init"* ]]
  [[ "$cmd" == *"irqchip.gicv3_pseudo_nmi=1"* ]]
}

@test "debug cmdline adds panic and ignore_loglevel" {
  cmd="$(kt_build_cmdline debug)"
  [[ "$cmd" == *"panic=5"* ]]
  [[ "$cmd" == *"ignore_loglevel"* ]]
}

@test "probe cmdline disables the init handoff" {
  cmd="$(kt_build_cmdline probe)"
  [[ "$cmd" == *"init=/bin/false"* ]]
}

@test "kernel size gate: 64 MiB limit" {
  small="$TEST_TMP/small.bin"; head -c 1024 /dev/zero > "$small"
  kt_kernel_size_ok "$small" $((64*1024*1024))
  big="$TEST_TMP/big.bin"; head -c 100 /dev/zero > "$big"
  ! kt_kernel_size_ok "$big" 50
}

@test "safe untar extracts a normal archive" {
  mkdir -p "$TEST_TMP/src" "$TEST_TMP/dest"
  echo hello > "$TEST_TMP/src/file.txt"
  tar -cf "$TEST_TMP/ok.tar" -C "$TEST_TMP/src" file.txt
  run kt_safe_untar "$TEST_TMP/ok.tar" "$TEST_TMP/dest"
  [ "$status" -eq 0 ]
  [ -f "$TEST_TMP/dest/file.txt" ]
}

@test "safe untar rejects absolute paths (path traversal)" {
  echo evil > "$TEST_TMP/evil-abs.txt"
  tar -cPf "$TEST_TMP/abs.tar" "$TEST_TMP/evil-abs.txt"
  run kt_safe_untar "$TEST_TMP/abs.tar" "$TEST_TMP/dest2"
  [ "$status" -ne 0 ]
  [ ! -f "$TEST_TMP/dest2/$TEST_TMP/evil-abs.txt" ]
}

@test "HTTPS is required for downloads by default" {
  run kt_require_https "http://insecure.example/rootfs.tar.xz"
  [ "$status" -ne 0 ]
  run kt_require_https "https://kali.download/kali/x.tar.xz"
  [ "$status" -eq 0 ]
}
