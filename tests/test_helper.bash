#!/usr/bin/env bash
# tests/test_helper.bash — shared setup for bats tests. NEVER touches real disks:
# all system paths are redirected into a per-test temp tree (tests/mocks layout).

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MOCK_BIN="$REPO_ROOT/tests/mocks/bin"

setup_kt_env() {
  TEST_TMP="$(mktemp -d "${BATS_TEST_TMPDIR:-/tmp}/kt-test.XXXXXX")"
  export TEST_TMP
  export PATH="$MOCK_BIN:$PATH"
  export KT_MOCK_SYSFS=1
  export TARKIN_SYS="$TEST_TMP/sys"
  export TARKIN_PROC="$TEST_TMP/proc"
  export MOCK_CROSSYSTEM_STATE="$TEST_TMP/crossystem.state"
  export MOCK_CGPT_LOG="$TEST_TMP/cgpt.log"
  export MOCK_ROOTDEV_D="/dev/mmcblk0"
  export MOCK_ROOTDEV_S="/dev/mmcblk0p3"
  mkdir -p "$TARKIN_SYS/block" "$TARKIN_SYS/class/block" "$TARKIN_PROC"

  # fake USB disk sda (whole disk + partition sda1)
  FAKE_USB="$TARKIN_SYS/devices/pci0000/0000:0014.0/usb1/1-1/host0/target0/0:0:0:0/block/sda"
  mkdir -p "$FAKE_USB/sda1" "$(dirname "$FAKE_USB")"
  echo "8:0"  > "$FAKE_USB/dev"
  echo "8:1"  > "$FAKE_USB/sda1/dev"
  ln -sfn "$FAKE_USB" "$TARKIN_SYS/block/sda"
  ln -sfn "$FAKE_USB" "$TARKIN_SYS/class/block/sda"

  # fake internal eMMC (forbidden)
  FAKE_MMC="$TARKIN_SYS/devices/platform/11230000.mmc/mmc_host/mmc0/mmc0:0001/block/mmcblk0"
  mkdir -p "$FAKE_MMC/mmcblk0p3"
  echo "179:0" > "$FAKE_MMC/dev"
  echo "179:3" > "$FAKE_MMC/mmcblk0p3/dev"
  ln -sfn "$FAKE_MMC" "$TARKIN_SYS/block/mmcblk0"
  ln -sfn "$FAKE_MMC" "$TARKIN_SYS/class/block/mmcblk0"

  # mountinfo: empty (no system folders on any disk)
  mkdir -p "$TARKIN_PROC/1"
  : > "$TARKIN_PROC/1/mountinfo"

  # default device-tree for board tests (lives under the mocked /proc)
  mkdir -p "$TARKIN_PROC/device-tree"
  printf 'google,tarkin\0asus,cx5405\0' > "$TARKIN_PROC/device-tree/compatible"
  printf 'ASUS Chromebook CM1406\0' > "$TARKIN_PROC/device-tree/model"
  export KT_FAKE_DT="$TARKIN_PROC/device-tree"
}

load_libs() {
  # shellcheck disable=SC1091
  . "$REPO_ROOT/scripts/lib/chromeos.sh"
  # shellcheck disable=SC1091
  . "$REPO_ROOT/scripts/lib/logging.sh"
  # shellcheck disable=SC1091
  . "$REPO_ROOT/scripts/lib/security.sh"
  # shellcheck disable=SC1091
  . "$REPO_ROOT/scripts/lib/storage.sh"
  # shellcheck disable=SC1091
  . "$REPO_ROOT/scripts/lib/boot.sh"
  # shellcheck disable=SC1091
  . "$REPO_ROOT/scripts/lib/hardware.sh"
  # shellcheck disable=SC1091
  . "$REPO_ROOT/scripts/lib/config.sh"
}
