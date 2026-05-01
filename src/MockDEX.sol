// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./Token.sol";

contract MockDEX {
    Token public tokenA;
    Token public tokenB;

    uint256 public reserveA;
    uint256 public reserveB;

    constructor(address _tokenA, address _tokenB) {
        tokenA = Token(_tokenA);
        tokenB = Token(_tokenB);
    }

    function addLiquidity(uint256 amountA, uint256 amountB) external {
        tokenA.transferFrom(msg.sender, address(this), amountA);
        tokenB.transferFrom(msg.sender, address(this), amountB);

        reserveA += amountA;
        reserveB += amountB;
    }

    function getPrice() public view returns (uint256) {
        require(reserveA > 0, "No liquidity");
        return (reserveB * 1e18) / reserveA; // price of A in B
    }

    // swap A -> B (simple, manipulatable)
    function swapAForB(uint256 amountA) external {
        tokenA.transfer(address(this), amountA);

        uint256 amountB = (amountA * reserveB) / (reserveA + amountA);

        reserveA += amountA;
        reserveB -= amountB;

        tokenB.transfer(msg.sender, amountB);
    }

    // swap B -> A (used by attacker)
    function swapBForA(uint256 amountB) external {
        tokenB.transfer(address(this), amountB);

        uint256 amountA = (amountB * reserveA) / (reserveB + amountB);

        reserveB += amountB;
        reserveA -= amountA;

        tokenA.transfer(msg.sender, amountA);
    }
}