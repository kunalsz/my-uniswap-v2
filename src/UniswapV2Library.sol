// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {IUniswapV2Pair} from "./interfaces/IUniswapV2Pair.sol";
import {UniswapV2Pair} from "./UniswapV2Pair.sol";

/*
What it is supposed to do:
- calculate output amount based on input amount and pair reserves.
- get reserves of a pair
- calculate input amount based on output amount and pair reserves
- calculate pair address for two tokens and a factory
*/

library UniswapV2Library{
    error UniswapV2Library__InsufficientAmount(uint256 amount);
    error UniswapV2Library__InsufficientLiquidity(uint256 reserveIn,uint256 reserveOut);
    error UniswapV2Library__InvalidPath();

    uint256 public constant PRECISION = 1000;
    uint256 public constant FEE = 3; // 0.3%


    // price : calculates output amount based on input amount and pair reserves.
    function quote(
    uint256 amountIn,
    uint256 reserveIn,
    uint256 reserveOut
    ) public pure returns (uint256 amountOut) {
        if (amountIn == 0) revert UniswapV2Library__InsufficientAmount(amountIn);
        if (reserveIn == 0 || reserveOut == 0) revert UniswapV2Library__InsufficientLiquidity(reserveIn,reserveOut);

        return (amountIn * reserveOut) / reserveIn;
    }

    function getReserves(
        address factoryAddress,address tokenA,address tokenB
    ) public returns (uint256 reserveA, uint256 reserveB){
        // 1. get the pair address from the factory
        // sort
        (address token0,address token1) = sortTokens(tokenA,tokenB);
        // option 1 : pair address : UniswapV2Factory(factoryAddress).pairs(address(token0), address(token1))
        // but it makes an external call ; expensive
        (uint256 reserve0, uint256 reserve1) = IUniswapV2Pair(
            pairFor(factoryAddress, token0, token1)
        // 2. .getReserves() on that pair
        )._getReserves();

        (reserveA, reserveB) = tokenA == token0
            ? (reserve0, reserve1)
            : (reserve1, reserve0);

    }

    function getAmountOut(uint256 amountIn,uint256 reserveIn,uint256 reserveOut) public returns(uint256){
        // (x+rΔx)(y−Δy)=xy  , delY out , delX in
        uint256 amountInWithFees = amountIn*(PRECISION-FEE);
        uint256 numerator = reserveOut * amountInWithFees;
        uint256 denominator = reserveIn*PRECISION + amountInWithFees;

        return numerator/denominator;
    }

    function getAmountsOut(address factoryAddr,uint256 amountIn,address[] calldata path) public returns(uint256[] memory){
        // recursively execute getAmountOut on the path
        // [A,B,C]
        if(path.length < 2) revert UniswapV2Library__InvalidPath();

        // amountInA given
        uint256[] memory amounts = new uint256[](path.length);
        amounts[0] = amountIn;
        for(uint256 i =0;i<path.length-1;i++){
            // get reserves for the pairs
            (uint256 reserve0,uint256 reserve1) = getReserves(factoryAddr,path[i],path[i+1]);
            // execute getAmountOut
            // gives amount of B in first iteration by taking amount of A
            amounts[i+1] = getAmountOut(amounts[i],reserve0,reserve1);
        }

        // returns amounts array
        return amounts;
    }

    function getAmountIn(uint256 amountOut,uint256 reserveIn,uint256 reserveOut) public returns(uint256){
        uint256 numerator = reserveIn * amountOut * 1000;
        uint256 denominator = (reserveOut - amountOut) * 997;

        return (numerator / denominator) + 1; // +1 so it doesnt get truncated
    }

    function getAmountsIn(address factoryAddr,uint256 amountOut,address[] memory path) public returns(uint256[] memory amounts){
        amounts = new uint256[](path.length);
        // we'll go in reverse in this case
        amounts[amounts.length-1] = amountOut;

        for (uint256 i = path.length - 1; i > 0; i--) {
            (uint256 reserve0, uint256 reserve1) = getReserves(
                factoryAddr,
                path[i - 1],
                path[i]
            );
            amounts[i - 1] = getAmountIn(amounts[i], reserve0, reserve1);
        }
    }

    function pairFor(
        address factoryAddress,
        address tokenA, // provide sorted addresses
        address tokenB
    ) internal pure returns (address pairAddress) {
        // This piece of code generates an address in the same way CREATE2 does
        pairAddress = address(
            uint160(
                uint256(
                    keccak256(
                        abi.encodePacked(
                            hex"ff", // this first byte helps to avoid collisions with CREATE opcode. 
                            factoryAddress,
                            keccak256(abi.encodePacked(tokenA, tokenB)), // salt
                            keccak256(type(UniswapV2Pair).creationCode)
                        )
                    )
                )
            )
        );
    }


    function sortTokens(address tokenA,address tokenB) public returns (address token0,address token1){
        (token0, token1) = tokenA < tokenB
            ? (tokenA, tokenB)
            : (tokenB, tokenA);
    }
}