#!/usr/bin/env bash
# Lanza un hook en Python con el intérprete de cada equipo: `python` en Windows (Git Bash) y
# `python3` en Linux (VPS, nube). Uso desde .claude/settings.json:
#   bash "$CLAUDE_PROJECT_DIR/.claude/hooks/run.sh" <script.py>
# La entrada JSON del hook llega por stdin y pasa tal cual al script.

dir="${0%[/\\]*}"
[ "$dir" = "$0" ] && dir="."
script="$1"
shift

export PYTHONIOENCODING=utf-8
export PYTHONUTF8=1

case "$OSTYPE" in
  msys*|cygwin*|win32*) py=python ;;
  *) py=python3 ;;
esac
command -v "$py" >/dev/null 2>&1 || py=python3
command -v "$py" >/dev/null 2>&1 || { echo "hook $script: no se encontró Python" >&2; exit 0; }

exec "$py" "$dir/$script" "$@"
