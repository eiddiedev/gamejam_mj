#!/bin/zsh
set -eu
exec "${0:A:h}/河谷战役试玩.command" --script res://tools/valley/ossuary_trial.gd "$@" -- --fresh-start
