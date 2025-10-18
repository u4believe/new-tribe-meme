# Meme Launchpad - Intuition Testnet

A complete Solidity smart contract system for launching meme tokens with bonding curve mechanics and automatic DEX migration on the Intuition Testnet.

## 🚀 Features

- **Bonding Curve Pricing**: Dynamic token pricing that increases with each purchase
- **1% Slippage Fee**: All bonding curve purchases include a 1% fee sent to treasury
- **Automatic DEX Migration**: Tokens automatically migrate to DEX when market cap threshold is reached
- **TRUST Token Integration**: Uses TTRUST as the base currency for purchases
- **Supply Tier System**: Different base fees for different supply ranges

## 📋 Contract Architecture

### Core Contracts

1. **MemeLaunchpadFactory** - Main factory contract for deploying meme tokens
2. **MemeToken** - ERC20 token contract with bonding curve support
3. **LiquidityMigrator** - Handles DEX migration when thresholds are met

### Key Components

- **Bonding Curve**: `P = a + b * S` where P is price, a is base fee, S is tokens sold, b = 0.00000000001533
- **Slippage Fee**: 1% fee on all bonding curve purchases sent to treasury
- **Migration Threshold**: 49,000 TTRUST market cap
- **Supply Tiers**: Different base fees for 1M, 10M, 100M, and 1B token supplies

## 🛠️ Deployment

### Prerequisites

- Foundry installed
- Private key for deployment wallet
- TTRUST tokens in deployment wallet

### Deploy to Intuition Testnet

```bash
# Set your private key
export PRIVATE_KEY=your_private_key_here

# Deploy contracts
forge create --rpc-url https://testnet.rpc.intuition.systems \
  --private-key $PRIVATE_KEY \
  --chain 13579 \
  src/LiquidityMigrator.sol:LiquidityMigrator

# Deploy factory (replace LIQUIDITY_MIGRATOR_ADDRESS)
forge create --rpc-url https://testnet.rpc.intuition.systems \
  --private-key $PRIVATE_KEY \
  --chain 13579 \
  --constructor-args TRUST_TOKEN_ADDRESS TREASURY_WALLET_ADDRESS LIQUIDITY_MIGRATOR_ADDRESS \
  src/MemeLaunchpadFactory.sol:MemeLaunchpadFactory
```

### Using Deployment Script

```bash
# Deploy all contracts
forge script script/Deploy.s.sol:Deploy --rpc-url https://testnet.rpc.intuition.systems --broadcast --verify

# Deploy test token
forge script script/Deploy.s.sol:Deploy --sig "deployTestToken()" --rpc-url https://testnet.rpc.intuition.systems --broadcast
```

## 🧪 Testing

Run the comprehensive test suite:

```bash
# Run all tests
forge test

# Run specific test
forge test --match-test testTokenCreation

# Run tests with verbose output
forge test -vvv

# Run tests on specific fork
forge test --fork-url https://testnet.rpc.intuition.systems
```

## 📖 Usage

### Creating a Meme Token

1. **Approve Factory**: Approve the factory to spend your TTRUST tokens
2. **Deploy Token**: Call `deployMemeToken(name, symbol, maxSupply)`

```solidity
// Approve factory to spend TTRUST
IERC20(TRUST_TOKEN).approve(factoryAddress, creationFee);

// Deploy token
address tokenAddress = factory.deployMemeToken(
    "My Meme Token",
    "MMT",
    10000000 * 10**18 // 10M tokens
);
```

### Buying Tokens

Users can buy tokens using the bonding curve (includes 1% slippage fee):

```solidity
// Preview TRUST cost before buying
(uint256 trustNeeded, uint256 slippageFee) = factory.estimateBuyCost(tokenAddress, tokenAmount);

// Approve factory to spend TTRUST
IERC20(TRUST_TOKEN).approve(factoryAddress, trustNeeded);

// Buy tokens (1% slippage fee automatically deducted)
uint256 tokensReceived = factory.buyTokens(tokenAddress, trustNeeded);
```

### Token Allocations

- **Bonding Curve**: 100% (available for purchase through bonding curve)

### Migration Process

Tokens automatically migrate to DEX when:
1. Market cap reaches 49,000 TTRUST
2. All bonding curve tokens are sold

## ⚙️ Configuration

### Network Details

- **Chain ID**: 13579
- **RPC URL**: https://testnet.rpc.intuition.systems
- **Native Currency**: TTRUST
- **Block Explorer**: https://testnet.explorer.intuition.systems

### Contract Addresses (Post-Deployment)

After deployment, update these addresses:

```solidity
address constant LIQUIDITY_MIGRATOR = // Deployed address
address constant MEME_FACTORY = // Deployed address
```

### Supply Tiers

| Max Supply Range | Base Fee (a) |
|------------------|--------------|
| 1,000,000        | 0.1          |
| 10,000,000       | 0.01         |
| 100,000,000      | 0.001        |
| 1,000,000,000    | 0.0001       |

## 🔒 Security Features

### **Contract-Level Security**
- **✅ Reentrancy Protection**: All critical functions use `nonReentrant` modifier
- **✅ Overflow/Underflow Protection**: Solidity ^0.8.19 provides built-in checked arithmetic
- **✅ Access Control**: Only authorized contracts can mint tokens and trigger migrations

### **Function-Level Validation**
- **✅ Input Bounds**: Creator maxSupply validated within 1M-1B token range
- **✅ Address Validation**: Zero address checks on all critical functions
- **✅ Balance Checks**: Sufficient token/TRUST balances before transfers
- **✅ Allowance Verification**: Proper ERC20 allowance checks before spending

### **Security Architecture**
- **MemeLaunchpadFactory**: `nonReentrant` on `deployMemeToken()` and `buyTokens()`
- **LiquidityMigrator**: `nonReentrant` on `migrateToken()`
- **MemeToken**: Inherits `ReentrancyGuard` for additional protection

## 🎯 Token Economics

### Bonding Curve Formula

```
P = a + b * S
Where:
- P = Current token price in $TRUST
- a = Base fee (depends on max supply)
- S = Total tokens sold (supply bought so far)
- b = Slope constant = 0.00000000001533
```

### Base Fee by Supply Range

| Max Supply Range | Base Fee (a) |
|------------------|--------------|
| 1,000,000        | 0.1          |
| 10,000,000       | 0.01         |
| 100,000,000      | 0.001        |
| 1,000,000,000    | 0.0001       |

### Price Calculation

```solidity
uint256 currentPrice = baseFee + ((SLOPE * tokensSold) / 10**18);
```

### Cost Estimation

Preview TRUST cost before purchasing:

```solidity
// Estimate total TRUST needed for token purchase
(uint256 trustNeeded, uint256 slippageFee) = factory.estimateBuyCost(tokenAddress, tokenAmount);

// trustNeeded = Total TRUST including 1% slippage fee
// slippageFee = 1% fee amount that goes to treasury
```

### Market Cap Calculation

```
MarketCap = P * MaxSupply
```

### Slippage Fee

All bonding curve purchases include a 1% slippage fee that is automatically sent to the treasury:

```solidity
uint256 slippageFee = (trustAmount * 100) / 10000; // 1% of transaction
uint256 trustAfterSlippage = trustAmount - slippageFee;
```

## 🚦 Migration Mechanics

### Automatic Migration

When a token reaches the migration threshold:

1. **Threshold Check**: Market cap >= 49,000 TTRUST
2. **Liquidity Creation**: Creates DEX pair with available liquidity
3. **Token Lock**: Prevents further bonding curve purchases
4. **DEX Listing**: Token becomes tradeable on DEX

### Manual Migration

Creators can trigger migration if all bonding curve tokens are sold:

```solidity
// Check if ready for migration
bool ready = token.isReadyForMigration();

// Trigger migration (if implemented)
liquidityMigrator.migrateToken(tokenAddress, currentPrice, maxSupply);
```

## 📊 Monitoring

### Key Metrics

- **Current Price**: `factory.getCurrentPrice(tokenAddress)`
- **Market Cap**: `factory.getMarketCap(tokenAddress)`
- **Tokens Sold**: `factory.getTokenInfo(tokenAddress).tokensSold`
- **Cost Preview**: `factory.estimateBuyCost(tokenAddress, amount)` for purchase planning

### Events to Monitor

- `MemeTokenCreated`: New token deployment
- `TokensBought`: Bonding curve purchases (includes slippage fee)
- `TokenMigrated`: DEX migration events
- `MigratedToDEX`: Simplified migration event with token and pair addresses
- `FeePaid`: Creation fees collected

## 🛠️ Development

### Project Structure

```
├── src/
│   ├── MemeLaunchpadFactory.sol    # Main factory contract
│   ├── MemeToken.sol              # Token contract with bonding curve support
│   └── LiquidityMigrator.sol      # DEX migration handler
├── script/
│   └── Deploy.s.sol              # Deployment scripts
├── test/
│   └── MemeLaunchpadTest.t.sol   # Comprehensive tests
└── README.md                     # This file
```

### Adding New Features

1. **Extend Factory**: Add new functions to `MemeLaunchpadFactory`
2. **Update Token**: Modify `MemeToken` for new allocation schemes
3. **Test Changes**: Add tests for new functionality
4. **Deploy**: Update deployment scripts

## 🤝 Contributing

1. Fork the repository
2. Create feature branch
3. Add tests for new features
4. Ensure all tests pass
5. Submit pull request

## 📄 License

MIT License - see LICENSE file for details

## ⚠️ Disclaimer

This is experimental software for the Intuition Testnet. Use at your own risk. Always test thoroughly before mainnet deployment.

## 🔗 Links

- [Intuition Testnet Explorer](https://testnet.explorer.intuition.systems)
- [TRUST Token Contract](https://testnet.explorer.intuition.systems/address/0x4200000000000000000000000000000000000006)
- [Foundry Documentation](https://book.getfoundry.sh/)
