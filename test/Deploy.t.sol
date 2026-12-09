// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Deploy} from "../script/Deploy.s.sol";
import {ShortlistRegistry} from "../src/ShortlistRegistry.sol";

/// @notice Exercises script/Deploy.s.sol so deployment regressions fail CI.
contract DeployTest is Test {
    // Well-known anvil test key #0; never holds real funds.
    uint256 internal constant ANVIL_KEY = 0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80;

    /// @dev Environment variables are process-wide and forge runs tests in
    ///      parallel, so every scenario that mutates the environment lives in
    ///      this single test to avoid cross-test races.
    function test_Run_OwnerResolution() public {
        vm.setEnv("PRIVATE_KEY", vm.toString(ANVIL_KEY));

        // Default: the broadcasting key becomes the owner.
        vm.setEnv("REGISTRY_OWNER", "");
        ShortlistRegistry registry = new Deploy().run();
        assertEq(registry.owner(), vm.addr(ANVIL_KEY), "owner should default to deployer");
        assertEq(registry.VERSION(), "0.3.0");

        // Override: REGISTRY_OWNER hands ownership to another address.
        address multisig = makeAddr("multisig");
        vm.setEnv("REGISTRY_OWNER", vm.toString(multisig));
        registry = new Deploy().run();
        assertEq(registry.owner(), multisig, "REGISTRY_OWNER override ignored");

        vm.setEnv("REGISTRY_OWNER", "");
    }
}
