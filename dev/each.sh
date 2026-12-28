#!/bin/sh
# Every test of a file in a process of its own, several at a time: dev/each.sh survival/tests/people/town.gd
cd "$(dirname "$0")/.."
grep -o '^func test_[a-z_0-9]*' "$1" | cut -c6- | xargs -P "$(nproc)" -I{} sh -c 'timeout 170 dev/t.sh '"$1"' -- {} 2>&1 | sed "s/^\([0-9]* checks\)/{}: \1/"'
