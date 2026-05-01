// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";

import {Token} from "../src/Token.sol";
import {MockDEX} from "../src/MockDEX.sol";
import {SecureLending} from "../src/SecureLending.sol";
import {MockOracle} from "../src/MockOracle.sol";

contract SecureLendingTest is Test {

    Token tokenA;
    Token tokenB;
    MockDEX dex;
    SecureLending lending;
    MockOracle oracle;

    address user = address(1);

    function setUp() public {
        tokenA = new Token("TokenA", "A");
        tokenB = new Token("TokenB", "B");

        dex = new MockDEX(address(tokenA), address(tokenB));

        oracle = new MockOracle(1e18); // price = 1

        // mint tokens
        tokenA.mint(address(this), 1_000_000 ether);
        tokenB.mint(address(this), 1_000_000 ether);

        tokenA.mint(user, 10_000 ether);
        tokenB.mint(user, 10_000 ether);

        // add liquidity BEFORE creating SecureLending (it calls getPrice in constructor)
        tokenA.approve(address(dex), 100_000 ether);
        tokenB.approve(address(dex), 100_000 ether);
        dex.addLiquidity(100_000 ether, 100_000 ether);

        // SecureLending
        lending = new SecureLending(
            address(tokenA),
            address(tokenB),
            address(dex),
            address(oracle)
        );

        // fund lending pool
        tokenB.transfer(address(lending), 500_000 ether);
    }

    // --------------------------------------------------
    //  Normal flow works
    // --------------------------------------------------
    function testNormalBorrow() public {
        vm.startPrank(user);

        tokenA.approve(address(lending), 1000 ether);
        lending.deposit(1000 ether);

        lending.borrow(400 ether); // within 50% LTV

        vm.stopPrank();

        assertTrue(tokenB.balanceOf(user) > 10_000 ether);
    }

    // --------------------------------------------------
    //  Exploit should FAIL (DEX manipulation)
    // --------------------------------------------------
    function testExploitFails() public {
        vm.startPrank(user);

        dex.swapBForA(60_000 ether); // manipulate DEX

        tokenA.approve(address(lending), 1000 ether);
        lending.deposit(1000 ether);

        vm.expectRevert(); //  blocked by deviation / TWAP
        lending.borrow(1000 ether);

        vm.stopPrank();
    }

    // --------------------------------------------------
    //  Oracle stale should FAIL
    // --------------------------------------------------
    function testOracleStaleFails() public {
        vm.startPrank(user);

        tokenA.approve(address(lending), 1000 ether);
        lending.deposit(1000 ether);

        // simulate time passing
        vm.warp(block.timestamp + 2 hours);

        vm.expectRevert(); //  oracle timeout
        lending.borrow(100 ether);

        vm.stopPrank();
    }

    // --------------------------------------------------
    //  Oracle down should FAIL
    // --------------------------------------------------
    function testOracleDownFails() public {
        oracle.setOracleDown(true);

        vm.startPrank(user);

        tokenA.approve(address(lending), 1000 ether);
        lending.deposit(1000 ether);

        vm.expectRevert(); //  oracle failure
        lending.borrow(100 ether);

        vm.stopPrank();
    }

    // --------------------------------------------------
    //  LTV enforcement
    // --------------------------------------------------
    function testLTVLimit() public {
        vm.startPrank(user);

        tokenA.approve(address(lending), 1000 ether);
        lending.deposit(1000 ether);

        // try to borrow > 50%
        vm.expectRevert(); //  exceeds LTV
        lending.borrow(600 ether);

        vm.stopPrank();
    }
}