// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {InvariantBase} from "./harness/InvariantBase.sol";
import {HandlerBase} from "./harness/HandlerBase.sol";

interface IERC20 {
    function totalSupply() external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
    function transfer(address to, uint256 amount) external returns (bool);
}

/// @notice Generic handler for any ERC20: three actors, transfers only, amounts
/// bounded by the balance the actor actually holds on the fork.
///
/// This is the shape to copy when pointing the harness at a real target. The
/// handler knows nothing about the token beyond the three calls above, so the
/// same file works on any deployment.
contract TokenHandler is HandlerBase {
    IERC20 public immutable token;
    uint256 public immutable supplyAtStart;
    uint256 public ghostTransfers;
    uint256 public ghostCalls;
    uint256 public ghostLastBalance;

    constructor(IERC20 token_) {
        token = token_;
        supplyAtStart = token_.totalSupply();
        _addActors(3);
    }

    function transfer(uint256 actorSeed, uint256 recipientSeed, uint256 amount) external useActor(actorSeed) {
        ghostCalls += 1;
        uint256 balance = token.balanceOf(currentActor);
        ghostLastBalance = balance;
        if (balance == 0) return;
        address recipient = actorAt(bound(recipientSeed, 0, actorCount() - 1));
        amount = bound(amount, 1, balance);
        token.transfer(recipient, amount);
        ghostTransfers += 1;
    }
}

/// @notice Fork example. It skips unless RPC_URL and TARGET are set, because a
/// fork test that quietly runs against nothing is worse than a skipped test.
///
///   RPC_URL=https://... TARGET=0xA0b8...eB48 forge test --match-contract InvariantFork
///
/// Pin FORK_BLOCK as well if you want the run to be reproducible; without it the
/// head moves under you and a passing run cannot be repeated.
contract InvariantFork is InvariantBase {
    IERC20 internal token;
    TokenHandler internal handler;

    function setUp() public {
        if (!_selectFork()) {
            vm.skip(true);
            return;
        }
        address target = _envAddress("TARGET");
        if (target == address(0)) {
            vm.skip(true);
            return;
        }
        token = IERC20(target);
        handler = new TokenHandler(token);

        // Give the actors something to move. `deal` finds the balance slot for
        // most tokens; a proxy or a packed layout needs the slot supplied, and
        // then the env var is the honest way to say which one it is.
        uint256 slot = vm.envOr("BALANCE_SLOT", uint256(0));
        uint256 amount = vm.envOr("ACTOR_BALANCE", uint256(10_000e6));
        for (uint256 i; i < handler.actorCount(); ++i) {
            address actor = handler.actorAt(i);
            if (slot == 0) {
                deal(address(token), actor, amount);
            } else {
                vm.store(address(token), keccak256(abi.encode(actor, slot)), bytes32(amount));
            }
        }

        bytes4[] memory selectors = new bytes4[](1);
        selectors[0] = TokenHandler.transfer.selector;
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
        targetContract(address(handler));
    }

    /// A plain transfer must never change the supply. If it does, the token has
    /// a fee, a rebase or a hook, and every balance assumption downstream of it
    /// needs rechecking.
    function invariant_transfersDoNotChangeSupply() public view {
        assertEq(token.totalSupply(), handler.supplyAtStart(), "supply changed on transfer");
    }

    /// An invariant is also checked before the first call, so "the handler ran"
    /// cannot be one. It belongs in afterInvariant, which runs once at the end
    /// of the campaign: a suite where every call was filtered out would
    /// otherwise pass the invariant above for the wrong reason.
    function afterInvariant() public view {
        assertGt(handler.ghostCalls(), 0, "handler never ran");
        assertGt(handler.ghostTransfers(), 0, "handler ran but never moved a token");
    }
}
