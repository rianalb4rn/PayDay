// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { Test } from "forge-std/Test.sol";
import { Vm } from "forge-std/Vm.sol";
import { PayDayVault } from "../src/PayDayVault.sol";
import { PayDayReactive } from "../src/PayDayReactive.sol";
import { ISystemContract } from "../src/interfaces/ISystemContract.sol";

/// @notice Integration checks against FORKED live state (read-only, nothing
/// is broadcast, no real funds). Run with: forge test --match-contract PayDayForkTest
/// These prove the contracts talk to the REAL Reactive system contract and
/// the REAL Base Sepolia callback proxy, not just to mocks.
contract PayDayForkTest is Test {
    address constant SYSTEM = 0x8888888888888888888888888888888888888888;
    address constant CRON_SOURCE = 0x0000000000000000000000000000000000fffFfF;
    address constant BASE_SEPOLIA_PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;
    uint256 constant CRON100 =
        0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70;

    function testForkLasnaSystemContractExists() public {
        vm.createSelectFork("https://lasna-rpc.rnk.dev/");
        assertGt(SYSTEM.code.length, 0, "system contract must exist on Lasna");
        assertEq(vm.getChainId(), 5318007);
    }

    function testForkLasnaDeploySubscribeAndCallbackRequest() public {
        vm.createSelectFork("https://lasna-rpc.rnk.dev/");
        address deployer = address(0xA11CE);
        vm.deal(deployer, 10 ether);

        vm.startPrank(deployer);
        // Funded at deployment, as the docs recommend.
        PayDayReactive reactive = new PayDayReactive{ value: 0.01 ether }(84532, 120, CRON100);
        // Point it at a stand-in vault: the callback recipient only needs to
        // be a non-zero address for the system contract to record the request.
        reactive.setVault(address(0xCA11));
        vm.stopPrank();
        assertTrue(reactive.cronActive(), "cron subscription must be active");

        // Simulate a Cron100 tick delivered by the system contract.
        ISystemContract.LogRecord memory log = ISystemContract.LogRecord({
            chainId: 5318007,
            contractAddress: CRON_SOURCE,
            topic0: CRON100,
            topic1: 0,
            topic2: 0,
            topic3: 0,
            data: "",
            blockNumber: 1,
            opCode: 1,
            blockHash: 0,
            txHash: 0,
            logIndex: 0
        });
        vm.warp(block.timestamp + 120);
        vm.recordLogs();
        vm.prank(SYSTEM);
        reactive.react(log);

        // The real system contract must have emitted CallbackRequest.
        bytes32 callbackRequestTopic =
            keccak256("CallbackRequest(uint256,address,address,uint8,bytes)");
        Vm.Log[] memory logs = vm.getRecordedLogs();
        bool found;
        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics[0] == callbackRequestTopic && logs[i].emitter == SYSTEM) {
                found = true;
            }
        }
        assertTrue(found, "real system contract must emit CallbackRequest");
        assertEq(reactive.callbacksRequested(), 1);
    }

    function testForkBaseSepoliaProxyAndVault() public {
        vm.createSelectFork("https://sepolia.base.org/");
        assertEq(vm.getChainId(), 84532);
        assertGt(BASE_SEPOLIA_PROXY.code.length, 0, "callback proxy must exist on Base Sepolia");

        address deployer = address(0xA11CE);
        address recipient = address(0xBEEF);
        vm.deal(deployer, 10 ether);

        // A stand-in reactive address (the real one lives on Lasna).
        address reactive = address(0xCA11);
        vm.startPrank(deployer);
        PayDayVault vault = new PayDayVault{ value: 1 ether }(BASE_SEPOLIA_PROXY, reactive);
        vault.configure(recipient, 0.1 ether, 120);
        vm.stopPrank();

        // The proxy reports no debt for a fresh vault.
        (bool ok, bytes memory ret) =
            BASE_SEPOLIA_PROXY.staticcall(abi.encodeWithSignature("debt(address)", address(vault)));
        assertTrue(ok, "proxy debt() must be callable");
        assertEq(abi.decode(ret, (uint256)), 0, "fresh vault must have zero debt");

        // Simulate the network delivering the callback through the real proxy address.
        // (0xBEEF already holds funds on the fork, so compare the difference.)
        uint256 recipientBefore = recipient.balance;
        vm.warp(vault.nextDue());
        vm.prank(BASE_SEPOLIA_PROXY);
        vault.release(reactive);
        assertEq(recipient.balance, recipientBefore + 0.1 ether);
        assertEq(vault.paymentsCount(), 1);
    }
}
