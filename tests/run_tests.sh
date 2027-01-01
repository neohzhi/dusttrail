#!/usr/bin/env bash
# All automated checks. Usage:  GODOT=/path/to/godot tests/run_tests.sh
# Headless checks always run. The teardown check needs a real renderer: it runs when a display is available.
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
fail=0
run() {
	local name="$1"; shift
	local log
	log="$(timeout 600 "$GODOT" "$@" 2>&1)"; local code=$?
	if [ $code -ne 0 ] || grep -qE 'SCRIPT ERROR|Parse Error|Parameter "material" is null' <<<"$log"; then
		echo "FAIL  $name (exit $code)"; grep -E 'FAIL|SCRIPT|Parse|material' <<<"$log" | head -20; fail=1
	else
		echo "ok    $name"; grep -E '^BENCH|DONE|passed|FAILED' <<<"$log" | tail -6
	fi
}
run import   --headless --import
run physics  --headless --fixed-fps 60 res://tests/physics_test.tscn
run world    --headless res://tests/world_test.tscn
run ai       --headless --fixed-fps 60 res://tests/ai_bench.tscn
if [ -n "${DISPLAY:-}" ] || [ "${OS:-}" = "Windows_NT" ] || [ "$(uname)" = "Darwin" ]; then
	run teardown res://tests/teardown_test.tscn
else
	echo "skip  teardown (no display)"
fi
exit $fail
