#!/usr/bin/env bats
# tests/preflight/test_board.bats — google,tarkin board gate (mocked device-tree).

load ../test_helper

setup() {
  setup_kt_env
  load_libs
}

teardown() {
  rm -rf "${TEST_TMP:-/tmp/kt-gone}"
}

@test "google,tarkin board is accepted" {
  run kt_check_compatible
  [ "$status" -eq 0 ]
  run kt_board_model
  [[ "$output" == *"CM1406"* ]]
}

@test "other boards are rejected" {
  printf 'google,brya\0google,reed\0' > "$KT_FAKE_DT/compatible"
  run kt_check_compatible
  [ "$status" -ne 0 ]
}

@test "empty device-tree is rejected (never assume AArch64 is enough)" {
  rm -f "$KT_FAKE_DT/compatible"
  run kt_check_compatible
  [ "$status" -ne 0 ]
}

@test "RAM report is sane" {
  run kt_ram_mib
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^[0-9]+$ ]]
}
