# ADR 0002: Single Owner with Two-Step Ownership Transfer

- **Status:** Accepted
- **Date:** 2026-12-09
- **Deciders:** Engineering team
- **Related:** ADR 0001 (immutable design), `docs/DESIGN.md` §4

## Context

`ShortlistRegistry` previously exposed a public `initialize(address)` function.
Anyone could call it before the deployer did and take control of the registry
(an initialization front-run). It also had a single `admin` with no way to hand
the role over, so losing or rotating the key meant redeploying.

We need a model that:

- cannot be front-run at deployment,
- lets the operator move control to a multisig or rotate keys,
- cannot accidentally strand the contract with an unusable owner,
- stays minimal, in line with ADR 0001.

## Options considered

1. **Single owner, one-step transfer.** Simple, but a mistyped address
   permanently locks the registry.
2. **Single owner, two-step transfer** (nominate, then accept). One extra
   transaction; the nominee proves it controls the address before taking over.
3. **Role-based access control** (separate writer and admin roles). More
   flexible, but adds storage, events and audit surface that the current
   use case (one operator publishing a shortlist) does not need.

## Decision

Use **option 2**.

- The owner is set in the **constructor** and must be non-zero. There is no
  `initialize` function, so there is nothing to front-run.
- `transferOwnership(newOwner)` records a `pendingOwner` and emits
  `OwnershipTransferStarted`. Calling it again replaces the nominee.
- `acceptOwnership()` can only be called by `pendingOwner`; it moves ownership
  and emits `OwnershipTransferred`.
- `cancelOwnershipTransfer()` lets the owner withdraw a nomination.
- There is **no renounce function**. A registry without an owner could never be
  corrected, and an immutable contract cannot be fixed in place.

## Consequences

- Moving control takes two transactions from two different keys.
- Integrators should watch `OwnershipTransferStarted` and
  `OwnershipTransferred` to track who controls a deployment.
- If a separate writer role is needed later, it will be added in a new
  contract version with its own ADR (see ADR 0001 on migrations).
