// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Token} from "./Token.sol";
import {MockDEX} from "./MockDEX.sol";

interface IChainlinkOracle {
    function latestAnswer() external view returns (int256);
    function latestTimestamp() external view returns (uint256);
}

contract SecureLending {
    Token public collateralToken;
    Token public borrowToken;
    MockDEX public dex;
    IChainlinkOracle public oracle;

    mapping(address => uint256) public collateralDeposited;

    // -------------------------------
    // TWAP storage
    // -------------------------------
    uint256 public lastPrice;
    uint256 public lastTimestamp;

    // -------------------------------
    // Risk params
    // -------------------------------
    uint256 public constant LTV = 50; // 50%
    uint256 public constant MAX_DEVIATION = 20; // 20%
    uint256 public constant ORACLE_TIMEOUT = 1 hours;

    constructor(
        address _collateral,
        address _borrow,
        address _dex,
        address _oracle
    ) {
        collateralToken = Token(_collateral);
        borrowToken = Token(_borrow);
        dex = MockDEX(_dex);
        oracle = IChainlinkOracle(_oracle);

        lastPrice = dex.getPrice();
        lastTimestamp = block.timestamp;
    }

    // -------------------------------
    // REAL TWAP
    // -------------------------------
    function getTWAP() public view returns (uint256) {
        uint256 currentPrice = dex.getPrice();
        uint256 timeElapsed = block.timestamp - lastTimestamp;

        // weight old price by time
        if (timeElapsed == 0) return currentPrice;

        return (lastPrice * timeElapsed + currentPrice) /
            (timeElapsed + 1);
    }

    function updatePrice() external {
        lastPrice = dex.getPrice();
        lastTimestamp = block.timestamp;
    }

    // -------------------------------
    // ORACLE PRICE + STALENESS CHECK
    // -------------------------------
    function getOraclePrice() public view returns (uint256) {
        int256 price = oracle.latestAnswer();
        require(price > 0, "Bad oracle price");

        uint256 updatedAt = oracle.latestTimestamp();
        require(
            block.timestamp - updatedAt <= ORACLE_TIMEOUT,
            "Oracle stale"
        );

        return uint256(price);
    }

    // -------------------------------
    // SAFE PRICE (multi-source)
    // -------------------------------
    function getSafePrice() public view returns (uint256) {
        uint256 twap = getTWAP();
        uint256 oraclePrice = getOraclePrice();

        uint256 diff = twap > oraclePrice
            ? twap - oraclePrice
            : oraclePrice - twap;

        uint256 deviation = (diff * 100) / oraclePrice;

        require(deviation <= MAX_DEVIATION, "Price deviation too high");

        return oraclePrice; // use trusted source
    }

    // CORE LOGIC
    // -------------------------------
    function deposit(uint256 amount) external {
        collateralToken.transferFrom(msg.sender, address(this), amount);
        collateralDeposited[msg.sender] += amount;
    }

    function borrow(uint256 amount) external {
        uint256 price = getSafePrice();

        uint256 collateralValue =
            (collateralDeposited[msg.sender] * price) / 1e18;

        // LTV applied
        uint256 maxBorrow = (collateralValue * LTV) / 100;

        require(amount <= maxBorrow, "Exceeds LTV");

        borrowToken.transfer(msg.sender, amount);
    }
}