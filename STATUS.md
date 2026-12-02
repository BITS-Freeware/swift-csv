# Status

- **Current milestone:** M8 (Documentation and 0.1.0) — README and CHANGELOG done; tagging next.
- **Last done:** M7 pushed (3e1d460 + 0a1d9ed + 8d0aa3f), CI green. `CSVBenchmark perf` reads and writes 1,000,000 rows × 10 fields; `scripts/check.sh quick` runs it in release. Reader ASCII fast path (no unsafe code) and a direct-`Data` writer (3.07s → 0.67s write). Numbers recorded in `docs/PERF.md`; decision 0008.
- **Next step:** tag `v0.1.0` on the commit with the README/CHANGELOG, push the tag, check CI is green. Then list "Move to BITS-Freeware" under Needs the Maintainer.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars) and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.
- README examples are guarded by `READMEExampleTests` so the docs cannot drift from the API.

## Needs the Maintainer

- Nothing yet.

## Log

- 2026-12-02: M8 in progress (4461835). README API guide with examples verified against the real API (11 guard tests), `CHANGELOG.md` for 0.1.0. 127 tests green. Tag `v0.1.0` next.
- 2026-12-02: M7 done (3e1d460 + 0a1d9ed + 8d0aa3f). `CSVBenchmark perf` (1M×10, release): read 1.97s, write 0.67s; recorded in `docs/PERF.md`. Reader ASCII fast path (no unsafe code) + direct-`Data` writer (3.07s→0.67s). `scripts/check.sh quick` runs the benchmark. Decision 0008. 116 tests green. M8 (docs + v0.1.0) next.
- Older entries moved to `docs/LOG.md`.
