// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {MockToken} from "./MockToken.sol";

/// @notice A small share vault: deposit assets, receive shares, redeem shares
/// for assets. Used as the target of the offline invariant example.
/// @dev Shares are priced with a 1 wei virtual offset in both directions, which
/// is the usual defence against the first-depositor inflation attack. Every
/// rounding goes in the vault's favour, so the invariants in
/// test/InvariantVault.t.sol hold by construction. Point the harness at a vault
/// that rounds the other way and they should break, which is the point of the
/// example.
contract MockVault {
    MockToken public immutable asset;

    uint256 public totalAssets;
    uint256 public totalShares;
    mapping(address => uint256) public sharesOf;

    constructor(MockToken asset_) {
        asset = asset_;
    }

    function previewDeposit(uint256 assets) public view returns (uint256) {
        return assets * (totalShares + 1) / (totalAssets + 1);
    }

    function previewRedeem(uint256 shares) public view returns (uint256) {
        return shares * (totalAssets + 1) / (totalShares + 1);
    }

    function deposit(uint256 assets) external returns (uint256 shares) {
        require(assets > 0, "zero assets");
        shares = previewDeposit(assets);
        require(shares > 0, "zero shares");
        require(asset.transferFrom(msg.sender, address(this), assets), "transfer");
        totalAssets += assets;
        totalShares += shares;
        sharesOf[msg.sender] += shares;
    }

    function redeem(uint256 shares) external returns (uint256 assets) {
        require(shares > 0, "zero shares");
        require(sharesOf[msg.sender] >= shares, "balance");
        assets = previewRedeem(shares);
        require(assets > 0, "zero assets");
        sharesOf[msg.sender] -= shares;
        totalShares -= shares;
        totalAssets -= assets;
        require(asset.transfer(msg.sender, assets), "transfer");
    }
}
