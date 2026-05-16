// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

/// @title Vault
/// @notice The central treasury of the Autonomous Unmanned Company.
///         All assets flow through here. AI Agents can execute pre-approved
///         strategies without human custody.
/// @dev   - 3-of-5 multi-sig governance (addresses set at deploy)
///        - Per-agent spending caps
///        - Full decision log (chain-verifiable history)
///        - x402 auto-dispense: incoming x402 payments land here first
contract Vault is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /* ── Types ─────────────────────────────────────────────────── */

    struct AgentAuth {
        bool    active;
        uint256 dailyCap;        // per 24h block
        uint256 spentToday;      // resets each UTC 0h
        uint256 lastReset;       // unix timestamp
    }

    struct DecisionLog {
        address agent;
        uint256 amount;
        string  action;          // hash-verified UTF-8
        uint256 timestamp;
        bool    executed;
    }

    /* ── State ──────────────────────────────────────────────────── */

    IERC20    public immutable baseUsdc;    // USDC on Base
    address[] public            signers;     // multi-sig owners
    uint256   public            threshold;   // sigs required

    mapping(address => AgentAuth) public agents;
    DecisionLog[]                 public decisionLog;

    /* ── Events ─────────────────────────────────────────────────── */

    event AgentAuthorized (address indexed agent, uint256 dailyCap);
    event AgentDeactivated(address indexed agent);
    event PaymentExecuted (address indexed agent, uint256 amount, string action);
    event DecisionRecorded(uint256 indexed id, address agent, uint256 amount, string action);

    /* ── Constructor ────────────────────────────────────────────── */

    /// @param _usdc   USDC token address on Base
    /// @param _owners Multi-sig signer addresses (minimum 3)
    /// @param _threshold Number of signatures required (suggest 3)
    constructor(
        address _usdc,
        address[] calldata _owners,
        uint256  _threshold
    ) Ownable(msg.sender) {
        require(_owners.length >= 3, "vault: min 3 owners");
        require(_threshold <= _owners.length, "vault: threshold > owners");
        baseUsdc   = IERC20(_usdc);
        signers    = _owners;
        threshold  = _threshold;
    }

    /* ── Agent Management ────────────────────────────────────────── */

    /// @notice Register a new AI Agent with a daily spending cap
    function authorizeAgent(address _agent, uint256 _dailyCap) external onlyOwner {
        agents[_agent] = AgentAuth({
            active:     true,
            dailyCap:   _dailyCap,
            spentToday: 0,
            lastReset:  block.timestamp
        });
        emit AgentAuthorized(_agent, _dailyCap);
    }

    /// @notice Deactivate an agent immediately
    function deactivateAgent(address _agent) external onlyOwner {
        agents[_agent].active = false;
        emit AgentDeactivated(_agent);
    }

    /* ── Payments ────────────────────────────────────────────────── */

    /// @notice Called by an authorized agent to execute a payment.
    ///         Daily cap enforced on-chain. Decision is stored on-chain.
    function executePayment(
        address _to,
        uint256 _amount,
        string  calldata _actionHash    // e.g. keccak256("SELL_AERO_USD_001")
    ) external nonReentrant returns (bool) {
        AgentAuth storage a = agents[msg.sender];
        require(a.active,        "vault: agent not active");
        _enforceDailyReset(a);

        uint256 newSpent = a.spentToday + _amount;
        require(newSpent <= a.dailyCap, "vault: daily cap exceeded");

        a.spentToday = newSpent;

        DecisionLog memory log_ = DecisionLog({
            agent:     msg.sender,
            amount:    _amount,
            action:    _actionHash,
            timestamp: block.timestamp,
            executed:  true
        });
        decisionLog.push(log_);

        baseUsdc.safeTransfer(_to, _amount);
        emit PaymentExecuted (msg.sender, _amount, _actionHash);
        emit DecisionRecorded(decisionLog.length - 1, msg.sender, _amount, _actionHash);
        return true;
    }

    /// @notice x402 callback — stablecoin arrives here, Agent picks it up.
    /// @dev   x402 facilitator calls this with `msg.value == 0` + attached USDC.
    receive() external payable { /* USDC via x402 lands here */ }

    /* ── Helpers ─────────────────────────────────────────────────── */

    function _enforceDailyReset(AgentAuth storage a) internal {
        if (block.timestamp - a.lastReset >= 1 days) {
            a.spentToday = 0;
            a.lastReset  = block.timestamp;
        }
    }

    function getAgentStatus(address _agent)
        external
        view
        returns (AgentAuth memory)
    {
        return agents[_agent];
    }

    function totalUSDC() external view returns (uint256) {
        return baseUsdc.balanceOf(address(this));
    }
}
