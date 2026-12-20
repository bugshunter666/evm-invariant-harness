// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {MockToken} from "./MockToken.sol";

/// @notice The same share vault as MockVault, with one line missing: redeem
/// never reduces `totalAssets`.
///
/// It is here to be caught. The tokens leave the contract, the shares are
/// burned, but the books still claim the assets are there. Nothing reverts, no
/// single call looks wrong, and the next depositor prices their shares against
/// assets that no longer exist. The falsifiability suite runs one deposit and
/// one redeem against it and shows the solvency invariant breaking, which is
/// what proves the invariants in the offline example are able to fail.
contract MockVaultBuggy {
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
        // BUG: totalAssets -= assets; is missing here.
        require(asset.transfer(msg.sender, assets), "transfer");
    }
}
