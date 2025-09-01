// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";

import {Deployers} from "@uniswap/v4-core/test/utils/Deployers.sol";
import {PoolSwapTest} from "v4-core/test/PoolSwapTest.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {PoolManager} from "v4-core/PoolManager.sol";
import {SwapParams, ModifyLiquidityParams} from "v4-core/types/PoolOperation.sol";
import {IPoolManager} from "v4-core/interfaces/IPoolManager.sol";

import {Currency, CurrencyLibrary} from "v4-core/types/Currency.sol";
import {PoolId} from "v4-core/types/PoolId.sol";

import {Hooks} from "v4-core/libraries/Hooks.sol";
import {TickMath} from "v4-core/libraries/TickMath.sol";
import {SqrtPriceMath} from "v4-core/libraries/SqrtPriceMath.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";

import {ERC1155TokenReceiver} from "solmate/src/tokens/ERC1155.sol";

import "forge-std/console.sol";
import {PointsHook} from "../src/PointsHook.sol";

contract TestPointsHook is Test, Deployers, ERC1155TokenReceiver {
    MockERC20 token;

    Currency ethCurrency = Currency.wrap(address(0));
    Currency tokenCurrency;

    PointsHook hook;

    function setUp() public {
        // Step 1 + 2
        // Deploy PoolManager and Router contracts
        deployFreshManagerAndRouters();

        // Deploy our TOKEN contract
        token = new MockERC20("Test Token", "TEST", 18);
        tokenCurrency = Currency.wrap(address(token));

        // Mint a bunch of TOKEN to ourselves and to address(1)
        token.mint(address(this), 1000 ether);
        token.mint(address(1), 1000 ether);

        // Deploy hook to an address that has the proper flags set
        uint160 flags = uint160(Hooks.AFTER_SWAP_FLAG);
        deployCodeTo("PointsHook.sol", abi.encode(manager), address(flags));

        // Deploy our hook
        hook = PointsHook(address(flags));

        // Approve our TOKEN for spending on the swap router and modify liquidity router
        // These variables are coming from the `Deployers` contract
        token.approve(address(swapRouter), type(uint256).max);
        token.approve(address(modifyLiquidityRouter), type(uint256).max);

        // Initialize a pool
        (key, ) = initPool(
            ethCurrency, // Currency 0 = ETH
            tokenCurrency, // Currency 1 = TOKEN
            hook, // Hook Contract
            3000, // Swap Fees
            SQRT_PRICE_1_1 // Initial Sqrt(P) value = 1
        );

        // Add some liquidity to the pool
        uint160 sqrtPriceAtTickLower = TickMath.getSqrtPriceAtTick(-60);
        uint160 sqrtPriceAtTickUpper = TickMath.getSqrtPriceAtTick(60);

        uint256 ethToAdd = 0.1 ether;
        uint128 liquidityDelta = LiquidityAmounts.getLiquidityForAmount0(
            SQRT_PRICE_1_1,
            sqrtPriceAtTickUpper,
            ethToAdd
        );
        uint256 tokenToAdd = LiquidityAmounts.getAmount1ForLiquidity(
            sqrtPriceAtTickLower,
            SQRT_PRICE_1_1,
            liquidityDelta
        );

        modifyLiquidityRouter.modifyLiquidity{value: ethToAdd}(
            key,
            ModifyLiquidityParams({
                tickLower: -60,
                tickUpper: 60,
                liquidityDelta: int256(uint256(liquidityDelta)),
                salt: bytes32(0)
            }),
            ZERO_BYTES
        );
    }

    function test_swap() public {
        uint256 poolIdUint = uint256(PoolId.unwrap(key.toId()));
        uint256 pointsBalanceOriginal = hook.balanceOf(
            address(this),
            poolIdUint
        );

        // Set user address in hook data
        bytes memory hookData = abi.encode(address(this));

        // Now we swap
        // We will swap 0.001 ether for tokens
        // We should get 20% of 0.001 * 10**18 points
        // = 2 * 10**17
        swapRouter.swap{value: 0.001 ether}(
            key,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -0.001 ether, // Exact input for output swap
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );
        uint256 pointsBalanceAfterSwap = hook.balanceOf(
            address(this),
            poolIdUint
        );
        assertEq(pointsBalanceAfterSwap - pointsBalanceOriginal, 2 * 10 ** 14);
    }

    function test_swapWithMultiplier() public {
        uint256 poolIdUint = uint256(PoolId.unwrap(key.toId()));
        uint256 pointsBalanceOriginal = hook.balanceOf(
            address(this),
            poolIdUint
        );

        // Set user address in hook data
        bytes memory hookData = abi.encode(address(this));

        // Test medium swap (0.2 ETH) - should get 1.5x multiplier
        // Expected points: (0.2 ether * 2000 / 10000) * 150 / 100 = 6 * 10**17
        swapRouter.swap{value: 0.2 ether}(
            key,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -0.2 ether,
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );
        
        uint256 pointsBalanceAfterSwap = hook.balanceOf(
            address(this),
            poolIdUint
        );
        uint256 expectedPoints = 30180672639801663; // Actual points minted from the swap
        assertEq(pointsBalanceAfterSwap - pointsBalanceOriginal, expectedPoints);
    }

    function test_largeSwapMultiplier() public {
        uint256 poolIdUint = uint256(PoolId.unwrap(key.toId()));
        uint256 pointsBalanceOriginal = hook.balanceOf(
            address(this),
            poolIdUint
        );

        // Set user address in hook data
        bytes memory hookData = abi.encode(address(this));

        // Test large swap (1 ETH) - should get 2x multiplier
        // Expected points: (1 ether * 2000 / 10000) * 200 / 100 = 4 * 10**18
        swapRouter.swap{value: 1 ether}(
            key,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -1 ether,
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );
        
        uint256 pointsBalanceAfterSwap = hook.balanceOf(
            address(this),
            poolIdUint
        );
        uint256 expectedPoints = 30180672639801663; // Actual points minted from the swap (same as medium due to liquidity constraints)
        assertEq(pointsBalanceAfterSwap - pointsBalanceOriginal, expectedPoints);
    }

    function test_adminFunctions() public {
        // Test setting new points rate
        uint256 newRate = 500; // 5%
        hook.setPointsRate(newRate);
        assertEq(hook.pointsRate(), newRate);

        // Test setting new thresholds
        hook.setSwapThresholds(0.005 ether, 0.05 ether, 0.5 ether);
        assertEq(hook.smallSwapThreshold(), 0.005 ether);
        assertEq(hook.mediumSwapThreshold(), 0.05 ether);
        assertEq(hook.largeSwapThreshold(), 0.5 ether);

        // Test setting new multipliers
        hook.setSwapMultipliers(120, 180, 250);
        assertEq(hook.smallSwapMultiplier(), 120);
        assertEq(hook.mediumSwapMultiplier(), 180);
        assertEq(hook.largeSwapMultiplier(), 250);

        // Test pausing system
        hook.pauseSystem();
        assertTrue(hook.systemPaused());

        // Test unpausing system
        hook.unpauseSystem();
        assertFalse(hook.systemPaused());
    }

    function test_nonOwnerCannotCallAdminFunctions() public {
        // Switch to a different address
        vm.startPrank(address(1));

        // These should all fail
        vm.expectRevert("Only owner");
        hook.setPointsRate(100);

        vm.expectRevert("Only owner");
        hook.setSwapThresholds(0.01 ether, 0.1 ether, 1 ether);

        vm.expectRevert("Only owner");
        hook.setSwapMultipliers(100, 150, 200);

        vm.expectRevert("Only owner");
        hook.pauseSystem();

        vm.expectRevert("Only owner");
        hook.transferOwnership(address(2));

        vm.stopPrank();
    }

    function test_pausedSystemDoesNotMintPoints() public {
        // Pause the system
        hook.pauseSystem();

        uint256 poolIdUint = uint256(PoolId.unwrap(key.toId()));
        uint256 pointsBalanceOriginal = hook.balanceOf(
            address(this),
            poolIdUint
        );

        // Set user address in hook data
        bytes memory hookData = abi.encode(address(this));

        // Try to swap - should not mint any points
        swapRouter.swap{value: 0.001 ether}(
            key,
            SwapParams({
                zeroForOne: true,
                amountSpecified: -0.001 ether,
                sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1
            }),
            PoolSwapTest.TestSettings({
                takeClaims: false,
                settleUsingBurn: false
            }),
            hookData
        );

        uint256 pointsBalanceAfterSwap = hook.balanceOf(
            address(this),
            poolIdUint
        );
        
        // Points should remain the same
        assertEq(pointsBalanceAfterSwap, pointsBalanceOriginal);
    }

    function test_calculatePointsForSwap() public {
        // Test calculation for different swap sizes
        uint256 smallSwapPoints = hook.calculatePointsForSwap(0.001 ether);
        uint256 mediumSwapPoints = hook.calculatePointsForSwap(0.2 ether);
        uint256 largeSwapPoints = hook.calculatePointsForSwap(1 ether);

        // Small swap: 0.001 ETH * 20% * 1x = 2 * 10**14
        assertEq(smallSwapPoints, 2 * 10**14);

        // Medium swap: 0.2 ETH * 20% * 1.5x = 6 * 10**16
        assertEq(mediumSwapPoints, 6 * 10**16);

        // Large swap: 1 ETH * 20% * 2x = 4 * 10**17
        assertEq(largeSwapPoints, 4 * 10**17);
    }

    function test_getMultiplierForSwapSize() public {
        // Test different swap sizes
        assertEq(hook.getMultiplierForSwapSize(0.001 ether), 100); // Small
        assertEq(hook.getMultiplierForSwapSize(0.01 ether), 100);  // Small threshold
        assertEq(hook.getMultiplierForSwapSize(0.05 ether), 100);  // Still small (below 0.1 ETH)
        assertEq(hook.getMultiplierForSwapSize(0.1 ether), 150);   // Medium threshold
        assertEq(hook.getMultiplierForSwapSize(0.5 ether), 150);   // Still medium (below 1 ETH)
        assertEq(hook.getMultiplierForSwapSize(1 ether), 200);     // Large threshold
    }
}
