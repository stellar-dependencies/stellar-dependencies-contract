// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title ShortlistRegistry
/// @notice On-chain registry of shortlisted addresses with owner-gated writes.
contract ShortlistRegistry {
    /// @notice Owner allowed to mutate the registry.
    address public owner;

    /// @notice Tracks whether an address is shortlisted.
    mapping(address => bool) public isShortlisted;

    /// @notice Emitted when the owner is set at deployment.
    /// @param owner The initial owner.
    event Initialized(address indexed owner);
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
    /// @notice The address is already shortlisted.
    error AlreadyShortlisted();
    /// @notice The address is not shortlisted.
    error NotShortlisted();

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

    /// @notice Add an address to the shortlist.
    /// @dev Reverts with ZeroAddress for address(0) and AlreadyShortlisted for duplicates.
    /// @param account The address to shortlist.
    function add(address account) external onlyOwner {
        if (account == address(0)) revert ZeroAddress();
        if (isShortlisted[account]) revert AlreadyShortlisted();
        isShortlisted[account] = true;
        emit Shortlisted(account, msg.sender);
    }

    /// @notice Remove an address from the shortlist.
    /// @param account The address to remove.
    function remove(address account) external onlyOwner {
        if (!isShortlisted[account]) revert NotShortlisted();
        isShortlisted[account] = false;
        emit Unshortlisted(account, msg.sender);
    }
}
