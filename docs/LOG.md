# Log

Older entries from `STATUS.md`, moved to keep that file short. Newest first.

- 2026-12-04: Audit verification: strict UTF-8 in every reader, absolute streaming byte offsets, decoder no longer traps on out-of-range integers or short lenient rows, strict `Decimal`, Unix-epoch `.unixTimestamp`, U+FEFF dialects rejected; seeded property, differential, and fuzz tests. 166 tests green.
- 2026-12-04: Audit fixes: streaming row limit, writer quotes BOM and trim edge cases, strict UTF-8 in the decoder, opt-in formula sanitiser, throwing `onRow`, `Sendable`, 5.10 CI job. 145 tests green.
- 2026-12-03: Point the CHANGELOG release link at BITS-Freeware/swift-csv; the move is done.
- 2026-12-02: M8 done (4461835 + 45bde5d). README API guide (examples guarded by `READMEExampleTests`), `CHANGELOG.md`, and tag `v0.1.0` pushed with CI green. 127 tests green. All milestones complete; "Move to BITS-Freeware" listed under Needs the Maintainer.
- 2026-12-02: M8 in progress (4461835). README API guide with examples verified against the real API (11 guard tests), `CHANGELOG.md` for 0.1.0. 127 tests green. Tag `v0.1.0` next.
- 2026-12-02: M6 done (0de9de8 + 5a017db), CI green. Codable support for flat types; 116 tests green incl. strict round-trip. M7 (Performance) next.
- 2026-12-02: M5 done (f9ef453), CI green. 200 MB streaming read peaks at 23.5 MB on Linux (under the 32 MB gate); recorded in `docs/PERF.md`. M6 (Codable) next.
- 2026-12-02: M5 streaming reader + convenience entry points; every-byte-boundary test; 93 tests green. Memory gate wired for Linux (decision 0006); `scripts/check.sh long` + CI long mode; `docs/PERF.md` created.
- 2026-12-02: M4 pushed (604d6fc), CI green; `CSV.write` (quote-when-needed / always, doubled quotes, record end after every row), round-trip 1,000 seeded tables × 5 dialects, bare-CR semantics, decision 0005, 78 tests green.
- 2026-12-02: M3 done locally; `parseTable`/`HeaderMode`/`Row`/`Table`, duplicate+empty header handling, decision 0004, 66 tests green.
- 2026-12-02: M2 pushed (bb51d9d); also untracked the `.build/` artifacts that were committed by mistake in M1 (64801aa, no history rewrite). 44 tests green locally.
- 2026-12-02: M1 pushed; strict reader + RFC 4180 §2 tests, 23 tests green locally.
- 2026-12-02: M0 pushed (4af57fc); CI green on ubuntu-latest and macos-latest. M0 done.
- 2026-12-02: repository set up with README, AGENTS, ROADMAP and STATUS.
