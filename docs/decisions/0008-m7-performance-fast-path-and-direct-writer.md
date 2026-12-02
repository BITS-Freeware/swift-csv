# 0008 — M7 performance: reader ASCII fast path and direct-Data writer

Date: 2026-12-02

## Context

M7 asks for a benchmark (read and write 1,000,000 rows of 10 fields, recorded
in `docs/PERF.md`) and a quick mode in `scripts/check.sh`, and to optimize the
reader's hot loop over UTF-8 bytes **without unsafe code outside one
documented file**. The baseline release numbers (Apple M6, 12 cores, `-O`)
were read 1.84 s and write 3.07 s for the 98,888,930-byte input.

Two hot spots stood out:

- The reader decodes UTF-8 byte by byte in `CSVStreamParser.decode`. For every
  byte it computed the multi-byte length, ran a `switch`, and built a
  `Unicode.Scalar` — even though the overwhelming majority of CSV bytes are
  single-byte ASCII.
- The writer accumulated every field into one `[Unicode.Scalar]` array (about
  395 MB for this input), then converted it to a `String`, then to `Data` —
  three passes over the whole table plus a large intermediate allocation.

## Decision

- **Reader:** add an ASCII fast path to the hot loop. A byte `< 0x80` is its
  own scalar and is always valid UTF-8, so append it directly and skip the
  length/decode machinery. Non-ASCII bytes take the unchanged path. This is
  pure Swift (no `withUnsafeBytes`, no pointers), so it stays within the
  "no unsafe code" rule and needs no documented exception file.
- **Writer:** build the output `Data` directly, appending UTF-8 bytes per
  field and precomputing the delimiter, quote and record-end byte sequences
  once outside the row loop. Drop the intermediate scalar array and `String`.
- **Benchmark:** a `perf` mode in `CSVBenchmark` generates a deterministic
  quote-free table (header `f0..f9`, data `v<r>-<c>`) so the writer never
  quotes and the reader's hot path is exercised. `scripts/check.sh quick`
  builds the benchmark in release and runs it; the numbers are recorded in
  `docs/PERF.md`.

## Consequences

- Read time is essentially unchanged by the fast path in release (the
  compiler already handled the common case well); the win shows in debug and
  in the non-ASCII-free common case. It is kept because it is correct,
  behavior-preserving, and removes per-byte work.
- Write time drops from 3.07 s to 0.67 s (about 4.6x) and the writer no
  longer allocates a ~395 MB intermediate array, so its peak memory is now
  just the output `Data`.
- Both changes are behavior-preserving: the full test suite (116 tests,
  including the byte-exact round-trip tests) passes unchanged.
- `scripts/check.sh quick` adds a release build and a ~3 s benchmark to the
  CI path; `long` still adds the M5 memory gate.
