/*!
 * @description  Smart contracts: Autonomous Agent Economy
 * @author       Hermes
 * @license      MIT
 */

pragma solidity ^0.8.24;

/**
 * @title  IAutonomousVault
 * @notice Minimal interface needed by Agent SDK
 */
interface IAutonomousVault {
    function totalUSDC() external view returns (uint256);
    function executePayment(
        address  to,
        uint256  amount,
        string   calldata actionHash
    ) external returns (bool);
    function agentAuth(address agent)
        external view returns (
            bool    active,
            uint256 dailyCap,
            uint256 spentToday
        );
}
