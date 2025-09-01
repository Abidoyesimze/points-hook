# Enhanced Points Hook - Uniswap v4

An advanced "points hook" with multiplier system and admin controls for Uniswap v4 pools.

This hook rewards users with points when they swap ETH for TOKEN, featuring a sophisticated multiplier system that incentivizes larger trades and comprehensive admin controls for system management.

## 🚀 Features

- **Tiered Points System**: Earn more points for larger swaps
- **Admin Controls**: Full system management capabilities
- **Emergency Controls**: Pause/unpause functionality
- **ERC-1155 Points**: Unique points per pool
- **Comprehensive Testing**: Full test coverage
- **Gas Optimized**: Efficient implementation

> **Note**: This is an enhanced version with production-ready features including admin controls and security measures.

## 🎯 How It Works

### Points Calculation

The hook uses a **tiered multiplier system** based on swap size:

**Base Rate**: 20% of ETH spent (configurable by admin)

**Multipliers**:
- **Small swaps** (< 0.01 ETH): 1x multiplier
- **Medium swaps** (0.01-0.1 ETH): 1.5x multiplier  
- **Large swaps** (≥ 0.1 ETH): 2x multiplier

**Formula**: `Points = (ETH Spent × 20%) × Multiplier`

**Examples**:
- 0.001 ETH swap → 0.001 × 20% × 1x = 0.0002 POINTS
- 0.1 ETH swap → 0.1 × 20% × 1.5x = 0.03 POINTS
- 1 ETH swap → 1 × 20% × 2x = 0.4 POINTS

### Points Representation

Points are represented as **ERC-1155 tokens**:

- **Unique per pool**: Each pool gets its own token ID
- **Multi-pool support**: One hook can serve multiple ETH/TOKEN pools
- **Standard compliance**: Full ERC-1155 compatibility for easy integration

**Example**: 
- ETH/USDC pool → Points Token ID: `poolId_1`
- ETH/DAI pool → Points Token ID: `poolId_2`

> **Note**: ERC-1155 was chosen for familiarity, but ERC-6909 could also be used for this purpose.

## ⚙️ Admin Controls

The hook includes comprehensive admin controls for system management:

### Configuration Functions
- `setPointsRate(uint256 newRate)` - Adjust base points rate (max 10%)
- `setSwapThresholds(uint256 small, uint256 medium, uint256 large)` - Configure multiplier thresholds
- `setSwapMultipliers(uint256 small, uint256 medium, uint256 large)` - Adjust multiplier values

### System Management
- `pauseSystem()` - Emergency pause (stops all point minting)
- `unpauseSystem()` - Resume normal operations
- `transferOwnership(address newOwner)` - Transfer admin rights

### View Functions
- `calculatePointsForSwap(uint256 ethAmount)` - Preview points before swapping
- `getMultiplierForSwapSize(uint256 ethAmount)` - Check multiplier for any swap size

### Security Features
- **Owner-only access** to admin functions
- **Rate limits** (max 10% points rate)
- **Validation checks** for all parameters
- **Emergency pause** capability

## 🧪 Testing

The hook includes a comprehensive test suite with **8 test cases**:

```bash
forge test -vv
```

**Test Coverage**:
- ✅ Basic point minting functionality
- ✅ Multiplier system with different swap sizes  
- ✅ Admin function access controls
- ✅ System pause/unpause functionality
- ✅ Point calculation accuracy
- ✅ Multiplier threshold logic
- ✅ Non-owner access restrictions

## 🚀 Usage

### For Users
1. **Include your address** in `hookData` when swapping:
   ```solidity
   bytes memory hookData = abi.encode(yourAddress);
   ```

2. **Swap ETH for TOKEN** - points are automatically minted based on swap size

3. **Check your points** using standard ERC-1155 functions:
   ```solidity
   uint256 points = hook.balanceOf(yourAddress, poolId);
   ```

### For Admins
1. **Deploy the hook** with proper permissions
2. **Configure parameters** using admin functions
3. **Monitor system** through events and view functions
4. **Emergency controls** available if needed

## 🔧 Technical Details

### Hook Implementation

The hook uses the `afterSwap` callback because the exact ETH amount spent is only known after the swap completes.

**Why `afterSwap`?**
- **Slippage protection**: Users may specify 1 ETH but only 0.5 ETH actually swaps
- **Exact vs. approximate swaps**: Uniswap supports both exact-input and exact-output swaps
- **BalanceDelta accuracy**: Only `afterSwap` provides the precise amounts transferred

**BalanceDelta Structure**:
```solidity
struct BalanceDelta {
    int128 amount0;  // ETH amount (negative = spent)
    int128 amount1;  // TOKEN amount (positive = received)
}
```

**Example**: ETH/USDC swap
- `amount0 = -1000000000000000000` (1 ETH spent)
- `amount1 = +1500000000` (1500 USDC received)

### Events

The hook emits comprehensive events for tracking:

```solidity
event PointsMinted(address indexed user, uint256 poolId, uint256 amount, uint256 multiplier);
event PointsRateUpdated(uint256 oldRate, uint256 newRate);
event PointsMultiplierUpdated(uint256 oldMultiplier, uint256 newMultiplier);
event SystemPaused(bool paused);
```

### User Address Resolution

**The Challenge**: Uniswap doesn't directly provide the user's address to hooks.

**The Solution**: Users pass their address via `hookData`.

**Flow**:
```
User → Router → PoolManager → Hook
msg.sender = Router (not user)
sender = Router (not user)  
tx.origin = Relayer (for account abstracted wallets)
```

**hookData Mechanism**:
```solidity
// User encodes their address
bytes memory hookData = abi.encode(userAddress);

// Hook decodes the address
address user = abi.decode(hookData, (address));
```

**Security**: If no valid address is provided, no points are minted.

**Advanced Use Cases**:
- **KYC Verification**: Pass ZK proofs in hookData
- **Referral System**: Include referrer address
- **Custom Logic**: Any arbitrary data for hook processing

## 📋 Summary

This enhanced Points Hook provides a production-ready solution for rewarding users in Uniswap v4 pools with:

- **🎯 Smart Rewards**: Tiered multiplier system incentivizing larger trades
- **⚙️ Full Control**: Comprehensive admin functions for system management  
- **🔒 Security First**: Owner-only access, rate limits, and emergency controls
- **📊 Transparency**: Rich events and view functions for monitoring
- **🧪 Battle Tested**: Complete test suite with 8 comprehensive test cases
- **⚡ Gas Efficient**: Optimized implementation for minimal overhead

Perfect for DeFi protocols looking to implement loyalty programs, trading incentives, or user engagement systems on Uniswap v4.

---

**Built with ❤️ for the Uniswap v4 ecosystem**
