// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

// The ERC-20 Solidity interface
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

// Allows the contract owner to temporarily stop deposits if a security issue or problem with
// a supported token is discovered
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

contract Gisava is ReentrancyGuard, Ownable, Pausable {
    constructor() Ownable(msg.sender) {}

    using SafeERC20 for IERC20;

    mapping(address => uint256) public nativeBalances;

    mapping(address => mapping(address => uint256)) public tokenBalances;

    mapping(address => bool) public supportedTokens;

    event Deposited(address indexed user, address indexed token, uint256 amount);

    event Withdrawn(address indexed user, address indexed token, uint256 amount);

    event SupportedTokenAdded(address indexed token);

    event SupportedTokenRemoved(address indexed token);

    error ZeroAmount();
    error ZeroAddress();
    error ZeroReceived();
    error InsufficientBalance();
    error NativeTransferFailed();

    error InvalidTokenContract();
    error TokenAlreadySupported();

    error TokenNotSupported();

    /**
     * @notice Pause deposits in an emergency
     * @dev Only the contract owner can pause the contract
     */
    function pause() external onlyOwner {
        _pause();
    }

    /**
     * @notice Resume normal contract operations
     * @dev Only the contract owner can unpause the contract
     */
    function unpause() external onlyOwner {
        _unpause();
    }

    /**
     * @notice Deposit native cryptocurrency into GISAVA.
     */
    function depositNative() external payable whenNotPaused {
        if (msg.value == 0) revert ZeroAmount();

        nativeBalances[msg.sender] += msg.value;

        emit Deposited(msg.sender, address(0), msg.value);
    }

    /**
     * @notice Withdraw native cryptocurrency from GISAVA.
     * @param amount Amount to withdraw, in wei (1 ETH == 10^18 WEI)
     */
    function withdrawNative(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();

        if (nativeBalances[msg.sender] < amount) {
            revert InsufficientBalance();
        }

        // Effects: update internal accounting first.
        nativeBalances[msg.sender] -= amount;

        emit Withdrawn(msg.sender, address(0), amount);

        // Interactions: transfer native cryptocurrency.
        (bool success,) = payable(msg.sender).call{value: amount}("");

        if (!success) revert NativeTransferFailed();
    }

    // Handle ERC20 tokens
    /**
     * @notice Deposit ERC-20 tokens into GISAVA
     * @param token The ERC-20 token contract
     * @param amount The amount of said tokens to deposit
     */
    function depositToken(IERC20 token, uint256 amount) external nonReentrant whenNotPaused {
        if (address(token) == address(0)) revert ZeroAddress();
        if (!supportedTokens[address(token)]) {
            revert TokenNotSupported();
        }
        if (amount == 0) revert ZeroAmount();

        // Record GISAVA's token balance before the transfer
        uint256 balanceBefore = token.balanceOf(address(this));

        // Transfer tokens from the user into GISAVA
        token.safeTransferFrom(msg.sender, address(this), amount);

        // Determine how many tokens GISAVA actually received
        uint256 balanceAfter = token.balanceOf(address(this));

        uint256 received = balanceAfter - balanceBefore;

        if (received == 0) revert ZeroReceived();

        // Credit the user's internal balance
        tokenBalances[msg.sender][address(token)] += received;

        emit Deposited(msg.sender, address(token), received);
    }

    /**
     * @notice Withdraw ERC-20 tokens from GISAVA
     * @param token The ERC-20 token contract
     * @param amount The amount of said tokens to withdraw
     */
    function withdrawToken(IERC20 token, uint256 amount) external nonReentrant {
        if (address(token) == address(0)) revert ZeroAddress();
        if (amount == 0) revert ZeroAmount();

        if (tokenBalances[msg.sender][address(token)] < amount) {
            revert InsufficientBalance();
        }

        // Effects: update internal accounting first
        tokenBalances[msg.sender][address(token)] -= amount;

        emit Withdrawn(msg.sender, address(token), amount);

        // Interactions: transfer tokens to the caller (user)
        token.safeTransfer(msg.sender, amount);
    }

    /**
     * @notice Add an ERC-20 token to the supported token list.
     * @dev Only the contract owner can add supported tokens.
     * @param token The address of the deployed ERC-20 token contract.
     */
    function addSupportedToken(address token) external onlyOwner {
        if (token == address(0)) revert ZeroAddress();

        if (token.code.length == 0) revert InvalidTokenContract();

        if (supportedTokens[token]) revert TokenAlreadySupported();

        supportedTokens[token] = true;

        emit SupportedTokenAdded(token);
    }

    /**
     * @notice Remove an ERC-20 token from the supported token list.
     * @dev Existing depositors can still withdraw delisted tokens.
     * @param token The address of the token contract.
     */
    function removeSupportedToken(address token) external onlyOwner {
        if (token == address(0)) revert ZeroAddress();

        if (!supportedTokens[token]) revert TokenNotSupported();

        supportedTokens[token] = false;

        emit SupportedTokenRemoved(token);
    }
}
