// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {MockToken} from "../src/mocks/MockToken.sol";
import {MockVault} from "../src/mocks/MockVault.sol";
import {MockVaultBuggy} from "../src/mocks/MockVaultBuggy.sol";

/// @notice Proof that the invariants in this repo can fail.
///
/// An invariant suite that has never failed is indistinguishable from one that
/// cannot fail. These tests run the same deposit and redeem against two vaults
/// that differ by one bookkeeping line: the correct one must stay solvent, and
/// the broken one must break the invariant the offline suite asserts.
///
/// They are ordinary tests, not fuzz campaigns, so the evidence repeats: same
/// sequence, same result, every run.
contract Falsifiability is Test {
    MockToken internal token;

    function setUp() public {
        token = new MockToken("Mock", "MCK");
    }

    function _roundTrip(address vault, uint256 amount) internal returns (uint256 shares, uint256 assets) {
        token.mint(address(this), amount);
        token.approve(vault, type(uint256).max);
        shares = MockVault(vault).deposit(amount);
        assets = MockVault(vault).redeem(shares);
    }

    /// The correct vault keeps its books equal to the tokens it holds, so the
    /// solvency invariant holds after a full round trip.
    function test_goodVaultKeepsItsBooks() public {
        MockVault vault = new MockVault(token);
        (uint256 shares, uint256 assets) = _roundTrip(address(vault), 1e18);

        assertGt(shares, 0, "no shares minted");
        assertEq(assets, 1e18, "round trip did not return the deposit");
        assertEq(token.balanceOf(address(vault)), vault.totalAssets(), "books != balance on the correct vault");
    }

    /// The broken vault still holds the tokens when it claims to, and the
    /// solvency invariant is the assertion that catches it.
    function test_buggyVaultIsCaughtByTheSolvencyInvariant() public {
        MockVaultBuggy vault = new MockVaultBuggy(token);
        (uint256 shares, uint256 assets) = _roundTrip(address(vault), 1e18);

        assertGt(shares, 0, "no shares minted");
        assertEq(assets, 1e18, "round trip did not return the deposit");

        // This is the invariant from InvariantVault.t.sol, applied to the broken
        // vault: the tokens it holds no longer cover the assets it reports.
        assertLt(
            token.balanceOf(address(vault)),
            vault.totalAssets(),
            "the missing bookkeeping line was not caught; this example proves nothing"
        );
        assertEq(token.balanceOf(address(vault)), 0, "vault should be empty after the redeem");
        assertEq(vault.totalAssets(), 1e18, "buggy vault should still report the assets");
    }
}
