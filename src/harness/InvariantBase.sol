// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "forge-std/interfaces/IERC20.sol";

/// @notice Shared plumbing for invariant suites, fork or offline.
///
/// A fork suite that silently runs against nothing is worse than a skipped one,
/// so the fork is opt-in: RPC_URL selects it, FORK_BLOCK pins it. Without both,
/// `_selectFork` returns false and the suite skips instead of reporting a pass
/// it did not earn.
abstract contract InvariantBase is Test {
    /// @return ok false when no RPC_URL is configured; the caller should
    /// vm.skip(true) and return.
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

    function _envAddress(string memory key) internal view returns (address) {
        return vm.envOr(key, address(0));
    }

    /// @notice The holder must actually be able to pay what it owes.
    /// The single most useful invariant in a token system: the contract's books
    /// say X is owed, and the tokens it holds must cover X.
    function assertCovers(IERC20 token, address holder, uint256 owed, string memory err) internal view {
        assertGe(token.balanceOf(holder), owed, err);
    }

    /// @notice A total must equal the sum of its parts.
    /// Catches shares minted outside the accounting, or value that exists in a
    /// mapping but not in the total.
    function assertSumEquals(uint256 sum, uint256 total, string memory err) internal pure {
        assertEq(sum, total, err);
    }

    /// @notice Nothing may leave a system that never received it.
    function assertConserved(uint256 inTotal, uint256 outTotal, uint256 stillHeld, string memory err) internal pure {
        assertEq(inTotal, outTotal + stillHeld, err);
    }
}
