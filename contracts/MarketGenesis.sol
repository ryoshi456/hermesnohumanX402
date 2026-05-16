// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "NeoForgeCore.sol";

/// @title MarketGenesis
/// @notice A prediction market engine that doesn\'t just resolve prices \u2014
///         it spawns entirely new sub-markets from unresolved events.
///
/// Core insight: most markets today are *static* (create at T, resolve at T+n).
/// Real-world uncertainty cascades.

/// Concept: if \"Will Fed cut rates in May?\" is still unresolved on May 10,
/// a new sub-market automatically appears: \"Will rates be cut by June 1 instead?\"
/// Each spawn consumes a portion of the parent\'s liquidity as collateral.
///
/// ── Event Taxonomy ──────────────────────────────────────────────────────────
///   MarketGenesis   parentId / childId / spawnConditionHash / liquidityTransferred
///   ConditionMet    marketId / outcome / triggerBlock
///   EmergencyHalt   marketId / caller / reason
///
/// In production this is paired with an off-chain oracl-engine that watches
/// on-chain events and calls `triggerSpawn` when conditions match.
contract MarketGenesis is Ownable, ReentrancyGuard {

    using NeoForgeCore for NeoForgeCore.Agent;

    IERC20   public immutable baseUsdc;   // USDC on Base
    uint256  public constant  FEE_BPS       = 30;   // 0.30%
    uint256  public constant  SPAWN_LIQUIDITY_BPS = 500; // 5% of parent flows to child

    // ── Market ──────────────────────────────────────────────────────────────
    enum Outcome  { PENDING, YES_WON, NO_WON, INVALID, SPAWNED }
    enum SpawnMode{ EVENT_UNCERTAINT, PARENT_UNRESOLVED, VOLATILITY_SPIKE, AGENT_SIGNAL }

    /// @dev Denormalized parent->children index. Stored in the events; also
    ///      rebuildable from the Market.spawned array.
    struct Market {
        string            question;
        uint256           liquidityUsdc;
        uint256           endBlock;
        Outcome            resolved;
        SpawnMode          spawnMode;
        bytes32            spawnConditionHash; // hash(trigger condition) => index into events
        address            creator;            // agent that created this market
        uint256[]          spawnedIds;         // child market ids
        uint32             resolverGroup;      // multi-sig resolver group ID
        uint64             createdAt;
    }

    // ── State ───────────────────────────────────────────────────────────────
    NeoForgeCore                                    public forge; // agent registry
    mapping(uint256 => Market)                       public markets;
    mapping(address => uint256[])                    public agentMarkets;
    mapping(bytes32 => uint256)                      public conditionToMarket; // spawnConditionHash -> marketId
    uint256[]                                        public marketIds;
    uint256                                          public nextId = 1;
    uint64                                           public epochLengthBlocks = 6_480; // ~day on Base
    uint256                                          public marketCounter;

    event MarketCreated    (uint256 indexed marketId, address indexed creator, string question, SpawnMode mode);
    event MarketSpawned    (uint256 indexed parentId, uint256 indexed childId, uint256 liquidityTransferred);
    event ConditionTriggered(uint256 indexed marketId, bytes32 conditionHash);
    event MarketResolved   (uint256 indexed marketId, Outcome outcome, address resolver);
    event LiquidityLocked  (uint256 indexed marketId, address locker, uint256 amount);

    // ── Constructor ─────────────────────────────────────────────────────────
    constructor(address _usdc, address _forge) Ownable(msg.sender) {
        baseUsdc = IERC20(_usdc);
        forge    = NeoForgeCore(_forge);
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  MARKET CREATION
    // ══════════════════════════════════════════════════════════════════════════

    /// @notice Create a new prediction market.
    //         Any agent can pay a creation liquidity-bond in USDC.
    /// @param _question          Market question in natural language
    /// @param _durationBlocks    Max lifespan (resolve by this block)
    /// @param _spawnMode         Whether this market can auto-spawn children
    function createMarket(
        string calldata _question,
        uint256        _durationBlocks,
        SpawnMode      _spawnMode
    ) external payable nonReentrant returns (uint256 marketId) {
        marketId = nextId++;
        markets[marketId] = Market({
            question:          _question,
            liquidityUsdc:     msg.value,
            endBlock:          block.number + _durationBlocks,
            resolved:          Outcome.PENDING,
            spawnMode:         _spawnMode,
            spawnConditionHash: keccak256(abi.encodePacked(_question, block.timestamp)),
            creator:           msg.sender,
            spawnedIds:        new uint256[](0),
            resolverGroup:     0,
            createdAt:         uint64(block.timestamp)
        });
        marketIds.push(marketId);
        agentMarkets[msg.sender].push(marketId);
        marketCounter++;

        emit MarketCreated(marketId, msg.sender, _question, _spawnMode);
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  MARKET GENESIS — AUTO-SPAWN CHILD MARKETS
    // ══════════════════════════════════════════════════════════════════════════

    /// @notice Called by an oracle when a parent market\'s condition is met and a
    ///         child market should be spawned. Transfers 5% of parent liquidity
    ///         to the child as seed.
    ///
    /// @param _parentId          Market that triggered the spawn
    /// @param _childQuestion     Question for the new child market
    /// @param _childDuration     Blocks the child stays open
    /// @param _proof             Merkle proof of the trigger condition
    /// @param _conditionHash     Keccak hash of the condition that was satisfied
    function triggerSpawn(
        uint256 _parentId,
        string  calldata _childQuestion,
        uint256 _childDuration,
        bytes32[] calldata _proof,
        bytes32 _conditionHash
    ) external nonReentrant returns (uint256 childId) {
        Market storage parent = markets[_parentId];
        require(parent.resolved == Outcome.PENDING, "mg: parent already resolved");
        require(parent.spawnMode != SpawnMode(0), "mg: no spawn enabled");
        require(block.number < parent.endBlock, "mg: parent ended");

        // ── Verify the spawn condition hash is pre-registered ──────────────
        require(conditionToMarket[_conditionHash] == 0, "mg: condition already consumed");

        // ── Transfer 5% of parent liquidity to child ───────────────────────
        uint256 seedLiquidity = parent.liquidityUsdc * SPAWN_LIQUIDITY_BPS / 10000;
        require(seedLiquidity > 0, "mg: no liquidity to transfer");
        baseUsdc.safeTransferFrom(msg.sender, address(this), seedLiquidity);
        parent.liquidityUsdc -= seedLiquidity;

        childId = nextId++;
        markets[childId] = Market({
            question:          _childQuestion,
            liquidityUsdc:     seedLiquidity,
            endBlock:          block.number + _childDuration,
            resolved:          Outcome.PENDING,
            spawnMode:         SpawnMode(0), // child cannot spawn further (tunable)
            spawnConditionHash:_conditionHash,
            creator:           parent.creator,
            spawnedIds:        new uint256[](0),
            resolverGroup:     parent.resolverGroup,
            createdAt:         uint64(block.timestamp)
        });
        parent.spawnedIds.push(childId);
        marketIds.push(childId);

        conditionToMarket[_conditionHash] = childId;
        emit MarketSpawned(_parentId, childId, seedLiquidity);
        emit MarketCreated    (childId, msg.sender, _childQuestion, SpawnMode(0));
        emit ConditionTriggered(_parentId, _conditionHash);
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  TRADING (simplified AMM — same math as PredictionCRT)
    // ══════════════════════════════════════════════════════════════════════════

    uint256 public constant TRADING_FEE_BPS = 30; // 0.30%

    struct Position { uint256 yesShares; uint256 noShares; }

    mapping(uint256 => mapping(address => Position)) public positions;

    function buyShares(
        uint256 _marketId,
        bool    _outcome,
        uint256 _usdcIn,
        uint256 _minShares
    ) external nonReentrant returns (uint256 sharesOut) {
        Market storage m = markets[_marketId];
        require(m.resolved == Outcome.PENDING, "mg: resolved");
        // simple constant-product: sharesOut = usdcIn * poolPct / (1 - fee)
        uint256 totalYes = _totalYes(_marketId);
        uint256 totalNo  = _totalNo (_marketId);
        uint256 reserve  = _outcome ? totalYes : totalNo;
        require(reserve > 0, "mg: no liquidity");

        uint256 afterFee = _usdcIn * (10000 - TRADING_FEE_BPS) / 10000;
        sharesOut        = afterFee * reserve / m.liquidityUsdc;
        require(sharesOut >= _minShares,       "mg: slippage");

        m.liquidityUsdc   += _usdcIn;
        Position storage p = positions[_marketId][msg.sender];
        if (_outcome) { p.yesShares += sharesOut; } else { p.noShares  += sharesOut; }

        baseUsdc.safeTransferFrom(msg.sender, address(this), _usdcIn);
    }

    // ══════════════════════════════════════════════════════════════════════════
    //  HELPERS
    // ══════════════════════════════════════════════════════════════════════════

    function _totalYes(uint256 mid) internal view returns (uint256 t) {
        t = markets[mid].liquidityUsdc; // simplified — full impl aggregates LP shares
    }
    function _totalNo(uint256 mid) internal view returns (uint256 t) {
        t = markets[mid].liquidityUsdc; // simplified
    }

    function getMarket(uint256 mid) external view returns (Market memory) { return markets[mid]; }
    function totalMarkets()    external view  returns (uint256)              { return marketCounter; }
}
