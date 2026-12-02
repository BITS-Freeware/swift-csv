# Status

- **Current milestone:** M8 (Documentation and 0.1.0) — done. All milestones complete.
- **Last done:** M8: README API guide (examples guarded by `READMEExampleTests`), `CHANGELOG.md`, and tag `v0.1.0` pushed with CI green (45bde5d).
- **Next step:** none — swift-csv 0.1.0 is released. "Move to BITS-Freeware" is listed under Needs the Maintainer.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars) and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.
- README examples are guarded by `READMEExampleTests` so the docs cannot drift from the API.

## Needs the Maintainer

- Move to BITS-Freeware (the repository is public and MIT-licensed; the move is a maintainer action).

## Log

- 2026-12-02: M8 done (4461835 + 45bde5d). README API guide (examples guarded by `READMEExampleTests`), `CHANGELOG.md`, tag `v0.1.0` pushed with CI green. 127 tests green. All milestones complete; "Move to BITS-Freeware" listed under Needs the Maintainer.
- 2026-12-02: M8 in progress (4461835). README API guide with examples verified against the real API (11 guard tests), `CHANGELOG.md` for 0.1.0. 127 tests green. Tag `v0.1.0` next.
- Older entries moved to `docs/LOG.md`.
