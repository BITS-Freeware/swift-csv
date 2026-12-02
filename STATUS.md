# Status

- **Current milestone:** M5 (streaming) — in progress.
- **Last done:** M5 streaming reader built and tested: `CSVStreamParser` (chunked `feed`/`finish`), `read(url:)`/`read(fileHandle:)`/`read(from: AsyncSequence)` convenience entry points, every suite case split at every byte boundary yields the same rows (test at `StreamingTests.swift:30`), multi-byte chars and quoted fields split across boundaries handled. 93 tests green.
- **Next step:** M5 memory gate. Parser buffers verified flat (`scalars` ~110, one field, one row); the macOS "peak" is the OS file-read path, not the parser. Added `--max-mb` gate (enforced on Linux only, where `VmHWM`/RSS excludes file-backed pages), `scripts/check.sh long` runs the 200 MB benchmark with the 32 MB gate, CI runs long mode on Linux. Record the Linux peak in `docs/PERF.md` once CI reports it.
- **Blocked on:** nothing (Linux peak number pending CI).

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars) and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: M5 streaming reader + convenience entry points; every-byte-boundary test; 93 tests green. Memory gate wired for Linux (decision 0006); `scripts/check.sh long` + CI long mode; `docs/PERF.md` created.
- 2026-12-02: M4 pushed (604d6fc), CI green; `CSV.write` (quote-when-needed / always, doubled quotes, record end after every row), round-trip 1,000 seeded tables × 5 dialects, bare-CR semantics, decision 0005, 78 tests green.
- 2026-12-02: M3 done locally; `parseTable`/`HeaderMode`/`Row`/`Table`, duplicate+empty header handling, decision 0004, 66 tests green.
- 2026-12-02: M2 pushed (bb51d9d); also untracked the `.build/` artifacts that were committed by mistake in M1 (64801aa, no history rewrite). 44 tests green locally.
- 2026-12-02: M1 pushed; strict reader + RFC 4180 §2 tests, 23 tests green locally.
- 2026-12-02: M0 pushed (4af57fc); CI green on ubuntu-latest and macos-latest. M0 done.
- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
