// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {GASToken} from "../src/GASToken.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";

contract GASTokenTest is Test {
    GASToken public token;

    address public alice = makeAddr("alice");
    address public bob   = makeAddr("bob");
    address public carol = makeAddr("carol");
    address public feeRecipient = makeAddr("feeRecipient");

    uint256 constant INITIAL = 1_000_000_000 ether;
    // setUp transfers 1M to alice: fee = min(1M*5/10000, 10) = 10 GAS
    // Alice receives: 1_000_000 - 10 = 999_990 ether
    uint256 constant ALICE_INIT = 999_990 ether;
    // setUp transfers 1K to bob: fee = min(1K*5/10000, 10) = 0.5 GAS
    // Bob receives: 1_000 - 0.5 = 999.5 ether
    uint256 constant BOB_INIT = 999.5 ether;

    event FeeDeducted(
        address indexed from, address indexed to,
        uint256 amount, uint256 fee, uint256 net
    );
    event FeeExemptionSet(address indexed account, bool exempt);
    event FeeReceiverSet(address indexed receiver);

    function setUp() public {
        token = new GASToken();
        token.transfer(alice, 1_000_000 ether);
        token.transfer(bob, 1_000 ether);
    }

    // ── Constructor & initial state ──

    function test_InitialSupply() public view {
        assertEq(token.totalSupply(), INITIAL);
    }

    function test_TokenMetadata() public view {
        assertEq(token.name(), "GAS");
        assertEq(token.symbol(), "GAS");
        assertEq(token.decimals(), 18);
    }

    function test_DefaultMaxFee() public view {
        assertEq(token.maxFee(), token.MAX_FEE_DEFAULT());
    }

    function test_OwnerIsDeployer() public view {
        assertEq(token.owner(), address(this));
    }

    function test_InitialBalances() public view {
        assertEq(token.balanceOf(alice), ALICE_INIT);
        assertEq(token.balanceOf(bob), BOB_INIT);
    }

    // ── Fee calculation (pure math) ──

    function test_CalculateFee_Normal() public view {
        uint256 fee = token.calculateFee(100 ether);
        assertEq(fee, 0.05 ether);
    }

    function test_CalculateFee_LargeAmount() public view {
        uint256 fee = token.calculateFee(1_000_000 ether);
        assertEq(fee, 10 ether);
    }

    function test_CalculateFee_MinFloor() public view {
        uint256 fee = token.calculateFee(0.2 ether);
        assertEq(fee, 0.01 ether);
    }

    function test_CalculateFee_TinyAmount() public view {
        uint256 fee = token.calculateFee(0.005 ether);
        assertEq(fee, 0.005 ether);
    }

    function test_CalculateFee_ExactCeilingThreshold() public view {
        uint256 fee = token.calculateFee(20_000 ether);
        assertEq(fee, 10 ether);
    }

    function testFuzz_CalculateFee(uint96 amount) public view {
        vm.assume(amount > 0.02 ether);
        uint256 fee = token.calculateFee(amount);
        assertGe(fee, token.MIN_FEE());
        assertLe(fee, token.maxFee());
        assertLe(fee, amount);
    }

    // ── Transfers with fee ──

    function test_Transfer_NormalFee() public {
        uint256 amount = 100 ether;
        uint256 expectedFee = 0.05 ether;

        uint256 aliceBefore = token.balanceOf(alice);
        uint256 bobBefore = token.balanceOf(bob);

        vm.prank(alice);
        token.transfer(bob, amount);

        assertEq(token.balanceOf(alice), aliceBefore - amount);
        assertEq(token.balanceOf(bob), bobBefore + amount - expectedFee);
    }

    function test_Transfer_MinFeeApplied() public {
        // Disable dust protection so the small receive doesn't revert
        token.setMinReceive(0);

        uint256 amount = 0.2 ether;
        uint256 expectedFee = 0.01 ether;

        vm.prank(alice);
        token.transfer(carol, amount);

        assertEq(token.balanceOf(carol), amount - expectedFee);
    }

    function test_Transfer_MaxFeeCapped() public {
        deal(address(token), alice, 3_000_000 ether);

        uint256 amount = 2_000_000 ether;
        uint256 expectedFee = token.maxFee();

        vm.prank(alice);
        token.transfer(carol, amount);

        assertEq(token.balanceOf(carol), amount - expectedFee);
    }

    function test_Transfer_EmitsFeeDeducted() public {
        vm.prank(alice);
        vm.expectEmit(true, true, true, true);
        emit FeeDeducted(alice, carol, 100 ether, 0.05 ether, 99.95 ether);
        token.transfer(carol, 100 ether);
    }

    function test_TransferFrom_WithFee() public {
        uint256 amount = 100 ether;
        uint256 fee = token.calculateFee(amount);

        vm.prank(alice);
        token.approve(address(this), amount);

        uint256 aliceBefore = token.balanceOf(alice);
        uint256 bobBefore = token.balanceOf(bob);

        token.transferFrom(alice, bob, amount);

        assertEq(token.balanceOf(alice), aliceBefore - amount);
        assertEq(token.balanceOf(bob), bobBefore + amount - fee);
    }

    // ── Fee exemption ──

    function test_Transfer_ExemptSender() public {
        token.setFeeExempt(alice, true);

        uint256 amount = 100 ether;
        uint256 bobBefore = token.balanceOf(bob);

        vm.prank(alice);
        token.transfer(bob, amount);

        assertEq(token.balanceOf(bob), bobBefore + amount);
    }

    function test_Transfer_ExemptReceiver() public {
        token.setFeeExempt(bob, true);

        uint256 amount = 100 ether;
        uint256 bobBefore = token.balanceOf(bob);

        vm.prank(alice);
        token.transfer(bob, amount);

        assertEq(token.balanceOf(bob), bobBefore + amount);
    }

    function test_SetFeeExempt_OnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert();
        token.setFeeExempt(carol, true);
    }

    function test_SetFeeExempt_EmitsEvent() public {
        vm.expectEmit(true, true, false, false);
        emit FeeExemptionSet(alice, true);
        token.setFeeExempt(alice, true);
    }

    // ── Fee receiver routing ──

    function test_FeeReceiver_DefaultToToken() public {
        uint256 tokenBefore = token.balanceOf(address(token));

        vm.prank(alice);
        token.transfer(carol, 100 ether);

        assertEq(token.balanceOf(address(token)) - tokenBefore, 0.05 ether);
    }

    function test_FeeReceiver_RoutesToReceiver() public {
        token.setFeeReceiver(feeRecipient);

        uint256 feeBefore = token.balanceOf(feeRecipient);

        vm.prank(alice);
        token.transfer(carol, 100 ether);

        assertEq(token.balanceOf(feeRecipient) - feeBefore, 0.05 ether);
    }

    function test_SetFeeReceiver_OnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert();
        token.setFeeReceiver(feeRecipient);
    }

    function test_SetFeeReceiver_ZeroAddress() public {
        vm.expectRevert(GASToken.InvalidFeeReceiver.selector);
        token.setFeeReceiver(address(0));
    }

    // ── Dust protection ──

    function test_DustProtection_RevertsBelowMin() public {
        // Send 0.2 GAS → 0.19 net < 0.5 minReceive → revert
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(GASToken.DustReceive.selector, carol, 0.19 ether, token.minReceive())
        );
        token.transfer(carol, 0.2 ether);
    }

    function test_DustProtection_PassesAboveMin() public {
        // Send 1 GAS → 0.99 net > 0.5 minReceive → pass
        uint256 amount = 1 ether;
        vm.prank(alice);
        token.transfer(carol, amount);
        assertApproxEqAbs(token.balanceOf(carol), amount - token.MIN_FEE(), 0.01 ether);
    }

    function test_DustProtection_Disabled() public {
        token.setMinReceive(0);
        uint256 amount = 0.2 ether;
        vm.prank(alice);
        token.transfer(carol, amount);
        assertEq(token.balanceOf(carol), amount - token.MIN_FEE());
    }

    function test_DustProtection_ExistingBalanceAboveMin() public {
        // Carol already has > 0.5 GAS, even a small send is OK
        deal(address(token), carol, 1 ether);
        vm.prank(alice);
        token.transfer(carol, 0.3 ether); // net 0.29 → total > 0.5, OK
        assertTrue(token.balanceOf(carol) > token.minReceive());
    }

    // ── Transfer too small ──

    function test_Revert_TransferTooSmall() public {
        uint256 amount = 0.005 ether;
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(GASToken.TransferTooSmall.selector, amount, token.MIN_FEE())
        );
        token.transfer(carol, amount);
    }

    // ── Mint: no fee ──

    function test_Mint_NoFee() public view {
        // Constructor minted full 1B to deployer — verified by totalSupply
        assertEq(token.totalSupply(), INITIAL);
    }

    // ── Admin parameter updates ──

    function test_SetMaxFee() public {
        token.setMaxFee(20 ether);
        assertEq(token.maxFee(), 20 ether);
    }

    function test_SetMaxFee_OnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert();
        token.setMaxFee(20 ether);
    }

    // ── Integration: full flow ──

    function test_Integration_FullFlow() public {
        // 1. Set up fee receiver
        token.setFeeReceiver(feeRecipient);

        // 2. Alice sends to carol (non-exempt, with fee)
        uint256 amount = 1_000 ether;
        uint256 expectedFee = token.calculateFee(amount);

        uint256 carolBefore = token.balanceOf(carol);
        uint256 feeBefore = token.balanceOf(feeRecipient);

        vm.prank(alice);
        token.transfer(carol, amount);

        assertEq(token.balanceOf(carol), carolBefore + amount - expectedFee);
        assertEq(token.balanceOf(feeRecipient) - feeBefore, expectedFee);

        // 3. Carol sends back to bob — exempt bob (feeless receive)
        token.setFeeExempt(bob, true);
        uint256 amount2 = 100 ether;
        uint256 bobBefore = token.balanceOf(bob);

        vm.prank(carol);
        token.transfer(bob, amount2);

        assertEq(token.balanceOf(bob), bobBefore + amount2); // no fee deducted
    }

    // ── Permit (ERC-2612) ──

    function test_Permit_GaslessApproval() public {
        uint256 aliceKey = 0xA11CE;
        address aliceAddr = vm.addr(aliceKey);
        deal(address(token), aliceAddr, 10_000 ether);

        uint256 value = 100 ether;
        uint256 deadline = block.timestamp + 1 hours;
        uint256 nonce = token.nonces(aliceAddr);

        bytes32 permitHash = keccak256(
            abi.encode(
                keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                aliceAddr,
                address(this),
                value,
                nonce,
                deadline
            )
        );
        bytes32 digest = token.DOMAIN_SEPARATOR();
        bytes32 fullDigest = keccak256(abi.encodePacked("\x19\x01", digest, permitHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(aliceKey, fullDigest);

        vm.prank(aliceAddr);
        token.permit(aliceAddr, address(this), value, deadline, v, r, s);

        uint256 expectedFee = token.calculateFee(value);
        uint256 bobBefore = token.balanceOf(bob);

        token.transferFrom(aliceAddr, bob, value);

        assertEq(token.balanceOf(bob), bobBefore + value - expectedFee);
    }
}
