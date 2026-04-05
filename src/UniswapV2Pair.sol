// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;
import {ERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";
import {IERC20} from "lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import {Math} from "lib/openzeppelin-contracts/contracts/utils/math/Math.sol";
import {UQ112x112} from "libraries/UQ112x112.sol";

/*
What it is supposed to do:
- track reserves of token0 and token1
- mint and burn liquidity tokens
- swap tokens
*/

contract UniswapV2Pair is ERC20{
    using UQ112x112 for uint224;

    // track reserves of token0 and token1
    uint112 public reserve0;
    uint112 public reserve1; 
    uint32 private blockTimestampLast;   
    IERC20 public token0;
    IERC20 public token1;
    uint256 public price0CumulativeLast;
    uint256 public price1CumulativeLast;

    uint256 public constant MIN_LIQUIDITY = 1e15;

    // EVENTS
    event Mint(address mintedTo,uint256 token0,uint256 token1);
    event Burn(address burnedTo,uint256 token0,uint256 token1);
    event Sync(uint256 reserve0, uint256 reserve1);
    event Swap(
        address indexed sender,
        uint256 amount0Out,
        uint256 amount1Out,
        address indexed to
    );

    // REVERTS
    error UniswapV2Pair__InsufficientAmount();
    error UniswapV2Pair__InsufficientInputAmount();
    error UniswapV2Pair__InsufficientLiquidity();
    error UniswapV2Pair__InvalidK();
    error UniswapV2Pair__BalanceOverflow();
    error UniswapV2Pair__TransferFailed();
    error UniswapV2Pair__ZeroAddress();
    error UniswapV2Pair__AlreadyInitialized();

    constructor() ERC20("UniswapV2Pair", "UNI-V2") {}
    
    // PUBLIC FUNCTIONS
    function mint(address to) public{
        // get the newly deposited amounts
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        uint256 amount0 = balance0 - reserve0;
        uint256 amount1 = balance1 - reserve1;

        uint256 liquidity;

        // calculate the amount of liquidity tokens to mint
        if(totalSupply() == 0){
            liquidity = Math.sqrt(amount0*amount1) - MIN_LIQUIDITY;
        }
        else{
            // the minm token 
            liquidity = Math.min(
                (amount0 * totalSupply()) / reserve0,
                (amount1 * totalSupply()) / reserve1
            );
        }

        _mint(to,liquidity);

        // update the reserves
        _update(balance0,balance1,reserve0,reserve1);

        emit Mint(to, amount0, amount1);
    }

    function burn(uint256 liquidityToBurn) public returns(uint256 amount0,uint256 amount1){
        // liquidity amount check
        if(liquidityToBurn > balanceOf(msg.sender)){
            revert UniswapV2Pair__InsufficientLiquidity();
        }
        // amounts he'll get back
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        uint256 totalSupply = totalSupply();

        amount0 = (liquidityToBurn * balance0)/totalSupply;
        amount1 = (liquidityToBurn * balance1)/totalSupply;

        // burn that LP token
        _burn(msg.sender,liquidityToBurn);

        // send those amounts back
        token0.transfer(msg.sender,amount0);
        token1.transfer(msg.sender,amount1);

        //update the reserves
        balance0 = IERC20(token0).balanceOf(address(this));
        balance1 = IERC20(token1).balanceOf(address(this));
        
        _update(balance0, balance1,reserve0,reserve1);

        emit Burn(msg.sender, amount0, amount1);
    }

    function swap(uint256 amount0Out,uint256 amount1Out, address to,bytes calldata data) public{
        // check if amounts > 0
        if(amount0Out == 0 && amount1Out == 0){
            revert UniswapV2Pair__InsufficientAmount();
        }

        // check if more than reserves
        // reserve0 & reserve1 can be thought of as "old balances" balances that the contract had before the swap started.
        (uint112 _reserve0,uint112 _reserve1) = _getReserves();
        if(amount0Out > _reserve0 || amount1Out > _reserve1){
            revert UniswapV2Pair__InsufficientLiquidity();
        }

        // transfer tokens to the user
        if (amount0Out > 0) _safeTransfer(address(token0), to, amount0Out);
        if (amount1Out > 0) _safeTransfer(address(token1), to, amount1Out);

        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));

        // user must have set either one of them > 0 , both cant be 0 while swapping
        // So, in these lines, we’re finding out new balances: they don’t include output amounts but include input ones.
        uint256 amount0In = Math.max(0, balance0 + amount0Out - _reserve0); // the difference , but atleast 0
        uint256 amount1In = Math.max(0, balance1 + amount1Out - _reserve1);

        if (amount0In == 0 && amount1In == 0) revert UniswapV2Pair__InsufficientInputAmount();

        // Adjusted = balance before swap - swap fee; fee stays in the contract
        // current balances - swap fee*input amounts
        uint256 balance0Adjusted = (balance0 * 1000) - (amount0In * 3);
        uint256 balance1Adjusted = (balance1 * 1000) - (amount1In * 3);

        if (
            balance0Adjusted * balance1Adjusted <
            uint256(_reserve0) * uint256(_reserve1) * (1000**2)
        ) revert UniswapV2Pair__InvalidK();

        _update(balance0, balance1, _reserve0, _reserve1);

        emit Swap(msg.sender, amount0Out, amount1Out, to);
    }

    function initialize(address token0_, address token1_) public {
        // check if not zero addr
        if (token0_ == address(0) || token1_ == address(0)){
            revert UniswapV2Pair__ZeroAddress();
        }

        token0 = IERC20(token0_);
        token1 = IERC20(token1_);
    }

    // PRIVATE FUNCTIONS
    function _update(
        uint256 balance0,
        uint256 balance1,
        uint112 reserve0_,
        uint112 reserve1_
    ) private {
        if (balance0 > type(uint112).max || balance1 > type(uint112).max)
            revert UniswapV2Pair__BalanceOverflow();

        unchecked {
            uint32 timeElapsed = uint32(block.timestamp) - blockTimestampLast;

            if (timeElapsed > 0 && reserve0_ > 0 && reserve1_ > 0) {
                price0CumulativeLast +=
                    uint256(UQ112x112.encode(reserve1_).uqdiv(reserve0_)) *
                    timeElapsed;
                price1CumulativeLast +=
                    uint256(UQ112x112.encode(reserve0_).uqdiv(reserve1_)) *
                    timeElapsed;
            }
        }

        reserve0 = uint112(balance0);
        reserve1 = uint112(balance1);
        blockTimestampLast = uint32(block.timestamp);

        emit Sync(reserve0, reserve1);
    }

    function _safeTransfer(
    address token,
    address to,
    uint256 value
    ) private {
    (bool success, bytes memory data) = token.call(
        abi.encodeWithSignature("transfer(address,uint256)", to, value)
    );
    if (!success || (data.length != 0 && !abi.decode(data, (bool))))
        revert UniswapV2Pair__TransferFailed();
    }

    function _getReserves() public view returns(uint112,uint112){
        return (reserve0,reserve1);
    }
}
