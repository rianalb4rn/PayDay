// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { Script, console } from "forge-std/Script.sol";
import { PayDayVault } from "../src/PayDayVault.sol";

/// @notice Deploys PayDayVault on Base Sepolia (chain 84532).
/// Run AFTER DeployReactive, because the vault needs the reactive address:
///   forge script script/DeployVault.s.sol --rpc-url $BASE_SEPOLIA_RPC --broadcast --private-key $PRIVATE_KEY --value <ETH funding>
/// Env: CALLBACK_PROXY (default Base Sepolia proxy), REACTIVE_ADDRESS (required),
///      FUNDING note: pass --value to fund the vault at deployment.
contract DeployVault is Script {
    function run() external returns (PayDayVault vault) {
        address callbackProxy = vm.envOr(
            "CALLBACK_PROXY", address(0x476F44b11F5C942c58f4c8E3d0300E5710743585)
        );
        address reactiveAddress = vm.envAddress("REACTIVE_ADDRESS");
        uint256 fundingWei = vm.envOr("FUNDING_WEI", uint256(0));

        vm.startBroadcast();
        vault = new PayDayVault{ value: fundingWei }(callbackProxy, reactiveAddress);
        vm.stopBroadcast();

        console.log("PayDayVault deployed:", address(vault));
        console.log("callbackProxy:", callbackProxy);
        console.log("reactive:", reactiveAddress);
    }
}
