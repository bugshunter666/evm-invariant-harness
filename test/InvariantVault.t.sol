// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {InvariantBase} from "./harness/InvariantBase.sol";
import {HandlerBase} from "./harness/HandlerBase.sol";
import {MockToken} from "../src/mocks/MockToken.sol";
import {MockVault} from "../src/mocks/MockVault.sol";

/// @notice Handler for the offline example. Every function is something a user
/// can do: deposit tokens they hold, redeem shares they hold. Nothing else.
contract VaultHandler is HandlerBase {
    MockVault public immutable vault;
    MockToken public immutable token;

    uint256 public ghostDepositedTotal;
    uint256 public ghostRedeemedTotal;
    mapping(address => uint256) public ghostDeposited;
    mapping(address => uint256) public ghostRedeemed;

    constructor(MockVault vault_, MockToken token_) {
        vault = vault_;
        token = token_;
        _addActors(3);
    }

    function deposit(uint256 actorSeed, uint256 amount) external useActor(actorSeed) {
        uint256 balance = token.balanceOf(currentActor);
        if (balance == 0) return;
        amount = bound(amount, 1, balance);
        token.approve(address(vault), amount);
        uint256 shares = vault.deposit(amount);
        ghostDepositedTotal += amount;
        ghostDeposited[currentActor] += amount;
        // Shares are the receipt; the invariant checks that they add up.
        assertGt(shares, 0);
    }

    function redeem(uint256 actorSeed, uint256 shares) external useActor(actorSeed) {
        uint256 held = vault.sharesOf(currentActor);
        if (held == 0) return;
        shares = bound(shares, 1, held);
        uint256 assets = vault.redeem(shares);
        ghostRedeemedTotal += assets;
        ghostRedeemed[currentActor] += assets;
    }
}

/// @notice The offline suite. It runs with no RPC and no network: a mock token,
/// a mock vault, three actors, and four statements that must always hold.
contract InvariantVault is InvariantBase {
    MockToken internal token;
    MockVault internal vault;
    VaultHandler internal handler;
    address[] internal actorList;

    function setUp() public {
        token = new MockToken("Mock", "MCK");
        vault = new MockVault(token);
        handler = new VaultHandler(vault, token);

        uint256 n = handler.actorCount();
        for (uint256 i; i < n; ++i) {
            address actor = handler.actorAt(i);
            actorList.push(actor);
            token.mint(actor, 1_000e18);
        }

        bytes4[] memory selectors = new bytes4[](2);
        selectors[0] = VaultHandler.deposit.selector;
        selectors[1] = VaultHandler.redeem.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
        targetContract(address(handler));
    }

    /// The vault's books have to match the tokens it actually holds. A vault
    /// that reports more assets than it owns is insolvent, and one that reports
    /// fewer has stranded money nobody can redeem.
    function invariant_vaultBalanceEqualsTotalAssets() public view {
        assertEq(token.balanceOf(address(vault)), vault.totalAssets(), "vault balance != totalAssets");
    }

    /// Every share is owned by someone. If totalShares ever exceeds the sum of
    /// holders' shares, a redemption path is minting value out of nothing.
    function invariant_sharesSumEqualsTotalShares() public view {
        uint256 sum;
        for (uint256 i; i < actorList.length; ++i) {
            sum += vault.sharesOf(actorList[i]);
        }
        assertEq(sum, vault.totalShares(), "share sum != totalShares");
    }

    /// No actor ends up with more tokens than they put in, while the vault is
    /// still open. This is the money-conservation invariant, and it is the one
    /// that catches rounding and share-price manipulation.
    function invariant_noActorProfits() public view {
        for (uint256 i; i < actorList.length; ++i) {
            address actor = actorList[i];
            assertLe(handler.ghostRedeemed(actor), handler.ghostDeposited(actor), "actor redeemed more than deposited");
        }
    }

    /// Proof the handler did something. An invariant is also evaluated before
    /// the first call, so this has to live in afterInvariant rather than in an
    /// invariant_ function.
    function afterInvariant() public view {
        assertGt(handler.ghostDepositedTotal(), 0, "handler never deposited");
    }

    /// Whatever is left is redeemable. Checked at the current share price so it
    /// fails if the price is ever pushed above what the vault can pay.
    function invariant_vaultCoversEveryShare() public view {
        assertGe(token.balanceOf(address(vault)), vault.previewRedeem(vault.totalShares()), "vault cannot cover its shares");
    }
}
