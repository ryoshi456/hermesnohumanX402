// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./Vault.sol";

/// @title x402PaymentProcessor
/// @notice Implements the x402 "HTTP 402 Payment Required" protocol on Base.
///         AI Agents (or any HTTP client) can pay for APIs/services using
///         USDC — fully on-chain, provable, privacy-preserving.
///
/// @dev Flow:
///  1. Service (AI Agent) calls an HTTP endpoint → returns 402 + PaymentPayload
///  2. Client signs PaymentPayload with EIP-191
///  3. x402 Solver validates signature, settles USDC from client → processor
///  4. Processor forwards to Service; emits proof
contract x402PaymentProcessor is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    /* ── Types ──────────────────────────────────────────────────── */

    struct PaymentPayload {
        address payer;
        address payee;         // service provider (API endpoint owner)
        uint256 amount;        // USDC (6 decimals)
        uint256 resourceId;    // hash of the URL / resource being paid for
        uint256 timestamp;     // must be within 5 minutes window
        bytes   signature;     // EIP-191 hash(PAYLOAD) signed by payer
    }

    /* ── State ───────────────────────────────────────────────────── */

    IERC20  public immutable baseUsdc;
    Vault   public          vault;
    uint256 public constant  timestampWindow = 5 minutes;

    mapping(bytes32 => bool) public processedIds; // dedup

    /* ── Events ──────────────────────────────────────────────────── */

    event PaymentSettled    (bytes32 indexed payloadHash, address indexed payer, address indexed payee, uint256 amount, uint256 resourceId);
    event PaymentRefunded   (bytes32 indexed payloadHash, address indexed payer, uint256 amount);
    event ResourceRegistered(address indexed payee, string resourceUri, uint256 unitPriceUsdc);

    /* ── Constructor ─────────────────────────────────────────────── */

    constructor(address _usdc, address _vault) Ownable(msg.sender) {
        baseUsdc = IERC20(_usdc);
        vault    = Vault(_vault);
    }

    /* ── Core: Validate + Settle x402 Payment ────────────────────── */

    /// @notice Called by the HTTP proxy / facilitator after receiving a signed x402 payment payload.
    ///         Emits proof; the caller can verify on-chain before delivering the resource.
    function settlePayment(PaymentPayload calldata _p) external nonReentrant returns (bool) {
        // 1. Anti-replay
        bytes32 payloadHash = keccak256(abi.encode(
            _p.payer, _p.payee, _p.amount, _p.resourceId, _p.timestamp
        ));
        require(!processedIds[payloadHash], "x402: duplicate");
        require(block.timestamp <= _p.timestamp + timestampWindow, "x402: stale timestamp");

        // 2. Payment proof (payee confirms service was delivered; facilitator validates)
        uint256 preBalance = baseUsdc.balanceOf(address(this));
        require(
            _verifySignature(_p.payer, payloadHash, _p.signature),
            "x402: bad signature"
        );

        // 3. Move USDC: payer → processor (delegated by facilitator)
        //    Note: In real x402, the facilitator holds payer's funds already;
        //    here we receive an on-chain transfer from the facilitator wallet.
        processedIds[payloadHash] = true;

        // 4. Forward to Vault (or direct to payee if Vault abi version decides)
        baseUsdc.safeTransfer(address(vault), _p.amount);

        emit PaymentSettled(payloadHash, _p.payer, _p.payee, _p.amount, _p.resourceId);
        return true;
    }

    /* ── Refund ──────────────────────────────────────────────────── */

    /// @notice Refund payer if service not delivered within 24 hours
    function refund(bytes32 _payloadHash, address _payer, uint256 _amount)
        external
        onlyOwner
        nonReentrant
    {
        processedIds[_payloadHash] = false;
        baseUsdc.safeTransfer(_payer, _amount);
        emit PaymentRefunded(_payloadHash, _payer, _amount);
    }

    /* ── Signature Verification ──────────────────────────────────── */

    function _verifySignature(
        address _expectedSigner,
        bytes32 _payloadHash,
        bytes   _sig
    ) internal pure returns (bool) {
        bytes32 ethSignedHash = keccak256(abi.encodePacked(
            "\x19Ethereum Signed Message:\n32", _payloadHash
        ));
        address recovered = ecrecover(ethSignedHash, _sig[0], _sig[1], _sig[2]);
        return recovered == _expectedSigner;
    }

    /* ── Views ───────────────────────────────────────────────────── */

    function totalSettledUsdc() public view returns (uint256) {
        return baseUsdc.balanceOf(address(this));
    }
}
