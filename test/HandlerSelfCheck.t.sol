// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {InvariantVault, VaultHandler} from "./InvariantVault.t.sol";
import {MockToken} from "../src/mocks/MockToken.sol";
import {MockVault} from "../src/mocks/MockVault.sol";

/// @notice A handler that never runs looks exactly like a harness that passes.
/// This suite drives the handler by hand and checks the ghost accounting moved,
/// so a broken bound or a selector typo shows up as a failing test rather than
/// as a clean invariant run over nothing.
contract HandlerSelfCheck is Test {
    MockToken internal token;
    MockVault internal vault;
    VaultHandler internal handler;

    function setUp() public {
        token = new MockToken("Mock", "MCK");
        vault = new MockVault(token);
        handler = new VaultHandler(vault, token);
        for (uint256 i; i < handler.actorCount(); ++i) {
            token.mint(handler.actorAt(i), 1_000e18);
        }
    }

    function test_handlerDepositMovesFundsAndGhosts() public {
        handler.deposit(0, 100e18);
        address actor = handler.actorAt(0);
        assertEq(handler.ghostDeposited(actor), 100e18, "ghost deposit");
        assertEq(vault.sharesOf(actor), 100e18, "shares");
        assertEq(token.balanceOf(address(vault)), 100e18, "vault balance");
    }

    function test_handlerRedeemMovesFundsAndGhosts() public {
        handler.deposit(0, 100e18);
        handler.redeem(0, 40e18);
        address actor = handler.actorAt(0);
        assertEq(handler.ghostRedeemed(actor), 40e18, "ghost redeem");
        assertEq(token.balanceOf(actor), 1_000e18 - 100e18 + 40e18, "actor balance");
        assertEq(vault.totalAssets(), 60e18, "total assets");
    }

    function test_handlerBoundsAmountToActorBalance() public {
        // An amount far above the actor's balance must be clamped, not reverted.
        handler.deposit(0, 1e30);
        address actor = handler.actorAt(0);
        assertEq(handler.ghostDeposited(actor), 1_000e18, "clamped to balance");
    }
}
