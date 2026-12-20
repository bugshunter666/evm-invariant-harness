// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {InvariantBase} from "../src/harness/InvariantBase.sol";

/// @notice The fork switch itself, tested without a live RPC of the reviewer's own.
///
/// `_selectFork` is the one place where the harness decides whether a suite runs
/// against a real chain or skips. Getting it backwards is the difference between
/// a fork suite that runs and one that reports a pass it did not earn, so it is
/// tested directly: with an RPC configured it must return true and actually fork,
/// and with none configured it must return false and leave the suite to skip.
///
/// Anvil is enough of a chain for this, which keeps the test offline.
contract ForkSelect is InvariantBase {
    function test_selectFork_is_true_when_an_rpc_is_configured() public {
        vm.setEnv("RPC_URL", vm.envOr("LOCAL_RPC", string("http://127.0.0.1:8545")));
        vm.setEnv("FORK_BLOCK", "0");
        assertTrue(_selectFork(), "a configured RPC must select a fork");
        // The fork is real when the chain id is the one the endpoint serves. Anvil
        // serves 31337 unless it was started with another id.
        assertEq(block.chainid, vm.envOr("LOCAL_CHAIN_ID", uint256(31337)), "the fork must be on the configured chain");
    }

    function test_selectFork_pins_the_block_when_one_is_configured() public {
        uint256 pinned = vm.envOr("PIN_BLOCK", uint256(2));
        vm.setEnv("RPC_URL", vm.envOr("LOCAL_RPC", string("http://127.0.0.1:8545")));
        vm.setEnv("FORK_BLOCK", vm.toString(pinned));
        assertTrue(_selectFork(), "a configured RPC must select a fork");
        // With FORK_BLOCK set the fork must sit exactly there. A run that quietly
        // follows the head instead cannot be repeated, which is the whole reason
        // the block is pinned.
        assertEq(block.number, pinned, "the fork must be pinned at FORK_BLOCK");
    }

    function test_selectFork_is_false_without_an_rpc() public {
        vm.setEnv("RPC_URL", "");
        assertFalse(_selectFork(), "no RPC must mean no fork, so the suite skips");
    }
}
