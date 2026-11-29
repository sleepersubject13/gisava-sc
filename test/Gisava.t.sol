// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {Gisava} from "../src/Gisava.sol";

contract GisavaTest is Test {
    Gisava public gisava;

    address public alice;
    address public bob;

    function setUp() public {
        gisava = new Gisava();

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
}
