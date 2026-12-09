// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console2} from "forge-std/Script.sol";
import {ShortlistRegistry} from "../src/ShortlistRegistry.sol";

/// @title Deploy
/// @notice Deployment script for the ShortlistRegistry contract.
/// @dev Credentials are never hardcoded or committed. Provide the deployer key
///      via the PRIVATE_KEY environment variable, or use a keystore account:
///
///        forge script script/Deploy.s.sol:Deploy \
///          --rpc-url $RPC_URL \
///          --account <keystore-account-name> \
///          --broadcast
///
///      The registry owner defaults to the broadcasting address. Set
///      REGISTRY_OWNER to hand ownership to a different address (for example a
///      multisig) at deployment time.
contract Deploy is Script {
    /// @notice Deploys the ShortlistRegistry contract.
    /// @return registry The deployed ShortlistRegistry instance.
    function run() external returns (ShortlistRegistry registry) {
        uint256 deployerPrivateKey = vm.envOr("PRIVATE_KEY", uint256(0));

        address deployer;
        if (deployerPrivateKey != 0) {
            deployer = vm.addr(deployerPrivateKey);
            vm.startBroadcast(deployerPrivateKey);
        } else {
            // --account / --sender / --ledger: Foundry supplies the signer.
            vm.startBroadcast();
            (, deployer,) = vm.readCallers();
        }

        address owner = vm.envOr("REGISTRY_OWNER", deployer);

        registry = new ShortlistRegistry(owner);

        vm.stopBroadcast();

        console2.log("ShortlistRegistry deployed at", address(registry));
        console2.log("Owner", owner);
        console2.log("Version", registry.VERSION());
    }
}
