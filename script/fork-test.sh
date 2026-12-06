#!/usr/bin/env bash
# Run the full flashbot test suite, including the Arbitrum fork tests.
# This is the re-run that cannot happen in a sandboxed agent environment:
# fork tests need live RPC access, so run this on your own machine/network.
#
# Usage: ./script/fork-test.sh
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v forge >/dev/null 2>&1; then
  echo "error: forge not found on PATH. Install Foundry first: https://book.getfoundry.sh/getting-started/installation"
  exit 1
fi

echo "==> forge build"
forge build

echo "==> fork tests (Arbitrum, via [rpc_endpoints] alias in foundry.toml)"
forge test --fork-url arbitrum -vvv

echo
echo "PASS: all fork tests green against Arbitrum mainnet."
echo "Note: test/LiquidationRegression.t.sol is still uncommitted — decide whether to keep it."
