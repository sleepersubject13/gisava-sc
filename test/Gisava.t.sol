// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {Gisava} from "../src/Gisava.sol";

import {MockUSDC} from "../src/mocks/MockUSDC.sol";
import {MockDAI} from "../src/mocks/MockDAI.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract GisavaTest is Test {
    Gisava public gisava;

    MockUSDC public mockUSDC;
    MockDAI public mockDAI;

    address public alice;
    address public bob;

    function setUp() public {
        gisava = new Gisava();
        mockUSDC = new MockUSDC();
        mockDAI = new MockDAI();

        gisava.addSupportedToken(address(mockUSDC));
        gisava.addSupportedToken(address(mockDAI));

        alice = makeAddr("alice");
        bob = makeAddr("bob");

        // Fund test accounts with some ETH
        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    function testDepositNative() public {
        vm.prank(alice);

        gisava.depositNative{value: 5 ether}();

        assertEq(gisava.nativeBalances(alice), 5 ether);

        assertEq(address(gisava).balance, 5 ether);
    }

    function testWithdrawNative() public {
        // Alice is interracting with the SC
        vm.prank(alice);

        // She deposit 15 ETH
        gisava.depositNative{value: 15 ether}();

        // Bob is now interracting with the SC
        vm.prank(bob);

        // He deposits 5 ETH
        gisava.depositNative{value: 5 ether}();

        // Alice should now have a balance of 15 ETH
        assertEq(gisava.nativeBalances(alice), 15 ether);

        // ...and Bob a balance of 5 ETH
        assertEq(gisava.nativeBalances(bob), 5 ether);

        // An invariant we need to make sure holds is the native balance available
        // is a summation of all the native balances of Bob and Alice
        assertEq(address(gisava).balance, 20 ether);

        // Alice is now back to interracting with the SC
        vm.prank(alice);

        // She withdraws 5 ETH from her prev balance of 15 ETH
        gisava.withdrawNative(5 ether);
        // ... Her balance should now be 10 ETH
        assertEq(gisava.nativeBalances(alice), 10 ether);
    }

    function testRevertWhenInsufficientBalance() public {
        vm.prank(alice);

        vm.expectRevert(Gisava.InsufficientBalance.selector);

        gisava.withdrawNative(1 ether);
    }

    function testRevertZeroAmount() public {
        vm.prank(alice);

        vm.expectRevert(Gisava.ZeroAmount.selector);

        gisava.withdrawNative(0 ether);
    }

    function testUsersHaveIndependentBalances() public {
        // Alice deposits 2 ETH
        vm.prank(alice);
        gisava.depositNative{value: 2 ether}();

        // Bob deposits 3 ETH
        vm.prank(bob);
        gisava.depositNative{value: 3 ether}();

        // Each user should have their own recorded balance
        assertEq(gisava.nativeBalances(alice), 2 ether);
        assertEq(gisava.nativeBalances(bob), 3 ether);

        // The contract holds the combined deposits. Invariant should hold...
        assertEq(address(gisava).balance, 5 ether);
    }

    function testDepositToken() public {
        // Give Alice 100 mUSDC
        uint256 amount = 100 * 10 ** mockUSDC.decimals();

        mockUSDC.transfer(alice, amount);

        // Alice approves GISAVA to spend her tokens
        vm.prank(alice);
        mockUSDC.approve(address(gisava), amount);

        // Alice deposits her tokens
        vm.prank(alice);
        gisava.depositToken(mockUSDC, amount);

        // Verify Alice's internal balance
        assertEq(gisava.tokenBalances(alice, address(mockUSDC)), amount);

        // Verify GISAVA actually received the tokens
        assertEq(mockUSDC.balanceOf(address(gisava)), amount);

        // Verify Alice's wallet balance
        assertEq(mockUSDC.balanceOf(alice), 0);
    }

    // The tx will revert because Alice will not have approved the
    // piggy bank to send on her behalf
    function testDepositWithoutApprovalReverts() public {
        uint256 amount = 100 * 10 ** mockUSDC.decimals();

        mockUSDC.transfer(alice, amount);

        vm.prank(alice);

        vm.expectRevert();

        gisava.depositToken(mockUSDC, amount);
    }

    // Attempting to deposit 0 units of token should also revert as well
    function testDepositZeroTokensReverts() public {
        vm.prank(alice);

        vm.expectRevert(Gisava.ZeroAmount.selector);

        gisava.depositToken(mockUSDC, 0);
    }

    // Alice should be able to withdraw tokens she previously deposited
    function testWithdrawToken() public {
        uint256 amount = 100 * 10 ** uint256(mockUSDC.decimals());

        // Fund Alice
        mockUSDC.transfer(alice, amount);

        // ... She approves and deposits tokens
        vm.startPrank(alice);
        mockUSDC.approve(address(gisava), amount);
        gisava.depositToken(mockUSDC, amount);

        // ... And withdraws her tokens
        gisava.withdrawToken(mockUSDC, amount);
        vm.stopPrank();

        // Her internal balance should be zero
        assertEq(gisava.tokenBalances(alice, address(mockUSDC)), 0);

        // Her wallet should have received the tokens back
        assertEq(mockUSDC.balanceOf(alice), amount);

        // GISAVA should no longer hold those tokens
        assertEq(mockUSDC.balanceOf(address(gisava)), 0);
    }

    // A user should not be able to withdraw more than what they have in
    // their balcnce
    function testWithdrawTokenExceedingBalanceReverts() public {
        uint256 amount = 100 * 10 ** uint256(mockUSDC.decimals());

        vm.prank(alice);
        vm.expectRevert(Gisava.InsufficientBalance.selector);

        gisava.withdrawToken(mockUSDC, amount);
    }

    function testWithdrawZeroTokensReverts() public {
        vm.prank(alice);
        vm.expectRevert(Gisava.ZeroAmount.selector);

        gisava.withdrawToken(mockUSDC, 0);
    }

    // Users funds must stay SEPRATE from each other...
    function testUsersHaveIndependentTokenBalances() public {
        uint256 usdcAmount = 100 * 10 ** uint256(mockUSDC.decimals());
        uint256 daiAmount = 2 * 10 ** uint256(mockDAI.decimals());

        // Fund Alice with both tokens.
        mockUSDC.transfer(alice, usdcAmount);
        mockDAI.transfer(alice, daiAmount);

        // Alice deposits USDC.
        vm.startPrank(alice);
        mockUSDC.approve(address(gisava), usdcAmount);
        gisava.depositToken(mockUSDC, usdcAmount);

        // Alice deposits DAI.
        mockDAI.approve(address(gisava), daiAmount);
        gisava.depositToken(mockDAI, daiAmount);
        vm.stopPrank();

        // Verify her USDC balance.
        assertEq(gisava.tokenBalances(alice, address(mockUSDC)), usdcAmount);

        // Verify her DAI balance.
        assertEq(gisava.tokenBalances(alice, address(mockDAI)), daiAmount);

        // Verify GISAVA holds the correct amount of each token.
        assertEq(mockUSDC.balanceOf(address(gisava)), usdcAmount);
        assertEq(mockDAI.balanceOf(address(gisava)), daiAmount);
    }

    function testOwnerCanAddSupportedToken() public {
        MockUSDC newToken = new MockUSDC();

        assertFalse(gisava.supportedTokens(address(newToken)));

        gisava.addSupportedToken(address(newToken));

        assertTrue(gisava.supportedTokens(address(newToken)));
    }

    function testOwnerCanRemoveSupportedToken() public {
        gisava.removeSupportedToken(address(mockUSDC));

        assertFalse(gisava.supportedTokens(address(mockUSDC)));
    }

    // [NOTE -- IMPORTANT]
    // OwnableUnauthorizedAccount takes an argument: the address of the account that
    // attempted the unauthorised operation

    function testNonOwnerCannotAddSupportedToken() public {
        MockUSDC newToken = new MockUSDC();

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));

        vm.prank(alice);

        gisava.addSupportedToken(address(newToken));
    }

    function testNonOwnerCannotRemoveSupportedToken() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));

        vm.prank(alice);

        gisava.removeSupportedToken(address(mockUSDC));
    }

    function testCannotDepositUnsupportedToken() public {
        // Deploy a token that GISAVA has not approved
        MockDAI unsupportedToken = new MockDAI();

        uint256 amount = 10 * 10 ** uint256(unsupportedToken.decimals());

        // Give Alice some tokens
        unsupportedToken.transfer(alice, amount);

        // Alice attempts to deposit them
        vm.startPrank(alice);
        unsupportedToken.approve(address(gisava), amount);

        vm.expectRevert(Gisava.TokenNotSupported.selector);
        gisava.depositToken(unsupportedToken, amount);
        vm.stopPrank();
    }

    function testCanWithdrawAfterTokenIsDelisted() public {
        uint256 amount = 100 * 10 ** uint256(mockUSDC.decimals());

        // Give Alice tokens
        mockUSDC.transfer(alice, amount);

        // Alice deposits USDC
        vm.startPrank(alice);
        mockUSDC.approve(address(gisava), amount);
        gisava.depositToken(mockUSDC, amount);
        vm.stopPrank();

        // Owner removes USDC from the allowlist
        gisava.removeSupportedToken(address(mockUSDC));

        // Alice can still withdraw her existing deposit
        vm.prank(alice);
        gisava.withdrawToken(mockUSDC, amount);

        assertEq(gisava.tokenBalances(alice, address(mockUSDC)), 0);

        assertEq(mockUSDC.balanceOf(alice), amount);
    }

    function testOwnerCanPauseContract() public {
        gisava.pause();

        assertTrue(gisava.paused());
    }

    function testOwnerCanUnpauseContract() public {
        gisava.pause();

        gisava.unpause();

        assertFalse(gisava.paused());
    }

    function testNonOwnerCannotPauseContract() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));

        vm.prank(alice);
        gisava.pause();
    }

    function testNonOwnerCannotUnpauseContract() public {
        gisava.pause();

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));

        vm.prank(alice);
        gisava.unpause();
    }

    function testCannotDepositNativeWhenPaused() public {
        uint256 amount = 1 ether;

        gisava.pause();

        vm.deal(alice, amount);

        vm.expectRevert(bytes4(keccak256("EnforcedPause()")));

        vm.prank(alice);
        gisava.depositNative{value: amount}();
    }

    function testCannotDepositTokenWhenPaused() public {
        uint256 amount = 100 * 10 ** uint256(mockUSDC.decimals());

        gisava.pause();

        mockUSDC.transfer(alice, amount);

        vm.startPrank(alice);
        mockUSDC.approve(address(gisava), amount);

        vm.expectRevert(bytes4(keccak256("EnforcedPause()")));
        gisava.depositToken(mockUSDC, amount);

        vm.stopPrank();
    }

    function testCanWithdrawNativeWhenPaused() public {
        uint256 amount = 1 ether;

        vm.deal(alice, amount);

        vm.prank(alice);
        gisava.depositNative{value: amount}();

        gisava.pause();

        vm.prank(alice);
        gisava.withdrawNative(amount);

        assertEq(gisava.nativeBalances(alice), 0);
    }

    function testCanWithdrawTokenWhenPaused() public {
        uint256 amount = 100 * 10 ** uint256(mockUSDC.decimals());

        mockUSDC.transfer(alice, amount);

        vm.startPrank(alice);
        mockUSDC.approve(address(gisava), amount);
        gisava.depositToken(mockUSDC, amount);
        vm.stopPrank();

        gisava.pause();

        vm.prank(alice);
        gisava.withdrawToken(mockUSDC, amount);

        assertEq(gisava.tokenBalances(alice, address(mockUSDC)), 0);

        assertEq(mockUSDC.balanceOf(alice), amount);
    }

    function testCanDepositNativeAfterUnpause() public {
        uint256 amount = 1 ether;

        gisava.pause();
        gisava.unpause();

        vm.deal(alice, amount);

        vm.prank(alice);
        gisava.depositNative{value: amount}();

        assertEq(gisava.nativeBalances(alice), amount);
    }

    function testCanDepositTokenAfterUnpause() public {
        uint256 amount = 100 * 10 ** uint256(mockUSDC.decimals());

        mockUSDC.transfer(alice, amount);

        gisava.pause();
        gisava.unpause();

        vm.startPrank(alice);
        mockUSDC.approve(address(gisava), amount);
        gisava.depositToken(mockUSDC, amount);
        vm.stopPrank();

        assertEq(gisava.tokenBalances(alice, address(mockUSDC)), amount);
    }

    function testCannotAddAddressWithoutContractCode() public {
        address invalidToken = address(0x1234);

        vm.expectRevert(Gisava.InvalidTokenContract.selector);

        gisava.addSupportedToken(invalidToken);
    }

    function testCannotAddZeroAddressAsSupportedToken() public {
        vm.expectRevert(Gisava.ZeroAddress.selector);

        gisava.addSupportedToken(address(0));
    }

    function testCannotAddAlreadySupportedToken() public {
        vm.expectRevert(Gisava.TokenAlreadySupported.selector);

        gisava.addSupportedToken(address(mockUSDC));
    }

    function testCannotRemoveUnsupportedToken() public {
        MockDAI unsupportedToken = new MockDAI();

        vm.expectRevert(Gisava.TokenNotSupported.selector);

        gisava.removeSupportedToken(address(unsupportedToken));
    }

    function testCannotRemoveZeroAddress() public {
        vm.expectRevert(Gisava.ZeroAddress.selector);

        gisava.removeSupportedToken(address(0));
    }

    function testCanAddPreviouslyDelistedToken() public {
        gisava.removeSupportedToken(address(mockUSDC));

        assertFalse(gisava.supportedTokens(address(mockUSDC)));

        gisava.addSupportedToken(address(mockUSDC));

        assertTrue(gisava.supportedTokens(address(mockUSDC)));
    }

    function testEmitsSupportedTokenAdded() public {
        MockUSDC newToken = new MockUSDC();

        vm.expectEmit(true, false, false, false, address(gisava));

        emit Gisava.SupportedTokenAdded(address(newToken));

        gisava.addSupportedToken(address(newToken));
    }

    function testEmitsSupportedTokenRemoved() public {
        vm.expectEmit(true, false, false, false, address(gisava));

        emit Gisava.SupportedTokenRemoved(address(mockUSDC));

        gisava.removeSupportedToken(address(mockUSDC));
    }
}
