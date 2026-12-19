# evm-invariant-harness

A fork-based invariant testing template for Solidity. You describe what must
always be true about a deployed contract, Foundry calls it thousands of times
with inputs a real user could send, and the run fails the moment one of those
statements stops holding.

Invariant testing is how you find the bug that no single function call shows:
the accounting drift after ten deposits and nine withdrawals, the share price
that can be pushed, the pot that pays out of another pot's escrow.

## Quick start

```bash
git clone https://github.com/bugshunter666/evm-invariant-harness
cd evm-invariant-harness
forge install            # or: git submodule update --init --recursive
forge test               # offline suite: 4 tests, 4 invariants, no network
```

The offline suite uses a mock token and a mock vault, so it runs anywhere with
no RPC and no API key. The fork suite skips itself unless you give it a target:

```bash
RPC_URL=https://... \
TARGET=0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48 \
FORK_BLOCK=21500000 \
forge test --match-contract InvariantFork -vv
```

`FORK_BLOCK` is optional, but pin it. Without a pinned block the chain head
moves under you and a run that passed cannot be repeated.

## Layout

```
src/mocks/MockToken.sol        minimal ERC20
src/mocks/MockVault.sol        share vault used by the offline example
test/harness/HandlerBase.sol   actors, pranks, bounded inputs
test/harness/InvariantBase.sol fork selection that skips instead of pretending
test/InvariantVault.t.sol      offline example: four invariants over a vault
test/InvariantFork.t.sol       fork example: generic ERC20 handler, skips without env
test/HandlerSelfCheck.t.sol    drives the handler by hand so a dead handler fails loudly
```

## The four invariants in the example

Over `MockVault`, with three actors depositing and redeeming:

1. `vaultBalanceEqualsTotalAssets`: the tokens the vault holds equal the assets
   it claims to hold. A vault reporting more than it owns is insolvent.
2. `sharesSumEqualsTotalShares`: every share belongs to someone. If
   `totalShares` exceeds the sum of holders' shares, a path is minting value
   from nothing.
3. `noActorProfits`: no actor redeems more than they deposited, tracked in
   ghost variables on the handler rather than read back from the vault. This is
   the money-conservation invariant and it is the one that catches rounding and
   share-price manipulation.
4. `vaultCoversEveryShare`: the vault can pay out every outstanding share at the
   current price.

These hold on `MockVault` by construction, which is the point: the example is a
known-good target. To see the harness catch something, make the mock pay out one
token too many in `redeem` and rerun. The third invariant fails with the exact
numbers, which is what a real finding looks like:

```
[FAIL: actor redeemed more than deposited: 1000000000000000001 > 1000000000000000000]
invariant_noActorProfits
```

## Pointing it at a real target

1. Fork the chain the contract actually runs on, at the block you care about,
   and set `TARGET` to the deployed address. Test the deployment, not the
   repository. A repository can be behind the deployment, and that gap is itself
   worth reporting.
2. Write the handler. It exposes only calls a real user or role could make, with
   every amount bounded by something real: the balance the actor holds on the
   fork, the debt the market allows, the cap the contract enforces. Give actors
   funds with `deal` (or `BALANCE_SLOT` when the token is a proxy and `deal`
   cannot find the slot).
3. Write the invariants. Start from what the protocol promises in its own docs,
   not from what the code happens to do. Then check the ones you can falsify:
   money conservation, share accounting, permissions, and totals that must equal
   the sum of their parts.

## Handler rules

- **Bound every input.** `bound(x, min, max)` where max is a live balance or a
  real limit. Unbounded inputs produce calls no user could make, and the fuzzer
  spends its budget on reverts.
- **Keep ghost accounting.** Deposit totals, value out, per actor. The contract
  does not expose what it owes each user, and an invariant that only reads the
  contract's own view of itself can only catch internal inconsistency.
- **`fail_on_revert = false`.** A handler will still produce some reverting
  calls. With reverts treated as failures, the first one ends the run and you
  learn nothing. Reverts that matter get asserted inside the handler instead.
- **`targetSelector`.** Restrict the fuzzer to the handler's own functions. Left
  open, it will call the handler's getters and burn the run.
- **Prove the handler runs.** An invariant is also evaluated before the first
  call, so "the handler did something" cannot be an invariant. Put it in
  `afterInvariant()`, which runs once at the end, and check the calls table in
  `-vv` output. A handler that never runs passes every invariant.

## Pitfalls

- An invariant that restates the code passes forever. If you can derive it from
  one function body, it is not an invariant.
- Time and price. If the bug needs a week to pass or the oracle to move, the
  handler has to `vm.warp` and the harness has to model the oracle. Otherwise
  the run never reaches the state you care about.
- Fork tests are slow. Thirty-two runs at depth 32 is about a minute against a
  public RPC. Raise `[invariant] runs` and `depth` in `foundry.toml` for CI, not
  for every iteration.
- A green run is not a clean bill of health. It says the statements you wrote
  survived the calls you allowed.

## What this does not do

- No formal proof. This is testing with a good search strategy.
- No economic modelling: no liquidations under stress, no oracle manipulation
  beyond what the handler can express.
- Not a substitute for reading the code and the deployment.

## License

MIT.
