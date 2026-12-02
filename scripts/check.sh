#!/bin/sh
# Runs exactly what CI runs. Usage: scripts/check.sh [quick|long]
#   (no arg)  build + test
#   quick     build + test + the M7 performance benchmark (release build)
#   long      quick + the M5 memory benchmark (gate enforced on Linux only)
set -eu
cd "$(dirname "$0")/.."

swift build
swift test

if [ "${1:-}" = "quick" ] || [ "${1:-}" = "long" ]; then
    # M7: read and write 1,000,000 rows of 10 fields and print the times.
    # Built in release so the numbers are representative; the output is
    # informational here (the recorded numbers live in docs/PERF.md).
    swift build -c release --product CSVBenchmark
    .build/release/CSVBenchmark perf --rows 1000000 --fields 10
fi

if [ "${1:-}" = "long" ]; then
    # M5: the 200 MB streaming read must stay under 32 MB of peak memory.
    # The gate is only enforced on Linux, where the measurement (VmHWM /
    # RSS) excludes file-backed pages. On macOS phys_footprint counts the
    # file's resident page-cache pages, so the benchmark reports the peak
    # but does not fail the build there.
    swift build --product CSVBenchmark
    .build/debug/CSVBenchmark memory --size-mb 200 --chunk 65536 --max-mb 32
fi
