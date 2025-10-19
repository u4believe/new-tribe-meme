// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/**
 * @title MockTRUST
 * @dev Mock TRUST token for testing purposes
 */
contract MockTRUST is ERC20 {
    constructor() ERC20("Mock TRUST", "MTRUST") {
        _mint(msg.sender, 1_000_000 * 10**18); // 1M tokens
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}