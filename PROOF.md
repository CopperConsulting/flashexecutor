# Proof — FlashExecutor build & fork tests

Product: FlashExecutor flash-loan arbitrage + liquidation executor,
Copper Consulting Agency (Baton Rouge, LA).

Run: **December 6, 2026, 4:21 PM CST** (22:21 UTC), in
`~/workspace/portfolio/solidity/` (local copy of `~/workspace/flashbot/`,
first-party files verified byte-identical with `diff -r`).

Toolchain: `forge` Version 1.8.5 (commit `51a52c59cffd940f76eddd0b4bb1791aa4b5ac7f`),
solc 0.8.24 (per `foundry.toml`).

Status: **build succeeded; 9 tests passed, 0 failed, 0 skipped.**
Nothing was pushed to GitHub; everything is local.

## Command 1 — build

```
$ ~/.foundry/bin/forge build
```

Exit code: **0**

```text
Compiling 43 files with Solc 0.8.24
Solc 0.8.24 finished in 4.26s
Compiler run successful with warnings:
Warning (2018): Function state mutability can be restricted to pure
  --> test/FlashExecutor.t.sol:29:5:
   |
29 |     function _noOpArbParams() internal view returns (bytes memory) {
   |     ^ (Relevant source part starts here and spans across multiple lines).

warning[missing-events-access-control]: `aavePool` is changed without an event but is used for access control
    ╭▸ src/FlashExecutor.sol:185:9
    │
185 │         aavePool = _aavePool;
    │         ━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/missing-events-access-control

warning[missing-events-access-control]: `balancerVault` is changed without an event but is used for access control
    ╭▸ src/FlashExecutor.sol:190:9
    │
190 │         balancerVault = _balancerVault;
    │         ━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/missing-events-access-control

warning[missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check
    ╭▸ src/FlashExecutor.sol:168:17
    │
168 │     constructor(address _addressesProvider, address _aavePool, address _balancerVault) Ownable(msg.sender) {
    │                 ━━━━━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/missing-zero-check

warning[missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check
    ╭▸ src/FlashExecutor.sol:168:64
    │
168 │     constructor(address _addressesProvider, address _aavePool, address _balancerVault) Ownable(msg.sender) {
    │                                                                ━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/missing-zero-check

warning[missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check
    ╭▸ src/FlashExecutor.sol:168:45
    │
168 │     constructor(address _addressesProvider, address _aavePool, address _balancerVault) Ownable(msg.sender) {
    │                                             ━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/missing-zero-check

warning[missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check
    ╭▸ src/FlashExecutor.sol:184:26
    │
184 │     function setAavePool(address _aavePool) external onlyOwner {
    │                          ━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/missing-zero-check

warning[missing-zero-check]: address parameter is used in a state write or value transfer without a zero-address check
    ╭▸ src/FlashExecutor.sol:189:31
    │
189 │     function setBalancerVault(address _balancerVault) external onlyOwner {
    │                               ━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/missing-zero-check

warning[non-reentrant-not-first]: `nonReentrant` is not the first modifier
    ╭▸ src/FlashExecutor.sol:224:9
    │
224 │         nonReentrant
    │         ━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/non-reentrant-not-first

warning[reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on
    ╭▸ src/FlashExecutor.sol:268:9
    │
268 │         emit OpExecuted(op.strategy, op.provider, asset, amount, profitToken, profit);
    │         ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/reentrancy-events

warning[reentrancy-events]: event emitted after an external call; reentrancy can reorder or fabricate logs that off-chain consumers rely on
    ╭▸ src/FlashExecutor.sol:289:9
    │
289 │         emit OpExecuted(op.strategy, op.provider, address(tokens[0]), amounts[0], profitToken, profit);
    │         ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/reentrancy-events

warning[calls-loop]: external call inside a loop
    ╭▸ src/FlashExecutor.sol:338:36
    │
338 │                 uint256 amountIn = IERC20(path[0]).balanceOf(address(this));
    │                                    ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/calls-loop

warning[calls-loop]: external call inside a loop
    ╭▸ src/FlashExecutor.sol:340:17
    │
340 │ ┏                 IUniswapV2Router(leg.router).swapExactTokensForTokens(
341 │ ┃                     amountIn, leg.amountOutMin, path, address(this), block.timestamp
342 │ ┃                 );
    │ ┗━━━━━━━━━━━━━━━━━┛
    │
    ╰ help: https://getfoundry.sh/forge/linting/calls-loop

warning[calls-loop]: external call inside a loop
    ╭▸ src/FlashExecutor.sol:346:36
    │
346 │                 uint256 amountIn = IERC20(tokenIn).balanceOf(address(this));
    │                                    ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/calls-loop

warning[calls-loop]: external call inside a loop
    ╭▸ src/FlashExecutor.sol:348:17
    │
348 │ ┏                 IUniswapV3Router(leg.router).exactInput(
349 │ ┃                     IUniswapV3Router.ExactInputParams({
350 │ ┃                         path: path,
351 │ ┃                         recipient: address(this),
    ‡ ┃
355 │ ┃                     })
356 │ ┃                 );
    │ ┗━━━━━━━━━━━━━━━━━┛
    │
    ╰ help: https://getfoundry.sh/forge/linting/calls-loop

warning[calls-loop]: external call inside a loop
    ╭▸ src/FlashExecutor.sol:360:36
    │
360 │                 uint256 amountIn = IERC20(routes[0].from).balanceOf(address(this));
    │                                    ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/calls-loop

warning[calls-loop]: external call inside a loop
    ╭▸ src/FlashExecutor.sol:362:17
    │
362 │ ┏                 IAerodromeRouter(leg.router).swapExactTokensForTokens(
363 │ ┃                     amountIn, leg.amountOutMin, routes, address(this), block.timestamp
364 │ ┃                 );
    │ ┗━━━━━━━━━━━━━━━━━┛
    │
    ╰ help: https://getfoundry.sh/forge/linting/calls-loop

warning[require-revert-in-loop]: `require` or `revert` inside a loop
    ╭▸ src/FlashExecutor.sol:366:17
    │
366 │                 revert UnknownLegKind(leg.kind);
    │                 ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    │
    ╰ help: https://getfoundry.sh/forge/linting/require-revert-in-loop

warning[unused-return]: return value of an external call is not used
    ╭▸ src/FlashExecutor.sol:340:17
    │
340 │ ┏                 IUniswapV2Router(leg.router).swapExactTokensForTokens(
341 │ ┃                     amountIn, leg.amountOutMin, path, address(this), block.timestamp
342 │ ┃                 );
    │ ┗━━━━━━━━━━━━━━━━━┛
    │
    ╰ help: https://getfoundry.sh/forge/linting/unused-return

warning[unused-return]: return value of an external call is not used
    ╭▸ src/FlashExecutor.sol:348:17
    │
348 │ ┏                 IUniswapV3Router(leg.router).exactInput(
349 │ ┃                     IUniswapV3Router.ExactInputParams({
350 │ ┃                         path: path,
351 │ ┃                         recipient: address(this),
    ‡ ┃
355 │ ┃                     })
356 │ ┃                 );
    │ ┗━━━━━━━━━━━━━━━━━┛
    │
    ╰ help: https://getfoundry.sh/forge/linting/unused-return

warning[unused-return]: return value of an external call is not used
    ╭▸ src/FlashExecutor.sol:362:17
    │
362 │ ┏                 IAerodromeRouter(leg.router).swapExactTokensForTokens(
363 │ ┃                     amountIn, leg.amountOutMin, routes, address(this), block.timestamp
364 │ ┃                 );
    │ ┗━━━━━━━━━━━━━━━━━┛
    │
    ╰ help: https://getfoundry.sh/forge/linting/unused-return

```

Notes on the build output: it compiled 43 files with solc 0.8.24 and
succeeded. The warnings are lint/style warnings only (missing zero-address
checks, missing events on access-control setters, `nonReentrant` modifier
order, events emitted after external calls, calls inside loops, unused
return values, and one test-helper mutability note). No errors.

## Command 2 — fork tests (Arbitrum public RPC)

```
$ ~/.foundry/bin/forge test --fork-url https://arb1.arbitrum.io/rpc -vvv
```

Exit code: **0**

```text
No files changed, compilation skipped

Ran 2 tests for test/LiquidationRegression.t.sol:LiquidationRegressionTest
[PASS] test_liquidation_approvesPoolBeforeLiquidationCall() (gas: 164980)
[PASS] test_liquidation_poolReceivedDebtRepayment() (gas: 165410)
Suite result: ok. 2 passed; 0 failed; 0 skipped; finished in 1.59s (1.37ms CPU time)

Ran 7 tests for test/FlashExecutor.t.sol:FlashExecutorTest
[PASS] test_aaveFlashLoan_noOp() (gas: 454319)
[PASS] test_balancerFlashLoan_noOp() (gas: 123304)
[PASS] test_constructor_setsState() (gas: 25130)
[PASS] test_execute_onlyOwner() (gas: 48734)
[PASS] test_pause_blocksExecute() (gas: 200053)
[PASS] test_profitCheck_revertsWhenUnprofitable() (gas: 127963)
[PASS] test_rescueToken() (gas: 330568)
Suite result: ok. 7 passed; 0 failed; 0 skipped; finished in 4.81s (5.76s CPU time)

Ran 2 test suites in 5.19s (6.40s CPU time): 9 tests passed, 0 failed, 0 skipped (9 total tests)
```

## Summary

| Suite | Tests | Result |
|---|---|---|
| `test/LiquidationRegression.t.sol` — `LiquidationRegressionTest` | 2 | PASS |
| `test/FlashExecutor.t.sol` — `FlashExecutorTest` | 7 | PASS |
| **Total** | **9** | **9 passed, 0 failed, 0 skipped** |

What was verified: Balancer (0% fee) and Aave V3 (0.05% premium) flash-loan
round trips on a live Arbitrum fork, only-owner access, pause/unpause, the
on-chain minimum-profit check reverting unprofitable operations, token
rescue, and the liquidation approval regression (mock-based, no fork needed).

No blockers. No output in this file was invented — both logs above are the
verbatim recorded output of the commands shown.

## Update — December 6, 2026, ~6:15 PM CST (00:15 UTC Dec 7) — container sweep

Standing owner rules checked: no-Ollama-default and Docker-or-Podman-by-default.

### Rule 1 — Ollama audit: none

```
$ grep -riE 'ollama|11434|localhost' --exclude-dir=lib --exclude-dir=out --exclude-dir=cache .
(no matches, exit 1)
```

This repo has no AI of any kind — no Ollama, no local model, no
localhost service. Nothing changed for Rule 1.

### Rule 2 — Dockerfile added; native re-verification

Files added: `Dockerfile` (Foundry image `ghcr.io/foundry-rs/foundry`,
runs the pinned `forge install` + `forge build` at build time, defaults
to the non-fork test suite; no deploy step, no keys) and `.dockerignore`
(keeps `lib/`, `out/`, `cache/`, `.git/` out of the image context).
`README.md` now documents container commands first (both `docker` and
`podman` build/run), native Foundry second.

Toolchain: `forge` Version 1.8.5 (same as the Dec 6, 4:21 PM run),
solc 0.8.24.

```
$ ~/.foundry/bin/forge build
```

Exit code: **0** (`Compiler run successful with warnings:` — same
lint/style warnings as the earlier run, no errors).

```
$ ~/.foundry/bin/forge test --match-contract LiquidationRegressionTest
```

Exit code: **0**

```text
No files changed, compilation skipped

Ran 2 tests for test/LiquidationRegression.t.sol:LiquidationRegressionTest
[PASS] test_liquidation_approvesPoolBeforeLiquidationCall() (gas: 164980)
[PASS] test_liquidation_poolReceivedDebtRepayment() (gas: 165410)
Suite result: ok. 2 passed; 0 failed; 0 skipped; finished in 5.78ms (1.15ms CPU time)

Ran 1 test suite in 6.50ms (5.78ms CPU time): 2 tests passed, 0 failed, 0 skipped (2 total tests)
```

### Fresh-dependency check (validates the Dockerfile's install step)

In a clean copy with no `lib/` (`/tmp/fe-test2`), the Dockerfile's
exact sequence was run natively:

```
$ git init -q
$ forge install foundry-rs/forge-std@v1.17.0 OpenZeppelin/openzeppelin-contracts@v5.7.0 aave/aave-v3-core@v1.19.4
$ forge build
$ forge test --match-contract LiquidationRegressionTest
```

All four steps succeeded: the pinned install fetched forge-std 1.17.0,
OpenZeppelin 5.7.0 (`tag=v5.7.0@cab19933`), and Aave V3 core 1.19.4
(`tag=v1.19.4@b74526a7`); build exit 0; non-fork tests 2 passed,
0 failed. Two findings from this check:

- Bare `forge install` (no arguments) does **not** work for this repo:
  outside a git checkout it errors (`git submodule exited with code
  128: fatal: not a git repository`), and with a `.gitmodules` file but
  no committed submodule links it exits 0 while installing nothing.
  That is why the Dockerfile and README use the explicit pinned
  `forge install` form, and why `git init` precedes it in the image.
- The Dockerfile's install pins match the versions in the local
  verified `lib/` (forge-std 1.17.0, OpenZeppelin 5.7.0, Aave 1.19.4).

### Image build: NOT verified

`which docker podman` returns nothing on this machine — no container
engine is installed, and none was installed for this check. The image
has **not** been built, so the Dockerfile is unproven as an image; only
its install/build/test steps were verified natively as above. Do not
claim the image builds until someone runs `docker build` or
`podman build` on a machine with an engine.
