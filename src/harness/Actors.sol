// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";

/// @notice A fixed cast of actors the fuzzer can pretend to be.
///
/// Every call the fuzzer makes has to come from somebody. Using a small, fixed
/// set of addresses (rather than msg.sender directly) is what makes "the same
/// user deposits twice, then a different user redeems" reachable at all.
abstract contract Actors is Test {
    address[] internal _actorList;
    address internal currentActor;

    modifier useActor(uint256 seed) {
        currentActor = _actorList[bound(seed, 0, _actorList.length - 1)];
        vm.startPrank(currentActor);
        _;
        vm.stopPrank();
    }

    /// @notice Creates `count` actors named actor0..actorN with 1_000 ether each.
    function _addActors(uint256 count) internal {
        for (uint256 i; i < count; ++i) {
            _addActor(makeAddr(string.concat("actor", vm.toString(i))));
        }
    }

    /// @notice Adds one specific address as an actor and funds it with ether.
    function _addActor(address actor) internal {
        _actorList.push(actor);
        vm.deal(actor, 1_000 ether);
    }

    function actorCount() public view returns (uint256) {
        return _actorList.length;
    }

    function actorAt(uint256 i) public view returns (address) {
        return _actorList[i];
    }

    function actors() public view returns (address[] memory) {
        return _actorList;
    }
}
