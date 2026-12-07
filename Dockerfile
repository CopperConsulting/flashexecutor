# FlashExecutor — container image (Docker and Podman)
#
# Build and run the non-fork test suite in a container. No private keys,
# no RPC URLs, no deployment: the contract is NOT deployed by this image
# (deployment stays a manual, native `forge script` step — see README.md).
#
# Why the install line names the dependencies explicitly: bare
# `forge install` only installs dependencies already recorded as git
# submodules, and this repo does not commit lib/ or submodule links
# (see .gitignore), so a bare `forge install` is a silent no-op in a
# fresh checkout (verified Dec 6, 2026). The pinned install below
# fetches exactly the dependency versions the verified local build used:
# forge-std 1.17.0, OpenZeppelin 5.7.0, Aave V3 core 1.19.4.
# `git init` is needed because `forge install` records dependencies
# via git submodules.
FROM ghcr.io/foundry-rs/foundry:latest

WORKDIR /app

COPY foundry.toml ./
COPY src/ ./src/
COPY test/ ./test/
COPY script/ ./script/

RUN git init -q \
    && forge install foundry-rs/forge-std@v1.17.0 OpenZeppelin/openzeppelin-contracts@v5.7.0 aave/aave-v3-core@v1.19.4 \
    && forge build

# Default: run the non-fork test suite (mock-based liquidation regression).
# Fork tests need a live Arbitrum RPC, so run those natively instead:
#   forge test --fork-url https://arb1.arbitrum.io/rpc
CMD ["forge", "test", "--match-contract", "LiquidationRegressionTest"]
