// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @title ShortlistRegistry
/// @author DependencyLens contributors
/// @notice On-chain registry of shortlisted addresses with owner-gated writes.
/// @dev Immutable by design (see docs/adr/0001-immutable-vs-upgradeable.md):
///      no proxy, no upgrade path, no payable functions and no external calls.
///      The registry never holds or moves funds. All state is public.
contract ShortlistRegistry {
    /// @notice Semantic version of this contract's interface and behavior.
    string public constant VERSION = "0.3.0";

    /// @notice Owner allowed to mutate the registry.
    address public owner;

    /// @notice Address nominated to become owner; zero when no transfer is pending.
    address public pendingOwner;

    /// @notice Maximum number of addresses accepted by a single batch call.
    uint256 public constant MAX_BATCH_SIZE = 100;

    /// @notice Maximum number of addresses the shortlist may hold at once.
    /// @dev Keeps getShortlisted() and off-chain enumeration bounded.
    uint256 public constant MAX_SHORTLIST_SIZE = 10_000;

    /// @notice Tracks whether an address is shortlisted.
    mapping(address => bool) public isShortlisted;

    /// @dev Enumerable list of shortlisted addresses (order not guaranteed).
    address[] private _shortlisted;

    /// @dev 1-based position of each address in `_shortlisted`; 0 means absent.
    mapping(address => uint256) private _positionOf;

    /// @notice Emitted when the owner is set at deployment.
    /// @param owner The initial owner.
    event Initialized(address indexed owner);
    /// @notice Emitted when the owner nominates a new owner.
    /// @param previousOwner The current owner.
    /// @param newOwner The nominated owner.
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    /// @notice Emitted when the owner withdraws a pending nomination.
    /// @param owner The current owner.
    /// @param cancelledOwner The nominee that was withdrawn (may be zero).
    event OwnershipTransferCancelled(address indexed owner, address indexed cancelledOwner);
    /// @notice Emitted when ownership changes hands.
    /// @param previousOwner The former owner.
    /// @param newOwner The new owner.
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    /// @notice Emitted when an address is added to the shortlist.
    /// @param account The address that was shortlisted.
    /// @param caller The owner that performed the change.
    event Shortlisted(address indexed account, address indexed caller);
    /// @notice Emitted when an address is removed from the shortlist.
    /// @param account The address that was removed.
    /// @param caller The owner that performed the change.
    event Unshortlisted(address indexed account, address indexed caller);

    /// @notice An address argument was the zero address.
    error ZeroAddress();
    /// @notice The caller is not the owner.
    error NotOwner();
    /// @notice The caller is not the pending owner.
    error NotPendingOwner();
    /// @notice The address is already shortlisted.
    error AlreadyShortlisted();
    /// @notice The address is not shortlisted.
    error NotShortlisted();
    /// @notice An index was outside the bounds of the shortlist.
    /// @param index The requested index.
    /// @param length The current shortlist length.
    error IndexOutOfBounds(uint256 index, uint256 length);
    /// @notice The shortlist already holds MAX_SHORTLIST_SIZE addresses.
    error ShortlistFull();
    /// @notice A batch call was given no addresses.
    error EmptyBatch();
    /// @notice A batch call exceeded MAX_BATCH_SIZE.
    /// @param size The number of addresses supplied.
    /// @param max The maximum allowed.
    error BatchTooLarge(uint256 size, uint256 max);

    /// @dev Restrict a function to the current owner.
    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    /// @notice Deploy the registry with an initial owner.
    /// @param owner_ The owner allowed to mutate the registry. Must be non-zero.
    constructor(address owner_) {
        if (owner_ == address(0)) revert ZeroAddress();
        owner = owner_;
        emit Initialized(owner_);
    }

    /// @notice Start a two-step ownership transfer to `newOwner`.
    /// @dev Ownership only moves once `newOwner` calls acceptOwnership(), so a
    ///      typo cannot lock the registry. Calling again replaces the nominee.
    /// @param newOwner The address to nominate. Must be non-zero.
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        pendingOwner = newOwner;
        emit OwnershipTransferStarted(owner, newOwner);
    }

    /// @notice Cancel a pending ownership transfer.
    /// @dev No-op apart from the event if nothing is pending.
    function cancelOwnershipTransfer() external onlyOwner {
        address nominee = pendingOwner;
        delete pendingOwner;
        emit OwnershipTransferCancelled(owner, nominee);
    }

    /// @notice Accept a pending ownership transfer.
    /// @dev Only callable by pendingOwner.
    function acceptOwnership() external {
        if (msg.sender != pendingOwner) revert NotPendingOwner();
        address previousOwner = owner;
        owner = msg.sender;
        delete pendingOwner;
        emit OwnershipTransferred(previousOwner, msg.sender);
    }

    /// @notice Add an address to the shortlist.
    /// @dev Reverts with ZeroAddress for address(0) and AlreadyShortlisted for duplicates.
    /// @param account The address to shortlist.
    function add(address account) external onlyOwner {
        _add(account);
    }

    /// @notice Remove an address from the shortlist.
    /// @dev Uses swap-and-pop, so removal is O(1) and does not preserve order.
    /// @param account The address to remove.
    function remove(address account) external onlyOwner {
        _remove(account);
    }

    /// @notice Add several addresses to the shortlist in one transaction.
    /// @dev All-or-nothing: if any address is invalid or already shortlisted
    ///      (including duplicates within `accounts`) the whole call reverts.
    /// @param accounts The addresses to shortlist.
    function addMany(address[] calldata accounts) external onlyOwner {
        _checkBatch(accounts.length);
        // A successful batch always grows the list by exactly accounts.length,
        // so fail fast before doing any per-entry work.
        if (_shortlisted.length + accounts.length > MAX_SHORTLIST_SIZE) revert ShortlistFull();
        for (uint256 i = 0; i < accounts.length; ++i) {
            _add(accounts[i]);
        }
    }

    /// @notice Remove several addresses from the shortlist in one transaction.
    /// @dev All-or-nothing: if any address is not shortlisted (including a
    ///      repeat within `accounts`) the whole call reverts.
    /// @param accounts The addresses to remove.
    function removeMany(address[] calldata accounts) external onlyOwner {
        _checkBatch(accounts.length);
        for (uint256 i = 0; i < accounts.length; ++i) {
            _remove(accounts[i]);
        }
    }

    /// @notice Number of currently shortlisted addresses.
    /// @return The size of the shortlist.
    function shortlistedCount() external view returns (uint256) {
        return _shortlisted.length;
    }

    /// @notice Return every shortlisted address.
    /// @dev Intended for off-chain reads. Cost grows with the list; prefer
    ///      getShortlistedPage for large registries.
    /// @return A copy of the shortlist.
    function getShortlisted() external view returns (address[] memory) {
        return _shortlisted;
    }

    /// @notice Return the shortlisted address at `index`.
    /// @param index Zero-based index into the shortlist.
    /// @return The address stored at that index.
    function shortlistedAt(uint256 index) external view returns (address) {
        uint256 length = _shortlisted.length;
        if (index >= length) revert IndexOutOfBounds(index, length);
        return _shortlisted[index];
    }

    /// @notice Return a page of shortlisted addresses.
    /// @dev Returns an empty array when `offset` is past the end. The page is
    ///      truncated when fewer than `limit` entries remain.
    /// @param offset Zero-based index of the first entry to return.
    /// @param limit Maximum number of entries to return.
    /// @return page The requested slice of the shortlist.
    function getShortlistedPage(uint256 offset, uint256 limit) external view returns (address[] memory page) {
        uint256 length = _shortlisted.length;
        if (offset >= length || limit == 0) return new address[](0);
        // Compare against the remaining length rather than computing
        // offset + limit, which would overflow (and revert) for huge limits.
        uint256 remaining = length - offset;
        uint256 end = limit < remaining ? offset + limit : length;
        page = new address[](end - offset);
        for (uint256 i = offset; i < end; ++i) {
            page[i - offset] = _shortlisted[i];
        }
    }

    /// @dev Validate a batch length against the configured bounds.
    function _checkBatch(uint256 size) private pure {
        if (size == 0) revert EmptyBatch();
        if (size > MAX_BATCH_SIZE) revert BatchTooLarge(size, MAX_BATCH_SIZE);
    }

    /// @dev Shared implementation for single and batch adds.
    function _add(address account) private {
        if (account == address(0)) revert ZeroAddress();
        if (isShortlisted[account]) revert AlreadyShortlisted();
        if (_shortlisted.length >= MAX_SHORTLIST_SIZE) revert ShortlistFull();
        isShortlisted[account] = true;
        _shortlisted.push(account);
        _positionOf[account] = _shortlisted.length;
        emit Shortlisted(account, msg.sender);
    }

    /// @dev Shared implementation for single and batch removals (swap-and-pop).
    function _remove(address account) private {
        if (!isShortlisted[account]) revert NotShortlisted();
        uint256 index = _positionOf[account] - 1;
        uint256 lastIndex = _shortlisted.length - 1;
        if (index != lastIndex) {
            address last = _shortlisted[lastIndex];
            _shortlisted[index] = last;
            _positionOf[last] = index + 1;
        }
        _shortlisted.pop();
        delete _positionOf[account];
        isShortlisted[account] = false;
        emit Unshortlisted(account, msg.sender);
    }
}
