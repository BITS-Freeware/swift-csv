# Status

- **Current milestone:** none open. M0 to M8 are done, and 0.1.0 is released.
- **Last done:** a full review for 0.2.0 (see Unreleased in `CHANGELOG.md`). The
  lenient reader agrees with Python's `csv` module on 60,000 random inputs.
- **Next step:** release 0.2.0.
- **Blocked on:** nothing.

## Notes

- `CSV.parse` is strict by default; errors carry line, column (scalars), and byte offset.
- Vendored suite is flattened (NAME.csv next to NAME.json) because SwiftPM flattens nested resource dirs.
- `location_coordinates.json` is a single object, not an array; the harness handles both shapes.
- Decision 0001: bare CR and a leading BOM are strict errors. Decision 0002: `location_coordinates.csv` is a lenient-mode case. Decision 0003: lenient reuses the strict parser with a flag; the upstream CSV/JSON phone-number mismatch is documented, not edited.
- The vendored `location_coordinates.csv` phone number (`2095257564`) disagrees with its own JSON (`1234567890`) — an upstream data inconsistency, verified against max-mapper/csv-spectrum.
- README examples are guarded by `READMEExampleTests` so the docs cannot drift from the API.

## Needs the Maintainer

- Release 0.2.0: approve the version, then tag the commit on `main`. Files that
  0.1.0 wrote from types with renamed coding keys have empty columns; say so in
  the release notes.
- Changes left for a decision: an option to allow duplicate header names,
  support for lists in a field, and Swift 6 language mode.

## Log

- 2026-12-23: review for 0.2.0: columns from coding keys, single-value types,
  one reader over bytes, and CI with a pinned action (194 tests). Older entries
  are in `docs/LOG.md`.
