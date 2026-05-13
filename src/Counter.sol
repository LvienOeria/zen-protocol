// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Warmup: counter with inc/dec, events, and underflow guard
contract Counter {
    uint256 private _count;

    error Underflow();

    event Incremented(address indexed by, uint256 newCount);
    event Decremented(address indexed by, uint256 newCount);

    function count() external view returns (uint256) {
        return _count;
    }

    function inc() external returns (uint256) {
        unchecked {
            ++_count;
        }
        emit Incremented(msg.sender, _count);
        return _count;
    }

    function dec() external returns (uint256) {
        if (_count == 0) revert Underflow();
        unchecked {
            --_count;
        }
        emit Decremented(msg.sender, _count);
        return _count;
    }
}
