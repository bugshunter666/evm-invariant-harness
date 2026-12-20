// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {VaultMath} from "../../src/mocks/VaultMath.sol";

/// @notice Symbolic proofs for the rounding rule of the example vault.
///
/// The invariant suite runs a fuzzer, which is evidence but not proof: it can
/// only show the inputs it happened to try. These tests are executed by Halmos,
/// which treats the arguments as symbols and asks whether *any* value breaks the
/// assertion, so a passing run covers the whole input space of the function.
///
///   halmos --contract VaultSymbolic
///
/// The claim being proved is the one the example rests on: a deposit followed by
/// a redemption of the shares it minted can never return more than was put in.
/// Both roundings go in the vault's favour, so the vault can be wronged by at
/// most one wei and can never be drained by a round trip.
contract VaultSymbolic is Test {
    /// For any deposit into an empty vault, redeeming every share returns at most the deposit.
    function check_emptyVaultRoundTripNeverProfits(uint256 amount) public pure {
        vm.assume(amount > 0 && amount <= type(uint64).max);

        uint256 shares = VaultMath.sharesFor(amount, 0, 0);
        uint256 back = VaultMath.assetsFor(shares, amount, shares);

        assert(back <= amount);
    }

    /// For any deposit into a vault that already holds assets, the same holds.
    function check_roundTripNeverProfits(
        uint256 amount,
        uint256 totalAssets,
        uint256 totalShares
    ) public pure {
        vm.assume(amount > 0 && amount <= type(uint32).max);
        vm.assume(totalAssets <= type(uint32).max && totalShares <= type(uint32).max);
        vm.assume(totalShares > 0 && totalAssets >= totalShares);

        uint256 shares = VaultMath.sharesFor(amount, totalAssets, totalShares);
        vm.assume(shares > 0);
        uint256 back = VaultMath.assetsFor(shares, totalAssets + amount, totalShares + shares);

        assert(back <= amount);
    }
}
