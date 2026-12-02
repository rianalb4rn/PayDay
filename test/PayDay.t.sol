// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { Test } from "forge-std/Test.sol";
import { PayDayVault } from "../src/PayDayVault.sol";
import { PayDayReactive } from "../src/PayDayReactive.sol";
import { ISystemContract } from "../src/interfaces/ISystemContract.sol";

/// @notice Minimal stand-in for the Reactive system contract. In tests its
/// code is etched at the real SYSTEM address so the reactive contract talks
/// to it exactly like on Lasna. It only records what it was asked to do.
contract MockSystem {
    struct Subscription {
        uint256 chainId;
        address contractAddr;
        uint256 topic0;
    }

    struct CallbackReq {
        uint256 chainId;
        address recipient;
        uint64 gasLimit;
        bytes payload;
    }

    Subscription[] public subscriptions;
    CallbackReq[] public callbacks;

    function subscribe(uint256 chainId_, address contract_, uint256 topic0_, uint256, uint256, uint256)
        external
    {
        subscriptions.push(Subscription(chainId_, contract_, topic0_));
    }

    function unsubscribe(uint256, address, uint256, uint256, uint256, uint256) external {}

    function requestCallbackV_1_0(ISystemContract.CallbackConfiguration_V_1_0 memory cfg) external {
        callbacks.push(CallbackReq(cfg.chainId, cfg.recipient, cfg.gasLimit, cfg.payload));
    }

    function subscriptionCount() external view returns (uint256) {
        return subscriptions.length;
    }

    function callbackCount() external view returns (uint256) {
        return callbacks.length;
    }
}

contract PayDayTest is Test {
    address constant SYSTEM = 0x8888888888888888888888888888888888888888;
    address constant CRON_SOURCE = 0x0000000000000000000000000000000000fffFfF;
    uint256 constant CRON100 =
        0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70;
    uint256 constant CRON10 =
        0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687;
    uint256 constant BASE_SEPOLIA = 84532;

    PayDayVault vault;
    PayDayReactive reactive;

    address owner = address(0xA11CE);
    address recipient = address(0xBEEF);
    address proxy = address(0x1234); // mock callback proxy

    function setUp() public {
        // Etch the mock system contract at the real SYSTEM address.
        MockSystem mock = new MockSystem();
        vm.etch(SYSTEM, address(mock).code);
        vm.deal(owner, 10 ether);

        vm.startPrank(owner);
        reactive = new PayDayReactive(BASE_SEPOLIA, 120, CRON100);
        vault = new PayDayVault{ value: 1 ether }(proxy, address(reactive));
        vault.configure(recipient, 0.1 ether, 120);
        reactive.setVault(address(vault));
        vm.stopPrank();
    }

    function _cronLog(uint256 topic0) internal pure returns (ISystemContract.LogRecord memory) {
        return ISystemContract.LogRecord({
            chainId: 5318007,
            contractAddress: CRON_SOURCE,
            topic0: topic0,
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
    }

    // ---- Vault ----

    function testVaultPaysWhenDue() public {
        vm.warp(vault.nextDue());
        uint256 before = recipient.balance;
        vm.prank(proxy);
        vault.release(address(reactive));
        assertEq(recipient.balance, before + 0.1 ether);
        assertEq(vault.paymentsCount(), 1);
        assertEq(vault.totalPaid(), 0.1 ether);
    }

    function testVaultSkipsWhenNotDue() public {
        uint256 before = recipient.balance;
        vm.prank(proxy);
        vault.release(address(reactive));
        assertEq(recipient.balance, before);
        assertEq(vault.paymentsCount(), 0);
    }

    function testVaultRejectsWrongCaller() public {
        vm.warp(vault.nextDue());
        vm.prank(address(0xDEAD));
        vm.expectRevert(PayDayVault.NotProxy.selector);
        vault.release(address(reactive));
    }

    function testVaultRejectsWrongReactive() public {
        vm.warp(vault.nextDue());
        vm.prank(proxy);
        vm.expectRevert(PayDayVault.NotReactive.selector);
        vault.release(address(0xDEAD));
    }

    function testVaultSkipsWhenPaused() public {
        vm.prank(owner);
        vault.pause();
        vm.warp(vault.nextDue());
        uint256 before = recipient.balance;
        vm.prank(proxy);
        vault.release(address(reactive));
        assertEq(recipient.balance, before);
        assertEq(vault.paymentsCount(), 0);
    }

    function testVaultSkipsWhenUnfunded() public {
        vm.prank(owner);
        vault.withdraw(1 ether);
        vm.warp(vault.nextDue());
        vm.prank(proxy);
        vault.release(address(reactive));
        assertEq(vault.paymentsCount(), 0);
    }

    function testVaultOnlyOwnerConfigures() public {
        vm.prank(address(0xDEAD));
        vm.expectRevert(PayDayVault.NotOwner.selector);
        vault.configure(recipient, 0.1 ether, 120);
    }

    function testVaultWithdrawOwnerOnly() public {
        vm.prank(address(0xDEAD));
        vm.expectRevert(PayDayVault.NotOwner.selector);
        vault.withdraw(0.1 ether);
        vm.prank(owner);
        vault.withdraw(0.1 ether);
        assertEq(owner.balance, 9.1 ether); // 10 - 1 funded + 0.1 withdrawn
    }

    // ---- Reactive ----

    function testReactiveSubscribesCronOnDeploy() public view {
        MockSystem system = MockSystem(SYSTEM);
        assertEq(system.subscriptionCount(), 1);
        (uint256 chainId, address contractAddr, uint256 topic0) = system.subscriptions(0);
        assertEq(chainId, block.chainid);
        assertEq(contractAddr, CRON_SOURCE);
        assertEq(topic0, CRON100);
    }

    function testReactiveRequestsCallbackWhenDue() public {
        vm.warp(block.timestamp + 120);
        vm.prank(SYSTEM);
        reactive.react(_cronLog(CRON100));
        MockSystem system = MockSystem(SYSTEM);
        assertEq(system.callbackCount(), 1);
        (uint256 chainId, address recipient_, uint64 gasLimit, bytes memory payload) =
            system.callbacks(0);
        assertEq(chainId, BASE_SEPOLIA);
        assertEq(recipient_, address(vault));
        assertGe(gasLimit, 100_000);
        // Payload must be exactly release(address(0)) — the network
        // overwrites the first argument with this contract's address.
        assertEq(payload, abi.encodeWithSignature("release(address)", address(0)));
    }

    function testReactiveRateLimitsCallbacks() public {
        vm.warp(block.timestamp + 120);
        vm.startPrank(SYSTEM);
        reactive.react(_cronLog(CRON100));
        reactive.react(_cronLog(CRON100));
        reactive.react(_cronLog(CRON100));
        vm.stopPrank();
        assertEq(MockSystem(SYSTEM).callbackCount(), 1);
        assertEq(reactive.callbacksRequested(), 1);
        assertEq(reactive.ticksSeen(), 3);
    }

    function testReactiveIgnoresOtherTopics() public {
        vm.warp(block.timestamp + 120);
        vm.prank(SYSTEM);
        reactive.react(_cronLog(CRON10));
        assertEq(MockSystem(SYSTEM).callbackCount(), 0);
    }

    function testReactiveOnlySystem() public {
        vm.prank(address(0xDEAD));
        vm.expectRevert(PayDayReactive.NotSystem.selector);
        reactive.react(_cronLog(CRON100));
    }

    function testReactivePauseResumeCron() public {
        assertTrue(reactive.cronActive());
        vm.prank(owner);
        reactive.pauseCron();
        assertFalse(reactive.cronActive());
        vm.prank(owner);
        reactive.resumeCron();
        assertTrue(reactive.cronActive());
    }

    // ---- Full loop: Cron tick -> callback request -> proxy delivery -> payment ----

    function testFullLoopPaysRecipient() public {
        // 1. Cron tick arrives after the interval.
        vm.warp(block.timestamp + 120);
        vm.prank(SYSTEM);
        reactive.react(_cronLog(CRON100));
        assertEq(MockSystem(SYSTEM).callbackCount(), 1);

        // 2. The network delivers the callback through the proxy.
        uint256 before = recipient.balance;
        vm.prank(proxy);
        vault.release(address(reactive));

        // 3. The scheduled payment lands.
        assertEq(recipient.balance, before + 0.1 ether);
        assertEq(vault.paymentsCount(), 1);

        // 4. The next tick is too early: a callback is requested only after
        // another full interval, and the vault would skip it anyway.
        vm.prank(SYSTEM);
        reactive.react(_cronLog(CRON100));
        assertEq(MockSystem(SYSTEM).callbackCount(), 1);
    }
}
