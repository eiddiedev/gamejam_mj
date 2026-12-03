#!/bin/zsh
set -eu
exec "${0:A:h}/河谷战役试玩.command" "$@" res://scenes/valley/PracticeCourt.tscn -- --fresh-start
