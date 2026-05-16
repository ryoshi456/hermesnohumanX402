// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "NeoForgeCore.sol";

/// @title TEEValidator
/// @notice Verifies that a job was executed inside a trusted enclave.
//
/// In production: this contract holds the public key of the Intel SGX /
/// TDX attestation CA. The enclave signs `keccak256(newStrategy|agentAddress)`
/// and the validator confirms the signature.
//
/// For this repo: we simulate enclave signing with an HMAC key held in the
/// contract. This is **not production-grade** — the main point is proving
/// the *architecture* of TEE-validated strategy mutation.
//
/// @dev Breakdown of the TEE flow:
///   1. Off-chain enclave (Intel TDX / AWS Nitro) produces a new strategy hash.
///   2. Enclave signs the hash with its attestation key.
///   3. Agent sends new hash + attestation to this contract.
///   4. Contract verifies signature → accepts/rejects.
//
/// In production: replace `_hmac` with `ecrecover` against attestation CA pubkey.
contract TEEValidator is Ownable {
    bytes32 public constant ENCLAVE_KEY_HASH =
        keccak256("NeoForge-TEE-v1-enclave-key-simulated");

    // ── Events ───────────────────────────────────────────────────────────────
    event AttestationVerified(address indexed agent, bytes32 strategyHash, bool valid);
    event EnclaveKeyRotated(bytes32 newKeyHash, uint256 atBlock);

    // ── Verify an attestation ─────────────────────────────────────────────────
    /// @notice Simulated TEE proof verification.
    /// @param _attestation    bytes32 signed by the enclave (simulate via HMAC)
    /// @param _expectedDigest keccak256(newStrategyRoot | agentAddress)
    function verify(bytes32 _attestation, bytes32 _expectedDigest)
        external
        view
        returns (bool)
    {
        // Simulated: attestation = keccak256(ENCLAVE_KEY_HASH || expectedDigest)
        bytes32 expected = keccak256(abi.encodePacked(ENCLAVE_KEY_HASH, _expectedDigest));
        return _attestation == expected;
    }

    /// @notice Rotate the enclave key (owner only) — simulates attestation CA rotation.
    function rotateKey(bytes32 newKeyHash) external onlyOwner {
        ENCLAVE_KEY_HASH = newKeyHash; // NOTE: in real impl, emit key-rotation event + grace period
        emit EnclaveKeyRotated(newKeyHash, block.number);
    }
}
