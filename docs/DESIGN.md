# Design Document and Threat Model

## 1. Purpose

This document describes the intended behavior, storage layout, trust assumptions, and known risks of the optional on-chain contract that ships with this project. It is written so that a reviewer can understand what the contract is for — and, just as importantly, what it is *not* for — without reading the code first.

The contract is **optional** and is **not yet wired into the application**. Nothing in the app currently depends on it. It exists as a standalone, self-contained component that may be integrated in the future. Until that integration happens, treat it as experimental.

At a high level, the contract provides a small, auditable piece of on-chain bookkeeping. It records state that callers choose to publish, and exposes read access to that state. It is deliberately minimal: it holds no value, performs no transfers, and makes no external calls.

## 2. Non-Goals (What the Contract Does Not Do)

These are explicit, load-bearing exclusions. If a future change appears to violate any of them, that change requires a new design review.

- **It does not manage or send funds.** The contract holds no balance, has no payable entry points, and contains no transfer, call, or value-moving logic. It cannot custody, escrow, forward, or disburse tokens or native currency.
- **It does not act as a wallet, vault, or treasury.** There is no withdrawal path because there is nothing to withdraw.
- **It does not perform external calls.** It does not invoke other contracts, oracles, or off-chain services.
- **It does not enforce access control beyond what is documented in Section 4.** It is not an authorization or identity system.
- **It does not provide privacy.** All stored data is public on-chain by construction.
- **It does not guarantee availability or liveness.** It is a passive contract; it does not schedule, trigger, or guarantee any execution.
- **It does not upgrade itself.** There is no proxy or upgrade mechanism unless explicitly noted in the deployment notes.

## 3. Storage Layout

The contract keeps a small, flat set of storage entries:

| Entry | Type | Written by | Read by | Notes |
|-------|------|-----------|---------|-------|
| `owner` | `address` | constructor, `acceptOwnership` | anyone | Never zero. See ADR 0002. |
| `pendingOwner` | `address` | `transferOwnership`, `cancelOwnershipTransfer`, `acceptOwnership` | anyone | Zero when no transfer is pending. |
| `isShortlisted` | `mapping(address => bool)` | `add*` / `remove*` | anyone | Membership flag. |
| `_shortlisted` | `address[]` | `add*` / `remove*` | `getShortlisted`, `getShortlistedPage`, `shortlistedAt` | Enumerable list; order is not stable across removals. |
| `_positionOf` | `mapping(address => uint256)` | `add*` / `remove*` | contract | 1-based index into `_shortlisted`; 0 means absent. |

Constants: `VERSION`, `MAX_BATCH_SIZE` (100), `MAX_SHORTLIST_SIZE` (10,000).

Design constraints on storage:

- **Bounded.** The shortlist holds at most `MAX_SHORTLIST_SIZE` entries and batch
  calls accept at most `MAX_BATCH_SIZE` addresses, so no state-changing call
  iterates over an unbounded collection. Removal is O(1) (swap-and-pop).
- **No value-bearing fields.** No field represents a balance, claim, or redeemable amount.
- **Explicit errors instead of silent no-ops.** Adding an existing member reverts
  with `AlreadyShortlisted`; removing a non-member reverts with `NotShortlisted`.
- **Explicit initialization.** The owner is set exactly once, in the constructor.

## 4. Trust Assumptions

The contract's security properties depend on the following assumptions. Reviewers should evaluate whether these hold for their intended deployment.

1. **The owner key is trusted to curate the shortlist.** The owner can add and remove addresses and hand ownership to another address. The owner *cannot* move funds (there are none), and every change is visible through events.
2. **The owner is trusted to submit truthful data.** The contract records what the owner submits. It does not validate the real-world truth of that data. Consumers must decide how much they trust each writer.
3. **The underlying chain is live and censorship-resistant enough for the use case.** The contract inherits the liveness and finality assumptions of its host chain.
4. **Callers verify what they read.** On-chain data is public and can be stale relative to off-chain reality. Consumers are responsible for checking freshness where it matters.
5. **Deployment parameters are correct.** The deployer is trusted to initialize the contract with the intended admin and configuration. A misconfigured deployment is out of scope for the contract's own guarantees.

## 5. Known Risks and Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| Owner key compromise | Attacker can rewrite the shortlist or take ownership | Deploy with a multisig owner (`REGISTRY_OWNER`); two-step transfer means a takeover needs the new key to accept; monitor `OwnershipTransfer*` events |
| Malicious or erroneous owner action | Incorrect shortlist is published | `Shortlisted`/`Unshortlisted` events on every change for off-chain auditing; consumers cross-check critical data |
| Stale data consumed as current | Downstream decisions based on outdated records | Document freshness expectations; include timestamps or versioning in records where needed; consumers validate recency |
| Unbounded growth / gas griefing | Rising costs or DoS on writes | Bounded storage design; no unbounded iteration; per-key overwrite semantics |
| Initialization race | Unexpected owner | Owner is set in the constructor; there is no `initialize` function to front-run |
| Public visibility of stored data | Unintended disclosure | Treat all stored data as public; never store secrets or personal data on-chain |
| Contract left unwired / abandoned | Confusion about whether it is in use | This document and README state clearly that the contract is optional and not yet integrated |
| Dependency or compiler bugs | Unexpected behavior | Pin compiler and dependency versions; run static analysis and tests in CI; keep the contract minimal to reduce attack surface |

## 6. Status and Integration

- **Status:** Optional, experimental, not wired into the application.
- **Integration:** Any future integration must (a) preserve the non-goals in Section 2, (b) update this document, and (c) pass a fresh security review.

## 7. Related Documents

- `README.md` — project overview and pointers to this document.
- `SECURITY.md` — how to report vulnerabilities and the project's security policy.
- `docs/adr/0002-access-control.md` — access control decision.

---

*This document is a living artifact. Changes to the contract's behavior, storage, or trust model must be reflected here before merge.*