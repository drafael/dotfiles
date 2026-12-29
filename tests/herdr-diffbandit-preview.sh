#!/bin/sh
# Integration test with the installed GitView engine, Neovim and DiffBandit CLI.
set -eu
preview=$(CDPATH= cd -- "$(dirname -- "$0")/../bootstrap/herdr-diffbandit" && pwd)/preview.lua
engine=${HERDR_APP_HOME:-${XDG_CONFIG_HOME:-$HOME/.config}/herdr-app}/mods/gitview/bin/herdr-gitview
nvim=$(command -v nvim)
work=$(mktemp -d "${TMPDIR:-/tmp}/herdr-diffbandit.XXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
git init -q
file='a test.lua'
write() {
  printf '%s\n' "$1" 2 3 4 5 6 7 8 9 10 11 "$2" >"$file"
}
write original last
git add .
git -c user.name=Test -c user.email=test@example.invalid commit -qm original
write staged staged-end
git add .
write working working-end

render() {
  "$nvim" -l "$preview" 100 "$file" dark "$engine" json diff --repo "$PWD" --root --path "$file" --kind modified --theme dark "$@"
}
for side in staged changes; do
  if [ "$side" = staged ]; then
    render --cached >result
    old=original new=staged
  else
    render >result
    old=staged new=working
  fi
  jq -e --arg old "$old" --arg new "$new" '
    .diffbandit and any(.rows[]; .k == "fold") and
    (.rows[0] | .o == 1 and .n == 1 and .m == ("-" + $old + "\n+" + $new) and
      ([.s[][0]] | join("") | contains($old) and contains($new) and (contains("\u001b") | not))) and
    (.rows[-1] | .o == 12 and .n == 12 and (.m | endswith("+" + $new + "-end")))
  ' result >/dev/null
done
render --unless "$(jq -r .hash result)" | jq -e '.same' >/dev/null
render --unfold | jq -e '.diffbandit and (.rows | length == 12)' >/dev/null
# Missing pager: the same native comparison is still available.
ln -s "$(command -v git)" "$work/git"
(PATH="$work" render) >result
jq -e '(.diffbandit | not) and .rows[0].m == "-staged" and .rows[1].m == "+working"' result >/dev/null
# Keep both tails in a narrow pane, even when source contains connector glyphs.
prefix=$(printf '%0120d' 0)
write "│ $prefix OLD_END" last
git add "$file"
write "│ $prefix NEW_END" last
render >result
jq -e '
  .scrollCols > 100 and
  (.rows[0] | .gutter as [$a,$b] |
    ([.s[:$a][][0]] | join("") | contains("OLD_END")) and
    ([.s[$b:][][0]] | join("") | contains("NEW_END")) and
    ([.s[$a:$b][][0]] | join("") | test("^ *1 +1 *$")))
' result >/dev/null

# A pure insertion routes a connector from the underline on the previous row.
printf 'context\nnext\n' >"$file"
git add "$file"
printf 'context\ninserted\nnext\n' >"$file"
render >result
jq -e '
  .diffbandit and (.rows[0] | .s[.gutter[0]+1][3] == true) and
  any(.rows[0].s[]; .[0] == "▁") and .rows[2].n == 3 and .rows[2].o == null
' result >/dev/null
printf '%s\n' 'DiffBandit previews, folds, review lines, long lines, connectors and native fallback passed.'
