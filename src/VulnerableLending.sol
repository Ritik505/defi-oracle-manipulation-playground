// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Token.sol";
import "./MockDEX.sol";

contract VulnerableLending {
    Token public collateralToken; // Token A
    Token public borrowToken;     // Token B
    MockDEX public dex;

    mapping(address => uint256) public collateralDeposited;

    constructor(address _collateral, address _borrow, address _dex) {
        collateralToken = Token(_collateral);
        borrowToken = Token(_borrow);
        dex = MockDEX(_dex);
    }

    function deposit(uint256 amount) external {
        collateralToken.transferFrom(msg.sender, address(this), amount);
        collateralDeposited[msg.sender] += amount;
    }

    function borrow(uint256 amount) external {
        uint256 price = dex.getPrice(); // VULNERABLE

        uint256 collateralValue = (collateralDeposited[msg.sender] * price) / 1e18;

        require(collateralValue >= amount, "Not enough collateral");

        borrowToken.transfer(msg.sender, amount);
    }
}