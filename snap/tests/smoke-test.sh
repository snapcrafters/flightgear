#!/usr/bin/env bash
# Smoke test for an installed flightgear snap. Run as a normal user with sudo.
#
#   snap/tests/smoke-test.sh [report.md]
#
# Four checks that together mean the snap works for a user:
#   1. FG_HOME (settings, scenery, aircraft) is in SNAP_USER_COMMON, and an old
#      per-revision FG_HOME is moved there
#   2. fgfs starts (--version) and the bundled fgdata matches the snap version
#   3. the Qt launcher opens without QML, image or plugin errors
#   4. a flight at KSFO gets through scenery and FDM init and keeps running,
#      and TerraSync downloads scenery
#
# Every check runs (one failure doesn't stop the rest) and the results go to
# report.md as a Markdown table, with the log of each failed check. Exits 1 if
# any check failed.
#
# Uses Xvfb (installed with apt if missing), unless SMOKE_USE_DISPLAY=1,
# which uses the current desktop session instead. Deletes FlightGear's user
# data (~/snap/flightgear) first, so don't run it where that matters.
set -uo pipefail

report="$(realpath -m "${1:-smoke-report.md}")"
name=flightgear
snap list $name >/dev/null 2>&1 || { echo "the $name snap is not installed" >&2; exit 1; }
rev="$(readlink /snap/$name/current)"
user_data="$HOME/snap/$name/$rev"
user_common="$HOME/snap/$name/common"
version="$(snap list $name | awk -v n=$name '$1 == n {print $2}')"
work="$(mktemp -d)"
results=()
failed=0
xvfb_pid=""
fg_pid=""

cleanup() {
  pkill -f "/snap/$name/" 2>/dev/null
  [[ -n "$xvfb_pid" ]] && kill "$xvfb_pid" 2>/dev/null
  rm -rf "$work"
}
trap cleanup EXIT

check() {
  local desc="$1" log="$work/log-${#results[@]}"
  shift
  echo "== $desc"
  if "$@" >"$log" 2>&1; then
    results+=("| ✅ | $desc |")
  else
    results+=("| ❌ | $desc |")
    failed=$((failed + 1))
    {
      echo "<details><summary>❌ $desc</summary>"
      echo
      echo '```'
      tail -n 40 "$log"
      echo '```'
      echo "</details>"
      echo
    } >>"$work/failures.md"
    sed 's/^/    /' "$log" | tail -n 20
  fi
}

start_fg() {  # log args...
  local log="$1"
  shift
  flightgear "$@" >"$log" 2>&1 &
  fg_pid=$!
}

wait_log() {  # log regex seconds: wait for a log line while fgfs keeps running
  for _ in $(seq "$3"); do
    grep -qE "$2" "$1" && return 0
    kill -0 "$fg_pid" 2>/dev/null || { echo "flightgear exited early"; return 1; }
    sleep 1
  done
  echo "timed out waiting for: $2"
  return 1
}

stop_fg() {
  kill "$fg_pid" 2>/dev/null
  for _ in $(seq 15); do kill -0 "$fg_pid" 2>/dev/null || break; sleep 1; done
  kill -9 "$fg_pid" 2>/dev/null
  wait "$fg_pid" 2>/dev/null
  pkill -f "/snap/$name/" 2>/dev/null
  return 0
}

# --- setup ------------------------------------------------------------------

rm -rf "$HOME/snap/$name"
if [[ "${SMOKE_USE_DISPLAY:-0}" != 1 ]]; then
  if ! command -v Xvfb >/dev/null; then
    sudo apt-get update -qq && sudo apt-get install -y -qq xvfb xauth >/dev/null
  fi
  Xvfb :99 -screen 0 1280x800x24 -nolisten tcp &
  xvfb_pid=$!
  export DISPLAY=:99
  unset WAYLAND_DISPLAY
  sleep 2
fi
# The gnome extension's gpu-2404 plug provides Mesa (llvmpipe on CI).
snap list mesa-2404 >/dev/null 2>&1 || sudo snap install mesa-2404
sudo snap connect $name:gpu-2404 mesa-2404:gpu-2404 2>/dev/null
since="$(date '+%Y-%m-%d %H:%M:%S')"

# --- checks -----------------------------------------------------------------

t_fg_home() {
  mkdir -p "$user_data/.fgfs/TerraSync"
  echo smoke >"$user_data/.fgfs/TerraSync/smoke-marker"
  local out
  out="$(timeout 60 flightgear --version 2>&1)" || { echo "$out"; return 1; }
  grep -E '^FG_HOME=' <<<"$out"
  ls -la "$user_common/.fgfs" "$user_data" 2>&1
  grep -qx "FG_HOME=$user_common/.fgfs" <<<"$out" \
    && [[ -f "$user_common/.fgfs/TerraSync/smoke-marker" && ! -e "$user_data/.fgfs" ]]
}

t_version() {
  local out data
  out="$(timeout 60 flightgear --version 2>&1)" || { echo "$out"; return 1; }
  data="$(cat "/snap/$name/current/fgdata/version")"
  echo "$out" | grep -E 'version:|^FG_' | head -n 8
  echo "snap $version, fgdata $data"
  grep -qx "FlightGear version: $version" <<<"$out" && [[ "$data" == "$version" ]]
}

t_launcher() {
  local log="$work/launcher.log" bad
  start_fg "$log" --launcher
  sleep 30
  kill -0 "$fg_pid" 2>/dev/null || { grep -vE '25 kHz|nav\.dat|^\s*$' "$log" | tail -n 30; echo "launcher exited"; return 1; }
  stop_fg
  bad="$(grep -iE 'is not installed|failed to (load|get) image|platform plugin|QQmlApplicationEngine failed' "$log")"
  [[ -z "$bad" ]] || { echo "$bad"; return 1; }
}

t_flight() {
  local log="$work/flight.log" ok=0 files
  start_fg "$log" --airport=KSFO --enable-terrasync --log-level=info
  wait_log "$log" 'Scenery loaded, will init FDM' 300 \
    && wait_log "$log" 'Finished initializing' 120 \
    && sleep 20 && kill -0 "$fg_pid" 2>/dev/null || ok=1
  stop_fg
  if [[ $ok == 0 ]]; then
    grep -E 'TerraSync dir|Scenery loaded|Finished initializing' "$log" | tail -n 10
  else
    grep -vE '25 kHz|nav\.dat|^\s*$' "$log" | tail -n 30
  fi
  files="$(find "$user_common/.fgfs/TerraSync" -type f 2>/dev/null | grep -vc smoke-marker)"
  echo "TerraSync files downloaded: $files"
  [[ $ok == 0 && $files -gt 0 ]]
}

check "FG_HOME is in SNAP_USER_COMMON and an old one is moved there" t_fg_home
check "fgfs starts and the bundled fgdata matches the snap version" t_version
check "launcher opens without QML, image or plugin errors" t_launcher
check "flight at KSFO starts and keeps running; TerraSync downloads scenery" t_flight

# AppArmor denials are listed for information only (some are harmless, such
# as Qt asking NetworkManager for the network state).
denials="$(sudo journalctl -k --since "$since" 2>/dev/null | grep "snap\.$name\." | grep DENIED \
  | grep -oE 'operation="[^"]+"|name="[^"]+"|member="[^"]+"' | paste -sd' ' | head -c 3000)"

{
  echo "## FlightGear snap smoke test ($version, revision $rev)"
  echo
  echo "| | check |"
  echo "|---|---|"
  printf '%s\n' "${results[@]}"
  echo
  [[ -f "$work/failures.md" ]] && cat "$work/failures.md"
  if [[ -n "$denials" ]]; then
    echo "<details><summary>AppArmor denials (information only)</summary>"
    echo
    echo '```'
    fold -w 160 <<<"$denials"
    echo '```'
    echo "</details>"
  fi
} >"$report"

cat "$report"
[[ -n "${GITHUB_STEP_SUMMARY:-}" ]] && cat "$report" >>"$GITHUB_STEP_SUMMARY"
echo "$failed check(s) failed"
[[ $failed == 0 ]]
