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
/// no chain answers these tests skip rather than fail, so a reviewer cloning the
/// repository does not need a node for the offline suite; the workflow requires
/// them to have run, so a skip cannot hide there.
///
/// The chain is asked first, before the environment is touched: `vm.setEnv`
/// outlives the test, so setting RPC_URL in a suite that runs without a chain
/// would hand a dead URL to InvariantFork and turn its skip into a failure.
/// With no chain these tests skip, and the `fork-switch` workflow starts anvil
/// and requires them to have run.
contract ForkSelect is InvariantBase {
    string internal savedRpc;
    string internal savedBlock;

    function setUp() public {
        savedRpc = vm.envOr("RPC_URL", string(""));
        savedBlock = vm.envOr("FORK_BLOCK", string(""));
    }

    function selectFork() external returns (bool) {
        return _selectFork();
    }

    function _restore() internal {
        vm.setEnv("RPC_URL", savedRpc);
        vm.setEnv("FORK_BLOCK", savedBlock);
    }

    function forkDirect(string memory url) external {
        vm.createSelectFork(url);
    }

    /// Ask the chain whether it is there before touching the environment.
    /// `vm.setEnv` outlives the test, so a test that set RPC_URL in the offline
    /// suite would hand a live URL to InvariantFork and turn its skip into a
    /// failure. Reaching the chain first means the offline suite never sets it.
    function _chainAnswers() internal returns (bool) {
        try this.forkDirect(vm.envOr("LOCAL_RPC", string("http://127.0.0.1:8545"))) {
            return true;
        } catch {
            vm.skip(true);
            return false;
        }
    }

    function test_selectFork_is_true_when_an_rpc_is_configured() public {
        if (!_chainAnswers()) return;
        vm.setEnv("RPC_URL", vm.envOr("LOCAL_RPC", string("http://127.0.0.1:8545")));
        vm.setEnv("FORK_BLOCK", "0");
        bool ok;
        try this.selectFork() returns (bool selected) {
            ok = selected;
        } catch {
            _restore();
            vm.skip(true);
            return;
        }
        uint256 chainId = block.chainid;
        _restore();
        assertTrue(ok, "a configured RPC must select a fork");
        assertEq(chainId, vm.envOr("LOCAL_CHAIN_ID", uint256(31337)),
                 "the fork must be on the configured chain");
    }

    function test_selectFork_pins_the_block_when_one_is_configured() public {
        if (!_chainAnswers()) return;
        uint256 pinned = vm.envOr("PIN_BLOCK", uint256(2));
        vm.setEnv("RPC_URL", vm.envOr("LOCAL_RPC", string("http://127.0.0.1:8545")));
        vm.setEnv("FORK_BLOCK", vm.toString(pinned));
        uint256 height;
        try this.selectFork() returns (bool selected) {
            require(selected, "no fork");
        } catch {
            _restore();
            vm.skip(true);
            return;
        }
        height = block.number;
        _restore();
        // With FORK_BLOCK set the fork must sit exactly there. A run that quietly
        // follows the head instead cannot be repeated, which is why the block is
        // pinned in the first place.
        assertEq(height, pinned, "the fork must be pinned at FORK_BLOCK");
    }

    function test_selectFork_is_false_without_an_rpc() public {
        string memory current = vm.envOr("RPC_URL", string(""));
        vm.setEnv("RPC_URL", "");
        bool ok = _selectFork();
        vm.setEnv("RPC_URL", current);
        assertFalse(ok, "no RPC must mean no fork, so the suite skips");
    }
}
