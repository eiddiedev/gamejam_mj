#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

FAST_TESTS=(
  "tests/valley_vigil_smoke.gd"
  "tests/valley_spawn_pathfinding.gd"
  "tests/valley_camp_progression.gd"
)

COMBAT_TESTS=(
  "tests/valley_watch_skills.gd"
  "tests/valley_dodge_ring.gd"
  "tests/valley_arsenal.gd"
  "tests/valley_enemy_assault.gd"
  "tests/valley_ossuary_champion.gd"
  "tests/valley_camp_routes.gd"
  "tests/valley_outpost_night_assault.gd"
  "tests/valley_mill_recovery.gd"
)

UI_TESTS=(
  "tests/valley_minimap_night.gd"
  "tests/valley_atlas_teleport.gd"
  "tests/valley_night_entrance.gd"
  "tests/valley_field_guide.gd"
  "tests/valley_interaction_outlines.gd"
  "tests/valley_feedback_trial.gd"
  "tests/valley_vitality.gd"
  "tests/valley_interaction_audio.gd"
  "tests/valley_field_audio.gd"
)

ACTION_TESTS=(
  "tests/valley_watcher_actions.gd"
  "tests/valley_stag_greeting.gd"
  "tests/valley_creature_farewells.gd"
  "tests/valley_npc_rewards.gd"
  "tests/valley_day_strikes.gd"
  "tests/valley_climbing.gd"
  "tests/valley_facility_climbing.gd"
  "tests/valley_watcher_cape.gd"
)

SAVE_TESTS=(
  "tests/valley_expedition.gd"
)

usage() {
  cat <<'EOF'
用法: ./tools/run_tests.sh [选项...] [测试文件名...]

分组选项（可多选，默认 --fast）:
  --fast       日常核心快检（3 个：守夜冒烟、刷怪寻路、营地推进，约 18s）
  --combat     战斗 / 技能 / 怪物 AI / 路线（8 个）
  --ui         引导 / 选卡 / 战斗 HUD / 交互反馈与场景音频与交互描边（9 个）
  --action     角色操作 / 生灵与委托 / 挥锤 / 攀爬 / 披风（8 个）
  --save       存档读写与远征流程（1 个）
  --all        全部 29 个核心回归测试
  --list       列出所有分组与测试文件
  -h, --help   显示帮助

示例:
  ./tools/run_tests.sh                       # 跑核心快检（约 18s）
  ./tools/run_tests.sh --fast --combat       # 核心快检 + 战斗专项
  ./tools/run_tests.sh valley_climbing       # 只跑单个测试
  ./tools/run_tests.sh --all                 # 合并前全量回归（29 个）
EOF
}

print_group() {
  local title="$1"
  shift
  echo "[$title] ($#)"
  for t in "$@"; do
    echo "  - $t"
  done
}

list_groups() {
  print_group "fast" "${FAST_TESTS[@]}"
  print_group "combat" "${COMBAT_TESTS[@]}"
  print_group "ui" "${UI_TESTS[@]}"
  print_group "action" "${ACTION_TESTS[@]}"
  print_group "save" "${SAVE_TESTS[@]}"
}

find_godot() {
  if [[ -n "${GODOT_BIN:-}" && -x "${GODOT_BIN}" ]]; then
    echo "$GODOT_BIN"
    return 0
  fi
  if command -v godot >/dev/null 2>&1; then
    command -v godot
    return 0
  fi
  local candidate
  for candidate in \
    "$ROOT/../Godot_mono.app/Contents/MacOS/Godot" \
    "$ROOT/../Godot.app/Contents/MacOS/Godot" \
    "$HOME/Applications/Godot_mono.app/Contents/MacOS/Godot" \
    "/Applications/Godot_mono.app/Contents/MacOS/Godot" \
    "/Applications/Godot.app/Contents/MacOS/Godot" \
    "$HOME/Applications/Godot.app/Contents/MacOS/Godot"; do
    if [[ -x "$candidate" ]]; then
      echo "$candidate"
      return 0
    fi
  done
  if command -v mdfind >/dev/null 2>&1; then
    local app
    while IFS= read -r app; do
      if [[ -x "$app/Contents/MacOS/Godot" ]]; then
        echo "$app/Contents/MacOS/Godot"
        return 0
      fi
    done < <(mdfind "kMDItemFSName == 'Godot*.app'" 2>/dev/null || true)
  fi
  return 1
}

SELECTED=()
add_tests() {
  local item existing found
  for item in "$@"; do
    found=0
    for existing in "${SELECTED[@]+"${SELECTED[@]}"}"; do
      if [[ "$existing" == "$item" ]]; then
        found=1
        break
      fi
    done
    if [[ $found -eq 0 ]]; then
      SELECTED+=("$item")
    fi
  done
}

if [[ $# -eq 0 ]]; then
  add_tests "${FAST_TESTS[@]}"
else
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --fast) add_tests "${FAST_TESTS[@]}" ;;
      --combat) add_tests "${COMBAT_TESTS[@]}" ;;
      --ui) add_tests "${UI_TESTS[@]}" ;;
      --action) add_tests "${ACTION_TESTS[@]}" ;;
      --save) add_tests "${SAVE_TESTS[@]}" ;;
      --all)
        add_tests "${FAST_TESTS[@]}" "${COMBAT_TESTS[@]}" "${UI_TESTS[@]}" "${ACTION_TESTS[@]}" "${SAVE_TESTS[@]}"
        ;;
      --list)
        list_groups
        exit 0
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        target="$1"
        if [[ -f "$target" ]]; then
          add_tests "$target"
        elif [[ -f "tests/${target}" ]]; then
          add_tests "tests/${target}"
        elif [[ -f "tests/${target}.gd" ]]; then
          add_tests "tests/${target}.gd"
        else
          echo "错误: 未识别的选项或测试文件: $target" >&2
          exit 2
        fi
        ;;
    esac
    shift
  done
fi

if [[ ${#SELECTED[@]} -eq 0 ]]; then
  echo "未选择任何测试。" >&2
  exit 2
fi

GODOT="$(find_godot || true)"
if [[ -z "$GODOT" ]]; then
  echo "错误: 未找到 Godot 可执行文件，可通过环境变量 GODOT_BIN 指定路径。" >&2
  exit 1
fi

if [[ -z "${DOTNET_ROOT:-}" && -x "$HOME/.dotnet/dotnet" ]]; then
  export DOTNET_ROOT="$HOME/.dotnet"
fi
if [[ -n "${DOTNET_ROOT:-}" && -x "$DOTNET_ROOT/dotnet" ]]; then
  export PATH="$DOTNET_ROOT:$PATH"
fi

echo "Godot: $GODOT"
echo "运行测试数: ${#SELECTED[@]}"
echo "----------------------------------------"

PASSED=0
FAILED=0
FAILED_LIST=()
TOTAL_START="$(date +%s)"

for test_path in "${SELECTED[@]}"; do
  cmd=("$GODOT" "--path" "$ROOT" "--headless" "--fixed-fps" "60" "--script" "res://${test_path}")
  if [[ "$test_path" == "tests/valley_field_guide.gd" ]]; then
    cmd+=("--" "--test-guide")
  elif [[ "$test_path" == "tests/valley_atlas_teleport.gd" ]]; then
    cmd+=("--" "--test-tips")
  fi

  start_ts="$(date +%s)"
  log_file="$(mktemp)"
  set +e
  "${cmd[@]}" >"$log_file" 2>&1
  status=$?
  set -e
  elapsed=$(( $(date +%s) - start_ts ))

  has_script_err=0
  if grep -qE 'SCRIPT ERROR:|Parse Error:|Failed to load script|^ERROR:' "$log_file"; then
    has_script_err=1
  fi

  if [[ $status -eq 0 && $has_script_err -eq 0 ]]; then
    PASSED=$((PASSED + 1))
    printf "[PASS] %-40s (%ds)\n" "$test_path" "$elapsed"
  else
    FAILED=$((FAILED + 1))
    FAILED_LIST+=("$test_path")
    printf "[FAIL] %-40s (%ds, exit=%d)\n" "$test_path" "$elapsed" "$status"
    tail -n 25 "$log_file" | sed 's/^/  | /'
  fi
  rm -f "$log_file"
done

TOTAL_ELAPSED=$(( $(date +%s) - TOTAL_START ))
echo "----------------------------------------"
echo "完成: ${PASSED} 通过, ${FAILED} 失败, 总耗时 ${TOTAL_ELAPSED}s"

if [[ $FAILED -gt 0 ]]; then
  echo "失败列表:"
  for f in "${FAILED_LIST[@]}"; do
    echo "  - $f"
  done
  exit 1
fi
