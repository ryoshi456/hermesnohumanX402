// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title MerkleLib
/// @notice Minimal on-tree utility used by NeoForgeCore to store
///         an agent\'s memory graph as a Merkle-list (append-only).
///         Each memory node (observation, outcome, consequence) is
///         hashed and chained. The root can be read publicly; proofs
///         are generated off-chain to verify a particular event exists
///         in an agent\'s history.
library MerkleLib {
    /// @param root   Current Merkle root (incremental)
    /// @param nodes  Flat array of leaf hashes in insertion order
    /// @param count  Total number of leaves inserted
    struct Tree { bytes32 root; bytes32[] nodes; uint256 count; }

    /// @return New root after appending point h
    function append(Tree storage self, bytes32 h) internal returns (bytes32 newRoot) {
        self.nodes.push(h);
        self.count++;
        newRoot = keccak256(abi.encode(self.root, h, self.count));
        self.root = newRoot;
    }

    /// @return The nth node hash
    function leaf(Tree storage self, uint256 n) internal view returns (bytes32) {
        return self.nodes[n];
    }

    /// @dev  verify(proof, leaf, index, root) \u2014 standalone, no storage
    function verify(
        bytes32[] memory proof,
        bytes32 leaf,
        uint256  index,
        bytes32 root
    ) internal pure returns (bool) {
        bytes32 computedHash = leaf;
        for (uint256 i; i < proof.length; i++) {
            bytes32 proofElement = proof[i];
            if (index % 2 == 0) {
                computedHash = keccak256(abi.encodePacked(computedHash, proofElement));
            } else {
                computedHash = keccak256(abi.encodePacked(proofElement, computedHash));
            }
            index /= 2;
        }
        return computedHash == root;
    }
}
