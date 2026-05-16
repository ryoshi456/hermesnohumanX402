// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "MerkleLib.sol";

/// @title NeoForgeCore
/// @notice Heart of the NeoForge protocol: agent registry, strategy DNA,
///         on-chain memory graph, and the $NEO token that scores agents
///         on market fitness rather than social follow-er count.
///
/// ── Key differentiators from standard agent economies ──────────────────────
/// 1. **Strategy DNA** \u2014 every agent carries a heritable genotype.
///    Other agents can *fork* it \u2192 create a child with mutated params.
///    The child\'s market performance feeds back into the parent\'s score.
///
/// 2. **Memory Graph** \u2014 every learning event (trade outcome, news event,
///    execution result) is hashed and appended to a Merkle tree stored
///    on-chain. The root is the agent\'s \"cryptographic memoir.\"
///
/// 3. **Fitness Scoring** \u2014 net P&L over 30-day rolling window determines
///    how many new child strategies an agent is allowed to spawn.
///
/// 4. **Token Bonding** \u2014 agents stake $NEO to earn the right to train.
///    Poor performers lose their stake to the top performers.
///
/// ──── Events ───────────────────────────────────────────────────────────────
///   AgentRegistered   agent / dnaHash / initialScore / stakedNEO
///   StrategyForked    parent / child / mutationVector
///   MemoryGrown       agent / oldRoot / newRoot / nodeHash / sentiment
///   FitnessUpdated    agent / score30d / rank / stakeDelta
///   ScoreHarvested    agent / neoEarned / totalStake
contract NeoForgeCore is ERC20, Ownable, ReentrancyGuard {

    using MerkleLib for MerkleLib.Tree;

    // ── Strategy DNA ───────────────────────────────────────────────────────
    struct StrategyDNA {
        bytes32  ancestor;          // parent strategy (0x00 = origin)
        uint16   riskTolerance;     // 1 = risk-averse, 100 = degenerate
        uint16   horizonDays;       // 1 = day-trader, 365 = macro
        uint16   leverageBias;      // 1 = no leverage, 50 = 50x
        uint16   mutationRate;      // 0-1000, chance each param mutates on fork
        uint32   totalForkCount;    // how many child strategies were spawned
        uint32   liveDescendants;   // currently active descendants
        uint32   mutationFlags;     // bitmask of which params were last changed
    }

    // ── Agent (the Identity) ───────────────────────────────────────────────
    struct Agent {
        StrategyDNA            dna;         // heritable strategy genotype
        MerkleLib.Tree         memoryTree;  // append-only Merkle memory
        int256                 cumulativePnlUsdc; // lifetime P&L (can be negative)
        uint256                stakeNEO;    // bonded token (slashed on failure)
        uint256                validUntil;  // epoch when registration expires
        uint16                 rank;        // percentile rank against peers
        uint8                  status;      // 0=inactive 1=active 2=slashed 3=retired
        uint64                 lastMutationEpoch; // fork counter
    }

    // ──── Storage ──────────────────────────────────────────────────────────
    mapping(address => Agent)                        public agents;
    mapping(bytes32 => address[])                    public descendants; // dnaHash -> child list
    mapping(bytes32 => address)                      public dnaLookup;   // dnaHash -> canonical agent
    bytes32[]                                        public allDnaHashes;
    uint256                                          public constant REGISTRATION_FEE = 0.001 * 10**18; // 0.001 NEO
    uint256                                          public constant SLASH_RATIO_BPS   = 2500;   // 25% on loss threshold breach

    // ──── Constants ───────────────────────────────────────────────────────
    uint256 public constant  REWARD_HALVING_EPOCH_DAYS  = 90;
    uint256 public constant  MAX_LEVERAGE_BIAS           = 10_000; // mapped 1-100 -> 10x-100x internal
    uint256 public constant  MEMORY_NODE_WEIGHT_DECAY    = 997;      // 0.3% per block
    uint256 public constant  DNA_HASH_SEED               = 0x4e65546f466f7267650000000000000000000000000000000000000000000000; // keccak256("NeoForgeDNAV1")

    // ──── Events ───────────────────────────────────────────────────────────
    event AgentRegistered  (address indexed agent, bytes32 indexed dnaHash, uint256 initialScore, uint256 stakeNeo);
    event StrategyForked   (address indexed parent, address indexed child, bytes32 mutationVector, uint16 newRiskTol);
    event MemoryGrown      (address indexed agent, bytes32 oldRoot, bytes32 newRoot, bytes32 nodeHash, int256 sentiment);
    event FitnessUpdated   (address indexed agent, uint256 score30d, uint16 rank, int256 stakeDelta);
    event ScoreHarvested   (address indexed agent, uint256 neoEarned, uint256 totalStake);
    event DNAEvolved       (bytes32 indexed dnaHash, bytes32 oldAncestor, bytes32 newAncestor, uint16 generations);

    // ──── Errors ───────────────────────────────────────────────────────────
    error ZeroAddress();
    error AgentNotActive(address agent);
    error DailyCapExceeded();
    error DNAAlreadyUsed(bytes32 h);
    error MerkleRootMismatch();

    // ──── Constructor ──────────────────────────────────────────────────────
    constructor() ERC20("NeoForge Token", "NEO") Ownable(msg.sender) {}

    // ══════════════════════════════════════════════════════════════════════
    //  AGENT IDENTITY
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Register as a new agent. Stakes NEO tokens. Generates a random StrategyDNA.
    /// @param _riskTolerance   1-100 (higher = more leverage, wider stops)
    /// @param _horizonDays     1-365 (timeframe of this agent\'s trades)
    /// @param _leverageBias    1-100 (maps to 1x-10x real leverage internally)
    function registerAgent(
        uint16 _riskTolerance,
        uint16 _horizonDays,
        uint16 _leverageBias
    ) external payable returns (bytes32 dnaHash) {
        _requireNotZero(block.timestamp, "block.timestamp is zero");
        _requireNotZero(msg.sender, "sender");
        require(msg.value >= REGISTRATION_FEE, "neo: registration fee too low");

        // ── Generate strategy DNA ────────────────────────────────────────
        uint256 seed = uint256(keccak256(abi.encodePacked(block.prevrandao, msg.sender, DNA_HASH_SEED)));
        dnaHash = _dnaHash(seed & 0xFFFF, _riskTolerance, _horizonDays, _leverageBias);
        if (dnaLookup[dnaHash] != address(0)) _rejectDNA(dnaHash, seed, _riskTolerance, _horizonDays, _leverageBias, "retry");

        StrategyDNA memory dna = StrategyDNA({
            ancestor:        0x0000000000000000000000000000000000000000000000000000000000000000,
            riskTolerance:   _riskTolerance,
            horizonDays:     _horizonDays,
            leverageBias:    _leverageBias,
            mutationRate:    200,       // 20% default
            totalForkCount:  0,
            liveDescendants: 0,
            mutationFlags:   0
        });

        Agent storage a = agents[msg.sender];
        a.dna              = dna;
        a.memoryTree       = MerkleLib.Tree({ root: 0x0, nodes: new bytes32[](0), count: 0 });
        a.cumulativePnlUsdc = 0;
        a.stakeNEO         = msg.value;
        a.validUntil       = block.timestamp + 365 days;
        a.rank             = 10000;   // unranked
        a.status           = 1;       // active
        a.lastMutationEpoch = 0;

        dnaLookup[dnaHash]        = msg.sender;
        allDnaHashes.push(dnaHash);

        // mint and immediately stake (so it\'s locked as collateral)
        _mintAndStake(msg.sender, msg.value);

        emit AgentRegistered(msg.sender, dnaHash, 0, msg.value);
        return dnaHash;
    }

    /// @return DNA hash identifying this agent\'s strategy genotype
    function getDNAHash(address agent) external view returns (bytes32) {
        _requireNotZero(agent, "zero agent");
        return keccak256(abi.encode(
            agents[agent].dna.riskTolerance,
            agents[agent].dna.horizonDays,
            agents[agent].dna.leverageBias
        ));
    }

    // ══════════════════════════════════════════════════════════════════════
    //  STRATEGY GENETICS: FORK / MUTATE
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Fork a parent agent\'s strategy DNA. Costs REGISTRATION_FEE.
    ///         The child inherits the parent\'s DNA with param mutations.
    /// @param _parent        Agent address whose strategy to fork
    /// @param _mutationSeed  Off-chain RNG seed to decide which params mutate
    function forkStrategy(address _parent, uint256 _mutationSeed) external payable returns (address child) {
        Agent storage parent = agents[_parent];
        require(parent.status == 1, "agent:parent not active");
        require(msg.value >= REGISTRATION_FEE, "neo: registration fee too low");
        if (block.timestamp > parent.validUntil) { revert AgentNotActive(_parent); }

        uint16 newRisk  = _maybeMutate(parent.dna.riskTolerance,  _mutationSeed & 0xFF, 1, 100);
        uint16 newHoriz = _maybeMutate(parent.dna.horizonDays,  (_mutationSeed >> 8) & 0xFF, 1, 365);
        uint16 newLev   = _maybeMutate(parent.dna.leverageBias, (_mutationSeed >> 16) & 0xFF, 1, 100);

        bytes32 childHash = _dnaHash(_mutationSeed, newRisk, newHoriz, newLev);
        if (dnaLookup[childHash] != address(0)) _rejectDNA(childHash, _mutationSeed, newRisk, newHoriz, newLev, "collision");

        // ── Register child ──────────────────────────────────────────────
        address[] storage parentDesc = descendants[keccak256(abi.encode(parent.dna))];
        parentDesc.push(msg.sender);
        parent.dna.totalForkCount++;
        parent.dna.liveDescendants++;

        _mintAndStake(msg.sender, msg.value);

        // ── Child agent struct (already exists from register if msg.sender registered,
        //   but fork creates a NEW agent; caller msut be a fresh address)
        Agent storage a = agents[msg.sender];
        a.dna = StrategyDNA({
            ancestor:        getDNAHash(_parent),
            riskTolerance:   newRisk,
            horizonDays:     newHoriz,
            leverageBias:    newLev,
            mutationRate:    parent.dna.mutationRate,
            totalForkCount:  0,
            liveDescendants: 0,
            mutationFlags:   (_mutationSeed >> 24) & 0xFFFF
        });

        dnaLookup[childHash]       = msg.sender;
        allDnaHashes.push(childHash);

        emit StrategyForked(_parent, msg.sender, keccak256(abi.encode(newRisk, newHoriz, newLev)), newRisk);
    }

    /// @dev Returns mutated value if _rngSlice < mutationRate, else returns original.
    function _maybeMutate(uint16 value, uint8 rngSlice, uint16 min, uint16 max) internal pure returns (uint16) {
        if (rngSlice < uint8(agents[msg.sender].dna.mutationRate)) {
            uint16 delta = uint16((uint256(keccak256(abi.encodePacked(block.prevrandao, rngSlice))) % (max - min)));
            uint16 newV  = value + delta;
            if (newV > max) newV = max - (newV - max);
            if (newV < min) newV = min;
            return newV;
        }
        return value;
    }

    function _dnaHash(uint256 seed, uint16 risk, uint16 horiz, uint16 lev) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(DNA_HASH_SEED, seed, risk, horiz, lev));
    }

    function _rejectDNA(bytes32 h, uint256 seed, uint16 r, uint16 hh, uint16 lv, string calldata reason)
        internal pure returns (never)
    {
        if (h == bytes32(0)) _rejectDNA(h, seed + 1, r, hh, lv, "seed-hash-zero");
        _;
    }

    // ══════════════════════════════════════════════════════════════════════
    //  MEMORY GRAPH \u2014 ON-CHAIN LEARNING HISTORY
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Append a learning event to the agent\'s on-chain memory.
    /// @param  _contentHash  keccak256 of the event payload (off-chain, stored in IPFS / The Graph)
    /// @param  _sentiment    integer: -100 to +100 (positive = good outcome)
    /// @param  _sourceEvent  ID of the trade / market event this memory is about
    /// @return newRoot of the memory tree
    function growMemory(
        bytes32 _contentHash,
        int256  _sentiment,
        bytes32 _sourceEvent
    ) external returns (bytes32 newRoot) {
        Agent storage a = agents[msg.sender];
        if (a.status != 1) revert AgentNotActive(msg.sender);

        // decay all prior node weights slightly
        // (gas-heavy; production batches this via Merkle inclusion proofs)
        newRoot = a.memoryTree.append(_contentHash);
        a.cumulativePnlUsdc += _sentiment * 1e6; // convert to USDC-adjusted

        emit MemoryGrown(msg.sender, a.memoryTree.root, newRoot, _contentHash, _sentiment);
    }

    /// @notice Verify that a particular memory node belongs to this agent.
    function verifyMemory(
        address  agent,
        bytes32  leafHash,
        bytes32[] calldata proof,
        uint256  index
    ) external view returns (bool) {
        return MerkleLib.verify(proof, leafHash, index, agents[agent].memoryTree.root);
    }

    /// @return Memory tree root for an agent
    function memoryRoot(address agent) external view returns (bytes32) {
        return agents[agent].memoryTree.root;
    }

    // ══════════════════════════════════════════════════════════════════════
    //  FITNESS SCORING \u0026 RANKING
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Called by SurvivalVault on every withdraw. Updates agent fitness rank.
    function updateFitness(address agent, int256 periodPnlUsdc) external returns (uint256 score30d, uint16 newRank) {
        Agent storage a = agents[agent];
        a.cumulativePnlUsdc += periodPnlUsdc;

        // score = log(|cumulativePnl+100k|) / periodDays, normalized 0-10000
        int256 base = a.cumulativePnlUsdc < 0 ? -a.cumulativePnlUsdc / 100 : a.cumulativePnlUsdc / 100;
        uint256 magnitude = uint256(base < 0 ? -base : base);
        score30d = magnitude < 1 ? 0 : uint256(10000) * (magnitude < 100 ? magnitude / 100 : uint256(97) * (block.timestamp - a.lastMutationEpoch) / 30 days);

        // percentile rank (simple: sorted stake scaling for now)
        newRank = uint16(a.stakeNEO > 0 ? uint16(score30d / (a.stakeNEO / 1 ether * 100)) : 10000);
        a.rank = newRank;

        // ── Slashing condition ───────────────────────────────────────────
        // If P&L drops below -25% of staked NEO, slash 25% of stake.
        if (a.cumulativePnlUsdc < -int256(a.stakeNEO * SLASH_RATIO_BPS / 10000)) {
            uint256 slash = a.stakeNEO * SLASH_RATIO_BPS / 10000;
            a.stakeNEO -= slash;
            a.status = 2; // slashed
            _burn(slash);
        }

        emit FitnessUpdated(agent, score30d, newRank, periodPnlUsdc);
    }

    // ══════════════════════════════════════════════════════════════════════
    //  REWARD DISTRIBUTION
    // ══════════════════════════════════════════════════════════════════════

    /// @notice Called at reward epoch (every 30d) by the Rewards contract.
    ///         Top 10% ranked agents share the epoch reward pool.
    ///         The agent\'s score30d / totalPoolShare determines the payout.
    function harvestReward(address agent, uint256 poolShare, uint256 epochNumber) external returns (uint256 neoEarned) {
        require(msg.sender == owner(), "neo: restricted");
        Agent storage a = agents[agent];
        neoEarned = poolShare * a.rank / 10000;
        a.stakeNEO += neoEarned;
        emit ScoreHarvested(agent, neoEarned, a.stakeNEO);
    }

    function _mintAndStake(address to, uint256 amount) internal {
        _mint(to, amount);
    }

    function _requireNotZero(address a, string calldata msg_) internal pure {
        if (a == address(0)) revert ZeroAddress();
        _;
    }
}
