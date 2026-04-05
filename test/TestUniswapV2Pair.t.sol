// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {ERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import {Token} from "src/Token.sol";
import {UniswapV2Pair} from "src/UniswapV2Pair.sol";
import {UniswapV2Factory} from "src/UniswapV2Factory.sol";

contract TestUniswapV2Pair is Test {
    IERC20 token0;
    IERC20 token1;
    UniswapV2Pair pair;
    UniswapV2Factory factory;
    address userA = makeAddr("userA"); 
    address userB = makeAddr("userB"); 

    function setUp() public{
        token0 = new Token("Token0","T0",100 ether);
        token1 = new Token("Token1","T1",100 ether);

        factory = new UniswapV2Factory();
        address pairAddr = factory.createPair(address(token0), address(token1));
        pair = UniswapV2Pair(pairAddr);

        token0.transfer(userA,10 ether);
        token1.transfer(userA,10 ether);
        token0.transfer(userB,10 ether);
        token1.transfer(userB,10 ether);
    }

    // LIQUIDITY/MINT TESTS
    modifier addInitialLiquidity(){
        vm.startPrank(userA);
        token0.transfer(address(pair), 1 ether);
        token1.transfer(address(pair), 1 ether);
        pair.mint(userA); // 1:1

        _;
    }

    function testMintInitial() public{
        vm.startPrank(userA);
        token0.transfer(address(pair), 1 ether);
        token1.transfer(address(pair), 1 ether);
        pair.mint(userA); // 1:1

        // check LP tokens
        uint256 userALP = pair.balanceOf(userA);
        // liquidity = Math.sqrt(amount0*amount1) - MIN_LIQUIDITY;
        // Math.sqrt(1e18*1e18) - 1e15;
        assert(userALP==1 ether-1e15);
    }

    function testMintAlreadyBalanced() public addInitialLiquidity{
        vm.startPrank(userB);
        token0.transfer(address(pair), 1 ether);
        token1.transfer(address(pair), 1 ether);
        pair.mint(userB); // 1:1

        // check LP tokens
        uint256 userBLP = pair.balanceOf(userB);
        // chooses the minm one, here both are equal
        // liquidity = (amount0 * totalSupply()) / reserve0,
        // (1e18 * 2*(1e18 - 1e15))/2*1e18
        assert(userBLP==1 ether-1e15);
    }

    function testMintAlreadyUnBalanced() public addInitialLiquidity{
        vm.startPrank(userB);
        token0.transfer(address(pair), 1 ether);
        token1.transfer(address(pair), 2 ether);
        pair.mint(userB); // 1:2

        // check LP tokens
        uint256 userBLP = pair.balanceOf(userB);
        // chooses the minm one, token0
        // liquidity = (amount0 * totalSupply()) / reserve0,
        // (1e18 * 3*(1e18 - 1e15))/3*1e18
        assert(userBLP==1 ether-1e15);
    }

    // BURN 
    function testBurn() public addInitialLiquidity(){
        // rn userA has 1 ether-1e15 LP
        uint256 initialA = pair.balanceOf(userA);
        uint256 initABalance = token0.balanceOf(userA);
        assert(initialA==1 ether-1e15);
        assert(initABalance==9 ether);

        // lets burn this amount
        vm.startPrank(userA);
        pair.burn(1 ether-1e15);

        uint256 finalA = pair.balanceOf(userA);
        // amount0 = (liquidityToBurn * balance0)/totalSupply;
        // (1 ether-1e15) * 1 ether / (1 ether-1e15)
        uint256 finalABalance = token0.balanceOf(userA); // 9+1 ether

        assert(finalA==0);
        assert(finalABalance==10 ether);
        
    }

    function testBurnExcessLiquidity() public addInitialLiquidity{
        vm.startPrank(userA);
        // excess amount
        vm.expectRevert();
        pair.burn(1 ether);
    }

    function testBurnUnbalancedLiquidity() public addInitialLiquidity{
        vm.startPrank(userB);
        token0.transfer(address(pair), 1 ether); // 9 rem
        token1.transfer(address(pair), 2 ether); // 8 rem
        pair.mint(userB); // 1:2

        uint256 initBBalance = pair.balanceOf(userB);
        uint256 initalToken1Balance = token1.balanceOf(userB);
        assert(initBBalance==1 ether-1e15);
        assert(initalToken1Balance==8 ether);

        pair.burn(1 ether-1e15);

        // amount0 = (liquidityToBurn * balance0)/totalSupply;
        // 1 ether-1e15 * (1+1) /  2*1 ether-1e15 = 1
        uint256 finalToken0Balance = token0.balanceOf(userB); // 9+1
        // 1 ether-1e15 * (1+2) / 2*1 ether-1e15 = 1.5
        uint256 finalToken1Balance = token1.balanceOf(userB); // 8+ 1.5 = 9.5, punished for unabalanced liquidity
        assert(finalToken0Balance==10 ether);
        assert(finalToken1Balance<10 ether);
    }

    // SWAPS
    function testSwap() public addInitialLiquidity{
        vm.startPrank(userB);
        // lets take out that 1 ether of token1
        token0.transfer(address(pair), 1 ether);
        // gets the reserves of tokens(before the swap happens,older balance)
            // _reserve0 = 1 ether
            // _reserve1 = 1 ether
        // gets the balance of tokens (after the swap happens)
            // balance0 = 2 ether
            // balance1 = 1 ether - amount1Out
        // uint256 amount0In = Math.max(0, balance0 + amount0Out - _reserve0);
            // Maths.max(0,2+amount0Out-1) = (0,1+amount0Out) = (0,1) = 1
            // amount1In = (0,1-amount1Out + amount1Out - 1) = 0
        // uint256 balance0Adjusted = (balance0 * 1000) - (amount0In * 3);
            // 2*1000 - (1)*3 = 2000-3 = 1997
            // balance1Adjusted = (1 ether - amount1Out)*1000 - 0 
        // check for balance0Adjusted * balance1Adjusted < uint256(_reserve0) * uint256(_reserve1) * (1000**2)
            // 1997 * (1 ether - amount1Out)*1000 < 1*1*1000*1000
            // amount1Out < 0.499248873309964947 token1
        pair.swap(0,0.4992 ether,userB,"");

        uint256 finalBalance0 = token0.balanceOf(userB); // 10-1 = 9
        uint256 finalBalance1 = token1.balanceOf(userB); // 8+0
        assert(finalBalance0==9 ether);
        assert(finalBalance1==10.4992 ether);

        // a swap is made very huge relative to the reserves, so the price impact is very high
    }

    function testSwapSmallAmount() public addInitialLiquidity{
        vm.startPrank(userB);
        // lets take out that 1 ether of token1
        token0.transfer(address(pair), 0.01 ether);
        // not much is lost here
        pair.swap(0,0.009 ether,userB,"");
    }

    function testSwapInsufficientAmount() public addInitialLiquidity{
        vm.startPrank(userB);
        vm.expectRevert(); // UniswapV2Pair__InsufficientAmount
        pair.swap(0,0,userB,"");
    }

    function testSwapInsufficientLiquidity() public addInitialLiquidity{
        vm.startPrank(userB);
        token0.transfer(address(pair), 1 ether);
        // tries to take out more than the reserves
        vm.expectRevert(); // UniswapV2Pair__InsufficientLiquidity
        pair.swap(0,3 ether,userB,"");
    }

    function testSwapInvalidK() public addInitialLiquidity{
        vm.startPrank(userB);
        token0.transfer(address(pair), 1 ether);
        // tries to take out more than the reserves
        vm.expectRevert(); // UniswapV2Pair__InvalidK
        pair.swap(0,0.5 ether,userB,"");
    }

    function testSwapBothTokens() public addInitialLiquidity{
        vm.startPrank(userB);
        token0.transfer(address(pair), 0.5 ether);
        token1.transfer(address(pair), 0.5 ether);
        // tries to take out more than the reserves
        pair.swap(0.3 ether,0.3 ether,userB,"");

        uint256 finalBalance0 = token0.balanceOf(userB); // 10-0.5+0.3 = 9.8
        uint256 finalBalance1 = token1.balanceOf(userB); // 10-0.5+3 = 9.8
        assert(finalBalance0==9.8 ether);
        assert(finalBalance1==9.8 ether);

    }



}
