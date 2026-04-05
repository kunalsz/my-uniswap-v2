// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {Token} from "src/Token.sol";
import {UniswapV2Factory} from "src/UniswapV2Factory.sol";
import {UniswapV2Pair} from "src/UniswapV2Pair.sol";
import {UniswapV2Library} from "src/UniswapV2Library.sol";

contract TestUniswapV2Library is Test {
    address userA = makeAddr("UserA");
    Token tokenA;
    Token tokenB;
    Token tokenC;
    UniswapV2Factory factory;
    UniswapV2Pair pair;
    UniswapV2Pair pairBC;

    function setUp() public{
        tokenA = new Token("Token A", "TKA", 100 ether);
        tokenB = new Token("Token B", "TKB", 100 ether);
        tokenC = new Token("Token C", "TKC", 100 ether);

        factory = new UniswapV2Factory();
        address pairAddress = factory.createPair(address(tokenA), address(tokenB));
        pair = UniswapV2Pair(pairAddress);

        tokenA.transfer(userA, 100 ether);
        tokenB.transfer(userA, 100 ether);
        tokenC.transfer(userA, 10 ether);

        address pairAddressBC = factory.createPair(address(tokenB), address(tokenC));
        pairBC = UniswapV2Pair(pairAddressBC);
    }

    modifier addInitialLiquidity(){
        vm.startPrank(userA);
        tokenA.transfer(address(pair), 1 ether);
        tokenB.transfer(address(pair), 1 ether);
        pair.mint(userA); // 1:1

        _;
    }
    function testSortTokens() public{
        address tokenC = address(0x1);
        address tokenD = address(0x2);
        (address token0, address token1) = UniswapV2Library.sortTokens(tokenC, tokenD);
        assert(token0 == tokenC);
        assert(token1 == tokenD);
    }

    function testQuote() public{
        uint256 amountIn = 1 ether;
        uint256 reserveIn = 10 ether;
        uint256 reserveOut = 20 ether;

        uint256 amountOut = UniswapV2Library.quote(amountIn, reserveIn, reserveOut);
        assertEq(amountOut, 2 ether);
    }

    function testGetReserves() public addInitialLiquidity{
        (uint256 reserveA, uint256 reserveB) = UniswapV2Library.getReserves(address(factory), address(tokenA), address(tokenB));
        assertEq(reserveA, 1 ether);
        assertEq(reserveB, 1 ether);
    }

    function testGetAmountOut() public addInitialLiquidity{
        uint256 amountIn = 0.5 ether;
        uint256 reserveIn = 1 ether;
        uint256 reserveOut = 1 ether;

        uint256 amountOut = UniswapV2Library.getAmountOut(amountIn, reserveIn, reserveOut);
        // amountInWithFees = 0.5 * 997 = 498.5
        // numerator = 1 * 498.5 = 498.5
        // denominator = 1*1000 + 498.5 = 1498.5
        // amountOut = 498.5 / 1498.5 ≈ 332665999332665999
        assertEq(amountOut, 332665999332665999);
    }

    function testGetAmountOutBC() public addInitialLiquidity{
        vm.startPrank(userA);
        tokenB.transfer(address(pairBC), 10 ether);
        tokenC.transfer(address(pairBC), 10 ether);
        pairBC.mint(userA); // 1:1

        uint256 amountIn = 332665999332665999;
        uint256 reserveIn = 10 ether;
        uint256 reserveOut = 10 ether;

        uint256 amountOut = UniswapV2Library.getAmountOut(amountIn, reserveIn, reserveOut);
        console.log("Amount Out:", amountOut);
    }

    function testGetAmountsOutTokens() public addInitialLiquidity{
        vm.startPrank(userA);
        tokenB.transfer(address(pairBC), 10 ether);
        tokenC.transfer(address(pairBC), 10 ether);
        pairBC.mint(userA); // 1:1

        address[] memory path = new address[](3);
        path[0] = address(tokenA);
        path[1] = address(tokenB);
        path[2] = address(tokenC);

        uint256 amountIn = 0.5 ether;
        uint256[] memory amounts = UniswapV2Library.getAmountsOut(address(factory), amountIn, path);
        // A->B : 0.5 in, 0.332665999332665999 out
        // B->C : 0.332665999332665999 in, 0.221109999110000000 out
        assertEq(amounts[0], 0.5 ether);
        assertEq(amounts[1], 332665999332665999);
        assertEq(amounts[2], 321020769629669077);
    }

}