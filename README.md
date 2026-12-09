# DependencyLens Contract

[![CI](https://github.com/stellar-dependencies/stellar-dependencies-contract/actions/workflows/ci.yml/badge.svg)](https://github.com/stellar-dependencies/stellar-dependencies-contract/actions/workflows/ci.yml)
[![Coverage](https://github.com/stellar-dependencies/stellar-dependencies-contract/actions/workflows/coverage.yml/badge.svg)](https://github.com/stellar-dependencies/stellar-dependencies-contract/actions/workflows/coverage.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

`ShortlistRegistry` is an optional Solidity contract for DependencyLens. It stores a
public, owner-curated shortlist of addresses on-chain and emits an event for every
change, so the backend and frontend can read or index it.

- **Version:** 0.3.0 (also exposed on-chain as `VERSION`). See [`CHANGELOG.md`](CHANGELOG.md).
- **Status:** standalone, not yet wired into the app, **not audited**.
- **Funds:** none. The contract has no payable functions, makes no external calls and
  rejects ether.
- Independent of Drips; no affiliation or funding guarantee.

This repository is one of three:

- **stellar-dependencies-contract** (this repo): Solidity contract
- **stellar-dependencies-backend**: API and GitHub/npm scanner
- **stellar-dependencies-frontend**: web UI

## Contents

- [Quick start](#quick-start)
- [Contract interface](#contract-interface)
- [Access control model](#access-control-model)
- [Errors](#errors)
- [Limits](#limits)
- [Registry invariants](#registry-invariants)
- [Testing](#testing)
- [Compiler and EVM version pinning](#compiler-and-evm-version-pinning)
- [Formatting, linting and docs](#formatting-linting-and-docs)
- [ABI export](#abi-export)
- [Deploy to a testnet](#deploy-to-a-testnet)
- [Project structure](#project-structure)
- [Documentation](#documentation)

## Quick start

Requires [Foundry](https://book.getfoundry.sh/) and `jq` (for ABI export).

```sh
git clone --recurse-submodules https://github.com/stellar-dependencies/stellar-dependencies-contract
cd stellar-dependencies-contract
forge build
forge test
```

Already cloned without submodules? Run `git submodule update --init --recursive` to fetch
`lib/forge-std`.

## Contract interface

Source: [`src/ShortlistRegistry.sol`](src/ShortlistRegistry.sol). Every external function,
event and error has NatSpec.

### Writes (owner only)

| Function | Description | Emits |
| --- | --- | --- |
| `add(address account)` | Add one address. | `Shortlisted(account, caller)` |
| `remove(address account)` | Remove one address. | `Unshortlisted(account, caller)` |
| `addMany(address[] accounts)` | Add 1 to 100 addresses. All-or-nothing. | `Shortlisted` per address |
| `removeMany(address[] accounts)` | Remove 1 to 100 addresses. All-or-nothing. | `Unshortlisted` per address |
| `transferOwnership(address newOwner)` | Nominate a new owner. | `OwnershipTransferStarted` |
| `cancelOwnershipTransfer()` | Withdraw the nomination. | `OwnershipTransferCancelled` |

### Ownership handover (pending owner only)

| Function | Description | Emits |
| --- | --- | --- |
| `acceptOwnership()` | Complete a transfer started by the owner. | `OwnershipTransferred` |

### Reads (anyone)

| Function | Returns |
| --- | --- |
| `owner()` / `pendingOwner()` | Current owner / nominated owner (zero if none). |
| `isShortlisted(address)` | Whether the address is on the shortlist. |
| `shortlistedCount()` | Number of shortlisted addresses. |
| `shortlistedAt(uint256 index)` | Address at `index`. Reverts if out of range. |
| `getShortlisted()` | The whole list. Use pagination for large lists. |
| `getShortlistedPage(uint256 offset, uint256 limit)` | Up to `limit` addresses starting at `offset`; empty past the end. |
| `VERSION`, `MAX_BATCH_SIZE`, `MAX_SHORTLIST_SIZE` | Constants. |

> **Ordering:** removal uses swap-and-pop, so the last entry moves into the removed slot.
> Do not rely on list order; key off-chain state by address.

### Example (cast)

```sh
# Read
cast call $REGISTRY "isShortlisted(address)(bool)" 0xAbc... --rpc-url $RPC_URL
cast call $REGISTRY "getShortlistedPage(uint256,uint256)(address[])" 0 50 --rpc-url $RPC_URL

# Write (owner)
cast send $REGISTRY "addMany(address[])" "[0xAbc...,0xDef...]" --account deployer --rpc-url $RPC_URL
```

## Access control model

A single owner, set in the constructor, with a two-step transfer. The rationale is in
[`docs/adr/0002-access-control.md`](docs/adr/0002-access-control.md).

| Role | How assigned | Permissions |
| --- | --- | --- |
| **Owner** | Constructor argument; later via `acceptOwnership` | All writes, start or cancel an ownership transfer |
| **Pending owner** | Nominated by `transferOwnership` | `acceptOwnership` only |
| **Anyone** | N/A | Read-only |

- There is no `initialize` function, so deployment cannot be front-run.
- The owner can never be the zero address, and there is no renounce function.
- Unauthorized callers are rejected with `NotOwner()` or `NotPendingOwner()` before any state
  changes. Tests cover every privileged function.

## Errors

The contract uses custom errors only:

| Error | When |
| --- | --- |
| `NotOwner()` | Caller is not the owner. |
| `NotPendingOwner()` | Caller of `acceptOwnership` is not the nominee. |
| `ZeroAddress()` | Zero address passed as owner, nominee or shortlist entry. |
| `AlreadyShortlisted()` | Adding an address that is already listed (also a repeat within a batch). |
| `NotShortlisted()` | Removing an address that is not listed. |
| `ShortlistFull()` | The add would exceed `MAX_SHORTLIST_SIZE`. |
| `EmptyBatch()` | `addMany`/`removeMany` called with an empty array. |
| `BatchTooLarge(size, max)` | Batch longer than `MAX_BATCH_SIZE`. |
| `IndexOutOfBounds(index, length)` | `shortlistedAt` index past the end. |

## Limits

| Constant | Value | Why |
| --- | --- | --- |
| `MAX_BATCH_SIZE` | 100 | Keeps a batch well inside block gas limits. |
| `MAX_SHORTLIST_SIZE` | 10,000 | Keeps enumeration and full-list reads bounded (see `docs/DESIGN.md`). |

## Registry invariants

`test/ShortlistRegistry.invariants.t.sol` drives the registry through random sequences of
adds, removes and ownership transfers and checks after every call that:

1. **Membership is consistent:** `isShortlisted` matches the handler's model for every actor.
2. **No duplicates:** the enumerable list has no repeats and its length equals `shortlistedCount()`.
3. **Owner integrity:** the owner is never zero, only changes through `transferOwnership` +
   `acceptOwnership`, and no stale `pendingOwner` is left behind.
4. **Removal is final:** a removed address stays off the list until it is added again.
5. **No duplicate adds:** adding a listed address reverts instead of creating a second entry.
6. **Bounded growth:** `count == successful adds - successful removes` and never exceeds the cap.
7. **Index consistency:** every enumerated slot holds a live member.

Invariant runs use `fail_on_revert = true`, so a handler that stops making progress fails
the suite.

```sh
forge test --match-path test/ShortlistRegistry.invariants.t.sol
```

## Testing

| Suite | What it covers |
| --- | --- |
| `test/ShortlistRegistry.t.sol` | Unit and fuzz tests: every function, event, revert path and limit. |
| `test/ShortlistRegistry.invariants.t.sol` | Stateful invariant tests (above). |
| `test/Deploy.t.sol` | The deploy script, including the `REGISTRY_OWNER` override. |

```sh
forge test                       # everything
forge test --match-test Ownership -vvv
forge coverage --no-match-coverage "^(test|script)/"
```

`src/ShortlistRegistry.sol` has 100% line, statement, branch and function coverage. CI fails if
line coverage drops below 80% (see `MIN_COVERAGE` in `.github/workflows/coverage.yml`).

Gas usage is tracked in `.gas-snapshot`. CI checks it with:

```sh
forge snapshot --check --no-match-path "test/*.invariants.t.sol" --no-match-test "^testFuzz_"
```

Run the same command without `--check` to update it after an intended gas change.

## Compiler and EVM version pinning

Build settings are pinned in `foundry.toml` so that every contributor, CI run, and
downstream consumer compiles the exact same bytecode. The reasoning behind the pins is
recorded here so the choices are not lost.

### Pinned values

- **`solc`**: `0.8.24`
- **`evm_version`**: `paris`
- **`optimizer`**: enabled, `runs = 200`
- **`via_ir`**: disabled

These values are the source of truth in `foundry.toml`. If the file and this section
ever disagree, `foundry.toml` wins and this section must be updated.

### Why `solc 0.8.24`

- **Feature requirements**: the contract relies on Solidity 0.8.x checked arithmetic and
  custom errors, which are only available from 0.8.4 onward. 0.8.24 is a recent, stable
  release in that line.
- **Security fixes**: 0.8.24 includes the compiler fixes accumulated through the 0.8.x
  series (notably the fixes for the via-IR codegen and optimizer bugs disclosed in earlier
  0.8.x releases). Pinning a single recent version avoids silently picking up an older,
  affected compiler.
- **Reproducibility**: a fixed version means the compiler binary is deterministic across
  machines; combined with the pinned optimizer settings, `forge build` produces identical
  bytecode everywhere.

### Why `evm_version = paris`

- **Target chain compatibility**: `paris` is the merge-era EVM. It is supported by every
  current mainnet, L2, and testnet that DependencyLens might deploy to, including chains
  that have not yet enabled the `shanghai`/`cancun` opcodes (`PUSH0`, transient storage,
  `MCOPY`). Targeting `paris` keeps the deployed bytecode portable.
- **No required newer opcodes**: the contract does not need `PUSH0` or any post-merge
  opcode, so there is no benefit to raising the target and a real portability cost.
- **Security fixes**: the `paris` target avoids the `PUSH0`-related incompatibilities that
  bit projects deploying `shanghai`-compiled bytecode to chains without `PUSH0` support.

Raising `evm_version` is a deliberate change: it must be justified by a concrete need and
confirmed against every target chain's supported opcode set.

### Reproducing a build

1. Install the Foundry version used by this repo. The toolchain is pinned via
   `foundry.toml`; install a matching release from
   [Foundry releases](https://github.com/foundry-rs/foundry/releases). Check the installed
   version with:

   ```sh
   forge --version
   ```

2. From the repository root, build:

   ```sh
   forge build
   ```

3. Expected output: `forge build` compiles `src/` and `test/` and writes artifacts to
   `out/`. A successful run prints a `Compiler run successful!` line and exits `0`. The
   compiled `ShortlistRegistry` artifact is written to
   `out/ShortlistRegistry.sol/ShortlistRegistry.json`.

4. To confirm reproducibility, compare the `bytecode.object` field in that artifact
   against a build from a clean checkout on another machine. Identical inputs (same
   `foundry.toml`, same sources, same Foundry/solc versions) must yield identical
   bytecode.

`forge build` uses the pinned compiler automatically; Foundry downloads solc 0.8.24 on first
use.

## Formatting, linting and docs

CI runs each of these and fails on any finding:

```sh
forge fmt --check   # formatting (config in foundry.toml [fmt])
forge lint          # static lints (config in foundry.toml [lint])
forge doc           # NatSpec docs build
```

[Slither](https://github.com/crytic/slither) can be run locally with the committed config:

```sh
slither . --config-file slither.config.json
```

Accepted findings are listed in [`SECURITY.md`](SECURITY.md).

## ABI export

`abi/ShortlistRegistry.json` is the stable, versioned interface used by the backend and
frontend. Use it instead of reading `out/` artifacts.

```sh
./scripts/export-abi.sh          # rebuild and write abi/ShortlistRegistry.json
./scripts/export-abi.sh --check  # fail if the committed ABI is stale (CI runs this)
```

Commit the regenerated ABI with any interface change. Each GitHub release attaches it as a
release asset after re-running the tests.

## Deploy to a testnet

The deployment script lives at `script/Deploy.s.sol`. It reads the deployer credentials from your environment or a Foundry keystore account, never from a committed file. See [`.env.example`](.env.example) for the variables it understands.

> **Never commit private keys.** `.gitignore` already excludes `.env` files, so keep any local secrets in `.env` (or your shell) and out of version control.

### 1. Provide credentials

Pick **one** of the following approaches.

**Option A — environment variable**

```sh
export PRIVATE_KEY=0x<your-testnet-private-key>
```

**Option B — Foundry keystore (recommended)**

Import the key into an encrypted keystore once, then reference it by name:

```sh
cast wallet import deployer --interactive
```

This stores the key encrypted on disk; you will be prompted for the password when deploying.

### 2. Choose the owner (optional)

By default the deployer becomes the owner. To make a multisig the owner from the start:

```sh
export REGISTRY_OWNER=0x<multisig-address>
```

### 3. Run the deployment

With the environment variable:

```sh
forge script script/Deploy.s.sol \
  --rpc-url <TESTNET_RPC_URL> \
  --broadcast
```

With a keystore account, add `--account`:

```sh
forge script script/Deploy.s.sol \
  --rpc-url <TESTNET_RPC_URL> \
  --account deployer \
  --broadcast
```

### 4. (Optional) Verify the contract

If the target network has a block explorer, add `--verify` and supply the explorer API key:

```sh
forge script script/Deploy.s.sol \
  --rpc-url <TESTNET_RPC_URL> \
  --account deployer \
  --broadcast \
  --verify \
  --etherscan-api-key <EXPLORER_API_KEY>
```

### 5. Confirm the deployment

The script prints the deployed `ShortlistRegistry` address, its owner and `VERSION`. Confirm them on the testnet explorer before wiring the address into the backend or frontend:

```sh
cast call $REGISTRY "owner()(address)" --rpc-url $RPC_URL
cast call $REGISTRY "VERSION()(string)" --rpc-url $RPC_URL
```

The contract is immutable ([ADR 0001](docs/adr/0001-immutable-vs-upgradeable.md)). A new
version means a new deployment and an explicit migration of the shortlist (for example, read
it with `getShortlistedPage` and replay it with `addMany`).

## Project structure

```
src/ShortlistRegistry.sol                  contract
test/ShortlistRegistry.t.sol               unit and fuzz tests
test/ShortlistRegistry.invariants.t.sol    invariant tests
test/Deploy.t.sol                          deploy script tests
script/Deploy.s.sol                        deployment script
scripts/export-abi.sh                      ABI export / check
abi/ShortlistRegistry.json                 committed ABI
lib/forge-std                              forge-std (git submodule)
docs/                                      design, integration, audit checklist
docs/adr/                                  architecture decision records
foundry.toml                               pinned compiler, fuzz, fmt and lint settings
slither.config.json                        Slither configuration
.gas-snapshot                              gas baseline checked in CI
```

## Documentation

- [Design and threat model](docs/DESIGN.md): purpose, storage layout, trust assumptions,
  non-goals (it does not manage or send funds) and known risks.
- [Integration design](docs/INTEGRATION_DESIGN.md): how a shortlist could flow from the
  frontend to the registry, trust boundaries, who pays gas, and the options considered.
- [Audit checklist](docs/AUDIT_CHECKLIST.md): what must be true before an audit, plus the
  known limitations log.
- [ADR 0001](docs/adr/0001-immutable-vs-upgradeable.md): immutable rather than upgradeable.
- [ADR 0002](docs/adr/0002-access-control.md): single owner with two-step transfer.
- [Security policy](SECURITY.md) and [contributing guide](CONTRIBUTING.md).

## License

[MIT](LICENSE)
