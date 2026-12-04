#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/../.."
repo="$PWD"
export NIGHTWATCH_HORDE_LAUNCHER="$repo/tools/valley/北墙尸潮对照试玩.command"
scene=res://scenes/valley/HordeTrial.tscn
classic=false
bench=false
for arg in "$@"; do
  [[ "$arg" != --classic ]] || classic=true
  [[ "$arg" != --bench ]] || bench=true
done
args=()
for arg in "$@"; do
  [[ "$arg" == --classic || "$arg" == --bench ]] || args+=("$arg")
done
if $classic; then
  revision=5a0d12b0797e6b33537e558ca71549c864def13e
  trial_dir=$(mktemp -d "${TMPDIR:-/tmp}/nightwatch-classic.XXXXXX")
  trap 'rm -rf -- "$trial_dir"' EXIT
  git archive "$revision" scripts scenes tools/valley/feedback_trial.gd project.godot display.tres heading.tres typeface.tres | tar -x -C "$trial_dir"
  # The importer can update resource sidecars; keep these writes in the trial.
  for dir in assets audio art; do cp -cR "$repo/$dir" "$trial_dir/$dir"; done
  cp "$repo/tools/valley/"{horde_trial,profile_feedback}.gd "$trial_dir/tools/valley/"
  cp "$repo/scenes/valley/HordeTrial.tscn" "$trial_dir/scenes/valley/"
  cp "$repo/tools/valley/河谷战役试玩.command" "$trial_dir/tools/valley/"
  # Compiled assets can be reused. The class index must match the old scripts.
  if [[ -d "$repo/.godot/imported" ]]; then
    mkdir -p "$trial_dir/.godot"
    cp -cR "$repo/.godot/imported" "$trial_dir/.godot/imported"
  fi
  cd "$trial_dir"
fi
runner="$PWD/tools/valley/河谷战役试玩.command"
if [[ ! -e .godot/global_script_class_cache.cfg ]]; then "$runner" --headless --import; fi
user_args=()
if $classic; then user_args+=(--classic); fi
if $bench; then
  "$runner" --resolution 1280x800 --disable-vsync --script res://tools/valley/profile_feedback.gd -- --horde --skip-opening --no-tips "${user_args[@]}" "${args[@]}"
else
  "$runner" "$scene" -- "${user_args[@]}" "${args[@]}"
fi
