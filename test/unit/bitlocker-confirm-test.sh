#!/usr/bin/env bash
set -uo pipefail

ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
configurator="$ROOT/configs/airootfs/root/configurator"
WORK=$(mktemp -d) || exit 1
trap 'rm -rf "$WORK"' EXIT

failures=0
check() {
  local label="$1" expected="$2" actual="$3"
  if [[ $expected == "$actual" ]]; then
    printf "  ok   %s\n" "$label"
  else
    printf "  FAIL %s: expected [%s], got [%s]\n" "$label" "$expected" "$actual"
    failures=$((failures + 1))
  fi
}

detected_part=""
gum_choice="Continue with free-space install"
gum_status=0
detect_bitlocker() {
  [[ -n $detected_part ]] || return 1
  printf "%s\n" "$detected_part"
}
t() {
  case $1 in
    common.back) printf "Back" ;;
    bitlocker.found) printf "BitLocker signature detected on %s." "${2:-}" ;;
    bitlocker.freeSpace.hint) printf "The installer will use unallocated space; it will not format the BitLocker partition." ;;
    bitlocker.freeSpace.recovery) printf "Windows may ask for its BitLocker recovery key after boot changes. Have the key available." ;;
    bitlocker.freeSpace.prompt) printf "BitLocker remains enabled. Choose whether to continue." ;;
    bitlocker.freeSpace.continue) printf "Continue with free-space install" ;;
    *) return 1 ;;
  esac
}
say() { printf "%s\n" "$*" >>"$WORK/messages"; }
gum() {
  [[ $1 == choose ]] || return 99
  printf "called\n" >>"$WORK/gum-called"
  ((gum_status == 0)) || return "$gum_status"
  printf "%s\n" "$gum_choice"
}

eval "$(sed -n '/^confirm_bitlocker_free_space() {$/,/^}$/p' "$configurator")"
declare -F confirm_bitlocker_free_space >/dev/null || { echo "confirmation function missing" >&2; exit 1; }

confirm_bitlocker_free_space; status=$?
check "no BitLocker skips prompt" 0 "$status"
[[ ! -e $WORK/gum-called ]] || failures=$((failures + 1))

rm -f "$WORK/messages" "$WORK/gum-called"
detected_part=/dev/sda3
gum_choice="Continue with free-space install"
confirm_bitlocker_free_space; status=$?
check "explicit continue proceeds" 0 "$status"
grep -q "unallocated space" "$WORK/messages" || failures=$((failures + 1))
grep -q "recovery key" "$WORK/messages" || failures=$((failures + 1))

rm -f "$WORK/messages" "$WORK/gum-called"
gum_choice="Back"
confirm_bitlocker_free_space; status=$?
check "back cancels install" 1 "$status"

rm -f "$WORK/messages" "$WORK/gum-called"
gum_status=130
confirm_bitlocker_free_space; status=$?
check "cancelled prompt cancels install" 1 "$status"

if ((failures)); then
  echo "FAIL: $failures check(s) failed"
  exit 1
fi
echo "ok: BitLocker free-space confirmation behavior"
