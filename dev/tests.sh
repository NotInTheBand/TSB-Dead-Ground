#!/bin/sh
# All tests of the people's part side by side, a short report: dev/tests.sh [name of a file, such as front]
# Those that measure time run alone at the end, or the others would slow them down.
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
one="${1:-*}"
grep -Ho '^func test_[a-z_0-9]*' survival/tests/people/$one.gd | sed 's/:func / /' >"$out/list"
grep -v 'test_cost' "$out/list" | xargs -P "$(nproc)" -n 2 sh -c 'timeout 170 dev/t.sh "$1" -- "$2" >"$0/$(basename "$1" .gd).$2" 2>&1' "$out"
grep 'test_cost' "$out/list" | xargs -r -n 2 sh -c 'timeout 170 dev/t.sh "$1" -- "$2" >"$0/$(basename "$1" .gd).$2" 2>&1' "$out"
for file in survival/tests/people/$one.gd; do
	name="$(basename "$file" .gd)"
	all="$(grep -c "^$file " "$out/list")"
	[ "$all" = 0 ] && continue
	echo "$name: $(cat "$out/$name".test_* | grep -c ' 0 wrong$') of $all tests fine, $(cat "$out/$name".test_* | sed -n 's/^\([0-9]*\) checks.*/\1/p' | paste -sd+ | bc) checks"
done
cat "$out"/*.test_* | grep -E '^WRONG|SCRIPT ERROR|Parse Error|  at: .*res://' | sort | uniq -c | sort -rn | head -30 | cut -c1-220
[ -n "$TOLD" ] && cat "$out"/*.test_* | grep '^  [a-z]' | grep -v 'at: ' | sort -u | cut -c1-260
rm -rf "$out"
