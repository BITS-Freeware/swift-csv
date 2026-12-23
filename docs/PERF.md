# Performance

Numbers are recorded here as the benchmarks run. The memory benchmark (M5)
measures the streaming parser's peak memory while reading a generated 200 MB
file in 64 KB chunks.

## M5 — Streaming memory (200 MB file, 64 KB chunks)

The parser's own buffers stay flat while reading: the byte buffer holds the
current row plus one slice of the chunk, and the row and field buffers hold one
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

## M7 — Throughput (1,000,000 rows × 10 fields, release build)

The benchmark generates a deterministic 98,888,930-byte CSV (header plus
1,000,000 rows of 10 unquoted fields), then times a streaming read of those
bytes and a write of the same table. It runs in `scripts/check.sh quick`
(release build) and the numbers below are recorded from that run.

| Operation | Bytes | Time |
|-----------|-------|------|
| Read (streaming, 64 KB chunks) | 98,888,930 | 1.97 s |
| Write | 98,888,930 | 0.67 s |

Machine: Apple M6, 12 cores, macOS 27.2.1, Swift release build (`-O`).
Throughput is about 50 MB/s read and 148 MB/s write.

The same benchmark before and after decision 0010 (one reader over bytes), both
on one 4-core Linux machine:

| Operation | Bytes | Before | After |
|-----------|-------|--------|-------|
| Read (streaming, 64 KB chunks) | 98,888,930 | 5.27 s | 0.67 s |
| Write | 98,888,930 | 2.47 s | 0.83 s |

Two optimizations landed with this milestone:

- **Reader ASCII fast path.** The hot loop decodes UTF-8 byte by byte. For
  the common case where a byte is ASCII (`< 0x80`) it is its own scalar and
  always valid, so the loop now appends it directly and skips the multi-byte
  length/decode machinery. Non-ASCII bytes take the unchanged path, so the
  behavior is identical and no `unsafe` code is introduced.
- **Writer builds `Data` directly.** The writer previously accumulated every
  field into one `[Unicode.Scalar]` array (about 395 MB for this input), then
  converted it to a `String`, then to `Data` — three passes over the data. It
  now appends UTF-8 bytes straight into the output `Data`, precomputing the
  delimiter, quote and record-end byte sequences once. This cut the write time
  from 3.07 s to 0.67 s.
