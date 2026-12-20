// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "forge-std/interfaces/IERC20.sol";
import {HandlerBase} from "../src/harness/HandlerBase.sol";
import {InvariantBase} from "../src/harness/InvariantBase.sol";

/// @notice A concrete contract so the library itself can be called directly.
contract LibraryProbe is HandlerBase, InvariantBase {
    function addActors(uint256 count) external {
        _addActors(count);
    }

    function addActor(address actor) external {
        _addActor(actor);
    }

    /// useActor pranks the calls the handler makes, not the handler's own frame,
    /// so the probe calls out and the callee records who it saw.
    function callOut(uint256 seed, SenderRecorder recorder) external useActor(seed) {
        recorder.ping();
    }

    function recordIn(address who, uint256 amount) external {
        _recordIn(who, amount);
    }

    function recordOut(address who, uint256 amount) external {
        _recordOut(who, amount);
    }

    function boundAmount(uint256 amount, uint256 available) external pure returns (uint256) {
        return _boundAmount(amount, available);
    }

    function selectFork() external returns (bool) {
        return _selectFork();
    }

    function envAddress(string memory key) external view returns (address) {
        return _envAddress(key);
    }

    function covers(IERC20 token, address holder, uint256 owed) external view {
        assertCovers(token, holder, owed, "covers");
    }

    function sumEquals(uint256 sum, uint256 total) external pure {
        assertSumEquals(sum, total, "sum");
    }

    function conserved(uint256 inTotal, uint256 outTotal, uint256 stillHeld) external pure {
        assertConserved(inTotal, outTotal, stillHeld, "conserved");
    }
}

/// @notice Tests for the harness library itself, not for a target contract.
/// The fuzz suites drive the mocks; without these, the code a reader is meant to
/// copy into their own project is the least tested part of the repository.
contract HarnessLibraryTest is Test {
    LibraryProbe probe;

    function setUp() public {
        probe = new LibraryProbe();
    }

    // Actors

    function test_addActorsCreatesExactlyThatMany() public {
        probe.addActors(3);
        assertEq(probe.actorCount(), 3, "count must be exactly the number asked for");
    }

    function test_addActorsFundsEveryActor() public {
        probe.addActors(2);
        for (uint256 i; i < probe.actorCount(); ++i) {
            assertEq(probe.actorAt(i).balance, 1_000 ether, "every actor is funded");
        }
    }

    function test_addActorsOnZeroAddsNothing() public {
        probe.addActors(0);
        assertEq(probe.actorCount(), 0, "zero actors means zero entries");
    }

    function test_useActorPranksTheCallAsAnActor() public {
        probe.addActors(2);
        SenderRecorder recorder = new SenderRecorder();
        probe.callOut(0, recorder);
        assertEq(recorder.lastSender(), probe.actorAt(0), "the call is made as the selected actor");
    }

    function test_useActorNeverSelectsPastTheEnd() public {
        probe.addActors(2);
        SenderRecorder recorder = new SenderRecorder();
        // the top of the range must map to an actor that exists, not run off the end
        probe.callOut(type(uint256).max, recorder);
        address seen = recorder.lastSender();
        assertTrue(seen == probe.actorAt(0) || seen == probe.actorAt(1), "seed lands on a real actor");
    }

    function test_actorsReturnsTheWholeCast() public {
        probe.addActors(2);
        address[] memory all = probe.actors();
        assertEq(all.length, 2, "the cast is returned whole");
    }

    // Ghost ledger

    function test_ghostLedgerAddsUpPerActorAndInTotal() public {
        address a = address(0xA11CE);
        address b = address(0xB0B);
        probe.recordIn(a, 100);
        probe.recordIn(a, 50);
        probe.recordIn(b, 7);
        probe.recordOut(a, 40);
        assertEq(probe.ghostIn(a), 150, "in per actor");
        assertEq(probe.ghostIn(b), 7, "in per actor, second actor");
        assertEq(probe.ghostOut(a), 40, "out per actor");
        assertEq(probe.ghostInTotal(), 157, "in total");
        assertEq(probe.ghostOutTotal(), 40, "out total");
    }

    function test_ghostNetCanBeNegative() public {
        address a = address(0xA11CE);
        probe.recordIn(a, 10);
        probe.recordOut(a, 25);
        assertEq(probe.ghostNet(a), -15, "net is in minus out, and may be negative");
    }

    function test_ghostNetIsZeroForAnUntouchedActor() public {
        assertEq(probe.ghostNet(address(0xDEAD)), 0, "nothing recorded, nothing netted");
    }

    // HandlerBase

    function test_boundAmountReturnsZeroWhenThereIsNothingToSpend() public view {
        assertEq(probe.boundAmount(5, 0), 0, "no funds means no amount, so the caller can return early");
    }

    function test_boundAmountStaysInsideTheRange() public view {
        for (uint256 amount = 0; amount < 40; ++amount) {
            uint256 bounded = probe.boundAmount(amount, 10);
            assertGe(bounded, 1, "never zero when there is something to spend");
            assertLe(bounded, 10, "never more than what is available");
        }
    }

    // InvariantBase

    function test_selectForkIsFalseWithoutAnRpcUrl() public {
        vm.setEnv("RPC_URL", "");
        assertFalse(probe.selectFork(), "no RPC_URL means the suite skips, not that it passes");
    }

    function test_envAddressDefaultsToZero() public view {
        assertEq(probe.envAddress("SOMETHING_UNSET_12345"), address(0), "unset keys default to zero");
    }

    function test_assertCoversPassesAndFails() public {
        MockBalance token = new MockBalance();
        token.setBalance(address(this), 10);
        probe.covers(IERC20(address(token)), address(this), 10);
        vm.expectRevert();
        probe.covers(IERC20(address(token)), address(this), 11);
    }

    function test_assertSumEqualsPassesAndFails() public {
        probe.sumEquals(3, 3);
        vm.expectRevert();
        probe.sumEquals(3, 4);
    }

    function test_assertConservedPassesAndFails() public {
        probe.conserved(10, 4, 6);
        vm.expectRevert();
        probe.conserved(10, 4, 5);
    }
}

contract SenderRecorder {
    address public lastSender;

    function ping() external {
        lastSender = msg.sender;
    }
}

contract MockBalance {
    mapping(address => uint256) public balanceOf;

    function setBalance(address who, uint256 amount) external {
        balanceOf[who] = amount;
    }
}
