// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { Script, console } from "forge-std/Script.sol";
import { PayDayReactive } from "../src/PayDayReactive.sol";

/// @notice Deploys PayDayReactive on Reactive Lasna (chain 5318007).
/// Run: forge script script/DeployReactive.s.sol --rpc-url $LASNA_RPC --broadcast --private-key $PRIVATE_KEY --value <lREACT funding>
/// Env: DESTINATION_CHAIN_ID (default 84532), INTERVAL_SECONDS (default 86400),
///      CRON_TOPIC (default Cron100 ~2 min; use Cron10 for a fast demo).
contract DeployReactive is Script {
    function run() external returns (PayDayReactive reactive) {
        uint256 destinationChainId = vm.envOr("DESTINATION_CHAIN_ID", uint256(84532));
        uint256 intervalSeconds = vm.envOr("INTERVAL_SECONDS", uint256(86400));
        uint256 cronTopic = vm.envOr(
            "CRON_TOPIC",
            uint256(0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70)
        );

        vm.startBroadcast();
        reactive = new PayDayReactive(destinationChainId, intervalSeconds, cronTopic);
        vm.stopBroadcast();

        console.log("PayDayReactive deployed:", address(reactive));
        console.log("destinationChainId:", destinationChainId);
        console.log("intervalSeconds:", intervalSeconds);
        console.log("cronTopic0:", cronTopic);
    }
}
