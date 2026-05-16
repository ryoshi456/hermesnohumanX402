// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/// @title PredictionCRT — Constant-Reference Prediction Market
/// @notice A simplified, gas-efficient prediction market using dual-constant-product pools
///         (YES pool vs NO pool). LP shares are ERC20; traders swap directly.
///
/// ── Different from PredictionMarket.sol in previous repo ────────────────────
///   This version uses dual AMM pools (YES share <-> USDC and NO share <-> USDC)
///   instead of a single portfolio of LVL+NO. This allows traders to directly long
///   probability, and LPs to earn fees from both sides without rebalancing.
///
/// @dev Use this for production-grade reference. MarketGenesis.sol is the
///      chain (parent events spawn children market); this market is the leaf.

contract PredictionCRT is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /// ──── Events ─────────────────────────────────────────────────────────────
    event PoolCreated   (uint256 indexed marketId, uint256 usdcLiquidity);
    event SharesTraded  (uint256 indexed marketId, address indexed trader, bool outcome, uint256 usdcIn, uint256 sharesOut);
    event LiquidityAdded(uint256 indexed marketId, address indexed provider, uint256 usdcIn, uint256 lpShares);
    event MarketResolved(uint256 indexed marketId, uint8 outcome, address resolver);

    /// ──── Constants ──────────────────────────────────────────────────────────
    uint256 public constant FEE_BPS      = 30;   // 0.30%
    uint256 public constant LP_FEE_BPS   = 20;   // allocated to LPs before fees drop
    uint256 public constant RESOLVER_BPS = 10;   // resolver bonus on fast resolution

    /// ──── Types ──────────────────────────────────────────────────────────────
    enum Outcome { YES, NO, INVALID }

    struct Market {
        string    question;
        uint256   usdcReserve;      // total USDC backing the pool
        uint256   yesReserve;       // YES shares outstanding
        uint256   noReserve;        // NO  shares outstanding
        uint256   lpSharesTotal;    // outstanding LP tokens
        uint256   endBlock;
        Outcome   resolved;
        address   resolver;
        uint64    createdAt;
    }

    struct LPBalance { uint256 lpShares; }

    /// ──── State ──────────────────────────────────────────────────────────────
    IERC20   public immutable baseUsdc;
    address  public nfCore;
    uint256  public nextMarket;
    mapping(uint256 => Market)        public markets;
    mapping(uint256 => mapping(address => LPBalance)) public lpBalances;
    mapping(uint256 => mapping(address => uint256))  public yesHoldings;
    mapping(uint256 => mapping(address => uint256))  public noHoldings;

    constructor(address _usdc, address _forge) Ownable(msg.sender) {
        baseUsdc = IERC20(_usdc);
        nfCore   = _forge;
    }

    // ══════════════════════════════════════════════════════════════════════════════
    //  MARKET CREATION
    // ══════════════════════════════════════════════════════════════════════════════

    function createMarket(
        string calldata _question,
        uint256 _durationBlocks
    ) external returns (uint256 marketId) {
        marketId = ++nextMarket;
        markets[marketId] = Market({
            question:      _question,
            usdcReserve:   0,
            yesReserve:    0,
            noReserve:     0,
            lpSharesTotal: 0,
            endBlock:      block.number + _durationBlocks,
            resolved:      Outcome.YES,  // cant use ".PENDING", but 0/1/2 map here
            resolver:      msg.sender,
            createdAt:     uint64(block.timestamp)
        });
        emit PoolCreated(marketId, 0);
    }

    // ══════════════════════════════════════════════════════════════════════════════
    //  TRADING
    // ══════════════════════════════════════════════════════════════════════════════

    /// @notice Buy YES or NO shares against USDC
    function buyShares(
        uint256 _marketId,
        bool    _outcome,
        uint256 _usdcIn,
        uint256 _minShares
    ) external nonReentrant returns (uint256 sharesOut) {
        Market storage m = markets[_marketId];
        require(uint256(m.resolved) == 0, "crt: resolved");

        uint256 reserveIn  = _outcome ? m.yesReserve  : m.noReserve;
        uint256 reserveOut = m.usdcReserve;
        uint256 fee        = _usdcIn * FEE_BPS / 10000;

        // shares = contribution * reserveIn / reserveOut (inverted AMM: YES = probability %)
        // sharesOut is the number of YES/NO ERC20 tokens minted to the buyer
        uint256 effectiveIn = _usdcIn - fee;
        sharesOut = reserveIn == 0
            ? effectiveIn  // first liquidity provides 1:1
            : (effectiveIn * reserveIn) / reserveOut;

        require(sharesOut >= _minShares, "crt: slippage");

        m.usdcReserve += _usdcIn;
        if (_outcome) m.yesReserve += sharesOut; else m.noReserve += sharesOut;
        if (_outcome) yesHoldings[_marketId][msg.sender] += sharesOut;
        else          noHoldings [ _marketId][msg.sender] += sharesOut;

        baseUsdc.safeTransferFrom(msg.sender, address(this), _usdcIn);

        emit SharesTraded(_marketId, msg.sender, _outcome, _usdcIn, sharesOut);
    }

    /// @notice Add LP liquidity. Mints LP tokens proportional to USDC provided.
    function addLiquidity(uint256 _marketId, uint256 _usdcIn)
        external
        nonReentrant
        returns (uint256 lpShares)
    {
        Market storage m = markets[_marketId];
        require(m.lpSharesTotal == 0 || lpBalances[_marketId][msg.sender].lpShares > 0, "crt: new LP");

        // floor = proportional to existing liquidity
        lpShares = m.usdcReserve == 0
            ? _usdcIn
            : (_usdcIn * m.lpSharesTotal) / m.usdcReserve;

        m.usdcReserve   += _usdcIn;
        m.lpSharesTotal += lpShares;
        lpBalances[_marketId][msg.sender].lpShares += lpShares;
        baseUsdc.safeTransferFrom(msg.sender, address(this), _usdcIn);

        emit LiquidityAdded(_marketId, msg.sender, _usdcIn, lpShares);
    }

    // ══════════════════════════════════════════════════════════════════════════════
    //  RESOLUTION
    // ══════════════════════════════════════════════════════════════════════════════

    function resolve(uint256 _marketId, Outcome _outcome) external {
        Market storage m = markets[_marketId];
        require(uint256(m.resolved) == 0,                "crt: already resolved");
        require(block.number >= m.endBlock,               "crt: market open");
        require(msg.sender == m.resolver,                 "crt: not resolver");

        m.resolved = _outcome;
        // Lazy redemption: winning holders call redeemShares()

        emit MarketResolved(_marketId, uint8(_outcome), msg.sender);
    }

    /// @notice Redeem winning shares after resolution.
    function redeemShares(uint256 _marketId) external {
        Market storage m = markets[_marketId];
        require(m.resolved != Outcome.YES,           "crt: unresolved");
        require(m.resolved != Outcome(2),             "crt: INVALID"); // 2=INVALID -> everyone 1:1

        bool won = (m.resolved == Outcome.YES && yesHoldings[_marketId][msg.sender] > 0) ||
                   (m.resolved == Outcome.NO  && noHoldings [ _marketId][msg.sender] > 0);
        require(won,                                "crt: no winning shares");

        uint256 totalWinningReserve = m.resolved == Outcome.YES ? m.yesReserve : m.noReserve;
        uint256 totalLosingReserve  = m.resolved == Outcome.YES ? m.noReserve  : m.yesReserve;

        // Winner share = (my shares / total winning shares) * total pool
        uint256 myShares   = m.resolved == Outcome.YES
            ? yesHoldings[_marketId][msg.sender]
            : noHoldings [ _marketId][msg.sender];
        uint256 pool       = m.usdcReserve - totalLosingReserve;  // USDC earmarked for winners
        uint256 payout     = (myShares * pool) / totalWinningReserve;

        // burn redeemed shares
        if (m.resolved == Outcome.YES) yesHoldings[_marketId][msg.sender] = 0;
        else                            noHoldings [ _marketId][msg.sender] = 0;

        baseUsdc.safeTransfer(msg.sender, payout);
    }

    // ── Views ─────────────────────────────────────────────────────────────────
    function quoteBuy(uint256 mid, bool outcome, uint256 usdcIn) external view returns (uint256 shares) {
        Market storage m = markets[mid];
        uint256 reserveIn  = outcome ? m.yesReserve : m.noReserve;
        uint256 fee        = usdcIn * FEE_BPS / 10000;
        uint256 eff        = usdcIn - fee;
        return reserveIn == 0 ? eff : (eff * reserveIn) / m.usdcReserve;
    }

    function currentPriceYes(uint256 mid) external view returns (uint256) {
        Market storage m = markets[mid];
        return m.usdcReserve == 0 ? 0 : (m.yesReserve * 10000) / m.usdcReserve;
    }
}
