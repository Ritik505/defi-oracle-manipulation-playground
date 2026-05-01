// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract MockOracle {
    // -------------------------------
    // Oracle data (Chainlink-style)
    // -------------------------------
    int256 public answer;
    uint256 public updatedAt;
    uint80 public roundId;

    // -------------------------------
    // Access control
    // -------------------------------
    address public owner;

    // -------------------------------
    // Flags for testing risks
    // -------------------------------
    bool public isDown;

    constructor(int256 _initialPrice) {
        owner = msg.sender;
        answer = _initialPrice;
        updatedAt = block.timestamp;
        roundId = 1;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "Not authorized");
        _;
    }

    // -------------------------------
    // Update price (like oracle push)
    // -------------------------------
    function setPrice(int256 _price) external onlyOwner {
        require(!isDown, "Oracle is down");
        require(_price > 0, "Invalid price");

        answer = _price;
        updatedAt = block.timestamp;
        roundId++;
    }

    // -------------------------------
    // Simulate oracle downtime
    // -------------------------------
    function setOracleDown(bool _down) external onlyOwner {
        isDown = _down;
    }

    // -------------------------------
    // Chainlink-style interface
    // -------------------------------
    function latestAnswer() external view returns (int256) {
        require(!isDown, "Oracle down");
        return answer;
    }

    function latestTimestamp() external view returns (uint256) {
        require(!isDown, "Oracle down");
        return updatedAt;
    }

    function latestRoundData()
        external
        view
        returns (
            uint80,
            int256,
            uint256,
            uint256,
            uint80
        )
    {
        require(!isDown, "Oracle down");

        return (
            roundId,
            answer,
            updatedAt, // startedAt
            updatedAt, // updatedAt
            roundId
        );
    }
}