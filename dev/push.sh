#!/bin/sh
# Pushes this branch and looks whether it really arrived. The shared folder sometimes drops a connection.
cd "$(dirname "$0")/.."
branch="$(git branch --show-current)"
for try in 1 2 3 4; do
	git push -q origin "$branch" 2>/dev/null
	git fetch -q && [ "$(git rev-parse "$branch")" = "$(git rev-parse "origin/$branch")" ] && echo "pushed $(git rev-parse --short HEAD)" && exit 0
	sleep $((try * 3))
done
echo "NOT pushed" && exit 1
