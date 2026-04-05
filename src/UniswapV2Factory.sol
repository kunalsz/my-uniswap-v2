// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {UniswapV2Pair} from "./UniswapV2Pair.sol";
import {IUniswapV2Pair} from "./interfaces/IUniswapV2Pair.sol";

contract UniswapV2Factory {
    mapping(address => mapping(address => address)) public pairs;
    address[] public allPairs;

    // EVENTS
    event UniswapV2Factory__PairCreated(address indexed token0,address indexed token1, address pair,uint256);

    // ERRORS
    error UniswapV2Factory__IdenticalAddresses();
    error UniswapV2Factory__ZeroAddress();
    error UniswapV2Factory__PairExists();

    function createPair(address tokenA, address tokenB) public returns (address pair) {
        // check if identical addrs
        if (tokenA == tokenB) {
            revert UniswapV2Factory__IdenticalAddresses();
        } 

        // sort them
        (address token0, address token1) = tokenA < tokenB
            ? (tokenA, tokenB)
            : (tokenB, tokenA);

        if (token0 == address(0) || token1 == address(0)) {
            revert UniswapV2Factory__ZeroAddress();
        } 

        if (pairs[token0][token1] != address(0)) revert UniswapV2Factory__PairExists();

        // this creation byte code includes:
            // Constructor logic. This part is responsible for smart contract initialization and deployment. Not stored on blockchain
            // Runtime bytecode, which is actual business logic of contract. It’s this bytecode that’s stored on the Ethereum blockchain.
        bytes memory bytecode = type(UniswapV2Pair).creationCode;
        // every unique pair of tokens will produce a unique salt
        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        // create2 to:
            // Create a new address deterministically using `bytecode` + `salt`
            // Deploy a new `ZuniswapV2Pair` contract and Get that pair’s address.
        assembly {
            pair := create2(0, add(bytecode, 32), mload(bytecode), salt)
        }

        IUniswapV2Pair(pair).initialize(token0, token1);

        pairs[token0][token1] = pair;
        pairs[token1][token0] = pair;
        allPairs.push(pair);

        emit UniswapV2Factory__PairCreated(token0, token1, pair, allPairs.length);
    }
}