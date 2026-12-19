#!/bin/bash
set -euo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_quickshell "switching full bars"
setup_scratch_shell

clone="$SCRATCH_HOME/.config/omarchy/plugins/acme.bar"
mkdir -p "$clone"
cp "$SCRATCH_ROOT/shell/plugins/bar/"{Bar.qml,BarModel.js} "$clone/"
jq '.id = "acme.bar" | .name = "Test Bar" | .omarchy.clonedFrom = "omarchy.bar"' \
  "$SCRATCH_ROOT/shell/plugins/bar/manifest.json" >"$clone/manifest.json"
printf '%s\n' '{"version":1,"bar":{"layout":{"center":[{"id":"omarchy.clock"}]}}}' >"$SCRATCH_HOME/.config/omarchy/shell.json"

start_scratch_shell
wait_scratch_shell

# Check the active loader as well as the clock. The outgoing clock can
# still be visible while the replacement component is being loaded.
assert_clock() {
  local id=$1 geometry plugins matches=0
  for _ in {1..60}; do
    plugins=$(scratch_ipc shell listPlugins 2>/dev/null || true)
    geometry=$(scratch_ipc shell debugBarGeometry 2>/dev/null || true)
    if jq -e --arg id "$id" 'any(.[]; .id == $id and .active)' <<<"$plugins" >/dev/null 2>&1 &&
       jq -e 'any(.[]; .id == "omarchy.clock" and .visible and .width > 0)' <<<"$geometry" >/dev/null 2>&1; then
      matches=$((matches + 1))
      if (( matches >= 3 )); then
        pass "$id keeps its clock visible"
        return
      fi
    else
      matches=0
    fi
    sleep 0.1
  done
  fail "$id lost its clock after switching bars" "$geometry"
}
assert_clock omarchy.bar
for id in acme.bar omarchy.bar; do
  [[ $(scratch_ipc shell enablePlugin "$id" '{}') == ok ]] || fail "could not select $id"
  assert_clock "$id"
done

# Reloading the widget registry while the clone is active can change the
# order in which the old and new loaders report their state on return.
[[ $(scratch_ipc shell enablePlugin acme.bar '{}') == ok ]] || fail "could not select clone"
assert_clock acme.bar
scratch_ipc shell reloadPlugins >/dev/null
assert_clock acme.bar
[[ $(scratch_ipc shell enablePlugin omarchy.bar '{}') == ok ]] || fail "could not restore default"
assert_clock omarchy.bar
