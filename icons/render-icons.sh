#!/bin/bash
set -euo pipefail

PLUGIN_DIR="$(cd "$(dirname "$0")/.." && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/sojiroh.dock"
OUT_DIR="$STATE_DIR/icons"
THEME_DIR="$HOME/.local/state/omarchy/current/theme"

SET=$(omarchy-icons-current --id 2>/dev/null || echo "papercraft")

# If the user chose Omarchy's "original" icon set (unthemed upstream app icons),
# clear our themed SVGs so the dock falls back to the system icon theme.
if [[ $SET == "original" ]] || [[ ! -d $THEME_DIR ]]; then
  rm -rf "$OUT_DIR"
  exit 0
fi

TPL_DIR="$PLUGIN_DIR/icons/$SET"
[[ -d $TPL_DIR ]] || TPL_DIR="$PLUGIN_DIR/icons/papercraft"

mkdir -p "$STATE_DIR"
TMP_OUT=$(mktemp -d "$STATE_DIR/.icons-tmp.XXXXXX")
trap 'rm -rf "$TMP_OUT"' EXIT

omarchy-theme-set-templates --icons "$THEME_DIR" "$TMP_OUT" "$TPL_DIR"

mkdir -p "$OUT_DIR"
for svg in "$TMP_OUT"/*.svg; do
  [[ -f $svg ]] || continue
  mv -f "$svg" "$OUT_DIR/${svg##*/}"
done
