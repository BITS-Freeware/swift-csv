# Performance

Numbers are recorded here as the benchmarks run. The memory benchmark (M5)
measures the streaming parser's peak memory while reading a generated 200 MB
file in 64 KB chunks.

## M5 — Streaming memory (200 MB file, 64 KB chunks)

The parser's own buffers stay flat while reading: the scalar buffer holds only
the current line plus one lookahead scalar, and the row/field buffers hold one
row. The footprint growth seen on macOS is the OS file-read path (the file's
resident page-cache pages), not the parser — see
`docs/decisions/0006-measure-memory-on-linux.md`.

| Platform | Metric | Peak | Gate |
|----------|--------|------|------|
| macOS | `phys_footprint` (includes file-backed pages) | 206.5 MB | not enforced |
| Linux | `VmHWM` (RSS, excludes file-backed pages) | 23.5 MB | PASS (< 32 MB) |

The Linux peak is the number that counts for the M5 budget. It is produced by
`scripts/check.sh long` on the Linux CI runner, which enforces the 32 MB gate
and fails the build if the parser's resident memory exceeds it. The 23.5 MB
peak (1,417,837 rows, 199,999,990 bytes, 64 KB chunks) is the parser's own
resident memory: the scalar buffer holds one line plus a lookahead scalar, and
the row/field buffers hold one row, so it is flat regardless of file size.
