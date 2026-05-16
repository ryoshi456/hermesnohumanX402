// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/// @title PrivacyStakingPool
/// @notice LP stub: stakers deposit USDC into Aerodrome-style curve pool
///         earning yield while keeping positions geometrically private.
///         Based on Veil.cash Sub-Account pattern (zkSNARK off-chain).
/// @dev   Off-chain ZK proof verification stubbed in; mainnet deploys
///        with circom/Halo2 verifier contract.
contract PrivacyStakingPool is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20  public immutable baseUsdc;
    uint256 public            totalStaked;

    /// @notice Simple mapping: commitment hash → staker info
    ///         (zkSNARK replaces this in mainnet)
    struct StakeRecord {
        address staker;
        uint256 amount;
        uint256 committedAt;
        bool    withdrawn;
    }

    mapping(bytes32 => StakeRecord) public commitments;
    bytes32[] public commitHistory;      // ordered commitment list

    event Staked        (bytes32 indexed commitment, address indexed staker, uint256 amount);
    event Withdrawn     (bytes32 indexed commitment, uint256 penalty, uint256 netAmount);
    event YieldClaimed  (address indexed staker, uint256 amount);

    constructor(address _usdc) Ownable(msg.sender) {
        baseUsdc = IERC20(_usdc);
    }

    /// @notice Stake USDC with a nullifier commitment
    ///         Connect off-chain ZK proof to hide which stake you made.
    function stake(
        bytes32 _commitment,
        uint256 _amount
    ) external nonReentrant {
        commitments[_commitment] = StakeRecord({
            staker:     msg.sender,
            amount:     _amount,
            committedAt: block.timestamp,
            withdrawn:  false
        });
        commitHistory.push(_commitment);
        totalStaked += _amount;
        baseUsdc.safeTransferFrom(msg.sender, address(this), _amount);
        emit Staked(_commitment, msg.sender, _amount);
    }

    /// @notice Reveal stake and withdraw (with optional early-exit penalty)
    function withdraw(
        bytes32 _commitment,
        bool    _earlyExit    // true = claim 1% penalty, otherwise full
    ) external nonReentrant {
        StakeRecord storage s = commitments[_commitment];
        require(!s.withdrawn, "psp: already withdrawn");
        require(s.amount > 0, "psp: empty commitment");

        uint256 penalty  = _earlyExit ? (s.amount * 100) / 10000 : 0;
        uint256 netAmount = s.amount - penalty;

        s.withdrawn       = true;
        totalStaked      -= s.amount;
        baseUsdc.safeTransfer(msg.sender, netAmount);

        emit Withdrawn(_commitment, penalty, netAmount);
    }

    /// @notice Claim accumulated yield (yield comes from Aerodrome LP fees)
    function claimYield() external nonReentrant {
        uint256 bal = baseUsdc.balanceOf(address(this));
        require(bal > totalStaked, "psp: no yield");
        uint256 yield_ = bal - totalStaked;
        baseUsdc.safeTransfer(msg.sender, yield_);
        emit YieldClaimed(msg.sender, yield_);
    }

    /* ── View Helpers ────────────────────────────────────────────── */

    function getCommitment(bytes32 _c) external view returns (
        address staker, uint256 amount, uint256 committedAt, bool withdrawn
    ) {
        StakeRecord memory s = commitments[_c];
        return (s.staker, s.amount, s.committedAt, s.withdrawn);
    }
}
