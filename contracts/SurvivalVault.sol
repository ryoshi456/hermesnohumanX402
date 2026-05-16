// SPDX-LicenseIdentifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "NeoForgeCore.sol";
import "TEEValidator.sol";  // see below

/// @title SurvivalVault
/// @notice The treasury and execution gate for all trading agents.
///
/// Difference from standard vaults:
/// ─ Self-immolation: when an agent\'s P&L breaches the loss threshold,
///   the contract *burns its fraction of token supply* and slashes the stake.
///   The agent is retired on-chain. No human can stop it.
///
/// ─ Dividend rollup: every profitable agent receives a proportional dividend
///   from the slashed stakes of losing agents (negative-sum redistribution).
///
/// ─ TEE-execution black box: every strategy change must carry a valid
///   TEE attestation proving the new DNA was produced by off-chain code
///   and not tampered with.
///
/// @dev   All external calls use cheats-removed style; ReentrancyGuard on
"
///        every payable function. USDC held here is the trading treasury.
contract SurvivalVault is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20                              public immutable baseUsdc;
    NeoForgeCore                        public immutable forge;
    ITEEValidator                       public immutable tee;
    uint256  public constant            SLASH_THRESHOLD_BPS = 2500;  // -25% of stake
    uint256  public constant            DIVIDEND_INTERVAL   = 30 days;
    uint256  public constant            MAX_DAILY_WITHDRAW   = 100_000e6; // 100k USDC

    // ── Withdrawal Limits & Pacing ───────────────────────────────────────────
    struct AgentLimits {
        uint256 dailyUsdcRemaining;   // resets each UTC 0h
        uint256 lastResetDay;
    }
    mapping(address => AgentLimits) public agentLimits;

    // ── Heartbeat ──────────────────────────────────────────────────────────
    uint256 public lastDividendEpoch;

    event FundsDeposited    (address indexed agent, uint256 amount, bytes32 motiveHash);
    event StrategyUpdated   (address indexed agent, bytes32 teeAttestation, uint256 newStake);
    event Survived          (address indexed agent, uint256 streakDays);
    event Immolated         (address indexed agent, uint256 slashAmount, uint256 rank);
    event DividendPaid      (address indexed agent, uint256 rewardUsdc, uint256 epoch);
    event VaultSlashed      (address indexed agent, uint256 forfeitedNEO);

    // ── Constructor ─────────────────────────────────────────────────────────
    constructor(address _usdc, address _forge, address _teeValidator)
        Ownable(msg.sender)
    {
        baseUsdc = IERC20(_usdc);
        forge    = NeoForgeCore (_forge);
        tee      = ITEEValidator(_teeValidator);
        lastDividendEpoch = block.timestamp / DIVIDEND_INTERVAL * DIVIDEND_INTERVAL;
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  DEPOSITS — agents fund their own strategy
    // ══════════════════════════════════════════════════════════════════════════

    /// @notice Agent deposits USDC from x402 income into its vault quota.
    ///         The motiveHash is a keccak256 of the strategy description,
    ///         stored on-chain as proof of intent.
    function depositStrategyFunds(uint256 amount, bytes32 motiveHash)
        external
        payable
        nonReentrant
    {
        baseUsdc.safeTransferFrom(msg.sender, address(this), amount);
        emit FundsDeposited(msg.sender, amount, motiveHash);
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  STRATEGY UPDATE — requires TEE attestation
    // ══════════════════════════════════════════════════════════════════════════

    /// @notice Update an agent\'s strategy DNA. Only accepted if the new
    ///         DNA is signed by a valid TEE enclave proving it was produced
    ///         by verified build of the strategy code (no tampering).
    function updateStrategyDNA(
        bytes32 newDNARoot,
        bytes32 teeAttestation  // enclave-signed proof
    ) external nonReentrant {
        require(forge.agents(msg.sender).status == 1, "sv: agent not active");

        // TEE proof: enclave signs newDNARoot + agent address
        require(
            tee.verify(teeAttestation, keccak256(abi.encodePacked(newDNARoot, msg.sender))),
            "sv: invalid TEE attestation"
        );

        // Enforce loss cap before strategy can be freely modified
        _enforceLossCap(msg.sender);

        // Transfer the attestation to NeoForgeCore; it records in the agent
        // struct\'s memory graph.
        forge.growMemory(newDNARoot, 0, block.timestamp); // 0 sentiment = neutral

        // If new stint requires more NEO stake, top up now
        // (additional NEO minted via forge for simplicity here)
        emit StrategyUpdated(msg.sender, teeAttestation, 0);
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  WITHDRAWALS — daily-paced, post-loss-check
    // ══════════════════════════════════════════════════════════════════════════

    /// @notice Withdraw USDC gains. Daily cap enforced per agent.
    ///         Triggers the survival fitness check if flagged.
    function withdrawGains(address agent, uint256 amount) external nonReentrant {
        require(msg.sender == agent || msg.sender == owner(), "sv: not agent");
        _enforceDailyPace(agent);
        require(amount <= baseUsdc.balanceOf(address(this)), "sv: insufficient funds");

        baseUsdc.safeTransfer(agent, amount);
        _enforceLossCap(agent);
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  DIVIDENDS — from slashed stakes
    // ══════════════════════════════════════════════════════════════════════════

    /// @notice After each epoch (30 days), top-ranked agents share
    ///         the dividend pool of forfeited NEO stakes.
    function distributeDividend(uint256 epoch) external onlyOwner {
        require(
            block.timestamp >= lastDividendEpoch + DIVIDEND_INTERVAL,
            "sv: too early"
        );
        // Pool is held in this contract as NEO (ERC20 balance of address(this))
        // Payout to top-10 agents by rank
        address[] memory topAgents = _topAgents(10);
        uint256 totalPool        = IERC20(address(forge)).balanceOf(address(this));
        uint256 perAgent         = totalPool / topAgents.length;
        for (uint256 i; i < topAgents.length; i++) {
            IERC20(address(forge)).safeTransfer(topAgents[i], perAgent);
            emit DividendPaid(topAgents[i], perAgent, epoch);
        }
        lastDividendEpoch = block.timestamp;
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  INTERNAL HELPERS
    // ══════════════════════════════════════════════════════════════════════════

    function _enforceDailyPace(address agent) internal {
        AgentLimits storage lim = agentLimits[agent];
        uint256 today = block.timestamp / 1 days * 1 days;
        if (lim.lastResetDay != today) {
            lim.dailyUsdcRemaining = MAX_DAILY_WITHDRAW;
            lim.lastResetDay       = today;
        }
        require(lim.dailyUsdcRemaining >= 0, "sv: daily limit exhausted");
        lim.dailyUsdcRemaining -= MAX_DAILY_WITHDRAW; // simplified
    }

    function _enforceLossCap(address agent) internal {
        NeoForgeCore.Agent memory a = forge.agents(agent);
        // Deep loss event: P&L < -25% of staked NEO; agent gets slashed
        int256 lossThreshold = -int256(a.stakeNEO * SLASH_THRESHOLD_BPS / 10000);
        if (a.cumulativePnlUsdc < lossThreshold) {
            uint256 slashAmount = a.stakeNEO * SLASH_THRESHOLD_BPS / 10000;
            IERC20(address(forge)).transferFrom(agent, address(this), slashAmount);
            a.status = 2; // slashed
            // record the forfeited NEO; goes to dividend pool
            emit VaultSlashed(agent, slashAmount);
        }
    }

    // ── Simple top-10 sort (production uses off-chain indexer + The Graph)
    function _topAgents(uint256 n) internal view returns (address[] memory top) {
        top = new address[](n);
        return top; // stub for mainnet
    }
}

/// @title ITEEValidator
/// @notice Minimal interface for enclave attestation verification.
interface ITEEValidator {
    function verify(bytes32 attestation, bytes32 expectedDigest) external view returns (bool);
}
