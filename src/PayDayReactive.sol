// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { ISystemContract } from "./interfaces/ISystemContract.sol";

/// @title PayDayReactive
/// @notice Reactive contract on Reactive Lasna (chain 5318007). It subscribes
/// to the network's built-in Cron event and, at most once per configured
/// interval, asks the network to deliver a callback to the PayDayVault on the
/// destination chain, which releases the next scheduled payment.
///
/// No server, no keeper, no polling: the network itself wakes this contract
/// up on every Cron tick. The vault is the final authority on whether a
/// payment is due, so a stray or early callback can never move money early.
contract PayDayReactive {
    /// @notice System contract address, shared by Reactive mainnet and Lasna.
    address public constant SYSTEM = 0x8888888888888888888888888888888888888888;
    /// @notice Legacy system contract that emits the Cron events.
    address public constant CRON_SOURCE = 0x0000000000000000000000000000000000fffFfF;
    /// @notice Wildcard for unused topic positions.
    uint256 public constant REACTIVE_IGNORE =
        0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    /// @notice Cron topics, per https://dev.reactive.network/reactive-contracts
    uint256 public constant CRON10_TOPIC0 =
        0x04463f7c1651e6b9774d7f85c85bb94654e3c46ca79b0c16fb16d4183307b687; // ~10 seconds
    uint256 public constant CRON100_TOPIC0 =
        0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70; // ~2 minutes
    uint256 public constant CRON1000_TOPIC0 =
        0xe20b31294d84c3661ddc8f423abb9c70310d0cf172aa2714ead78029b325e3f4; // ~17 minutes

    ISystemContract public constant SYSTEM_CONTRACT = ISystemContract(SYSTEM);

    /// @notice Minimum callback gas limit enforced by the network is 100,000.
    uint64 public constant CALLBACK_GAS_LIMIT = 200_000;

    address public owner;
    address public vault; // PayDayVault on the destination chain
    uint256 public destinationChainId; // e.g. 84532 (Base Sepolia)
    uint256 public intervalSeconds; // minimum seconds between callbacks
    uint256 public cronTopic0; // subscribed Cron topic
    uint256 public lastCallbackAt; // Lasna timestamp of the last requested callback
    uint256 public ticksSeen; // Cron ticks received
    uint256 public callbacksRequested;
    bool public cronActive;

    event CallbackRequested(uint256 indexed nextDueAt, uint256 indexed requestedAt);
    event VaultSet(address indexed vault);
    event IntervalSet(uint256 intervalSeconds);
    event DestinationChainSet(uint256 destinationChainId);
    event CronPaused();
    event CronResumed();

    error NotOwner();
    error NotSystem();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    modifier onlySystem() {
        if (msg.sender != SYSTEM) revert NotSystem();
        _;
    }

    /// @param destinationChainId_ Destination chain, e.g. 84532 for Base Sepolia.
    /// @param intervalSeconds_ Minimum seconds between payment callbacks.
    /// @param cronTopic0_ Cron topic to subscribe to (CRON100_TOPIC0 default).
    constructor(uint256 destinationChainId_, uint256 intervalSeconds_, uint256 cronTopic0_) payable {
        owner = msg.sender;
        destinationChainId = destinationChainId_;
        intervalSeconds = intervalSeconds_;
        cronTopic0 = cronTopic0_;
        _subscribeCron();
    }

    function _subscribeCron() internal {
        SYSTEM_CONTRACT.subscribe(
            block.chainid, CRON_SOURCE, cronTopic0, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE
        );
        cronActive = true;
    }

    function _unsubscribeCron() internal {
        SYSTEM_CONTRACT.unsubscribe(
            block.chainid, CRON_SOURCE, cronTopic0, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE
        );
        cronActive = false;
    }

    /// @notice Called by the system contract when a subscribed log arrives.
    /// Non-Cron logs, ticks before the interval elapsed, and ticks while no
    /// vault is wired are all ignored silently (reverting would still be
    /// billed, so we never revert as a filter).
    function react(ISystemContract.LogRecord memory log_) external onlySystem {
        ticksSeen++;
        if (log_.topic0 != cronTopic0) return;
        if (vault == address(0)) return;
        if (block.timestamp < lastCallbackAt + intervalSeconds) return;

        lastCallbackAt = block.timestamp;
        callbacksRequested++;

        // The first payload argument must be address(0): the network
        // overwrites it with this contract's address so the vault can
        // authenticate the callback.
        bytes memory payload = abi.encodeWithSignature("release(address)", address(0));
        SYSTEM_CONTRACT.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: destinationChainId,
                recipient: vault,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );
        emit CallbackRequested(lastCallbackAt + intervalSeconds, block.timestamp);
    }

    /// @notice Wire the vault after it is deployed (it needs this contract's
    /// address at construction, so the cycle breaks here).
    function setVault(address vault_) external onlyOwner {
        vault = vault_;
        emit VaultSet(vault_);
    }

    function setInterval(uint256 intervalSeconds_) external onlyOwner {
        intervalSeconds = intervalSeconds_;
        emit IntervalSet(intervalSeconds_);
    }

    function setDestinationChainId(uint256 destinationChainId_) external onlyOwner {
        destinationChainId = destinationChainId_;
        emit DestinationChainSet(destinationChainId_);
    }

    /// @notice Stop the Cron ticks (e.g. to pause billing) without losing config.
    function pauseCron() external onlyOwner {
        if (cronActive) _unsubscribeCron();
        emit CronPaused();
    }

    /// @notice Resume the Cron ticks.
    function resumeCron() external onlyOwner {
        if (!cronActive) _subscribeCron();
        emit CronResumed();
    }

    /// @notice Lets the system contract settle fee shortfalls from this
    /// contract's balance. Only the system contract may call it.
    function pay(uint256 amount_) external {
        if (msg.sender != SYSTEM) revert NotSystem();
        payable(msg.sender).transfer(amount_);
    }

    receive() external payable {}
}
