#!/bin/zsh
set -eu
cd "${0:A:h}/../.."
runner="${GODOT_BIN:-}"
if [[ -z "$runner" ]]; then
  for candidate in "${commands[godot]:-}" "$HOME/Applications/Godot_mono.app/Contents/MacOS/Godot" /Applications/Godot.app/Contents/MacOS/Godot; do
    if [[ -n "$candidate" && -x "$candidate" ]]; then
      runner="$candidate"
      break
    fi
  done
fi
if [[ -z "$runner" ]]; then
  echo "未找到 Godot。请用 Godot 4.7.2 打开本目录上两层的 project.godot。"
  exit 1
fi
if [[ -z "${DOTNET_ROOT:-}" && -x "$HOME/.dotnet/dotnet" ]]; then
  export DOTNET_ROOT="$HOME/.dotnet"
fi
if [[ -n "${DOTNET_ROOT:-}" && -x "$DOTNET_ROOT/dotnet" ]]; then
  export PATH="$DOTNET_ROOT:$PATH"
fi
exec "$runner" --path "$PWD" "$@"
