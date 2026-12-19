// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";

/// @notice Shared plumbing for invariant suites that may or may not run against
/// a fork.
///
/// A fork test that silently runs against nothing is worse than a skipped one,
/// so the fork is opt-in: RPC_URL selects it, FORK_BLOCK pins it. Without both
/// the suite skips instead of reporting a pass it did not earn.
abstract contract InvariantBase is Test {
    /// @return ok false when no RPC_URL is configured, in which case the caller
    /// should vm.skip(true) and return.
    function _selectFork() internal returns (bool ok) {
        string memory rpc = vm.envOr("RPC_URL", string(""));
        if (bytes(rpc).length == 0) return false;
        uint256 blockNumber = vm.envOr("FORK_BLOCK", uint256(0));
        if (blockNumber == 0) {
            vm.createSelectFork(rpc);
        } else {
            vm.createSelectFork(rpc, blockNumber);
        }
        return true;
    }

    /// @notice Reads an address from the environment, or the zero address when
    /// it is not set.
    function _envAddress(string memory key) internal view returns (address) {
        return vm.envOr(key, address(0));
    }
}
