// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {BaseHook} from "v4-periphery/src/utils/BaseHook.sol";
import {ERC1155} from "solmate/src/tokens/ERC1155.sol";

import {Currency} from "v4-core/types/Currency.sol";
import {PoolKey} from "v4-core/types/PoolKey.sol";
import {PoolId} from "v4-core/types/PoolId.sol";
import {BalanceDelta} from "v4-core/types/BalanceDelta.sol";
import {SwapParams, ModifyLiquidityParams} from "v4-core/types/PoolOperation.sol";

import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";

import {Hooks} from "v4-core/libraries/Hooks.sol";

contract PointsHook is BaseHook, ERC1155 {
    // Events
    event PointsMultiplierUpdated(uint256 oldMultiplier, uint256 newMultiplier);
    event PointsRateUpdated(uint256 oldRate, uint256 newRate);
    event SystemPaused(bool paused);
    event PointsMinted(address indexed user, uint256 poolId, uint256 amount, uint256 multiplier);

    // State variables
    address public owner;
    uint256 public pointsRate = 2000; // 20% base rate (in basis points, so 2000 = 20%)
    uint256 public pointsMultiplier = 100; // 100 = 1x multiplier (in basis points)
    bool public systemPaused = false;
    
    // Multiplier thresholds (in wei)
    uint256 public smallSwapThreshold = 0.01 ether; // 0.01 ETH
    uint256 public mediumSwapThreshold = 0.1 ether;  // 0.1 ETH
    uint256 public largeSwapThreshold = 1 ether;     // 1 ETH
    
    // Multipliers for different swap sizes (in basis points)
    uint256 public smallSwapMultiplier = 100;  // 1x
    uint256 public mediumSwapMultiplier = 150; // 1.5x
    uint256 public largeSwapMultiplier = 200;  // 2x

    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner");
        _;
    }

    modifier whenNotPaused() {
        require(!systemPaused, "System is paused");
        _;
    }

    constructor(IPoolManager _manager) BaseHook(_manager) {
        owner = msg.sender;
    }

    function getHookPermissions()
        public
        pure
        override
        returns (Hooks.Permissions memory)
    {
        return
            Hooks.Permissions({
                beforeInitialize: false,
                afterInitialize: false,
                beforeAddLiquidity: false,
                beforeRemoveLiquidity: false,
                afterAddLiquidity: false,
                afterRemoveLiquidity: false,
                beforeSwap: false,
                afterSwap: true,
                beforeDonate: false,
                afterDonate: false,
                beforeSwapReturnDelta: false,
                afterSwapReturnDelta: false,
                afterAddLiquidityReturnDelta: false,
                afterRemoveLiquidityReturnDelta: false
            });
    }

    function uri(uint256) public view virtual override returns (string memory) {
        return "https://api.example.com/token/{id}";
    }

    function _afterSwap(
        address,
        PoolKey calldata key,
        SwapParams calldata swapParams,
        BalanceDelta delta,
        bytes calldata hookData
    ) internal override returns (bytes4, int128) {
        // If this is not an ETH-TOKEN pool with this hook attached, ignore
        if (!key.currency0.isAddressZero()) return (this.afterSwap.selector, 0);

        // We only mint points if user is buying TOKEN with ETH
        if (!swapParams.zeroForOne) return (this.afterSwap.selector, 0);

        // Check if system is paused
        if (systemPaused) return (this.afterSwap.selector, 0);

        // Calculate ETH spent amount
        uint256 ethSpendAmount = uint256(int256(-delta.amount0()));
        
        // Calculate base points (pointsRate% of ETH spent)
        uint256 basePoints = (ethSpendAmount * pointsRate) / 10000;
        
        // Determine multiplier based on swap size
        uint256 multiplier = _getMultiplierForSwapSize(ethSpendAmount);
        
        // Calculate final points with multiplier
        uint256 finalPoints = (basePoints * multiplier) / 100;

        // Mint the points
        _assignPoints(key.toId(), hookData, finalPoints, multiplier);

        return (this.afterSwap.selector, 0);
    }

    function _assignPoints(
        PoolId poolId,
        bytes calldata hookData,
        uint256 points,
        uint256 multiplier
    ) internal {
        // If no hookData is passed in, no points will be assigned to anyone
        if (hookData.length == 0) return;

        // Extract user address from hookData
        address user = abi.decode(hookData, (address));

        // If there is hookData but not in the format we're expecting and user address is zero
        // nobody gets any points
        if (user == address(0)) return;

        // Mint points to the user
        uint256 poolIdUint = uint256(PoolId.unwrap(poolId));
        _mint(user, poolIdUint, points, "");
        
        // Emit event for tracking
        emit PointsMinted(user, poolIdUint, points, multiplier);
    }

    function _getMultiplierForSwapSize(uint256 ethAmount) internal view returns (uint256) {
        if (ethAmount >= largeSwapThreshold) {
            return largeSwapMultiplier;
        } else if (ethAmount >= mediumSwapThreshold) {
            return mediumSwapMultiplier;
        } else if (ethAmount >= smallSwapThreshold) {
            return smallSwapMultiplier;
        } else {
            return 100; // 1x multiplier for very small swaps
        }
    }

    // Admin functions
    function setPointsRate(uint256 _newRate) external onlyOwner {
        require(_newRate <= 1000, "Rate too high"); // Max 10%
        uint256 oldRate = pointsRate;
        pointsRate = _newRate;
        emit PointsRateUpdated(oldRate, _newRate);
    }

    function setSwapThresholds(
        uint256 _small,
        uint256 _medium,
        uint256 _large
    ) external onlyOwner {
        require(_small < _medium && _medium < _large, "Invalid thresholds");
        smallSwapThreshold = _small;
        mediumSwapThreshold = _medium;
        largeSwapThreshold = _large;
    }

    function setSwapMultipliers(
        uint256 _small,
        uint256 _medium,
        uint256 _large
    ) external onlyOwner {
        require(_small >= 100 && _medium >= 100 && _large >= 100, "Multipliers too low");
        smallSwapMultiplier = _small;
        mediumSwapMultiplier = _medium;
        largeSwapMultiplier = _large;
    }

    function pauseSystem() external onlyOwner {
        systemPaused = true;
        emit SystemPaused(true);
    }

    function unpauseSystem() external onlyOwner {
        systemPaused = false;
        emit SystemPaused(false);
    }

    function transferOwnership(address _newOwner) external onlyOwner {
        require(_newOwner != address(0), "Invalid new owner");
        owner = _newOwner;
    }

    // View functions
    function getMultiplierForSwapSize(uint256 ethAmount) external view returns (uint256) {
        return _getMultiplierForSwapSize(ethAmount);
    }

    function calculatePointsForSwap(uint256 ethAmount) external view returns (uint256) {
        uint256 basePoints = (ethAmount * pointsRate) / 10000;
        uint256 multiplier = _getMultiplierForSwapSize(ethAmount);
        return (basePoints * multiplier) / 100;
    }
}
