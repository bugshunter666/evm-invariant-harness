# evm-invariant-harness

[![test](https://github.com/bugshunter666/evm-invariant-harness/actions/workflows/test.yml/badge.svg)](https://github.com/bugshunter666/evm-invariant-harness/actions/workflows/test.yml)

A small lab for finding the bugs that no single function call shows: the
accounting drift after ten deposits and nine withdrawals, the share price that
can be pushed, the pot that pays out of another pot's escrow.

You state what must always be true. Foundry calls your handler thousands of
times with inputs a real user could send. The run fails the moment one of those
statements stops holding.

The repo is built so that a stranger can copy a handler, point it at their own
contract, and have a working invariant suite the same afternoon. Everything it
ships with runs offline: no RPC, no API key, no fork.

## Quick start

```bash
git clone https://github.com/bugshunter666/evm-invariant-harness
cd evm-invariant-harness
forge test            # offline suite: 22 tests, 4 invariants, no network
```

The fork suite skips itself unless you give it a target:

```bash
RPC_URL=https://... \
TARGET=0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48 \
FORK_BLOCK=21500000 \
forge test --match-contract InvariantFork -vv
```

`FORK_BLOCK` is optional, but pin it. Without a pinned block the chain head moves
under you and a run that passed cannot be repeated.

## Proofs, not just fuzzing

A fuzzer is evidence: it can only fail on the inputs it tried. The same handler
arithmetic can be proved for every input instead. `test/symbolic/HarnessBounded.t.sol`
runs under [Halmos](https://github.com/a16z/halmos), which treats the arguments as
symbols and asks whether any value breaks the assertion:

```bash
halmos --contract HarnessBounded
```

```
[PASS] check_boundedAmountIsZeroOnlyWhenNothingIsAvailable(uint256) (paths: 1, time: 0.04s)
[PASS] check_boundedAmountStaysInsideTheRange(uint256,uint256) (paths: 19, time: 0.33s)
Symbolic test result: 2 passed; 0 failed; time: 0.48s
```

That run is from 20 December 2026, Halmos 0.1.13, and it is the whole run. It
proves the two properties a handler depends on: with nothing available the
bounded amount is zero, and otherwise it is never zero and never above what is
available.

The same command runs in CI on every push, in `.github/workflows/proofs.yml`, so
a change that breaks one of those properties fails the build rather than waiting
for someone to remember to run Halmos. Two commands to reproduce everything here:

```bash
forge test                 # the fuzz and unit suites, offline
halmos --contract HarnessBounded   # the two proofs, every input
```

**What is not proved.** `test/symbolic/VaultSymbolic.t.sol` states the vault
round-trip claim, and Halmos does not finish it: the expression multiplies and
divides the same symbolic value, and the solver times out even when the input is
narrowed to 16 bits. It is kept in the repository with this note rather than
deleted, because "the solver could not do it" is a result worth recording, and
the fuzz suite is what covers that claim today. The bounded proofs above are
small on purpose: a proof you can reproduce in half a second is worth more than
a claim nobody can re-run.

## The method, in five steps

1. **Name the money.** Before reading code, write down what value the contract
   holds, who can move it, and what stops them. An invariant that does not
   mention value is a linter, not a test.
2. **Write the handler.** The handler is the only contract the fuzzer may call.
   Every function in it must be something a real user could do: bounded amounts,
   funded actors, no calls a live system would reject for an unrelated reason.
3. **Keep a ghost ledger.** Record every inflow and outflow as it happens, in
   the handler, because the contract's own totals are exactly what you are
   testing. Invariants then compare what happened with what the contract claims.
4. **State the invariants** against the ghost ledger and the token balances, not
   only against the contract's view of itself.
5. **Prove the suite can fail.** Run the same invariants against a deliberately
   broken copy. If they still pass, the suite is decoration. This repo ships
   that proof in `test/Falsifiability.t.sol`.

## Layout

```
src/harness/Actors.sol         a fixed cast of funded actors, and useActor
src/harness/GhostLedger.sol    per-actor and total inflow/outflow accounting
src/harness/HandlerBase.sol    Actors + GhostLedger + bounded amounts + selector targeting
src/harness/InvariantBase.sol  fork selection that skips instead of pretending,
                               plus assertCovers / assertSumEquals / assertConserved
src/mocks/MockToken.sol        minimal ERC20
src/mocks/MockVault.sol        share vault, rounds in its own favour
src/mocks/MockVaultBuggy.sol   the same vault missing one bookkeeping line
test/InvariantVault.t.sol      the worked example: handler, ghosts, four invariants
test/Falsifiability.t.sol      the same invariants catching the broken vault
test/HandlerSelfCheck.t.sol    proof the handler actually does something
test/InvariantFork.t.sol       generic ERC20 handler against a real deployment
```

`test/harness/HandlerBase.sol` and `test/harness/InvariantBase.sol` still exist
and re-export the `src/harness` contracts, so older links keep working.

## Writing a handler

```solidity
contract VaultHandler is HandlerBase {
    MockVault public immutable vault;
    MockToken public immutable token;

    constructor(MockVault vault_, MockToken token_) {
        vault = vault_;
        token = token_;
        _addActors(3);
    }

    function deposit(uint256 actorSeed, uint256 amount) external useActor(actorSeed) {
        uint256 balance = token.balanceOf(currentActor);
        amount = _boundAmount(amount, balance);
        if (amount == 0) return;              // nothing to spend, not a failure
        token.approve(address(vault), amount);
        uint256 shares = vault.deposit(amount);
        _recordIn(currentActor, amount);      // ghost accounting, same call
        assertGt(shares, 0);                  // the handler's own postcondition
    }
}
```

Three rules that matter more than they look:

- **Bound to what the actor actually has.** A fuzzer that spends its budget on
  `transferFrom` reverts explores nothing. `_boundAmount` returns 0 instead of
  reverting, so the call is a cheap no-op.
- **Record the ghost in the same call as the action.** If a path can move value
  without passing through the ledger, every invariant that uses the ledger is
  blind to that path.
- **Target selectors, not the whole contract.** `_targetSelectors` keeps the
  call budget on functions that change state instead of view helpers.

## The worked example

`test/InvariantVault.t.sol` points the harness at a share vault and asserts four
things:

| invariant | what it catches |
|---|---|
| `invariant_vaultBalanceEqualsTotalAssets` | the vault reporting assets it does not hold |
| `invariant_sharesSumEqualsTotalShares` | shares minted outside the accounting |
| `invariant_noActorProfits` | anyone redeeming more than they put in |
| `invariant_vaultCoversEveryShare` | a share price pushed above what the vault can pay |

## Proof that it can fail

`test/Falsifiability.t.sol` runs one deposit and one redeem against two vaults
that differ by a single line: `MockVaultBuggy` never reduces `totalAssets` when
it pays out. The correct vault keeps its books equal to its balance. The broken
one ends the round trip holding zero tokens while still reporting `1e18` in
assets, and the solvency invariant catches exactly that.

This is the part to copy into your own suite. An invariant run that has never
failed tells you nothing; one that fails on a known-broken copy and passes on the
correct one is evidence.

## What it does not do

- It does not prove correctness. It finds counterexamples to the statements you
  wrote, and only those. An invariant nobody wrote is a bug nobody found.
- The handler decides what is reachable. If a path cannot be expressed as a
  handler function, the fuzzer will never take it.
- Fork tests depend on a third-party RPC and a block that must be pinned. A run
  against a moving head is not reproducible.
- It ships no target contracts beyond the mocks. Point it at your own.
- `fail_on_revert = false` in `foundry.toml`: reverts are the fuzzer's way of
  learning bounds. If your handler reverts on ordinary input, that is a handler
  bug, not a finding.

## License

MIT
