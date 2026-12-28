#!/bin/sh
# All tests of the people's part, a short report: dev/tests.sh [name of a file, such as front]
cd "$(dirname "$0")/.."
for file in survival/tests/people/${1:-*}.gd; do
	grep -q '^func test_' "$file" || continue
	out="$(mktemp)"
	dev/each.sh "$file" >"$out" 2>&1
	echo "$file: $(grep -c ' 0 wrong$' "$out") of $(grep -c '^func test_' "$file") tests fine, $(grep -o ': [0-9]* checks' "$out" | tr -dc '0-9\n' | paste -sd+ | bc) checks"
	grep -E '^WRONG|SCRIPT ERROR|Parse Error|  at: .*res://' "$out" | sort | uniq -c | sort -rn | head -20 | cut -c1-220
	rm -f "$out"
done
