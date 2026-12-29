#!/bin/sh
# Install the local preview and key bindings into pinned GitView v0.7.0.
set -eu
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
mods=${HERDR_APP_HOME:?Set HERDR_APP_HOME}/mods
list=$mods/gitview/modes.js
diff=$mods/gitview-diff/main.js
engine=$mods/gitview-diff/engine.js
rows=$mods/gitview-diff/diffview.js

# Stage the edits first. Refuse to install a partial or incompatible patch.
tmp=$(mktemp -d "$mods/.diffbandit.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
grep -Fq 'export const MODES = {' "$list"
grep -Fq 'const KEYS = [' "$diff"
# The release runs cfg.bin directly; older installs pass hostEnv via env.
sed -e 's/function gv(args) {/function gv(args, prefix = []) {/' \
    -e 's|exec(cfg.bin, \["json",|exec("/usr/bin/env", [...prefix, cfg.bin, "json",|' \
    -e 's/hostEnv(cfg), cfg.bin/hostEnv(cfg), ...prefix, cfg.bin/' "$engine" >"$tmp/engine.js"
grep -Fq 'function gv(args, prefix = [])' "$tmp/engine.js"
grep -Fq '...prefix, cfg.bin' "$tmp/engine.js"

# Keep the native pane, cursor, actions and notes. Its help button expects ? last.
if ! grep -Fq 'diff = await previewDiff(this,' "$diff"; then
  awk '
    /^import .*diffbandit\.js/ || /^KEYS\.push\(diffBandit\);/ { next }
    /this.col = COL_FALLBACK/ { print "    this.reflow = debounced(cx, 150, (cx) => resizeDiff(this, cx));" }
    { sub(/diff = await gv\(/, "diff = await previewDiff(this, ") }
    { sub(/diffHeader\(t, this.view,/, "diffHeader(t, previewHeader(this, preview),") }
    { print }
    /this.view = view;$/ { print "    if (view && !view.on && !shared(\"gitview.previewOff\")) setShared(\"gitview.previewOff\", [\"markdown\", \"html\"]);" }
    /this\.(col = col|width = width|diff = diff);$/ { print substr($0, 1, index($0, "this")-1) "this.reflow();" }
  ' "$diff" >"$tmp/main.js"
  printf '\n%s\n' 'import { diffBandit, previewDiff, previewHeader, resizeDiff } from "./diffbandit.js";
KEYS.unshift(diffBandit);' >>"$tmp/main.js"
else
  cp "$diff" "$tmp/main.js"
fi
grep -Fq 'diff = await previewDiff(this,' "$tmp/main.js"
grep -Fq 'this.reflow = debounced' "$tmp/main.js"
[ "$(grep -Fc 'this.reflow();' "$tmp/main.js")" = 3 ]

# This also upgrades a pane that already has the original, clipped preview.
sed -e 's/this.maxCols = diffs.widestColumns/this.maxCols = this.diff.scrollCols ?? diffs.widestColumns/' \
    -e 's/^      offsetX: this.scroll.left,$/      col: this.col, offsetX: this.scroll.left,/' \
    "$tmp/main.js" >"$tmp/pane.js"
grep -Fq 'this.diff.scrollCols ?? diffs.widestColumns' "$tmp/pane.js"
grep -Fq 'col: this.col, offsetX: this.scroll.left' "$tmp/pane.js"

# Only change the text layer; keep the row's cursor, mouse and note handlers.
if ! grep -Fq 'import { bands }' "$rows"; then
  sed 's/^      h_flex()$/      row.gutter ? bands(row, ctx, selected, readable) : h_flex()/' "$rows" >"$tmp/diffview.js"
  printf '\n%s\n' 'import { bands } from "./bands.js";' >>"$tmp/diffview.js"
else
  cp "$rows" "$tmp/diffview.js"
fi
[ "$(grep -Fc 'row.gutter ? bands(' "$tmp/diffview.js")" = 1 ]

cp "$src/bands.js" "$mods/gitview-diff/bands.js"
cp "$src/open.lua" "$mods/gitview/diffbandit.lua"
cp "$src/preview.lua" "$mods/gitview-diff/preview.lua"
for mod in gitview gitview-diff; do
  cp "$src/diffbandit.js" "$mods/$mod/diffbandit.js"
done
mv "$tmp/engine.js" "$engine"
mv "$tmp/pane.js" "$diff"
mv "$tmp/diffview.js" "$rows"
if ! grep -Fq 'from "./diffbandit.js"' "$list"; then
  printf '\n%s\n' 'import { diffBandit } from "./diffbandit.js";
MODES.files.keys.push(diffBandit);
MODES.commit.keys.push(diffBandit);' >>"$list"
fi
