// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {UniswapV2Pair} from "src/UniswapV2Pair.sol";

interface IUniswapV2Pair{
    function initialize(address,address) external;

    function _getReserves() external returns(uint256,uint256);

    function swap(uint256 ,uint256 , address,bytes calldata ) external;

    function mint(address) external returns (uint256);

    function burn(uint256) external returns (uint256, uint256);

    function transferFrom(
        address,
        address,
        uint256
    ) external returns (bool);
}