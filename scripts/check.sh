#!/bin/sh
# Runs exactly what CI runs. Usage: scripts/check.sh [long]
# "long" adds the memory benchmark (M5) and the performance benchmark (M7).
set -eu
cd "$(dirname "$0")/.."

swift build
swift test

# "long" adds the memory benchmark (M5) and the performance benchmark (M7).
# Until then it runs the same checks.
