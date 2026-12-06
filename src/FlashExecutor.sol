// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IPool} from "@aave/core-v3/contracts/interfaces/IPool.sol";
import {IPoolAddressesProvider} from "@aave/core-v3/contracts/interfaces/IPoolAddressesProvider.sol";
import {IFlashLoanSimpleReceiver} from "@aave/core-v3/contracts/flashloan/interfaces/IFlashLoanSimpleReceiver.sol";

/// @notice Minimal Balancer V2 Vault interface (flash loans only).
interface IBalancerVault {
    function flashLoan(
        address recipient,
        address[] memory tokens,
        uint256[] memory amounts,
        bytes memory userData
    ) external;
}

/// @notice Callback interface Balancer V2 expects on the flash loan recipient.
interface IFlashLoanRecipient {
    function receiveFlashLoan(
        IERC20[] memory tokens,
        uint256[] memory amounts,
        uint256[] memory feeAmounts,
        bytes memory userData
    ) external;
}

/// @notice Minimal Uniswap V2-style router interface (SushiSwap, PancakeSwap, Camelot...).
interface IUniswapV2Router {
    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        address[] calldata path,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
}

/// @notice Minimal Aerodrome/Velodrome-style router interface (Base).
interface IAerodromeRouter {
    struct Route {
        address from;
        address to;
        bool stable;
        address factory; // address(0) = router's default factory
    }

    function swapExactTokensForTokens(
        uint256 amountIn,
        uint256 amountOutMin,
        Route[] calldata routes,
        address to,
        uint256 deadline
    ) external returns (uint256[] memory amounts);
}
/// @notice Minimal Uniswap V3 SwapRouter interface.
interface IUniswapV3Router {
    struct ExactInputParams {
        bytes path;
        address recipient;
        uint256 deadline;
        uint256 amountIn;
        uint256 amountOutMinimum;
    }

    function exactInput(ExactInputParams calldata params) external payable returns (uint256 amountOut);
}

/// @title FlashExecutor
/// @notice Single executor contract for flash-loan powered arbitrage AND liquidations.
/// @dev The off-chain keeper finds opportunities, builds the calldata, and calls
///      `execute()`. All value movement happens atomically inside the flash loan
///      callback, so a failed opportunity reverts the whole transaction and the
///      only cost is gas. An on-chain minimum-profit check runs before repayment.
contract FlashExecutor is IFlashLoanSimpleReceiver, IFlashLoanRecipient, Ownable, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // -------------------------------------------------------------------------
    // Constants
    // -------------------------------------------------------------------------

    uint8 public constant STRATEGY_ARBITRAGE = 0;
    uint8 public constant STRATEGY_LIQUIDATION = 1;

    uint8 public constant PROVIDER_AAVE = 0; // Aave V3 flashLoanSimple, 0.05% premium
    uint8 public constant PROVIDER_BALANCER = 1; // Balancer V2 Vault flashLoan, 0% fee

    uint8 public constant LEG_V2 = 0; // Uniswap V2-style exact-in swap
    uint8 public constant LEG_V3 = 1; // Uniswap V3 exactInput swap
    uint8 public constant LEG_AERO = 2; // Aerodrome/Velodrome-style exact-in swap

    // -------------------------------------------------------------------------
    // Types
    // -------------------------------------------------------------------------

    /// @notice One swap hop. amountIn is always the contract's full balance of
    ///         the leg's input token, so legs chain automatically.
    struct SwapLeg {
        uint8 kind; // LEG_V2 or LEG_V3
        address router;
        bytes routeData; // V2: abi.encode(address[] path) | V3: abi.encode(bytes path)
        uint256 amountOutMin; // slippage guard for this hop
    }

    struct ArbParams {
        SwapLeg[] legs;
        address profitToken; // token profit is measured in (usually the borrowed asset)
        uint256 minProfit;
    }

    struct LiqParams {
        address lendingPool; // Aave V3 Pool to call liquidationCall on
        address user; // borrower being liquidated
        address collateralAsset; // collateral we will seize
        address debtAsset; // debt we repay (also the flash-borrowed asset)
        uint256 debtToCover; // use type(uint256).max to liquidate up to the close factor
        SwapLeg[] swapLegs; // seized collateral -> debt asset (to repay the flash loan)
        address profitToken; // token profit is measured in (usually the debt asset)
        uint256 minProfit;
    }

    /// @notice Passed through the flash loan as opaque params/userData.
    struct Op {
        uint8 provider;
        uint8 strategy;
        address asset;
        uint256 amount;
        bytes strategyParams; // abi-encoded ArbParams or LiqParams
    }

    // -------------------------------------------------------------------------
    // State
    // -------------------------------------------------------------------------

    address public aavePool;
    address public balancerVault;
    address public addressesProvider;

    // -------------------------------------------------------------------------
    // Events & errors
    // -------------------------------------------------------------------------

    event OpExecuted(
        uint8 indexed strategy,
        uint8 indexed provider,
        address indexed asset,
        uint256 amount,
        address profitToken,
        uint256 profit
    );
    event ProviderUpdated(string name, address addr);

    error UnknownProvider(uint8 provider);
    error UnknownStrategy(uint8 strategy);
    error UnknownLegKind(uint8 kind);
    error UnauthorizedCallback();
    error InsufficientProfit(address token, uint256 have, uint256 want);

    // -------------------------------------------------------------------------
    // Constructor & admin
    // -------------------------------------------------------------------------

    constructor(address _addressesProvider, address _aavePool, address _balancerVault) Ownable(msg.sender) {
        addressesProvider = _addressesProvider;
        aavePool = _aavePool;
        balancerVault = _balancerVault;
    }

    /// @notice Required by Aave's IFlashLoanSimpleReceiver interface.
    function ADDRESSES_PROVIDER() external view override returns (IPoolAddressesProvider) {
        return IPoolAddressesProvider(addressesProvider);
    }

    /// @notice Required by Aave's IFlashLoanSimpleReceiver interface.
    function POOL() external view override returns (IPool) {
        return IPool(aavePool);
    }

    function setAavePool(address _aavePool) external onlyOwner {
        aavePool = _aavePool;
        emit ProviderUpdated("aavePool", _aavePool);
    }

    function setBalancerVault(address _balancerVault) external onlyOwner {
        balancerVault = _balancerVault;
        emit ProviderUpdated("balancerVault", _balancerVault);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice Rescue tokens stuck in the contract (e.g. dust from a failed arb).
    function rescueToken(address token, uint256 amount) external onlyOwner {
        IERC20(token).safeTransfer(owner(), amount);
    }

    function rescueETH() external onlyOwner {
        (bool ok,) = owner().call{value: address(this).balance}("");
        require(ok, "ETH transfer failed");
    }

    receive() external payable {}

    // -------------------------------------------------------------------------
    // Entry point (called by the off-chain keeper, which must be the owner)
    // -------------------------------------------------------------------------

    /// @notice Start a flash-loan operation. The actual work happens in the
    ///         provider's callback below, atomically within one transaction.
    function execute(uint8 provider, uint8 strategy, address asset, uint256 amount, bytes calldata strategyParams)
        external
        onlyOwner
        whenNotPaused
        nonReentrant
    {
        Op memory op = Op({
            provider: provider,
            strategy: strategy,
            asset: asset,
            amount: amount,
            strategyParams: strategyParams
        });

        if (provider == PROVIDER_AAVE) {
            IPool(aavePool).flashLoanSimple(address(this), asset, amount, abi.encode(op), 0);
        } else if (provider == PROVIDER_BALANCER) {
            address[] memory tokens = new address[](1);
            tokens[0] = asset;
            uint256[] memory amounts = new uint256[](1);
            amounts[0] = amount;
            IBalancerVault(balancerVault).flashLoan(address(this), tokens, amounts, abi.encode(op));
        } else {
            revert UnknownProvider(provider);
        }
    }

    // -------------------------------------------------------------------------
    // Flash loan callbacks
    // -------------------------------------------------------------------------

    /// @notice Aave V3 flashLoanSimple callback.
    function executeOperation(
        address asset,
        uint256 amount,
        uint256 premium,
        address initiator,
        bytes calldata params
    ) external override returns (bool) {
        if (msg.sender != aavePool || initiator != address(this)) revert UnauthorizedCallback();

        Op memory op = abi.decode(params, (Op));
        (address profitToken, uint256 profit) = _runStrategy(op);

        // Repay principal + premium. If the strategy didn't produce enough,
        // this approve/transfer fails and the whole transaction reverts.
        IERC20(asset).forceApprove(aavePool, amount + premium);

        emit OpExecuted(op.strategy, op.provider, asset, amount, profitToken, profit);
        return true;
    }

    /// @notice Balancer V2 Vault flash loan callback (fee is 0 on all V2 vaults).
    function receiveFlashLoan(
        IERC20[] memory tokens,
        uint256[] memory amounts,
        uint256[] memory feeAmounts,
        bytes memory userData
    ) external override {
        if (msg.sender != balancerVault) revert UnauthorizedCallback();

        Op memory op = abi.decode(userData, (Op));
        (address profitToken, uint256 profit) = _runStrategy(op);

        // Balancer checks the Vault's balance grew by amounts + fees; we send it back.
        for (uint256 i = 0; i < tokens.length; i++) {
            tokens[i].safeTransfer(balancerVault, amounts[i] + feeAmounts[i]);
        }

        emit OpExecuted(op.strategy, op.provider, address(tokens[0]), amounts[0], profitToken, profit);
    }

    // -------------------------------------------------------------------------
    // Strategy execution (runs inside the flash loan callback)
    // -------------------------------------------------------------------------

    function _runStrategy(Op memory op) internal returns (address profitToken, uint256 profit) {
        if (op.strategy == STRATEGY_ARBITRAGE) {
            ArbParams memory p = abi.decode(op.strategyParams, (ArbParams));
            uint256 beforeBal = IERC20(p.profitToken).balanceOf(address(this));
            _executeLegs(p.legs);
            uint256 afterBal = IERC20(p.profitToken).balanceOf(address(this));
            _checkProfit(p.profitToken, beforeBal, afterBal, p.minProfit);
            return (p.profitToken, afterBal - beforeBal);
        }
        if (op.strategy == STRATEGY_LIQUIDATION) {
            LiqParams memory p = abi.decode(op.strategyParams, (LiqParams));
            uint256 beforeBal = IERC20(p.profitToken).balanceOf(address(this));

            // Repay part of the borrower's debt, seizing collateral at a discount.
            // debtToCover is capped by the protocol's close factor internally.
            // Aave pulls the debt asset from this contract via safeTransferFrom,
            // so it needs a prior approval. Without it every liquidation reverts.
            IERC20(p.debtAsset).forceApprove(p.lendingPool, p.debtToCover);
            IPool(p.lendingPool).liquidationCall(p.collateralAsset, p.debtAsset, p.user, p.debtToCover, false);

            // Sell the seized collateral back into the debt asset to repay the loan.
            _executeLegs(p.swapLegs);

            uint256 afterBal = IERC20(p.profitToken).balanceOf(address(this));
            _checkProfit(p.profitToken, beforeBal, afterBal, p.minProfit);
            return (p.profitToken, afterBal - beforeBal);
        }
        revert UnknownStrategy(op.strategy);
    }

    function _checkProfit(address token, uint256 beforeBal, uint256 afterBal, uint256 minProfit) internal pure {
        uint256 made = afterBal > beforeBal ? afterBal - beforeBal : 0;
        if (made < minProfit) revert InsufficientProfit(token, made, minProfit);
    }

    /// @notice Execute swap legs in order. Each leg swaps the contract's full
    ///         balance of its input token, so multi-hop paths chain naturally.
    function _executeLegs(SwapLeg[] memory legs) internal {
        for (uint256 i = 0; i < legs.length; i++) {
            SwapLeg memory leg = legs[i];
            if (leg.kind == LEG_V2) {
                address[] memory path = abi.decode(leg.routeData, (address[]));
                uint256 amountIn = IERC20(path[0]).balanceOf(address(this));
                IERC20(path[0]).forceApprove(leg.router, amountIn);
                IUniswapV2Router(leg.router).swapExactTokensForTokens(
                    amountIn, leg.amountOutMin, path, address(this), block.timestamp
                );
            } else if (leg.kind == LEG_V3) {
                bytes memory path = abi.decode(leg.routeData, (bytes));
                address tokenIn = _v3FirstToken(path);
                uint256 amountIn = IERC20(tokenIn).balanceOf(address(this));
                IERC20(tokenIn).forceApprove(leg.router, amountIn);
                IUniswapV3Router(leg.router).exactInput(
                    IUniswapV3Router.ExactInputParams({
                        path: path,
                        recipient: address(this),
                        deadline: block.timestamp,
                        amountIn: amountIn,
                        amountOutMinimum: leg.amountOutMin
                    })
                );
            } else if (leg.kind == LEG_AERO) {
                IAerodromeRouter.Route[] memory routes =
                    abi.decode(leg.routeData, (IAerodromeRouter.Route[]));
                uint256 amountIn = IERC20(routes[0].from).balanceOf(address(this));
                IERC20(routes[0].from).forceApprove(leg.router, amountIn);
                IAerodromeRouter(leg.router).swapExactTokensForTokens(
                    amountIn, leg.amountOutMin, routes, address(this), block.timestamp
                );
            } else {
                revert UnknownLegKind(leg.kind);
            }
        }
    }

    /// @notice First token of a Uniswap V3 path (token | fee | token | ...).
    function _v3FirstToken(bytes memory path) internal pure returns (address token) {
        assembly {
            token := shr(96, mload(add(path, 32)))
        }
    }
}
