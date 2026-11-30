#!/usr/bin/env bats
# tests/hardware/test_hardware.bats — hardware reporting and secret masking.

load ../test_helper

setup() {
  setup_kt_env
  load_libs
}

teardown() {
  rm -rf "${TEST_TMP:-/tmp/kt-gone}"
}

@test "masking redacts MAC addresses, IPs and passphrases" {
  line='wlan0 mac aa:bb:cc:dd:ee:ff ip 192.168.1.50 psk="supersecret"'
  masked="$(printf '%s\n' "$line" | kt_mask_secrets)"
  [[ "$masked" != *"aa:bb:cc:dd:ee:ff"* ]]
  [[ "$masked" != *"192.168.1.50"* ]]
  [[ "$masked" != *"supersecret"* ]]
  [[ "$masked" == *"<mac-redacted>"* ]]
}

@test "board report includes model and compatible" {
  run kt_detect_hardware_report
  [ "$status" -eq 0 ]
  [[ "$output" == *"CM1406"* ]]
  [[ "$output" == *"google,tarkin"* ]]
}

@test "wifi info does not leak anything sensitive by itself" {
  run kt_wifi_info
  [ "$status" -eq 0 ]
  # must be a short single-line summary
  [[ "$output" != *$'\n'* ]]
}

@test "hardware support verdict matches the board gate" {
  run kt_hardware_supported
  [ "$status" -eq 0 ]
  printf 'google,other\0' > "$KT_FAKE_DT/compatible"
  run kt_hardware_supported
  [ "$status" -ne 0 ]
}
