// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/** Mock USDC for local / sepolia testing */
contract MockUSDC is ERC20, Ownable {
    uint8  private constant _decimals = 6;
    uint256 private _totalSupply;

    constructor() ERC20("USD Coin", "USDC") Ownable(msg.sender) {}

    function mint(address to, uint256 amount) external onlyOwner {
        _totalSupply += amount;
        _mint(to, amount);
    }

    function decimals() public view override returns (uint8) {
        return _decimals;
    }
}
