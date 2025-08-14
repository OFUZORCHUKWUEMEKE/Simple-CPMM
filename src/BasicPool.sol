pragma solidity ^0.8.0;

import {ERC20} from "../lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import {SafeERC20} from "../lib/openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";
import "../lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";

contract BasicPool is Ownable, ERC20 {
    using SafeERC20 for IERC20;

    IERC20 public tokenA;
    IERC20 public tokenB;

    uint256 public reserviorA;
    uint256 public reserviorB;

    mapping(address => uint256) public liquidityProvided;
    uint256 public totalLiquidity;

    // Reward tracking
    uint256 public accumulatedRewards;
    uint256 public rewardRate = 100;
    mapping(address => uint256) public pendingRewards;
    mapping(address => uint256) public rewardDebt;

    event LiquidityAdded(
        address indexed user,
        uint256 amountA,
        uint256 amountB
    );

    event Swapped(
        address indexed user,
        uint256 amountIn,
        uint256 amountOut,
        uint256 reward
    );

    event LiquidityRemoved(
        address indexed user,
        uint256 amountA,
        uint256 amountB
    );

    event RewardsClaimed(
        address indexed user,
        uint256 amountA,
        uint256 amountB
    );

    event RewardsClaimed(address indexed user, uint256 amount);

    constructor() Ownable(msg.sender) ERC20("Pool Reward Token", "PRT") {}

    function setTokenA(address _tokenA) external onlyOwner {
        require(_tokenA != address(0), "Invalid address");
        tokenA = IERC20(_tokenA);
    }

    function setTokenB(address _tokenB) external onlyOwner {
        require(_tokenB != address(0), "Invalid address");
        tokenB = IERC20(_tokenB);
    }

    function addLiquidity(uint256 amountA, uint256 amountB) external {
        require(
            address(tokenA) != address(0) && address(tokenB) != address(0),
            "Tokens not set"
        );
        require(amountA > 0 && amountB > 0, "Amount must be > 0");
        // user must first approve tokens.
        tokenA.safeTransferFrom(msg.sender, address(this), amountA);
        tokenB.safeTransferFrom(msg.sender, address(this), amountB);

        uint256 liquidity;

        if (totalLiquidity == 0) {
            liquidity = sqrt(amountA * amountB);
        } else {
            uint256 liquidityA = (amountA * totalLiquidity) / reserviorA;
            uint256 liquidityB = (amountB * totalLiquidity) / reserviorB;
            liquidity = liquidityA < liquidityB ? liquidityA : liquidityB;
        }
        // Update tracking
        require(liquidity > 0, "Insufficient liquidity minted");

        liquidityProvided[msg.sender] += liquidity;
        totalLiquidity += liquidity;

        // update reserves
        reserviorA += amountA;
        reserviorB += amountB;

        emit LiquidityAdded(msg.sender, amountA, amountB);
    }

    function swapAforB(uint256 amountAIn, uint256 minAmountOut) external {
        require(amountAIn > 0, "Amount must be > 0");
        require(reserviorA > 0 && reserviorB > 0, "Insuffiient liqudity");
        tokenA.safeTransferFrom(msg.sender, address(this), amountAIn);
        // Calculate output amount using constant product formula
        uint256 amountBout = (reserviorB * amountAIn) /
            (reserviorA + amountAIn);
        require(amountBout >= minAmountOut, "Slippage too high");

        // update reserves
        reserviorA += amountAIn;
        reserviorB -= amountBout;

        //calculate and distribute rewards
        uint256 reward = (amountAIn * rewardRate) / 10000;
        _updateRewards(reward);

        tokenB.safeTransfer(msg.sender, amountBout);
        emit Swapped(msg.sender, amountAIn, amountBout, reward);
    }

    function swapBforB(uint256 amountBIn, uint256 minAmountAOut) external {
        require(amountBIn > 0, "Amount must be > 0");
        require(reserviorA > 0 && reserviorB > 0, "Insufficient Liquidity");

        tokenB.safeTransferFrom(msg.sender, address(this), amountBIn);

        uint256 amountAOut = (reserviorA * amountBIn) /
            (reserviorB + amountBIn);

        require(amountAOut >= minAmountAOut, "Slippage too high");

        // update reserves
        reserviorA -= amountAOut;
        reserviorB += amountBIn;

        //calculate and distribute rewards
        uint256 reward = (amountBIn * rewardRate) / 10000;
        _updateRewards(reward);

        tokenA.safeTransfer(msg.sender, amountAOut);
        emit Swapped(msg.sender, amountBIn, amountAOut, reward);
    }

    function removeliquidity() external {
        uint256 liquidity = liquidityProvided[msg.sender];

        require(liquidity > 0, "No liquidity to remove");

        _updateUserRewards(msg.sender);

        // calculate share of pool
        uint256 amountA = (reserviorA * liquidity) / totalLiquidity;

        uint256 amountB = (reserviorB * liquidity) / totalLiquidity;

        // Update state before transfers
        liquidityProvided[msg.sender] = 0;
        totalLiquidity -= liquidity;
        reserviorA -= amountA;
        reserviorB -= amountB;

        // Transfer Tokens
        tokenA.safeTransfer(msg.sender, amountA);
        tokenB.safeTransfer(msg.sender, amountB);

        emit LiquidityRemoved(msg.sender, amountA, amountB);
    }

    function claimRewards() external {
        _updateUserRewards(msg.sender);

        uint256 rewards = pendingRewards[msg.sender];
        require(rewards > 0, "No rewards to claim");

        pendingRewards[msg.sender] = 0;
        _mint(msg.sender, rewards);

        emit RewardsClaimed(msg.sender, rewards);
    }

    function _updateUserRewards(address user) internal {
        uint256 userLiquidity = liquidityProvided[user];
        if (userLiquidity > 0) {
            uint256 pending = (userLiquidity *
                (accumulatedRewards - rewardDebt[user])) / 1e18;
            pendingRewards[user] += pending;
            rewardDebt[user] = accumulatedRewards;
        }
    }

    function _updateRewards(uint256 newReward) internal {
        if (totalLiquidity > 0) {
            accumulatedRewards += (newReward * 1e18) / totalLiquidity;
        }
    }

    function sqrt(uint256 x) internal pure returns (uint256 y) {
        uint256 z = (x + 1) / 2;
        y = x;
        while (z < y) {
            y = z;
            z = (x / z + z) / 2;
        }
    }

    function emergencyWithdraw(
        address tokenAddress,
        uint256 amount
    ) external onlyOwner {
        IERC20(tokenAddress).safeTransfer(owner(), amount);
    }
}
