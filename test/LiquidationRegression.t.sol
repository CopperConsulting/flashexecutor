// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {FlashExecutor, IBalancerVault, IFlashLoanRecipient} from "../src/FlashExecutor.sol";

/// @notice Regression test for the liquidation-path bug fixed in b7c126f:
///         Aave V3's `liquidationCall` pulls the debt asset out of the executor
///         via `safeTransferFrom`, so the executor must approve the pool first.
///         Without that approval every liquidation reverts on mainnet.
///
///         This test encodes the interaction with mocks (no fork needed):
///         the mock pool pulls the debt asset with `transferFrom`, exactly like
///         the real Aave pool does, so deleting the `forceApprove` line makes
///         this test fail with ERC20InsufficientAllowance.
///
///         Run: forge test --match-contract LiquidationRegressionTest
contract LiquidationRegressionTest is Test {
    MockERC20 internal debtToken;
    MockBalancerVault internal vault;
    MockLendingPool internal pool;
    FlashExecutor internal executor;

    address internal borrower = address(0xB0B0);

    uint256 internal constant DEBT_TO_COVER = 100 ether;
    uint256 internal constant LIQ_PROFIT = 5 ether;

    function setUp() public {
        debtToken = new MockERC20("Mock Debt Token", "mDEBT");
        vault = new MockBalancerVault(debtToken);
        pool = new MockLendingPool(debtToken, LIQ_PROFIT);
        executor = new FlashExecutor(address(0), address(0), address(vault));

        // Fund the mocks: the vault must be able to lend, the pool must be
        // able to pay out the simulated liquidation proceeds.
        debtToken.mint(address(vault), 1_000_000 ether);
        debtToken.mint(address(pool), DEBT_TO_COVER + LIQ_PROFIT);
    }

    function _liqParams() internal view returns (bytes memory) {
        FlashExecutor.SwapLeg[] memory swapLegs = new FlashExecutor.SwapLeg[](0);
        FlashExecutor.LiqParams memory p = FlashExecutor.LiqParams({
            lendingPool: address(pool),
            user: borrower,
            collateralAsset: address(debtToken), // unused by the mock pool
            debtAsset: address(debtToken),
            debtToCover: DEBT_TO_COVER,
            swapLegs: swapLegs, // mock pool settles in the debt asset directly
            profitToken: address(debtToken),
            minProfit: 1 ether
        });
        return abi.encode(p);
    }

    /// @notice Full liquidation flow through a Balancer flash loan:
    ///         borrow -> approve pool -> liquidationCall (pool pulls debt via
    ///         transferFrom) -> profit check -> repay loan. The executor must
    ///         end up holding exactly the liquidation profit.
    function test_liquidation_approvesPoolBeforeLiquidationCall() public {
        executor.execute(
            executor.PROVIDER_BALANCER(),
            executor.STRATEGY_LIQUIDATION(),
            address(debtToken),
            DEBT_TO_COVER,
            _liqParams()
        );

        assertEq(debtToken.balanceOf(address(executor)), LIQ_PROFIT, "executor keeps the profit");
        assertEq(
            debtToken.balanceOf(address(vault)), 1_000_000 ether, "flash loan fully repaid"
        );
    }

    /// @notice The mock pool must actually have pulled the debt (not just been
    ///         called): its debt-token balance only grows by debtToCover if the
    ///         transferFrom succeeded, which requires the prior approval.
    function test_liquidation_poolReceivedDebtRepayment() public {
        uint256 poolBefore = debtToken.balanceOf(address(pool));
        executor.execute(
            executor.PROVIDER_BALANCER(),
            executor.STRATEGY_LIQUIDATION(),
            address(debtToken),
            DEBT_TO_COVER,
            _liqParams()
        );
        // Pool pulled DEBT_TO_COVER via transferFrom, then paid out
        // DEBT_TO_COVER + LIQ_PROFIT: net change is -LIQ_PROFIT.
        assertEq(debtToken.balanceOf(address(pool)), poolBefore - LIQ_PROFIT);
    }
}

/// @notice Minimal mintable ERC20 for the mocks.
contract MockERC20 is ERC20 {
    constructor(string memory name_, string memory symbol_) ERC20(name_, symbol_) {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

/// @notice Minimal Balancer V2 Vault stand-in: funds the flash loan, invokes the
///         recipient callback, then requires full repayment (0 fee like V2).
contract MockBalancerVault is IBalancerVault {
    IERC20 internal immutable token;

    constructor(MockERC20 token_) {
        token = IERC20(address(token_));
    }

    function flashLoan(
        address recipient,
        address[] memory tokens,
        uint256[] memory amounts,
        bytes memory userData
    ) external override {
        IERC20[] memory iTokens = new IERC20[](tokens.length);
        uint256[] memory fees = new uint256[](tokens.length);
        uint256[] memory before = new uint256[](tokens.length);
        for (uint256 i = 0; i < tokens.length; i++) {
            iTokens[i] = IERC20(tokens[i]);
            before[i] = iTokens[i].balanceOf(address(this));
            iTokens[i].transfer(recipient, amounts[i]);
        }
        IFlashLoanRecipient(recipient).receiveFlashLoan(iTokens, amounts, fees, userData);
        for (uint256 i = 0; i < tokens.length; i++) {
            require(
                IERC20(tokens[i]).balanceOf(address(this)) >= before[i] + fees[i],
                "flash loan not repaid"
            );
        }
    }
}

/// @notice Minimal Aave V3 Pool stand-in for the liquidation path. Mirrors the
///         real pool's key behavior: it pulls the debt asset from the
///         liquidator with `transferFrom` (hence the need for a prior
///         approval), then pays out the liquidation proceeds. Here the proceeds
///         are settled in the debt asset itself to keep the mock small; the
///         approval interaction under test is identical either way.
contract MockLendingPool {
    IERC20 internal immutable debtToken;
    uint256 internal immutable profit;

    constructor(MockERC20 debtToken_, uint256 profit_) {
        debtToken = IERC20(address(debtToken_));
        profit = profit_;
    }

    function liquidationCall(
        address, /* collateralAsset */
        address debtAsset,
        address, /* user */
        uint256 debtToCover,
        bool /* receiveAToken */
    ) external {
        // Exactly what the real Aave V3 pool does: pull the debt from the
        // liquidator. Reverts with ERC20InsufficientAllowance if the executor
        // did not approve this pool first.
        IERC20(debtAsset).transferFrom(msg.sender, address(this), debtToCover);
        // Simulated liquidation proceeds (debt covered + profit), settled in
        // the debt asset so the executor can repay the flash loan.
        debtToken.transfer(msg.sender, debtToCover + profit);
    }
}
