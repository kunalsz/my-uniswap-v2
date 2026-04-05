// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {IUniswapV2Factory} from "./interfaces/IUniswapV2Factory.sol";
import {IUniswapV2Pair} from "./interfaces/IUniswapV2Pair.sol";
import {UniswapV2Library} from "./UniswapV2Library.sol";

contract UniswapV2Router {
    // ERRORS
    error UniswapV2Router__PairDoesntExist();
    error UniswapV2Router__InsufficientBAmount();
    error UniswapV2Router__InsufficientAAmount();
    error UniswapV2Router__InsufficientAmount();
    error UniswapV2Router__SafeTransferFailed();

    IUniswapV2Factory public factory;

    constructor(address factoryAddress){
        factory = IUniswapV2Factory(factoryAddress);
    }

    function addLiquidity(
        address tokenA,address tokenB,
        uint256 amountADesired,uint256 amountBDesired,
        uint256 amountAMin,uint256 amountBMin,address to
    ) public returns(uint256 amountA,uint256 amountB,uint256 liquidity){
        // check is the pair exists
        if(factory.pairs(tokenA, tokenB)==address(0)){
            // if not create
            factory.createPair(tokenA, tokenB);
        }

        // calculate liquidity
        (amountA,amountB) = _calculateLiquidity(tokenA,tokenB,amountADesired,amountBDesired,amountAMin,amountBMin);

        // transfer tokens from the user and mint LP-tokens in exchange
        address pairAddress = UniswapV2Library.pairFor(
            address(factory),
            tokenA,
            tokenB
        );

        _safeTransferFrom(tokenA, msg.sender, pairAddress, amountA);
        _safeTransferFrom(tokenB, msg.sender, pairAddress, amountB);
        liquidity = IUniswapV2Pair(pairAddress).mint(to);
    }

    function removeLiquidity(
        address tokenA,
        address tokenB,
        uint256 liquidity,
        uint256 amountAMin,
        uint256 amountBMin
    ) public returns (uint256 amountA, uint256 amountB) {
        address pair = UniswapV2Library.pairFor(address(factory), tokenA, tokenB);
        // send LP tokens from user to the pair
        IUniswapV2Pair(pair).transferFrom(msg.sender, pair, liquidity);
        // burn those LP tokens
        (amountA, amountB) = IUniswapV2Pair(pair).burn(liquidity);
        if (amountA < amountAMin) revert UniswapV2Router__InsufficientAAmount();
        if (amountA < amountBMin) revert UniswapV2Router__InsufficientBAmount();
    }

    function swapExactTokensForTokens(uint256 amountIn,uint256 amountOutMin,address[] calldata path,address to) public returns(uint256[] memory amounts){
        // takes in the amount of token you wanna input and the minm output you expect
        // provide an array of token addresess you are dealing with
        // [A,B] , [A,B,C] for A->C
        amounts = UniswapV2Library.getAmountsOut(address(factory),amountIn,path);

        // check if amountOutMin
        if(amounts[amounts.length-1] < amountOutMin){
            revert UniswapV2Router__InsufficientAmount();
        }

        //if okay then take amount and swap
        _safeTransferFrom(
            path[0], msg.sender,
            UniswapV2Library.pairFor(address(factory),path[0],path[1]), // the pair for path[0],path[1] 
            amounts[0]
        );

        _swap(amounts,path,to);
    }

    function swapTokensForExactTokens(
        uint256 amountOut,
        uint256 amountInMax,
        address[] calldata path,
        address to
    ) public returns (uint256[] memory amounts) {
        // getAmountsIn
        amounts = UniswapV2Library.getAmountsIn(
            address(factory),
            amountOut,
            path
        );

        // check
        if(amounts[amounts.length-1] > amountInMax){
            revert UniswapV2Router__InsufficientAmount();
        }
        
        _safeTransferFrom(
            path[0],
            msg.sender,
            UniswapV2Library.pairFor(address(factory), path[0], path[1]),
            amounts[0]
        );
        _swap(amounts, path, to);
    }

    // Internal Functions
    function _calculateLiquidity(address tokenA,
        address tokenB,
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin
    ) internal returns (uint256 amountA, uint256 amountB){
        // get reserves
        (uint256 reserveA,uint256 reserveB) = UniswapV2Library.getReserves(address(factory),tokenA,tokenB);

        // If reserves are empty then this is a new pair, which means our liquidity will define the reserves ratio,
        if(reserveA==0 && reserveB==0){
            (amountA,amountB) = (amountADesired,amountBDesired);
        }

        // else calculate the optimal amounts
        else {
            // quote : it calculates output amount, which is tokenA price nominated in tokenB multiplied by input amount.
            uint256 amountBOptimal = UniswapV2Library.quote(
                amountADesired,
                reserveA,
                reserveB
            );
            // If amountBOptimal is less or equal to our desired amount 
            if (amountBOptimal <= amountBDesired) {
                // AND if it’s higher than our minimal amount, then it’s used.
                if(amountBOptimal <= amountBMin){
                    revert UniswapV2Router__InsufficientBAmount();
                }
                (amountA, amountB) = (amountADesired, amountBOptimal);
            }
            //  IF amountBOptimal is greater than our desired amount, it cannot be used and we need to find a different, optimal, amount A.
            else {
                uint256 amountAOptimal =  UniswapV2Library.quote(
                    amountBDesired,
                    reserveA,
                    reserveB
                );
                if(amountAOptimal <= amountADesired){
                    // AND IF higher than minimal amount :
                    if(amountAOptimal <= amountAMin){
                        revert UniswapV2Router__InsufficientAAmount();
                    }
                    (amountA, amountB) = (amountAOptimal, amountBDesired);
                }
            }
        }
    }

    function _safeTransferFrom(
        address token,
        address from,
        address to,
        uint256 value
    ) private {
        (bool success, bytes memory data) = token.call(
            abi.encodeWithSignature(
                "transferFrom(address,address,uint256)",
                from,
                to,
                value
            )
        );
        if (!success || (data.length != 0 && !abi.decode(data, (bool))))
            revert UniswapV2Router__SafeTransferFailed();
    }

    function _swap(
        uint256[] memory amounts,
        address[] memory path,
        address to_
    ) internal {
        for (uint256 i; i < path.length - 1; i++) {
            (address input, address output) = (path[i], path[i + 1]);
            (address token0, ) = UniswapV2Library.sortTokens(input, output);
            uint256 amountOut = amounts[i + 1];
            (uint256 amount0Out, uint256 amount1Out) = input == token0
                ? (uint256(0), amountOut)
                : (amountOut, uint256(0));
            address to = i < path.length - 2
                ? UniswapV2Library.pairFor(
                    address(factory),
                    output,
                    path[i + 2]
                )
                : to_;
            IUniswapV2Pair(
                UniswapV2Library.pairFor(address(factory), input, output)
            ).swap(amount0Out, amount1Out, to, "");
        }
    }
}