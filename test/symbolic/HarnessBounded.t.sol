// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {LibraryProbe} from "../HarnessLibrary.t.sol";

/// @notice Symbolic checks on the harness library's own arithmetic, run against
/// the library itself rather than a copy of its expression.
///
/// Halmos treats the arguments as symbols, so a pass covers every input, not the
/// ones a fuzzer happened to try. These are the properties a handler depends on.
///
///   halmos --contract HarnessBounded
contract HarnessBounded is Test {
    LibraryProbe probe;

    function setUp() public {
        probe = new LibraryProbe();
    }

    /// With nothing available, the handler gets zero and returns early.
    function check_boundedAmountIsZeroOnlyWhenNothingIsAvailable(uint256 amount) public view {
        assert(probe.boundAmount(amount, 0) == 0);
    }

    /// With something available, the amount is never zero and never above it.
    function check_boundedAmountStaysInsideTheRange(uint256 amount, uint256 available) public view {
        vm.assume(available > 0);
        uint256 value = probe.boundAmount(amount, available);
        assert(value >= 1);
        assert(value <= available);
    }
}
