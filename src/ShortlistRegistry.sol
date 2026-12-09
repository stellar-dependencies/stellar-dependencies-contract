// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title ShortlistRegistry
/// @notice On-chain registry of shortlisted addresses with admin-gated writes.
contract ShortlistRegistry {
    /// @notice Admin allowed to mutate the registry.
    address public admin;

    /// @notice Tracks whether an address is shortlisted.
    mapping(address => bool) public isShortlisted;

    /// @notice Emitted when the admin is set at deployment.
    /// @param admin The initial admin.
    event Initialized(address indexed admin);
    /// @notice Emitted when an address is added to the shortlist.
    /// @param account The address that was shortlisted.
    /// @param caller The admin that performed the change.
    event Shortlisted(address indexed account, address indexed caller);
    /// @notice Emitted when an address is removed from the shortlist.
    /// @param account The address that was removed.
    /// @param caller The admin that performed the change.
    event Unshortlisted(address indexed account, address indexed caller);

    /// @notice An address argument was the zero address.
    error ZeroAddress();
    /// @notice The caller is not the admin.
    error Unauthorized();
    /// @notice The address is already shortlisted.
    error AlreadyShortlisted();
    /// @notice The address is not shortlisted.
    error NotShortlisted();

    modifier onlyAdmin() {
        if (msg.sender != admin) revert Unauthorized();
        _;
    }

    /// @notice Deploy the registry with an initial admin.
    /// @param admin_ The admin allowed to mutate the registry. Must be non-zero.
    constructor(address admin_) {
        if (admin_ == address(0)) revert ZeroAddress();
        admin = admin_;
        emit Initialized(admin_);
    }

    /// @notice Add an address to the shortlist.
    /// @param account The address to shortlist.
    function shortlist(address account) external onlyAdmin {
        if (isShortlisted[account]) revert AlreadyShortlisted();
        isShortlisted[account] = true;
        emit Shortlisted(account, msg.sender);
    }

    /// @notice Remove an address from the shortlist.
    /// @param account The address to remove.
    function unshortlist(address account) external onlyAdmin {
        if (!isShortlisted[account]) revert NotShortlisted();
        isShortlisted[account] = false;
        emit Unshortlisted(account, msg.sender);
    }
}
