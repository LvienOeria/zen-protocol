// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Counter} from "../src/Counter.sol";

contract CounterTest is Test {
    Counter public counter;

    event Incremented(address indexed by, uint256 newCount);
    event Decremented(address indexed by, uint256 newCount);

    function setUp() public {
        counter = new Counter();
    }

    function test_InitialCount() public {
        assertEq(counter.count(), 0);
    }

    function test_Inc() public {
        uint256 c = counter.inc();
        assertEq(c, 1);
        assertEq(counter.count(), 1);
    }

    function test_IncEmitsEvent() public {
        vm.expectEmit(true, true, false, true);
        emit Incremented(address(this), 1);
        counter.inc();
    }

    function test_Dec() public {
        counter.inc();
        counter.inc();
        uint256 c = counter.dec();
        assertEq(c, 1);
        assertEq(counter.count(), 1);
    }

    function test_DecEmitsEvent() public {
        counter.inc();
        vm.expectEmit(true, true, false, true);
        emit Decremented(address(this), 0);
        counter.dec();
    }

    function test_RevertWhen_DecOnZero() public {
        vm.expectRevert(Counter.Underflow.selector);
        counter.dec();
    }

    function testFuzz_Inc(uint8 times) public {
        vm.assume(times > 0);
        uint256 start = counter.count();
        for (uint8 i = 0; i < times; i++) {
            counter.inc();
        }
        assertEq(counter.count(), start + times);
    }

    function testFuzz_IncDecSequence(uint8 n) public {
        vm.assume(n > 0);
        uint256 start = counter.count();
        for (uint8 i = 0; i < n; i++) {
            counter.inc();
        }
        assertEq(counter.count(), start + n);
        for (uint8 i = 0; i < n; i++) {
            counter.dec();
        }
        assertEq(counter.count(), start);
    }
}
