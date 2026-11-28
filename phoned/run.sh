#!/bin/sh
# Build phoned (release) and run it. Usage: ./run.sh [serve|doctor]
set -e
cd "$(dirname "$0")"
swift build -c release
[ $# -eq 0 ] && set -- serve
exec .build/release/phoned "$@"
