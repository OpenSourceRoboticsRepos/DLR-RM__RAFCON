#!/usr/bin/env bash
# Headless RAFCON demo: (1) Python-API state machine build/save/load/execute, (2) rafcon_core CLI on
# bundled state machines, (3) upstream pytest suites (core; gui + share_elements under Xvfb).
# Env: DEMO_GUI_TESTS [1]  DEMO_PYTEST_ARGS [extra args]  DEMO_TIMEOUT [per-step seconds, 1200]
set -u
cd /rafcon
TO="${DEMO_TIMEOUT:-1200}"
LOG=/tmp/rafcon_demo; mkdir -p "$LOG"
export HOME=${HOME:-/root} RAFCON_START_MINIMIZED=1
fail=0; summary=()

echo "=== [1/4] Python API: hierarchical + barrier-concurrency state machine ==="
if timeout "$TO" python3 docker/demo_api.py 2>&1 | tee "$LOG/api.txt" | grep -v '^\s*$' | tail -n 20; grep -q '\[demo_api\] OK' "$LOG/api.txt"; then
  summary+=("api: OK"); else summary+=("api: FAIL"); fail=1; fi

echo "=== [2/4] rafcon_core CLI: execute bundled state machines headless ==="
cli_ok=0; cli_n=0
# state machine | expected final outcome of the root state
# (barrier_concurrency_state: child "Second" raises ZeroDivisionError on purpose, the decider maps it to 'failure')
while IFS='|' read -r sm expect; do
  [ -z "$sm" ] && continue
  cli_n=$((cli_n+1)); name=$(basename "$sm"); out="$LOG/cli_$name.txt"
  timeout "$TO" rafcon_core -o "$sm" >"$out" 2>&1; rc=$?
  final=$(grep -E "Finished execution of .* \[[0-9]+ child states\]: Outcome" "$out" | tail -n 1 | sed -E "s/.*with name '([^']*)'.*Outcome '([^']*)'.*/\1 -> \2/")
  nstates=$(grep -c "Finished execution of" "$out")
  if [ $rc -eq 0 ] && grep -q "State machine execution finished" "$out" && [[ "$final" == *"-> $expect" ]]; then
    cli_ok=$((cli_ok+1)); echo "[cli] $name: OK  root: $final  ($nstates state executions)"
  else
    echo "[cli] $name: FAIL rc=$rc root: ${final:-?} (expected $expect)"; grep -vE "DEBUG|VERBOSE" "$out" | tail -n 15
  fi
done <<'LIST'
tests/assets/unit_test_state_machines/99_bottles_of_beer_monitoring|the end
source/rafcon/share/rafcon/examples/tutorials/print_info_and_wait|success
source/rafcon/share/rafcon/examples/tutorials/barrier_concurrency_state|failure
LIST
summary+=("cli: $cli_ok/$cli_n"); [ $cli_ok -eq $cli_n ] || fail=1

run_pytest () { # name, marker expr, xvfb?, extra args
  local name=$1 expr=$2 xv=$3 cmd
  cmd=(python3 -m pytest ${TARGET:-tests} -p no:cacheprovider -o addopts="-p no:pytest_capturelog -p no:pytest_catchlog --tb=short" -q -rfE -m "$expr" ${4:-} ${DEMO_PYTEST_ARGS:-})
  [ "$xv" = 1 ] && cmd=(xvfb-run -a -s "-screen 0 1920x1200x24" dbus-run-session -- "${cmd[@]}")
  timeout "$TO" "${cmd[@]}" >"$LOG/pytest_$name.txt" 2>&1
  local rc=$?; local line; line=$(grep -E "[0-9]+ (passed|failed)" "$LOG/pytest_$name.txt" | tail -n 1)
  echo "[pytest:$name] rc=$rc  $line"
  grep -E "^(FAILED|ERROR) tests/" "$LOG/pytest_$name.txt" | head -n 20
  summary+=("pytest $name: ${line:-rc=$rc}")
  return $rc
}

echo "=== [3/4] pytest core suite ==="
# test_start_from_here (replay_from_history) passes on its own but fails when run after the other core tests
# in the same process (sync-counter wait times out on the 2nd replay, then 3 cascading failures), so it runs in its own process.
SFH=tests/core/test_start_from_here.py::test_output_from_multiple_start_points
run_pytest core "core and not unstable and not user_input" 0 "--deselect $SFH" || fail=1
TARGET=$SFH run_pytest core_start_from_here "core" 0 || fail=1

if [ "${DEMO_GUI_TESTS:-1}" = 1 ]; then
  echo "=== [4/4] pytest gui + share_elements suites under Xvfb ==="
  run_pytest gui "(gui or share_elements) and not unstable and not user_input" 1 || gui_fail=1
fi

echo "=== summary ==="; printf '  %s\n' "${summary[@]}"
[ "${gui_fail:-0}" = 1 ] && echo "  (GUI test failures are reported but do not decide the result)"
if [ $fail -eq 0 ]; then echo "[demo] RESULT: PASS"; exit 0; else echo "[demo] RESULT: FAIL"; exit 1; fi
