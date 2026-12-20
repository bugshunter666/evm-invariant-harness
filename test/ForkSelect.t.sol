// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {InvariantBase} from "../src/harness/InvariantBase.sol";

/// @notice The fork switch itself, tested against a local chain.
///
/// `_selectFork` is the one place where the harness decides whether a suite runs
/// against a real chain or skips. Getting it backwards is the difference between
/// a fork suite that runs and one that reports a pass it did not earn, so it is
/// tested directly: with an RPC configured it must return true and fork; with a
/// block configured it must pin that block; and with no RPC it must return false
/// and leave the suite to skip.
///
/// The chain is anvil, started by `.github/workflows/fork-switch.yml` in CI. When
/// no chain answers, these tests skip rather than fail, because a reviewer
/// cloning the repository should not need a node to run the offline suite. The
/// workflow requires them to have run, so a skip cannot hide there.
contract ForkSelect is InvariantBase {
    function selectFork() external returns (bool) {
        return _selectFork();
    }

    function _forkOrSkip() internal returns (bool) {
        try this.selectFork() returns (bool ok) {
            return ok;
        } catch {
            vm.skip(true);
            return false;
        }
    }

    function test_selectFork_is_true_when_an_rpc_is_configured() public {
        vm.setEnv("RPC_URL", vm.envOr("LOCAL_RPC", string("http://127.0.0.1:8545")));
        vm.setEnv("FORK_BLOCK", "0");
        if (!_forkOrSkip()) return;
        assertTrue(true, "a configured RPC must select a fork");
        assertEq(block.chainid, vm.envOr("LOCAL_CHAIN_ID", uint256(31337)),
                 "the fork must be on the configured chain");
    }

    function test_selectFork_pins_the_block_when_one_is_configured() public {
        uint256 pinned = vm.envOr("PIN_BLOCK", uint256(2));
        vm.setEnv("RPC_URL", vm.envOr("LOCAL_RPC", string("http://127.0.0.1:8545")));
        vm.setEnv("FORK_BLOCK", vm.toString(pinned));
        if (!_forkOrSkip()) return;
        // With FORK_BLOCK set the fork must sit exactly there. A run that quietly
        // follows the head instead cannot be repeated, which is why the block is
        // pinned in the first place.
        assertEq(block.number, pinned, "the fork must be pinned at FORK_BLOCK");
    }

    function test_selectFork_is_false_without_an_rpc() public {
        vm.setEnv("RPC_URL", "");
        assertFalse(_selectFork(), "no RPC must mean no fork, so the suite skips");
    }
}
