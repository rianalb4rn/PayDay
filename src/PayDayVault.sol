// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title PayDayVault
/// @notice Callback contract on the destination chain (Base Sepolia). It holds
/// the user's ETH and, each time the PayDayReactive contract on Lasna asks
/// (through the Reactive callback proxy), releases one scheduled payment to
/// the configured recipient — but only when the payment is actually due.
///
/// Set it once, forget it: deposit, configure recipient + amount + interval,
/// and every interval the money moves by itself. The owner can top up,
/// reconfigure, pause, or withdraw leftovers at any time.
///
/// Authentication is two-fold, per https://dev.reactive.network/callback-contracts:
/// the caller must be the callback proxy, and the injected first argument
/// must be the authorized reactive contract.
contract PayDayVault {
    /// @notice Callback proxy on the destination chain (Base Sepolia).
    address public immutable callbackProxy;
    /// @notice Authorized PayDayReactive contract on Lasna.
    address public immutable reactive;

    address public owner;
    address public recipient;
    uint256 public amountPerPayment;
    uint256 public intervalSeconds;
    uint256 public nextDue; // destination-chain timestamp of the next payment
    uint256 public totalPaid;
    uint256 public paymentsCount;
    bool public paused;

    event Configured(
        address indexed recipient, uint256 amountPerPayment, uint256 intervalSeconds, uint256 nextDue
    );
    event PaymentReleased(
        address indexed recipient, uint256 amount, uint256 indexed nextDue, uint256 paymentsCount
    );
    /// @param reason 1 = paused, 2 = not due yet, 3 = insufficient balance, 4 = not configured
    event PaymentSkipped(uint8 indexed reason, uint256 nextDue);
    event Deposited(address indexed from, uint256 amount);
    event Withdrawn(address indexed to, uint256 amount);

    error NotOwner();
    error NotProxy();
    error NotReactive();
    error ZeroAddress();
    error ZeroAmount();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor(address callbackProxy_, address reactive_) payable {
        if (callbackProxy_ == address(0) || reactive_ == address(0)) revert ZeroAddress();
        callbackProxy = callbackProxy_;
        reactive = reactive_;
        owner = msg.sender;
    }

    receive() external payable {
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Top up the vault.
    function deposit() external payable {
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Set (or change) the payment plan. The first call arms the first
    /// payment `intervalSeconds` from now; later calls keep the existing
    /// `nextDue` so a reconfiguration never pays twice in a row.
    function configure(address recipient_, uint256 amountPerPayment_, uint256 intervalSeconds_)
        external
        onlyOwner
    {
        if (recipient_ == address(0)) revert ZeroAddress();
        if (amountPerPayment_ == 0 || intervalSeconds_ == 0) revert ZeroAmount();
        recipient = recipient_;
        amountPerPayment = amountPerPayment_;
        intervalSeconds = intervalSeconds_;
        if (nextDue == 0) nextDue = block.timestamp + intervalSeconds_;
        emit Configured(recipient_, amountPerPayment_, intervalSeconds_, nextDue);
    }

    /// @notice Called by the Reactive callback proxy. `reactive_` is injected
    /// by the network with the address of the reactive contract that
    /// requested the callback. Never pays early: when the payment is not due
    /// (or the vault is paused / unfunded / unconfigured) it simply records
    /// a skip instead of reverting, because a failed callback still bills
    /// the vault.
    function release(address reactive_) external {
        if (msg.sender != callbackProxy) revert NotProxy();
        if (reactive_ != reactive) revert NotReactive();
        if (paused) {
            emit PaymentSkipped(1, nextDue);
            return;
        }
        if (recipient == address(0) || amountPerPayment == 0) {
            emit PaymentSkipped(4, nextDue);
            return;
        }
        if (block.timestamp < nextDue) {
            emit PaymentSkipped(2, nextDue);
            return;
        }
        if (address(this).balance < amountPerPayment) {
            emit PaymentSkipped(3, nextDue);
            return;
        }

        totalPaid += amountPerPayment;
        paymentsCount++;
        nextDue = block.timestamp + intervalSeconds;
        payable(recipient).transfer(amountPerPayment);
        emit PaymentReleased(recipient, amountPerPayment, nextDue, paymentsCount);
    }

    /// @notice Lets the callback proxy settle callback-fee shortfalls from
    /// this contract's balance. Only the proxy may call it.
    function pay(uint256 amount_) external {
        if (msg.sender != callbackProxy) revert NotProxy();
        payable(msg.sender).transfer(amount_);
    }

    function pause() external onlyOwner {
        paused = true;
    }

    function unpause() external onlyOwner {
        paused = false;
    }

    /// @notice Reclaim leftover funds. Only the owner.
    function withdraw(uint256 amount_) external onlyOwner {
        payable(owner).transfer(amount_);
        emit Withdrawn(owner, amount_);
    }
}
