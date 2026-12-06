// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {FlashExecutor} from "../src/FlashExecutor.sol";

/// @notice Fork tests. Run against Arbitrum (public RPC is fine for reads):
///         forge test --fork-url https://arb1.arbitrum.io/rpc -vvv
contract FlashExecutorTest is Test {
    FlashExecutor internal executor;

    address internal constant AAVE_POOL_ARB = 0x794a61358D6845594F94dc1DB02A252b5b4814aD;
    address internal constant BALANCER_VAULT = 0xBA12222222228d8Ba445958a75a0704d566BF2C8;
    address internal constant WETH_ARB = 0x82aF49447D8a07e3bd95BD0d56f35241523fBab1;

    address internal owner = address(this);
    address internal attacker = address(0xBEEF);

    function setUp() public {
        // Fork is selected via --fork-url on the CLI.
        executor = new FlashExecutor(address(0xa97684ead0e402dC232d5A977953DF7ECBaB3CDb), AAVE_POOL_ARB, BALANCER_VAULT);
    }

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------

    function _noOpArbParams() internal view returns (bytes memory) {
        FlashExecutor.SwapLeg[] memory legs = new FlashExecutor.SwapLeg[](0);
        FlashExecutor.ArbParams memory p =
            FlashExecutor.ArbParams({legs: legs, profitToken: WETH_ARB, minProfit: 0});
        return abi.encode(p);
    }

    // -------------------------------------------------------------------------
    // Tests
    // -------------------------------------------------------------------------

    function test_constructor_setsState() public view {
        assertEq(executor.aavePool(), AAVE_POOL_ARB);
        assertEq(executor.balancerVault(), BALANCER_VAULT);
        assertEq(executor.owner(), owner);
    }

    function test_execute_onlyOwner() public {
        // NOTE: constants are read BEFORE expectRevert — each contract call
        // would otherwise consume the revert expectation.
        uint8 provider = executor.PROVIDER_BALANCER();
        uint8 strategy = executor.STRATEGY_ARBITRAGE();
        bytes memory params = _noOpArbParams();
        vm.prank(attacker);
        vm.expectRevert();
        executor.execute(provider, strategy, WETH_ARB, 1 ether, params);
    }

    function test_pause_blocksExecute() public {
        uint8 provider = executor.PROVIDER_BALANCER();
        uint8 strategy = executor.STRATEGY_ARBITRAGE();
        bytes memory params = _noOpArbParams();
        executor.pause();
        vm.expectRevert();
        executor.execute(provider, strategy, WETH_ARB, 1 ether, params);
        executor.unpause();
        // works again after unpause (borrow 0.01 WETH, no-op, repay)
        executor.execute(provider, strategy, WETH_ARB, 0.01 ether, params);
    }

    /// @notice Borrow 0.1 WETH from the Balancer Vault (0% fee), do nothing,
    ///         repay. Proves the full flash-loan round trip works.
    function test_balancerFlashLoan_noOp() public {
        uint256 amount = 0.1 ether;
        executor.execute(
            executor.PROVIDER_BALANCER(), executor.STRATEGY_ARBITRAGE(), WETH_ARB, amount, _noOpArbParams()
        );
        // Nothing left behind on success.
        assertEq(IERC20(WETH_ARB).balanceOf(address(executor)), 0);
    }

    /// @notice Same round trip via Aave V3 (0.05% premium). We fund the
    ///         premium with deal(); a real arb/liquidation earns it instead.
    function test_aaveFlashLoan_noOp() public {
        uint256 amount = 0.1 ether;
        uint256 premium = (amount * 5) / 10_000; // 0.05%
        deal(WETH_ARB, address(executor), premium + 0.001 ether);

        executor.execute(
            executor.PROVIDER_AAVE(), executor.STRATEGY_ARBITRAGE(), WETH_ARB, amount, _noOpArbParams()
        );
        // Only the pre-funded buffer remains; the loan + premium were repaid.
        assertLe(IERC20(WETH_ARB).balanceOf(address(executor)), premium + 0.001 ether);
    }

    /// @notice The on-chain profit check must revert unprofitable operations
    ///         (the whole transaction rolls back; you only pay gas).
    function test_profitCheck_revertsWhenUnprofitable() public {
        uint8 provider = executor.PROVIDER_BALANCER();
        uint8 strategy = executor.STRATEGY_ARBITRAGE();
        FlashExecutor.SwapLeg[] memory legs = new FlashExecutor.SwapLeg[](0);
        FlashExecutor.ArbParams memory p =
            FlashExecutor.ArbParams({legs: legs, profitToken: WETH_ARB, minProfit: 1000 ether});
        bytes memory params = abi.encode(p);
        vm.expectRevert(
            abi.encodeWithSelector(FlashExecutor.InsufficientProfit.selector, WETH_ARB, 0, 1000 ether)
        );
        executor.execute(provider, strategy, WETH_ARB, 0.1 ether, params);
    }

    function test_rescueToken() public {
        deal(WETH_ARB, address(executor), 1 ether);
        executor.rescueToken(WETH_ARB, 1 ether);
        assertEq(IERC20(WETH_ARB).balanceOf(owner), 1 ether);
    }
}
