
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {IERC20} from
    "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {SafeERC20} from
    "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {ReentrancyGuard} from
    "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract Gisava is ReentrancyGuard {
    using SafeERC20 for IERC20;

    mapping(address => uint256) public nativeBalances;

    mapping(address => mapping(address => uint256))
        public tokenBalances;


    event Deposited(
        address indexed user,
        address indexed token,
        uint256 amount
    );

    event Withdrawn(
        address indexed user,
        address indexed token,
        uint256 amount
    );

    error ZeroAmount();
    error ZeroAddress();
    error InsufficientBalance();
    error UnsupportedToken();
    error NativeTransferFailed();

    /**
     * @notice Deposit native cryptocurrency into GISAVA.
     */
    function depositNative() external payable {
        if (msg.value == 0) revert ZeroAmount();

        nativeBalances[msg.sender] += msg.value;

        emit Deposited(
            msg.sender,
            address(0),
            msg.value
        );
    }


    /**
     * @notice Withdraw native cryptocurrency from GISAVA.
     * @param amount Amount to withdraw, in wei (1 ETH == 10^18 WEI)
     */
    function withdrawNative(uint256 amount)
        external
        nonReentrant
    {
        if (amount == 0) revert ZeroAmount();

        if (nativeBalances[msg.sender] < amount) {
            revert InsufficientBalance();
        }

        // Effects: update internal accounting first.
        nativeBalances[msg.sender] -= amount;

        
        emit Withdrawn(
            msg.sender,
            address(0),
            amount
        );

        // Interactions: transfer native cryptocurrency.
        (bool success, ) = payable(msg.sender).call{
            value: amount
        }("");

        if (!success) revert NativeTransferFailed();

    }

}
