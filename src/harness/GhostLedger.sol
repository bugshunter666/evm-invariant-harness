// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @notice Accounting the contract does not keep, and that invariants need.
///
/// The point of a ghost ledger is to state what *should* have happened from the
/// outside: this actor put 100 in and took 40 out, so nothing may let them take
/// 61. A contract that lies about its own totals cannot hide from numbers it
/// never wrote.
///
/// Record every inflow and outflow at the moment the handler performs it, in
/// the same call. If a path can move value without passing through the ledger,
/// the invariant that uses it is blind to that path.
abstract contract GhostLedger {
    mapping(address => uint256) private _in;
    mapping(address => uint256) private _out;
    uint256 private _inTotal;
    uint256 private _outTotal;

    function _recordIn(address who, uint256 amount) internal {
        _in[who] += amount;
        _inTotal += amount;
    }

    function _recordOut(address who, uint256 amount) internal {
        _out[who] += amount;
        _outTotal += amount;
    }

    function ghostIn(address who) public view returns (uint256) {
        return _in[who];
    }

    function ghostOut(address who) public view returns (uint256) {
        return _out[who];
    }

    function ghostInTotal() public view returns (uint256) {
        return _inTotal;
    }

    function ghostOutTotal() public view returns (uint256) {
        return _outTotal;
    }

    /// @notice What an actor is up or down, in the unit the ledger records.
    function ghostNet(address who) public view returns (int256) {
        return int256(_in[who]) - int256(_out[who]);
    }
}
