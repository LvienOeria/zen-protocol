// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {GASToken} from "../src/GASToken.sol";
import {BurnSplitEngine} from "../src/BurnSplitEngine.sol";
import {VRFCoordinatorV2_5Mock} from "@chainlink/contracts/vrf/mocks/VRFCoordinatorV2_5Mock.sol";

/// @notice Deploys the full GAS Protocol on local anvil or Arbitrum testnet.
///         Usage:
///           anvil                      # Terminal 1
///           forge script script/Deploy.s.sol --rpc-url http://localhost:8545 --broadcast
contract DeployScript is Script {
    GASToken public token;
    VRFCoordinatorV2_5Mock public vrfMock;
    BurnSplitEngine public engine;

    function run() public {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerKey);

        // 1. Deploy token
        token = new GASToken();
        console.log("GASToken:", address(token));

        // 2. Deploy VRF mock (for local / testnet; replace with real coordinator on mainnet)
        vrfMock = new VRFCoordinatorV2_5Mock(100, 1 gwei, 1e15);
        console.log("VRFCoordinatorMock:", address(vrfMock));

        // 3. Create VRF subscription
        uint256 subId = vrfMock.createSubscription();
        vrfMock.fundSubscription(subId, 1_000 ether);
        console.log("VRF Subscription ID:", subId);

        // 4. Deploy engine
        bytes32 keyHash = bytes32(uint256(0x1234)); // mock keyHash
        engine = new BurnSplitEngine(
            address(token),
            address(vrfMock),
            keyHash,
            subId
        );
        console.log("BurnSplitEngine:", address(engine));

        // 5. Add engine as VRF consumer
        vrfMock.addConsumer(subId, address(engine));

        // 6. Transfer token ownership to engine (so engine can call setMaxFee)
        token.transferOwnership(address(engine));

        // 7. Wire engine as fee receiver & exempt from fees
        token.setFeeExempt(address(engine), true);
        token.setFeeReceiver(address(engine));

        // 8. Unpause engine
        engine.unpause();

        vm.stopBroadcast();

        // ── Summary ──
        console.log("--- Deployment Complete ---");
        console.log("GASToken address:       ", address(token));
        console.log("BurnSplitEngine address:", address(engine));
        console.log("VRF Subscription:       ", subId);
        console.log("Phase:                  ", engine.getCurrentPhase());
        console.log("Max fee cap:            ", engine.currentMaxGasCap());
    }
}
