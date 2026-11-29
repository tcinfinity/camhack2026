#!/bin/sh
# Releases what is on origin/main: tags it and lets .github/workflows/release.yml
# build and publish it. Usage: tools/release.sh v0.2.0
set -e
case "$1" in
v[0-9]*) ;;
*) echo "Usage: tools/release.sh v0.2.0" >&2; exit 1 ;;
esac
git fetch -q origin main
git tag -a "$1" origin/main -m "Last Signal $1"
git push origin "$1"
echo "Building. Follow it with: gh run watch"
