# DeFi Oracle Manipulation Playground

A practical demonstration of oracle manipulation vulnerabilities in DeFi lending protocols and practical mitigation strategies using TWAP, multi-source oracle validation, and risk-based position constraints.

---

## Problem Statement

**Oracle manipulation** is a critical attack vector in DeFi where malicious actors artificially distort price feeds to exploit lending protocols. In systems that rely on a single price source, an attacker can:

- Temporarily spike or crash asset prices via flash loans or large DEX swaps
- Trigger over-collateralization detection at inflated prices
- Borrow more than their collateral actually supports
- Drain protocol liquidity before price normalizes

This vulnerability has caused **hundreds of millions in losses** across production DeFi protocols (Harvest, Pancake, Euler, etc.).

---

## Disclaimer
This project is for educational and research purposes only.  
The secure implementation demonstrates common mitigation patterns but has not been audited for production use.

## Attack Overview

### The Vulnerable System

[VulnerableLending.sol](src/VulnerableLending.sol) demonstrates a naive lending protocol:

```solidity
function borrow(uint256 amount) external {
    uint256 price = dex.getPrice(); //  DIRECT DEX PRICE - MANIPULATABLE
    uint256 collateralValue = (collateralDeposited[msg.sender] * price) / 1e18;
    require(collateralValue >= amount, "Not enough collateral");
    borrowToken.transfer(msg.sender, amount);
}
```

**The flaw:** Price is read directly from an AMM without smoothing, validation, or alternative sources.

### The Attack Flow

An attacker with sufficient capital can:

1. **Manipulate DEX price** via a large swap (e.g., 60,000 tokens → drive price down)
2. **Deposit minimal collateral** (e.g., 1,000 tokens worth $1,000)
3. **Borrow aggressively** at the artificially inflated price (borrowing $1,000+ worth of tokens)
4. **Extract value** before the price normalizes

**Result:** Protocol loses collateral-to-borrowed-amount guarantees, enabling unprofitable liquidations.

See [Exploit.t.sol](test/Exploit.t.sol) for the complete attack test case.

---

## Defense Mechanism

[SecureLending.sol](src/SecureLending.sol) implements a **layered, multi-source defense strategy**:

### 1. **Time-Weighted Average Price (TWAP)**
```solidity
function getTWAP() public view returns (uint256) {
    uint256 currentPrice = dex.getPrice();
    uint256 timeElapsed = block.timestamp - lastTimestamp;
    return (lastPrice * timeElapsed + currentPrice) / (timeElapsed + 1);
}
```
- Weights historical prices to smooth out transient manipulation attempts
- Makes single-transaction attacks economically unfeasible

### 2. **Chainlink Oracle Integration**
```solidity
function getOraclePrice() public view returns (uint256) {
    int256 price = oracle.latestAnswer();
    require(price > 0, "Bad oracle price");
    uint256 updatedAt = oracle.latestTimestamp();
    require(block.timestamp - updatedAt <= ORACLE_TIMEOUT, "Oracle stale");
    return uint256(price);
}
```
- Trusted, tamper-resistant third-party price source
- Staleness checks prevent reliance on stale data
- Decoupled from AMM manipulation

### 3. **Price Deviation Checks**
```solidity
function getSafePrice() public view returns (uint256) {
    uint256 twap = getTWAP();
    uint256 oraclePrice = getOraclePrice();
    uint256 diff = twap > oraclePrice ? twap - oraclePrice : oraclePrice - twap;
    uint256 deviation = (diff * 100) / oraclePrice;
    require(deviation <= MAX_DEVIATION, "Price deviation too high"); // 20% threshold
    return oraclePrice;
}
```
- Cross-validates TWAP against oracle
- Rejects transactions when prices diverge suspiciously
- Acts as a circuit breaker during extreme market conditions

### 4. **Loan-to-Value (LTV) Limits**
```solidity
function borrow(uint256 amount) external {
    uint256 price = getSafePrice();
    uint256 collateralValue = (collateralDeposited[msg.sender] * price) / 1e18;
    uint256 maxBorrow = (collateralValue * LTV) / 100; // 50% LTV
    require(amount <= maxBorrow, "Exceeds LTV");
    borrowToken.transfer(msg.sender, amount);
}
```
- Conservative 50% LTV ensures a safety buffer
- Even if price drops post-borrow, positions remain solvent
- Reduces liquidation cascades during volatility

---

## Test Results

### Exploit Succeeds Against Vulnerable Contract 
```
[Exploit.t.sol] testExploit
- Manipulated price via 60,000 token swap
- Attacker deposits 1,000 collateral
- Borrows 1,000+ tokens (should only borrow ~500 legitimately)
- Extracts ~10,000 profit without risk
```

### Exploit Fails Against Secure Contract 
```
[SecureLending.t.sol] testExploitFails
- Same 60,000 token swap attempted
- Transaction reverts on getSafePrice() due to deviation check
- TWAP and oracle price divergence detected (>20%)
- Attack is blocked before any borrow execution

[SecureLending.t.sol] testOracleStaleFails
- Oracle data becomes stale (>1 hour)
- Transaction reverts on staleness check
- Protocol refuses to accept outdated pricing info

[SecureLending.t.sol] testNormalBorrow
- Legitimate user deposits 1,000 collateral
- Borrows 400 tokens (within 50% LTV)
- Transaction succeeds under normal market conditions
```

---

## Key Learnings

### Security Insights
- **Single-source oracles are a liability**, not a feature. AMM prices are composable attack surfaces.
- **Time-based smoothing is essential** but not sufficient alone. TWAP can be manipulated over longer periods with flash loans + capital.
- **Redundancy saves protocols.** Multiple independent price sources create defense-in-depth.
- **Conservative LTV is capital-efficient risk management**, not just a liquidation buffer.

### Oracle Risk Factors
- **Staleness:** Delayed updates enable exploitation windows
- **Deviation:** Sudden price changes can indicate manipulation or black swan events
- **Downtime:** Oracle failures require graceful degradation strategies
- **Centralization:** Chainlink relies on quorum; must handle partial failures

### Layered Defense Philosophy
1. **Prevent** manipulation via smoothing (TWAP)
2. **Detect** anomalies via deviation checks
3. **Validate** with trusted sources (Chainlink)
4. **Contain** exposure via LTV limits
5. **Isolate** risk with staleness checks

---

## Project Structure

```
oracle-manipulation-playground/
├── src/
│   ├── Token.sol              # ERC20-like custom token
│   ├── MockDEX.sol            # Manipulatable AMM price source
│   ├── VulnerableLending.sol   # Insecure lending (direct DEX price)
│   ├── SecureLending.sol       # Hardened lending (TWAP + oracle + checks)
│   └── MockOracle.sol          # Chainlink-style oracle mock
├── test/
│   ├── Exploit.t.sol           # Attack demonstration (succeeds)
│   └── SecureLending.t.sol      # Defense validation (attacks fail)
└── foundry.toml                # Forge configuration
```

---

## Author

**Ritik Verma**  
Blockchain Engineer  
Focused on DeFi vulnerabilities, oracle design, and layered defense mechanisms

---

## References

- [Curve Finance Oracle Manipulation](https://rekt.news/curve-rekt/)
- [Harvest Finance Attack Analysis](https://rekt.news/harvest-finance-rekt/)
- [Flash Loan Economics](https://arxiv.org/abs/2108.05589)
- [Chainlink Price Feed Documentation](https://docs.chain.link/data-feeds)
- [Compound Governance Oracle](https://docs.compound.finance/v2/price-feed/)
