# 0006 — Measure the streaming memory budget on Linux

## Context

M5 requires that a 200 MB file reads with peak memory under 32 MB, measured in
`scripts/check.sh`'s long mode. The benchmark samples the process's memory
footprint after every feed and reports the maximum.

On macOS the natural metric, `task_vm_info.phys_footprint`, counts the file's
resident page-cache pages. A control probe that reads a 50 MB file with *no
parser at all* grew the footprint to 52 MB, and the streaming benchmark showed
the parser's own buffer flat (`scalars` ~110, one field, one row) while the
footprint tracked the file size. So on macOS the "peak" is dominated by the OS
file-read path, not the parser, and a 32 MB gate there would fail for reasons
unrelated to the parser.

On Linux the metric is `VmHWM` from `/proc/self/status` (peak resident set
size). RSS excludes file-backed pages, so it measures the parser's own memory.
This is why the roadmap says "measure on Linux."

## Decision

The benchmark's `--max-mb` gate is enforced only on Linux. On macOS the
benchmark still runs and prints the peak (useful for spotting regressions in
the parser's own buffers) but reports `gate=skipped` and exits 0. CI runs the
long mode (with the 32 MB gate) only on the Linux runner.

## Consequences

- The 32 MB number recorded in `docs/PERF.md` is the Linux peak; the macOS
  number is reported separately and is not the gate.
- A future change that makes the parser retain input across feeds will show up
  as a rising Linux peak and fail the gate, even though it might look fine on
  macOS.
- The benchmark writes its generated file to a caller-supplied `--dir` so the
  200 MB file never lands on the internal disk.
