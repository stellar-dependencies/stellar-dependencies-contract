// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {ShortlistRegistry} from "../src/ShortlistRegistry.sol";

/// @notice Unit tests for ShortlistRegistry.
contract ShortlistRegistryTest is Test {
    ShortlistRegistry internal registry;

    address internal owner = makeAddr("owner");
    address internal stranger = makeAddr("stranger");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");

    event Initialized(address indexed owner);
    event Shortlisted(address indexed account, address indexed caller);
    event Unshortlisted(address indexed account, address indexed caller);
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    event OwnershipTransferCancelled(address indexed owner, address indexed cancelledOwner);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    function setUp() public {
        registry = new ShortlistRegistry(owner);
    }

    // ---------------------------------------------------------------------
    // Construction
    // ---------------------------------------------------------------------

    function test_Constructor_SetsOwner() public view {
        assertEq(registry.owner(), owner);
        assertEq(registry.pendingOwner(), address(0));
        assertEq(registry.shortlistedCount(), 0);
    }

    function test_Constructor_EmitsInitialized() public {
        vm.expectEmit(true, false, false, false);
        emit Initialized(alice);
        new ShortlistRegistry(alice);
    }

    function test_Constructor_RevertsOnZeroOwner() public {
        vm.expectRevert(ShortlistRegistry.ZeroAddress.selector);
        new ShortlistRegistry(address(0));
    }

    function test_Version() public view {
        assertEq(registry.VERSION(), "0.3.0");
    }

    // ---------------------------------------------------------------------
    // Access control
    // ---------------------------------------------------------------------

    function test_Add_RevertsForNonOwner() public {
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.add(alice);
    }

    function test_Remove_RevertsForNonOwner() public {
        _addAs(alice);
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.remove(alice);
    }

    function test_AddMany_RevertsForNonOwner() public {
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.addMany(_accounts(2, 1));
    }

    function test_RemoveMany_RevertsForNonOwner() public {
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.removeMany(_accounts(2, 1));
    }

    function test_TransferOwnership_RevertsForNonOwner() public {
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.transferOwnership(stranger);
    }

    function test_CancelOwnershipTransfer_RevertsForNonOwner() public {
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.cancelOwnershipTransfer();
    }

    function testFuzz_Add_RevertsForAnyNonOwner(address caller) public {
        vm.assume(caller != owner);
        vm.prank(caller);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.add(alice);
    }

    // ---------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------

    function _addAs(address who) internal {
        vm.prank(owner);
        registry.add(who);
    }

    function _accounts(uint256 n, uint256 seed) internal pure returns (address[] memory list) {
        list = new address[](n);
        for (uint256 i = 0; i < n; ++i) {
            list[i] = address(uint160(uint256(keccak256(abi.encode(seed, i)))));
        }
    }
}
