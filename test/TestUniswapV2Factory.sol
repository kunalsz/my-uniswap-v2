// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {UniswapV2Factory} from "../src/UniswapV2Factory.sol";
import {UniswapV2Pair} from "../src/UniswapV2Pair.sol";
import {Token} from "../src/Token.sol";


contract TestUniswapV2Factory is Test {
    UniswapV2Factory factory;
    Token tokenA;
    Token tokenB;

    function setUp() public{
        // deploy factory
        factory = new UniswapV2Factory();
        tokenA = new Token("Token A", "TKA", 1000 ether);
        tokenB = new Token("Token B", "TKB", 1000 ether);
    }

    function testCreatePair() public {
        address pairAddr = factory.createPair(address(tokenA), address(tokenB));
        UniswapV2Pair pair = UniswapV2Pair(pairAddr);

        // check pair is correct
        assertEq(address(pair.token0()), address(tokenA));
        assertEq(address(pair.token1()), address(tokenB));
    }

    function testCreatePairWithIdenticalTokens() public {
        vm.expectRevert(abi.encodeWithSelector(UniswapV2Factory.UniswapV2Factory__IdenticalAddresses.selector));
        factory.createPair(address(tokenA), address(tokenA));
    }

    function testCreatePairWithZeroAddress() public {
        vm.expectRevert(abi.encodeWithSelector(UniswapV2Factory.UniswapV2Factory__ZeroAddress.selector));
        factory.createPair(address(0), address(tokenB));
    }

    function testCreatePairThatAlreadyExists() public {
        factory.createPair(address(tokenA), address(tokenB));
        vm.expectRevert(abi.encodeWithSelector(UniswapV2Factory.UniswapV2Factory__PairExists.selector));
        factory.createPair(address(tokenA), address(tokenB));
    }
}