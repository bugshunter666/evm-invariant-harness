// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @notice The share maths of the example vault, pulled out as pure functions.
///
/// Kept separate so it can be proved symbolically without deploying anything:
/// Halmos can reason about these directly, which is how the rounding claim in
/// the README stops being a comment and becomes a proof.
library VaultMath {
    /// @notice Shares minted for `assets`, rounded down (in the vault's favour).
    function sharesFor(uint256 assets, uint256 totalAssets, uint256 totalShares) internal pure returns (uint256) {
        return assets * (totalShares + 1) / (totalAssets + 1);
    }

    /// @notice Assets returned for `shares`, rounded down (in the vault's favour).
    function assetsFor(uint256 shares, uint256 totalAssets, uint256 totalShares) internal pure returns (uint256) {
        return shares * (totalAssets + 1) / (totalShares + 1);
    }
}
