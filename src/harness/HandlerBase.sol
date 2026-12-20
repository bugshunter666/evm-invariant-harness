// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Actors} from "./Actors.sol";
import {GhostLedger} from "./GhostLedger.sol";

/// @notice Base for a handler: the only contract the fuzzer is allowed to call.
///
/// A handler's job is to make every call look like something a real user could
/// actually do. That means bounded amounts, funded actors, and no call that a
/// live system would reject for a reason unrelated to the bug being hunted: a
/// fuzzer that spends its budget on reverts explores nothing.
///
/// It also carries the ghost ledger (see GhostLedger.sol) so invariants can be
/// stated against what happened rather than only against what the target
/// reports about itself.
abstract contract HandlerBase is Actors, GhostLedger {
    /// @notice Clamps a fuzzed amount into `[1, available]`, and returns 0 when
    /// there is nothing to spend so the caller can return early.
    function _boundAmount(uint256 amount, uint256 available) internal pure returns (uint256) {
        if (available == 0) return 0;
        return bound(amount, 1, available);
    }

    /// @notice Registers `selectors` on this handler as fuzz targets.
    /// @dev `targetContract` alone lets the fuzzer call every public function,
    /// including view helpers that move nothing. Naming the selectors keeps the
    /// call budget on the paths that change state.
    function _targetSelectors(bytes4[] memory selectors) internal {
        targetSelector(FuzzSelector({addr: address(this), selectors: selectors}));
        targetContract(address(this));
    }
}
