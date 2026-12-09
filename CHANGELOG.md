# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/). The on-chain `VERSION` constant
matches the release number.

## [0.3.0] - 2026-12-09

### Breaking

- The owner is set in the constructor: `new ShortlistRegistry(owner)`. The
  public `initialize()` function, which anyone could front-run, is gone.
- `admin` is renamed `owner`; `Unauthorized()` is renamed `NotOwner()`.
- `shortlist()` / `unshortlist()` are renamed `add()` / `remove()`. The
  `Shortlisted` / `Unshortlisted` events keep their names.

### Added

- Enumeration: `shortlistedCount()`, `getShortlisted()`, `shortlistedAt()`,
  `getShortlistedPage()`.
- Batch writes: `addMany()` and `removeMany()` (all-or-nothing, at most
  `MAX_BATCH_SIZE` = 100 addresses).
- Size cap: `MAX_SHORTLIST_SIZE` = 10,000 (`ShortlistFull()`).
- Two-step ownership: `transferOwnership()`, `acceptOwnership()`,
  `cancelOwnershipTransfer()`, `pendingOwner()` and matching events.
- `VERSION` constant.
- `ZeroAddress()`, `NotPendingOwner()`, `IndexOutOfBounds()`, `EmptyBatch()`,
  `BatchTooLarge()` errors.
- Unit, fuzz, invariant and deploy-script tests (100% line and branch coverage
  of `src/`).
- Committed ABI at `abi/ShortlistRegistry.json` and `export-abi.sh --check`.
- `foundry.toml`, forge-std submodule, `slither.config.json`, `.env.example`,
  ADR 0002.

### Fixed

- The contract source lived in `src/lib.rs` and was never compiled.
- The deploy script did not compile and broke with `--account` signers.
- The invariant suite reverted on every call, so it checked nothing.
- CI: release job did not check out submodules; coverage parsed the wrong
  column; `forge doc --build` no longer exists.

### Removed

- `test/registry_test.rs`, a Soroban test for a crate that does not exist here.
- The placeholder `.gas-snapshot` entries.

## [0.2.0]

- Initial standalone import of `ShortlistRegistry` from the monorepo.
