// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console} from "forge-std/console.sol";
import {IPoolAddressesProvider} from "@aave/core-v3/contracts/interfaces/IPoolAddressesProvider.sol";
import {FlashExecutor} from "../src/FlashExecutor.sol";

/// @notice Deploys FlashExecutor. The Aave V3 Pool is resolved from the
///         chain's immutable PoolAddressesProvider; the Balancer V2 Vault
///         shares one address on every chain it is deployed on.
/// @dev Run per chain, e.g.:
///      forge script script/Deploy.s.sol --rpc-url arbitrum --broadcast --verify
contract Deploy is Script {
    // Chain -> Aave V3 PoolAddressesProvider (immutable per chain)
    function _providerFor(uint256 chainId) internal pure returns (address) {
        if (chainId == 1) return 0x2f39d218133AFaB8F2B819B1066c7E434Ad94E9e; // Ethereum
        if (chainId == 42161) return 0xa97684ead0e402dC232d5A977953DF7ECBaB3CDb; // Arbitrum
        if (chainId == 8453) return 0xe20fCBdBfFC4Dd138cE8b2E6FBb6CB49777ad64D; // Base
        if (chainId == 137) return 0xa97684ead0e402dC232d5A977953DF7ECBaB3CDb; // Polygon
        if (chainId == 10) return 0xa97684ead0e402dC232d5A977953DF7ECBaB3CDb; // Optimism
        revert("unsupported chain");
    }

    address internal constant BALANCER_V2_VAULT = 0xBA12222222228d8Ba445958a75a0704d566BF2C8;

    function run() external {
        address provider = _providerFor(block.chainid);
        address pool = IPoolAddressesProvider(provider).getPool();
        console.log("Aave V3 Pool:", pool);
        console.log("Balancer V2 Vault:", BALANCER_V2_VAULT);

        vm.startBroadcast();
        FlashExecutor executor = new FlashExecutor(provider, pool, BALANCER_V2_VAULT);
        vm.stopBroadcast();

        console.log("FlashExecutor deployed at:", address(executor));
        console.log("Owner (must be the keeper EOA):", executor.owner());
    }
}
