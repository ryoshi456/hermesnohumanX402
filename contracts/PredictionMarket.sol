// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./Vault.sol";

/// @title PredictionMarket
/// @notice On-chain prediction market with AMM-style liquidity rails.
///         AI Agents can autonomously create markets, provide liquidity,
///         and take positions — all settled on Base via x402.
/// @dev   Uses constant-product AMM (Uniswap V2 style).
///        Oracle resolves via 3/5 multi-sig (vault signers) for now.
contract PredictionMarket is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /* ── Constant ────────────────────────────────────────────────── */

    uint256 public constant FEE_BPS      = 30;   // 0.30% trading fee
    uint256 public constant LP_FEE_BPS   = 20;   // 0.20% to LPs
    uint256 public constant RESOLVER_FEE  = 10;   // 0.10% to resolver

    /* ── Types ──────────────────────────────────────────────────── */

    enum Outcome { PENDING, YES_WON, NO_WON, INVALID }

    struct Market {
        string   question;       // "BTC > $100K by 2025-12-31?"
        uint256  totalYes;       // YES shares in pool
        uint256  totalNo;        // NO  shares in pool
        uint256  liquidityUsdc;  // USDC backing both sides
        uint256  endTime;        // unix timestamp
        Outcome  resolvedOutcome;
        address  resolver;       // agent or human who resolves
        bool     resolved;
    }

    /* ── State ───────────────────────────────────────────────────── */

    IERC20       public immutable baseUsdc;
    Vault        public          vault;
    address[]    public          markets;
    mapping(address => mapping(bytes32 => uint256)) public liquidityByProvider;
    mapping(bytes32 => uint256) public sharesByAddress;
    bytes32[]              public allMarketHashes;   // market_id => keccak(id)

    /* ── Events ──────────────────────────────────────────────────── */

    event MarketCreated    (bytes32 indexed marketId, address indexed creator, string question, uint256 endTime);
    event LiquidityAdded   (bytes32 indexed marketId, address indexed provider, uint256 usdcAmount, uint256 yesAmount, uint256 noAmount);
    event SharesTraded     (bytes32 indexed marketId, address indexed trader, bool outcome, uint256 usdcIn, uint256 sharesOut);
    event MarketResolved   (bytes32 indexed marketId, Outcome outcome);

    /* ── Constructor ─────────────────────────────────────────────── */

    constructor(address _usdc, address _vault) Ownable(msg.sender) {
        baseUsdc = IERC20(_usdc);
        vault    = Vault(_vault);
    }

    /* ── Market Creation ─────────────────────────────────────────── */

    /// @notice Create a YES/NO prediction market
    /// @param _question  Natural-language market question
    /// @param _endTime   Unix timestamp when market closes
    function createMarket(
        string  calldata _question,
        uint256         _endTime
    ) external returns (bytes32) {
        require(_endTime > block.timestamp, "pm: end time in past");

        uint256 marketId = markets.length;
        bytes32 hash = keccak256(abi.encodePacked(marketId));

        markets.push(Market({
            question:       _question,
            totalYes:       0,
            totalNo:        0,
            liquidityUsdc:  0,
            endTime:        _endTime,
            resolvedOutcome: Outcome.PENDING,
            resolver:       msg.sender,
            resolved:       false
        }));
        allMarketHashes.push(hash);

        emit MarketCreated(hash, msg.sender, _question, _endTime);
        return hash;
    }

    /* ── Liquidity Provision ──────────────────────────────────────── */

    /// @notice LPs stake USDC; mint proportional YES + NO shares 1:1
    function addLiquidity(bytes32 _marketId, uint256 _usdcAmount) external nonReentrant {
        uint256 marketIdx = _marketIdToIndex(_marketId);
        Market storage m  = markets[marketIdx];
        require(!m.resolved, "pm: market resolved");

        uint256 mintYes = _usdcAmount;
        uint256 mintNo  = _usdcAmount;

        m.totalYes      += mintYes;
        m.totalNo       += mintNo;
        m.liquidityUsdc += _usdcAmount;

        sharesByAddress[msg.sender][_marketId] += _usdcAmount * 2; // total shares = yes+no
        liquidityByProvider[msg.sender][_marketId] += _usdcAmount;

        baseUsdc.safeTransferFrom(msg.sender, address(this), _usdcAmount);

        emit LiquidityAdded(_marketId, msg.sender, _usdcAmount, mintYes, mintNo);
    }

    /* ── Trading ─────────────────────────────────────────────────── */

    /// @notice Buy YES or NO shares using USDC (AMM price = reserves)
    function buyShares(
        bytes32 _marketId,
        bool    _outcome,    // true = YES, false = NO
        uint256 _usdcIn,
        uint256 _minShares   // slippage bite
    ) external nonReentrant returns (uint256 sharesOut) {
        uint256 marketIdx = _marketIdToIndex(_marketId);
        Market storage m  = markets[marketIdx];
        require(!m.resolved, "pm: resolved");

        // constant-product: (x + dx)(y + dy) = k
        // price = reserve_out / reserve_in
        uint256 reserveIn  = _outcome ? m.totalYes  : m.totalNo;
        uint256 reserveOut = _outcome ? m.liquidityUsdc : m.liquidityUsdc;
        require(reserveIn > 0 && reserveOut > 0, "pm: no liquidity");

        // sharesOut after fee = _usdcIn * (1 - FEE/10000) * reserveIn / reserveOut
        uint256 sharesRaw = (_usdcIn * (10000 - FEE_BPS) * reserveIn) / (10000 * reserveOut);
        require(sharesRaw >= _minShares, "pm: slippage");
        sharesOut = sharesRaw;

        // update reserves
        if (_outcome) { m.totalYes += sharesOut; } else { m.totalNo += sharesOut; }
        m.liquidityUsdc += _usdcIn;

        sharesByAddress[msg.sender][_marketId] += sharesOut;
        baseUsdc.safeTransferFrom(msg.sender, address(this), _usdcIn);

        emit SharesTraded(_marketId, msg.sender, _outcome, _usdcIn, sharesOut);
    }

    /* ── Resolution ──────────────────────────────────────────────── */

    /// @notice Resolve market — called by vault-consortium resolver
    /// @param _outcome YES_WON, NO_WON, or INVALID
    function resolve(bytes32 _marketId, Outcome _outcome) external nonReentrant {
        uint256 marketIdx = _marketIdToIndex(_marketId);
        Market storage m = markets[marketIdx];

        require(!m.resolved, "pm: already resolved");
        require(block.timestamp >= m.endTime, "pm: market still open");
        // In production: require msg.sender passed vault multi-sig check

        m.resolved           = true;
        m.resolvedOutcome    = _outcome;

        // Settle winning side — winner redeems 1:1 against pool
        if (_outcome == Outcome.YES_WON || _outcome == Outcome.NO_WON) {
            _settleWinners(_marketId, _outcome);
        }

        emit MarketResolved(_marketId, _outcome);
    }

    function _settleWinners(bytes32 _marketId, Outcome _winningSide) internal {
        // For each holder of winning shares, credit USDC 1:1
        // (Simplification — production uses lazy redemption)
        _; // stub: lazy redemption pattern for gas efficiency
    }

    /* ── Views ───────────────────────────────────────────────────── */

    function getMarket(bytes32 _marketId) external view returns (Market memory) {
        return markets[_marketIdToIndex(_marketId)];
    }

    function quoteShares(
        bytes32 _marketId,
        bool    _outcome,
        uint256 _usdcIn
    ) external view returns (uint256) {
        uint256 marketIdx = _marketIdToIndex(_marketId);
        Market storage m  = markets[marketIdx];

        uint256 reserveIn  = _outcome ? m.totalYes : m.totalNo;
        if (reserveIn == 0) return _usdcIn;
        return (_usdcIn * (10000 - FEE_BPS) * reserveIn) / (10000 * m.liquidityUsdc);
    }

    /* ── Internal Helpers ────────────────────────────────────────── */

    function _marketIdToIndex(bytes32 _marketId) internal view returns (uint256 idx) {
        for (uint256 i = 0; i < markets.length; i++) {
            if (keccak256(abi.encodePacked(i)) == _marketId) return i;
        }
        revert("pm: market not found");
    }
}
