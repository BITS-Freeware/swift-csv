# Status

- **Current milestone:** M8 (Documentation and 0.1.0) — starting.
- **Last done:** M7 pushed (3e1d460 + 0a1d9ed + 8d0aa3f), CI green. `CSVBenchmark perf` reads and writes 1,000,000 rows × 10 fields; `scripts/check.sh quick` runs it in release. Reader ASCII fast path (no unsafe code) and a direct-`Data` writer (3.07s → 0.67s write). Numbers recorded in `docs/PERF.md`; decision 0008. 116 tests green.
- **Next step:** M8: README API guide with examples verified against the real API, `CHANGELOG.md`, and tag `v0.1.0`. Done when: the tag is pushed with CI green. Then list "Move to BITS-Freeware" under Needs the Maintainer.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars) and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: M7 done (3e1d460 + 0a1d9ed + 8d0aa3f). `CSVBenchmark perf` (1M×10, release): read 1.97s, write 0.67s; recorded in `docs/PERF.md`. Reader ASCII fast path (no unsafe code) + direct-`Data` writer (3.07s→0.67s). `scripts/check.sh quick` runs the benchmark. Decision 0008. 116 tests green. M8 (docs + v0.1.0) next.
- 2026-12-02: M6 done (0de9de8 + 5a017db), CI green. Codable support for flat types; 116 tests green incl. strict round-trip. M7 (Performance) next.
- 2026-12-02: M5 done (f9ef453), CI green. 200 MB streaming read peaks at 23.5 MB on Linux (under the 32 MB gate); recorded in `docs/PERF.md`. M6 (Codable) next.
- 2026-12-02: M5 streaming reader + convenience entry points; every-byte-boundary test; 93 tests green. Memory gate wired for Linux (decision 0006); `scripts/check.sh long` + CI long mode; `docs/PERF.md` created.
- 2026-12-02: M4 pushed (604d6fc), CI green; `CSV.write` (quote-when-needed / always, doubled quotes, record end after every row), round-trip 1,000 seeded tables × 5 dialects, bare-CR semantics, decision 0005, 78 tests green.
- 2026-12-02: M3 done locally; `parseTable`/`HeaderMode`/`Row`/`Table`, duplicate+empty header handling, decision 0004, 66 tests green.
- 2026-12-02: M2 pushed (bb51d9d); also untracked the `.build/` artifacts that were committed by mistake in M1 (64801aa, no history rewrite). 44 tests green locally.
- 2026-12-02: M1 pushed; strict reader + RFC 4180 §2 tests, 23 tests green locally.
- 2026-12-02: M0 pushed (4af57fc); CI green on ubuntu-latest and macos-latest. M0 done.
- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
