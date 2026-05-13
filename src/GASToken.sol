// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Ownable2Step} from "@openzeppelin/contracts/access/Ownable2Step.sol";

interface IFeeCallback {
    function onFeeDeducted(address from, address to, uint256 amount, uint256 fee) external;
}

/// @notice GAS token — embedded protocol fee on every non-exempt transfer.
///         Fee = clamp(amount * 0.05%, 0.01 GAS, maxFee).
contract GASToken is ERC20, ERC20Permit, Ownable2Step {
    uint256 public constant MIN_FEE = 0.01 ether;       // 0.01 GAS floor
    uint256 public constant MAX_FEE_DEFAULT = 10 ether; // 10 GAS ceiling
    uint256 public constant FEE_BPS = 5;                 // 0.05%
    uint256 public constant BPS_DENOMINATOR = 10_000;

    uint256 public maxFee;
    address public feeReceiver;
    uint256 public minReceive = 0.5 ether;               // 0.5 GAS dust floor

    mapping(address => bool) public feeExempt;

    event FeeDeducted(
        address indexed from, address indexed to,
        uint256 amount, uint256 fee, uint256 net
    );
    event FeeExemptionSet(address indexed account, bool exempt);
    event FeeReceiverSet(address indexed receiver);
    event MaxFeeUpdated(uint256 oldMax, uint256 newMax);
    event MinReceiveUpdated(uint256 oldMin, uint256 newMin);

    error TransferTooSmall(uint256 amount, uint256 minFee);
    error DustReceive(address to, uint256 net, uint256 minReceive);
    error InvalidFeeReceiver();

    constructor()
        ERC20("GAS", "GAS")
        ERC20Permit("GAS")
        Ownable(msg.sender)
    {
        _mint(msg.sender, 1_000_000_000 ether); // 1B total supply
        maxFee = MAX_FEE_DEFAULT;
    }

    // ── Admin ──

    function setFeeReceiver(address receiver) external onlyOwner {
        if (receiver == address(0)) revert InvalidFeeReceiver();
        feeReceiver = receiver;
        emit FeeReceiverSet(receiver);
    }

    function setFeeExempt(address account, bool exempt) external onlyOwner {
        feeExempt[account] = exempt;
        emit FeeExemptionSet(account, exempt);
    }

    function setMaxFee(uint256 newMax) external onlyOwner {
        emit MaxFeeUpdated(maxFee, newMax);
        maxFee = newMax;
    }

    function setMinReceive(uint256 newMin) external onlyOwner {
        emit MinReceiveUpdated(minReceive, newMin);
        minReceive = newMin;
    }

    // ── Burn (used by engine to destroy 40% of fees) ──

    function burn(uint256 amount) external {
        _update(msg.sender, address(0), amount);
    }

    // ── Public: fee preview ──

    function calculateFee(uint256 amount) public view returns (uint256) {
        uint256 fee = amount * FEE_BPS / BPS_DENOMINATOR;
        if (fee < MIN_FEE) fee = MIN_FEE;
        if (fee > maxFee) fee = maxFee;
        if (fee > amount) fee = amount;
        return fee;
    }

    // ── OZ v5 _update override ──

    function _update(address from, address to, uint256 amount) internal override {
        // 1. Mint / burn: no fee
        if (from == address(0) || to == address(0)) {
            super._update(from, to, amount);
            return;
        }

        // 2. Whitelist exemption
        if (feeExempt[from] || feeExempt[to]) {
            super._update(from, to, amount);
            return;
        }

        // 3. Compute fee
        uint256 fee = calculateFee(amount);
        if (fee >= amount) revert TransferTooSmall(amount, MIN_FEE);
        uint256 net = amount - fee;

        // 4. Transfer net to recipient
        super._update(from, to, net);

        // 5. Route fee
        address receiver = feeReceiver != address(0) ? feeReceiver : address(this);
        super._update(from, receiver, fee);

        // 6. Notify engine if it implements IFeeCallback
        if (feeReceiver != address(0) && feeReceiver.code.length > 0) {
            IFeeCallback(feeReceiver).onFeeDeducted(from, to, amount, fee);
        }

        // 7. Dust check on recipient
        uint256 recipientBalance = balanceOf(to);
        if (recipientBalance > 0 && recipientBalance < minReceive) {
            revert DustReceive(to, net, minReceive);
        }

        emit FeeDeducted(from, to, amount, fee, net);
    }
}
