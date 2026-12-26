#!/usr/bin/env bash
# Checks herald.sh against throwaway repos in a temporary folder.
#
#   ./test/herald.test.sh [bash]     # the bash to run herald with, default: bash
set -u

HERE=$(cd "$(dirname "$0")/.." && pwd)
SH=${1:-bash}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
FAILED=0

# a repo whose only commit is two days old, so only the jokes under test apply
repo() {
  local when
  when="$(( $(date +%s) - 2 * 86400 )) +0000"
  mkdir -p "$1" && git -C "$1" init -q && echo "$1" > "$1/file" && git -C "$1" add file &&
    GIT_AUTHOR_DATE=$when GIT_COMMITTER_DATE=$when \
      git -C "$1" -c user.name=t -c user.email=t@example.invalid commit -q -m "$2"
}

check() { # name, expected substring, actual ("!" before the substring: must be absent)
  case "$2" in
    !*) if [[ "$3" != *"${2#!}"* ]]; then echo "ok   $1"; return; fi ;;
    *)  if [[ "$3" == *"$2"* ]]; then echo "ok   $1"; return; fi ;;
  esac
  echo "FAIL $1"; echo "     wanted: $2"; echo "     got:    $3"; FAILED=1
}

names() { python3 -c 'import json,sys; print(" ".join(r["name"] for r in json.load(sys.stdin)))'; }

# a folder given as an argument
repo "$TMP/one/alpha" "fix: one"
repo "$TMP/one/beta" "feat: two"
repo "$TMP/one/gamma" "docs: three"
echo change >> "$TMP/one/alpha/file"
check "counts the repos in the folder it is given" "alpha beta gamma" \
  "$("$SH" "$HERE/herald.sh" --json "$TMP/one" 2>&1 | names 2>&1)"
check "the folder may come before the option" "alpha beta gamma" \
  "$("$SH" "$HERE/herald.sh" "$TMP/one" --json 2>&1 | names 2>&1)"

# no argument: the folder herald sits in, and the home citizens
mkdir -p "$TMP/two/herald" "$TMP/home" && cp "$HERE/herald.sh" "$TMP/two/herald/"
repo "$TMP/two/delta" "fix: four"
repo "$TMP/home/Love" "fix: five"
check "without a folder, walks its own neighbours and the home citizens" "delta ~/Love" \
  "$(HOME="$TMP/home" "$SH" "$TMP/two/herald/herald.sh" --json 2>&1 | names 2>&1)"

# nothing to count
mkdir "$TMP/none"
check "an empty folder is an empty census" "[]" "$("$SH" "$HERE/herald.sh" --json "$TMP/none" 2>&1)"
check "a missing folder is refused" "not a folder I can open" "$("$SH" "$HERE/herald.sh" "$TMP/nowhere" 2>&1)"

# jokes are counted, not remembered
joke=$("$SH" "$HERE/herald.sh" --joke "$TMP/one" 2>&1)
check "the feature joke counts this census" "3 citizens, and exactly one" "$joke"
check "the feature joke holds no fixed number" "!Twenty-nine" "$joke"
for n in legible the-legible other; do repo "$TMP/three/$n" "fix: $n"; done
echo change >> "$TMP/three/other/file"
check "no 'only two' while a third has no upstream" "!only two" "$("$SH" "$HERE/herald.sh" --joke "$TMP/three" 2>&1)"

exit "$FAILED"
