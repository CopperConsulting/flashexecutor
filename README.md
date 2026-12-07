# FlashExecutor — Flash-Loan Arbitrage + Liquidation Executor

A Solidity portfolio product by **Copper Consulting Agency** (Baton Rouge, LA).

One on-chain executor contract for flash-loan powered arbitrage **and**
Aave V3 liquidations. The off-chain keeper (not included here — it is a
separate TypeScript service) finds opportunities, builds the calldata, and
calls `execute()`. All value movement happens atomically inside the flash-loan
callback, so a failed opportunity reverts the whole transaction and the only
cost is gas. An on-chain minimum-profit check runs before repayment.

## What it does

- **Arbitrage** — multi-hop swap paths across Uniswap V2-style routers,
  Uniswap V3 (`exactInput`), and Aerodrome/Velodrome-style routers.
  Swap legs chain automatically: each leg swaps the contract's full balance
  of its input token.
- **Liquidations** — repays part of an Aave V3 borrower's debt at a discount
  via `liquidationCall`, then sells the seized collateral back into the debt
  asset to repay the flash loan. The executor approves the lending pool
  before the call (Aave pulls the debt asset via `transferFrom` — without
  that approval every liquidation reverts; see the regression test below).
- **Flash-loan providers** — Balancer V2 Vault (0% fee) when it holds enough
  of the asset, otherwise Aave V3 `flashLoanSimple` (0.05% premium).
- **Safety controls** — `onlyOwner` execution, pausable, reentrancy guard,
  on-chain minimum-profit check (`InsufficientProfit` reverts unprofitable
  operations), owner-only token/ETH rescue functions.

## Layout

```
src/FlashExecutor.sol              # the executor contract
test/FlashExecutor.t.sol           # fork tests (Arbitrum)
test/LiquidationRegression.t.sol   # mock-based regression test, no fork needed
script/Deploy.s.sol                # deployment (resolves Aave Pool from the provider)
script/fork-test.sh                # convenience runner for build + fork tests
foundry.toml                       # Foundry config (solc 0.8.24, optimizer on)
Dockerfile                         # container image (Docker and Podman)
.dockerignore                      # keep lib/, out/, cache/ out of the image
lib/                               # aave-v3-core, forge-std, openzeppelin-contracts
```

## Run in a container — Docker or Podman (recommended)

The same image works with either engine. Building runs
`forge install` (pinned dependencies) and `forge build`; running the
image runs the non-fork test suite by default. No private keys, no RPC
URLs, no deployment — the contract is **not** deployed by this image.

```bash
# Docker
docker build -t flashexecutor .
docker run --rm flashexecutor

# Podman
podman build -t flashexecutor .
podman run --rm flashexecutor
```

`docker run` / `podman run` executes
`forge test --match-contract LiquidationRegressionTest` (mock-based,
no fork needed). To run a different command inside the image instead,
override the default, e.g. `docker run --rm flashexecutor forge build`.
Fork tests need a live Arbitrum RPC, so run those natively (below).

## Build & test natively (alternative)

Requires [Foundry](https://book.getfoundry.sh/getting-started/installation).

```bash
# Fetch dependencies into lib/ (not committed). The explicit pinned form
# is required: bare `forge install` is a silent no-op in a fresh checkout
# because this repo commits no git submodules (verified Dec 6, 2026).
forge install foundry-rs/forge-std@v1.17.0 OpenZeppelin/openzeppelin-contracts@v5.7.0 aave/aave-v3-core@v1.19.4
forge build

# Fork tests against Arbitrum (public RPC is fine for reads):
forge test --fork-url https://arb1.arbitrum.io/rpc -vvv

# Non-fork tests only (liquidation regression, mock-based):
forge test --match-contract LiquidationRegressionTest
```

### What the tests cover

`test/FlashExecutor.t.sol` (7 tests, Arbitrum fork):

- `test_constructor_setsState` — pool, vault, and owner are set correctly.
- `test_execute_onlyOwner` — non-owner calls revert.
- `test_pause_blocksExecute` — paused executor rejects execution, works
  again after unpause (borrows 0.01 WETH, no-op, repays).
- `test_balancerFlashLoan_noOp` — borrow 0.1 WETH from the Balancer Vault
  (0% fee), do nothing, repay; proves the full flash-loan round trip.
- `test_aaveFlashLoan_noOp` — same round trip via Aave V3 (0.05% premium,
  pre-funded in the test); loan + premium repaid.
- `test_profitCheck_revertsWhenUnprofitable` — the on-chain profit check
  reverts with `InsufficientProfit` when `minProfit` is not met.
- `test_rescueToken` — owner can rescue stuck tokens.

`test/LiquidationRegression.t.sol` (2 tests, no fork — mock pool/vault):

- Regression test for a real bug: Aave V3's `liquidationCall` pulls the debt
  asset out of the executor via `transferFrom`, so the executor must approve
  the pool first. Deleting the `forceApprove` line makes these tests fail
  with `ERC20InsufficientAllowance`.
- `test_liquidation_approvesPoolBeforeLiquidationCall` — full liquidation
  flow through a Balancer flash loan; the executor keeps exactly the
  liquidation profit and the loan is fully repaid.
- `test_liquidation_poolReceivedDebtRepayment` — verifies the mock pool
  actually pulled the debt via `transferFrom`.

## Deploy (one per chain)

```bash
# Deploys with YOUR wallet as owner. The keeper EOA must be this owner.
forge script script/Deploy.s.sol --rpc-url arbitrum \
  --broadcast --verify --private-key $PRIVATE_KEY
```

The script resolves the chain's live Aave V3 Pool from its immutable
`PoolAddressesProvider` and uses the canonical Balancer V2 Vault
(`0xBA12...BF2C8`, same address on every chain). Supported chain ids in the
script: 1 (Ethereum), 42161 (Arbitrum), 8453 (Base), 137 (Polygon),
10 (Optimism).

## Status — read this first

- **Built and fork-tested.** See `PROOF.md` for the full recorded output of
  `forge build` and the Arbitrum fork test run (9 tests passed, 0 failed).
- **NOT deployed to mainnet.** No deployed contract address exists for this
  product.
- **NOT audited.** This is a working executor, not an audited product. Get
  the contract reviewed by a qualified auditor before putting meaningful
  size through it.
- **Use a dedicated hot wallet** as the keeper EOA — never a main wallet.
  The executor is `onlyOwner`, so whoever holds that key controls it.
- **Test on a fork first.** Fund a fork with `anvil --fork-url ...`, deploy,
  and run small sizes before touching real funds.
- **No profit is guaranteed.** Arbitrage spreads on major pairs are usually
  captured by professional searchers within blocks; realistic edges are on
  L2s, long-tail tokens, new pools, and volatile periods. Liquidations carry
  a defined 5–8% bonus but you race other keepers, so latency matters.
- **Fees change.** Aave's 0.05% premium is governance-set — re-check
  `FLASHLOAN_PREMIUM_TOTAL` periodically.

## License

MIT — see the SPDX headers in the source files.
