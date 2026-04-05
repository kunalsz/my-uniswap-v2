// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {UniswapV2Factory} from "src/UniswapV2Factory.sol";

interface IUniswapV2Factory{
    function pairs(address, address) external pure returns (address);

    function createPair(address, address) external returns (address);
}