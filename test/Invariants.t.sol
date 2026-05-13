// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {GASToken} from "../src/GASToken.sol";
import {BurnSplitEngine} from "../src/BurnSplitEngine.sol";
import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/vrf/mocks/VRFCoordinatorV2_5Mock.sol";

contract Invariants is Test {
    GASToken public token;
    BurnSplitEngine public engine;
    VRFCoordinatorV2_5Mock public vrf;

    uint256 constant INITIAL = 1_000_000_000 ether;

    address alice = makeAddr("a");
    address bob   = makeAddr("b");
    address carol = makeAddr("c");

    function setUp() public {
        token = new GASToken();
        vrf = new VRFCoordinatorV2_5Mock(100, 1 gwei, 1e15);
        uint256 subId = vrf.createSubscription();
        vrf.fundSubscription(subId, 1_000 ether);

        engine = new BurnSplitEngine(address(token), address(vrf), bytes32(uint256(0x1)), subId);
        vrf.addConsumer(subId, address(engine));
        token.setFeeExempt(address(engine), true);
        token.setFeeReceiver(address(engine));
        engine.unpause();

        token.setMinReceive(0);
        token.transfer(alice, 1_000_000 ether);
        token.transfer(bob, 500_000 ether);
        token.transfer(carol, 100_000 ether);
        token.setMinReceive(0.5 ether);

        // Execute random sequence of transfers/distributions/claims
        address[3] memory actors = [alice, bob, carol];
        for (uint256 i = 0; i < 60; i++) {
            uint256 r = uint256(keccak256(abi.encode(i, block.prevrandao)));
            uint256 action = r % 5;

            if (action == 0 || action == 1) {
                // Transfer between actors
                uint256 fi = r % 3;
                uint256 ti = (r / 3) % 3;
                if (fi == ti) continue;
                address from = actors[fi];
                address to = actors[ti];
                uint256 bal = token.balanceOf(from);
                uint256 amt = bal > 1e18 ? (r % (bal / 1e18)) * 1e18 + 1e18 : 1e18;
                if (amt < 1e18 || amt > bal) continue;
                token.setMinReceive(0);
                vm.prank(from);
                try token.transfer(to, amt) {} catch {}
                token.setMinReceive(0.5 ether);
            } else if (action == 2) {
                // Distribution
                vm.warp(block.timestamp + 86500);
                try engine.triggerDistribution() {} catch {}
            } else if (action == 3) {
                // Claim rewards
                for (uint256 j = 0; j < 3; j++) {
                    vm.prank(actors[j]);
                    try engine.claimRewards() {} catch {}
                }
            } else {
                // VRF fulfillment (mock)
                try vrf.fulfillRandomWords(1, address(engine)) {} catch {}
            }
        }
    }

    /// @dev invariant: total supply ≤ genesis supply - total burned
    function test_Invariant_Supply_LE_GenesisMinusBurned() public {
        uint256 burned = engine.totalBurned();
        uint256 supply = token.totalSupply();
        assertLe(supply, INITIAL - burned);
    }

    /// @dev invariant: engine token balance covers virtual pool
    function test_Invariant_EngineBalance_CoversPool() public {
        uint256 engineBal = token.balanceOf(address(engine));
        uint256 prop = engine.proportionalPool();
        uint256 lotto = engine.lotteryPool();
        assertGe(engineBal, prop + lotto);
    }

    /// @dev invariant: each individual pool ≤ engine balance
    function test_Invariant_Pool_LTE_EngineBalance() public {
        uint256 engineBal = token.balanceOf(address(engine));
        assertLe(engine.proportionalPool(), engineBal);
        assertLe(engine.lotteryPool(), engineBal);
    }

    /// @dev invariant: total supply = initial - burned + mint (and mint is 0 after genesis)
    function test_Invariant_SupplyAndBurned_SumEqualsGenesis() public {
        assertEq(token.totalSupply() + engine.totalBurned(), INITIAL);
    }
}
