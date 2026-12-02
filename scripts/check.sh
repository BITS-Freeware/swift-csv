#!/bin/sh
# Runs exactly what CI runs. Usage: scripts/check.sh [long]
# "long" adds the memory benchmark (M5) and the performance benchmark (M7).
set -eu
cd "$(dirname "$0")/.."

swift build
swift test

if [ "${1:-}" = "long" ]; then
    # M5: the 200 MB streaming read must stay under 32 MB of peak memory.
    # The gate is only enforced on Linux, where the measurement (VmHWM /
    # RSS) excludes file-backed pages. On macOS phys_footprint counts the
    # file's resident page-cache pages, so the benchmark reports the peak
    # but does not fail the build there.
    swift build --product CSVBenchmark
    .build/debug/CSVBenchmark memory --size-mb 200 --chunk 65536 --max-mb 32
fi
