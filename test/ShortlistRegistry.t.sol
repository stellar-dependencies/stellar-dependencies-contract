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
    // add
    // ---------------------------------------------------------------------

    function test_Add_ShortlistsAccount() public {
        _addAs(alice);
        assertTrue(registry.isShortlisted(alice));
        assertEq(registry.shortlistedCount(), 1);
        assertEq(registry.shortlistedAt(0), alice);
    }

    function test_Add_EmitsShortlisted() public {
        vm.expectEmit(true, true, false, false);
        emit Shortlisted(alice, owner);
        _addAs(alice);
    }

    function test_Add_RevertsOnZeroAddress() public {
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.ZeroAddress.selector);
        registry.add(address(0));
    }

    function test_Add_RevertsOnDuplicate() public {
        _addAs(alice);
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.AlreadyShortlisted.selector);
        registry.add(alice);
    }

    function test_Add_RevertsWhenFull() public {
        uint256 max = registry.MAX_SHORTLIST_SIZE();
        uint256 batch = registry.MAX_BATCH_SIZE();
        for (uint256 i = 0; i < max / batch; ++i) {
            vm.prank(owner);
            registry.addMany(_accounts(batch, i));
        }
        assertEq(registry.shortlistedCount(), max);

        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.ShortlistFull.selector);
        registry.add(alice);
    }

    // ---------------------------------------------------------------------
    // remove
    // ---------------------------------------------------------------------

    function test_Remove_UnshortlistsAccount() public {
        _addAs(alice);
        vm.prank(owner);
        registry.remove(alice);
        assertFalse(registry.isShortlisted(alice));
        assertEq(registry.shortlistedCount(), 0);
    }

    function test_Remove_EmitsUnshortlisted() public {
        _addAs(alice);
        vm.expectEmit(true, true, false, false);
        emit Unshortlisted(alice, owner);
        vm.prank(owner);
        registry.remove(alice);
    }

    function test_Remove_RevertsWhenNotShortlisted() public {
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.NotShortlisted.selector);
        registry.remove(alice);
    }

    function test_Remove_RevertsOnSecondRemoval() public {
        _addAs(alice);
        vm.startPrank(owner);
        registry.remove(alice);
        vm.expectRevert(ShortlistRegistry.NotShortlisted.selector);
        registry.remove(alice);
        vm.stopPrank();
    }

    function test_Remove_MiddleEntrySwapsLastIntoPlace() public {
        _addAs(alice);
        _addAs(bob);
        _addAs(carol);

        vm.prank(owner);
        registry.remove(alice);

        assertEq(registry.shortlistedCount(), 2);
        assertEq(registry.shortlistedAt(0), carol);
        assertEq(registry.shortlistedAt(1), bob);
    }

    function test_Remove_ThenReAdd() public {
        _addAs(alice);
        _addAs(bob);
        vm.prank(owner);
        registry.remove(alice);
        _addAs(alice);

        assertTrue(registry.isShortlisted(alice));
        assertEq(registry.shortlistedCount(), 2);
        assertEq(registry.shortlistedAt(1), alice);

        // The moved entry must still be removable (position index stayed in sync).
        vm.prank(owner);
        registry.remove(bob);
        assertEq(registry.shortlistedCount(), 1);
        assertEq(registry.shortlistedAt(0), alice);
    }

    // ---------------------------------------------------------------------
    // Views
    // ---------------------------------------------------------------------

    function test_GetShortlisted_EmptyByDefault() public view {
        assertEq(registry.getShortlisted().length, 0);
    }

    function test_GetShortlisted_ReturnsAll() public {
        _addAs(alice);
        _addAs(bob);
        address[] memory list = registry.getShortlisted();
        assertEq(list.length, 2);
        assertEq(list[0], alice);
        assertEq(list[1], bob);
    }

    function test_ShortlistedAt_RevertsOutOfBounds() public {
        _addAs(alice);
        vm.expectRevert(abi.encodeWithSelector(ShortlistRegistry.IndexOutOfBounds.selector, 1, 1));
        registry.shortlistedAt(1);
    }

    function test_ShortlistedAt_RevertsWhenEmpty() public {
        vm.expectRevert(abi.encodeWithSelector(ShortlistRegistry.IndexOutOfBounds.selector, 0, 0));
        registry.shortlistedAt(0);
    }

    // ---------------------------------------------------------------------
    // Pagination
    // ---------------------------------------------------------------------

    function test_Page_FullAndPartial() public {
        vm.prank(owner);
        registry.addMany(_accounts(5, 7));
        address[] memory all = registry.getShortlisted();

        address[] memory first = registry.getShortlistedPage(0, 2);
        assertEq(first.length, 2);
        assertEq(first[0], all[0]);
        assertEq(first[1], all[1]);

        address[] memory tail = registry.getShortlistedPage(3, 10);
        assertEq(tail.length, 2);
        assertEq(tail[0], all[3]);
        assertEq(tail[1], all[4]);
    }

    function test_Page_OffsetPastEndIsEmpty() public {
        _addAs(alice);
        assertEq(registry.getShortlistedPage(1, 5).length, 0);
        assertEq(registry.getShortlistedPage(100, 5).length, 0);
    }

    function test_Page_ZeroLimitIsEmpty() public {
        _addAs(alice);
        assertEq(registry.getShortlistedPage(0, 0).length, 0);
    }

    function test_Page_MaxLimitDoesNotOverflow() public {
        _addAs(alice);
        _addAs(bob);
        address[] memory page = registry.getShortlistedPage(1, type(uint256).max);
        assertEq(page.length, 1);
        assertEq(page[0], bob);
    }

    function testFuzz_Page_ConcatenationEqualsFullList(uint8 n, uint8 pageSize) public {
        n = uint8(bound(n, 0, 60));
        pageSize = uint8(bound(pageSize, 1, 25));
        if (n > 0) {
            vm.prank(owner);
            registry.addMany(_accounts(n, 99));
        }
        address[] memory all = registry.getShortlisted();

        uint256 seen;
        for (uint256 offset = 0; offset < n; offset += pageSize) {
            address[] memory page = registry.getShortlistedPage(offset, pageSize);
            for (uint256 i = 0; i < page.length; ++i) {
                assertEq(page[i], all[seen++]);
            }
        }
        assertEq(seen, n);
    }

    // ---------------------------------------------------------------------
    // Batch operations
    // ---------------------------------------------------------------------

    function test_AddMany_AddsAll() public {
        address[] memory list = _accounts(10, 1);
        vm.prank(owner);
        registry.addMany(list);
        assertEq(registry.shortlistedCount(), 10);
        for (uint256 i = 0; i < list.length; ++i) {
            assertTrue(registry.isShortlisted(list[i]));
        }
    }

    function test_AddMany_EmitsPerAccount() public {
        address[] memory list = _accounts(2, 1);
        vm.expectEmit(true, true, false, false);
        emit Shortlisted(list[0], owner);
        vm.expectEmit(true, true, false, false);
        emit Shortlisted(list[1], owner);
        vm.prank(owner);
        registry.addMany(list);
    }

    function test_AddMany_RevertsUpFrontWhenBatchWouldOverflowCap() public {
        uint256 max = registry.MAX_SHORTLIST_SIZE();
        uint256 batch = registry.MAX_BATCH_SIZE();
        for (uint256 i = 0; i < max / batch - 1; ++i) {
            vm.prank(owner);
            registry.addMany(_accounts(batch, i));
        }
        vm.prank(owner);
        registry.addMany(_accounts(batch - 1, 1_000));
        assertEq(registry.shortlistedCount(), max - 1);

        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.ShortlistFull.selector);
        registry.addMany(_accounts(2, 2_000));

        // Exactly filling the last slot still works.
        _addAs(alice);
        assertEq(registry.shortlistedCount(), max);
    }

    function test_AddMany_RevertsOnEmpty() public {
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.EmptyBatch.selector);
        registry.addMany(new address[](0));
    }

    function test_AddMany_RevertsWhenTooLarge() public {
        uint256 max = registry.MAX_BATCH_SIZE();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(ShortlistRegistry.BatchTooLarge.selector, max + 1, max));
        registry.addMany(_accounts(max + 1, 1));
    }

    function test_AddMany_AcceptsExactlyMaxBatch() public {
        uint256 max = registry.MAX_BATCH_SIZE();
        vm.prank(owner);
        registry.addMany(_accounts(max, 1));
        assertEq(registry.shortlistedCount(), max);
    }

    function test_AddMany_IsAtomicOnInternalDuplicate() public {
        address[] memory list = new address[](3);
        list[0] = alice;
        list[1] = bob;
        list[2] = alice;
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.AlreadyShortlisted.selector);
        registry.addMany(list);
        assertFalse(registry.isShortlisted(alice));
        assertFalse(registry.isShortlisted(bob));
        assertEq(registry.shortlistedCount(), 0);
    }

    function test_AddMany_RevertsOnZeroAddress() public {
        address[] memory list = new address[](2);
        list[0] = alice;
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.ZeroAddress.selector);
        registry.addMany(list);
    }

    function test_RemoveMany_RemovesAll() public {
        address[] memory list = _accounts(10, 1);
        vm.startPrank(owner);
        registry.addMany(list);
        registry.removeMany(list);
        vm.stopPrank();
        assertEq(registry.shortlistedCount(), 0);
        for (uint256 i = 0; i < list.length; ++i) {
            assertFalse(registry.isShortlisted(list[i]));
        }
    }

    function test_RemoveMany_RevertsOnEmpty() public {
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.EmptyBatch.selector);
        registry.removeMany(new address[](0));
    }

    function test_RemoveMany_RevertsWhenTooLarge() public {
        uint256 max = registry.MAX_BATCH_SIZE();
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(ShortlistRegistry.BatchTooLarge.selector, max + 1, max));
        registry.removeMany(_accounts(max + 1, 1));
    }

    function test_RemoveMany_IsAtomicOnMissingEntry() public {
        _addAs(alice);
        address[] memory list = new address[](2);
        list[0] = alice;
        list[1] = bob;
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.NotShortlisted.selector);
        registry.removeMany(list);
        assertTrue(registry.isShortlisted(alice));
        assertEq(registry.shortlistedCount(), 1);
    }

    // ---------------------------------------------------------------------
    // Ownership
    // ---------------------------------------------------------------------

    function test_TransferOwnership_SetsPendingOwner() public {
        vm.expectEmit(true, true, false, false);
        emit OwnershipTransferStarted(owner, alice);
        vm.prank(owner);
        registry.transferOwnership(alice);
        assertEq(registry.pendingOwner(), alice);
        assertEq(registry.owner(), owner, "owner must not change until accepted");
    }

    function test_TransferOwnership_RevertsOnZero() public {
        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.ZeroAddress.selector);
        registry.transferOwnership(address(0));
    }

    function test_TransferOwnership_ReplacesNominee() public {
        vm.startPrank(owner);
        registry.transferOwnership(alice);
        registry.transferOwnership(bob);
        vm.stopPrank();
        assertEq(registry.pendingOwner(), bob);

        vm.prank(alice);
        vm.expectRevert(ShortlistRegistry.NotPendingOwner.selector);
        registry.acceptOwnership();
    }

    function test_AcceptOwnership_CompletesTransfer() public {
        vm.prank(owner);
        registry.transferOwnership(alice);

        vm.expectEmit(true, true, false, false);
        emit OwnershipTransferred(owner, alice);
        vm.prank(alice);
        registry.acceptOwnership();

        assertEq(registry.owner(), alice);
        assertEq(registry.pendingOwner(), address(0));
    }

    function test_AcceptOwnership_RevertsForOthers() public {
        vm.prank(owner);
        registry.transferOwnership(alice);
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotPendingOwner.selector);
        registry.acceptOwnership();
    }

    function test_AcceptOwnership_RevertsWhenNothingPending() public {
        vm.prank(stranger);
        vm.expectRevert(ShortlistRegistry.NotPendingOwner.selector);
        registry.acceptOwnership();
    }

    function test_AcceptOwnership_NewOwnerCanWriteOldCannot() public {
        vm.prank(owner);
        registry.transferOwnership(alice);
        vm.prank(alice);
        registry.acceptOwnership();

        vm.prank(alice);
        registry.add(bob);
        assertTrue(registry.isShortlisted(bob));

        vm.prank(owner);
        vm.expectRevert(ShortlistRegistry.NotOwner.selector);
        registry.add(carol);
    }

    function test_CancelOwnershipTransfer_ClearsPending() public {
        vm.startPrank(owner);
        registry.transferOwnership(alice);
        vm.expectEmit(true, true, false, false);
        emit OwnershipTransferCancelled(owner, alice);
        registry.cancelOwnershipTransfer();
        vm.stopPrank();

        assertEq(registry.pendingOwner(), address(0));
        vm.prank(alice);
        vm.expectRevert(ShortlistRegistry.NotPendingOwner.selector);
        registry.acceptOwnership();
    }

    // ---------------------------------------------------------------------
    // Fuzz and non-goals
    // ---------------------------------------------------------------------

    function testFuzz_AddThenRemove_RoundTrips(address account) public {
        vm.assume(account != address(0));
        _addAs(account);
        assertTrue(registry.isShortlisted(account));
        vm.prank(owner);
        registry.remove(account);
        assertFalse(registry.isShortlisted(account));
        assertEq(registry.shortlistedCount(), 0);
    }

    function test_RejectsEtherTransfers() public {
        vm.deal(stranger, 1 ether);
        vm.prank(stranger);
        (bool ok,) = address(registry).call{value: 1 ether}("");
        assertFalse(ok, "registry must not accept ether");
        assertEq(address(registry).balance, 0);
    }

    function test_RejectsUnknownSelectors() public {
        (bool ok,) = address(registry).call(abi.encodeWithSignature("upgradeTo(address)", alice));
        assertFalse(ok, "registry must not expose an upgrade entry point");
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
