// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";

/// @notice Base contract for an invariant handler.
///
/// A handler is the only thing the fuzzer is allowed to call. Its job is to
/// make every call look like something a real user could actually do: bounded
/// amounts, funded actors, no calls that a live system would reject for a
/// reason unrelated to the bug you are hunting.
///
/// Handlers also keep ghost accounting, the numbers the contract does not
/// expose but that you need in order to state an invariant. Deposits in, value
/// out, per actor. Invariants are checked against those, not only against the
/// contract's own view of itself.
abstract contract HandlerBase is Test {
    address[] public actors;
    address internal currentActor;

    modifier useActor(uint256 seed) {
        currentActor = actors[bound(seed, 0, actors.length - 1)];
        vm.startPrank(currentActor);
        _;
        vm.stopPrank();
    }

    function _addActors(uint256 count) internal {
        for (uint256 i; i < count; ++i) {
            address actor = makeAddr(string.concat("actor", vm.toString(i)));
            actors.push(actor);
            vm.deal(actor, 1_000 ether);
        }
    }

    function actorCount() external view returns (uint256) {
        return actors.length;
    }

    function actorAt(uint256 i) external view returns (address) {
        return actors[i];
    }
}
