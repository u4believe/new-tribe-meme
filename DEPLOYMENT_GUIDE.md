# 🚀 MemeLaunchpad Deployment Guide - Intuition Testnet

This guide will help you deploy your MemeLaunchpad contracts to the Intuition Testnet.

## 📋 Prerequisites

1. **Foundry**: Make sure you have Foundry installed
2. **Git**: Ensure Git is installed and configured
3. **Network Access**: Ensure you can access the Intuition Testnet RPC

## 🔧 Environment Setup

### 1. Configure Environment Variables

1. Copy the example environment file:
```bash
cp .env.example .env
```

2. Edit `.env` and fill in your actual values:
```bash
# Your deployment private key (without 0x prefix)
PRIVATE_KEY=your_actual_private_key_here

# Block explorer API key from https://intuition-testnet.explorer.caldera.xyz/
EXPLORER_API_KEY=your_actual_api_key_here
```

### 2. Generate Private Key (if needed)

If you don't have a private key for deployment:

```bash
# Generate a new private key
openssl rand -hex 32

# This will output something like: 4f3edf123456789abcdef...
# Use this value (without 0x) in your .env file
```

### 3. Get Block Explorer API Key

1. Visit: https://intuition-testnet.explorer.caldera.xyz/
2. Create an account or sign in
3. Navigate to API keys section
4. Generate a new API key
5. Add it to your `.env` file

## 🚀 Deployment Steps

### Step 1: Test Network Connection

First, let's verify that your network connection works:

```bash
# Test RPC connection
cast chain-id --rpc-url https://testnet.rpc.intuition.systems
```

Expected output: `13579`

### Step 2: Deploy Core Contracts

Deploy the main contracts to Intuition Testnet:

```bash
# Deploy using the custom deployment script
forge script script/Deploy.s.sol:Deploy --rpc-url https://testnet.rpc.intuition.systems --broadcast --verify
```

Or use the profile-based deployment:

```bash
# Deploy using Intuition Testnet profile
forge script script/Deploy.s.sol:Deploy --rpc-url https://testnet.rpc.intuition.systems --private-key $PRIVATE_KEY --broadcast --verify
```

### Step 3: Verify Deployment

After successful deployment, you should see output similar to:

```
Starting deployment to Intuition Testnet...
Chain ID: 13579
Deployer: 0xD4F79436a2a69C70127570749dc39Ae5D5C0c646

LiquidityMigrator deployed at: [CONTRACT_ADDRESS_1]
MemeLaunchpadFactory deployed at: [CONTRACT_ADDRESS_2]

=== Deployment Summary ===
Network: Intuition Testnet
Chain ID: 13579
TRUST Token: 0x4200000000000000000000000000000000000006
Treasury Wallet: 0xD4F79436a2a69C70127570749dc39Ae5D5C0c646
Liquidity Migrator: [CONTRACT_ADDRESS_1]
Launchpad Factory: [CONTRACT_ADDRESS_2]
```

### Step 4: Verify Contracts on Block Explorer

```bash
# Verify LiquidityMigrator
forge verify-contract [LIQUIDITY_MIGRATOR_ADDRESS] src/LiquidityMigrator.sol:LiquidityMigrator --chain intuition_testnet

# Verify MemeLaunchpadFactory
forge verify-contract [LAUNCHPAD_FACTORY_ADDRESS] src/MemeLaunchpadFactory.sol:MemeLaunchpadFactory --chain intuition_testnet
```

### Step 5: Test Token Creation

Deploy a test meme token to verify everything works:

```bash
forge script script/Deploy.s.sol:Deploy --sig "deployTestToken()" --rpc-url https://testnet.rpc.intuition.systems --private-key $PRIVATE_KEY --broadcast
```

## 🧪 Testing Deployment

### Run Tests on Intuition Testnet

```bash
# Run all tests with Intuition Testnet profile
forge test --rpc-url https://testnet.rpc.intuition.systems
```

### Test Specific Functionality

```bash
# Test token creation
forge script script/Deploy.s.sol:Deploy --sig "deployTestToken()" --rpc-url https://testnet.rpc.intuition.systems --private-key $PRIVATE_KEY

# Check contract addresses
cast call [LAUNCHPAD_FACTORY_ADDRESS] "treasuryWallet()" --rpc-url https://testnet.rpc.intuition.systems
cast call [LAUNCHPAD_FACTORY_ADDRESS] "liquidityMigrator()" --rpc-url https://testnet.rpc.intuition.systems
```

## 🔍 Network Information

### Intuition Testnet Details
- **Chain ID**: 13579
- **RPC URL**: https://testnet.rpc.intuition.systems
- **Block Explorer**: https://intuition-testnet.explorer.caldera.xyz/
- **Native Token**: TTRUST (same address as Ethereum mainnet)
- **Gas Token**: TTRUST

### Contract Addresses (After Deployment)
- **TRUST Token**: `0x4200000000000000000000000000000000000006`
- **Treasury Wallet**: `0xD4F79436a2a69C70127570749dc39Ae5D5C0c646`
- **Liquidity Migrator**: `[Deployed Address]`
- **MemeLaunchpad Factory**: `[Deployed Address]`

## 🛠️ Troubleshooting

### Common Issues

1. **"Stack too deep" Error**
   ```bash
   # Use the IR optimizer
   forge build --via-ir
   ```

2. **RPC Connection Issues**
   ```bash
   # Test RPC connection
   cast block-number --rpc-url https://testnet.rpc.intuition.systems
   ```

3. **Insufficient Funds**
   - Ensure your deployer address has TTRUST tokens
   - Get testnet TTRUST from the faucet

4. **Verification Issues**
   - Ensure your EXPLORER_API_KEY is correct
   - Wait for the transaction to be confirmed before verifying

### Getting Testnet Tokens

1. Visit the Intuition Testnet Faucet
2. Connect your wallet
3. Request TTRUST tokens for testing

## 📝 Post-Deployment Steps

### 1. Update DEX Factory Address
When a DEX (like Uniswap V2) is available on Intuition Testnet:

```bash
# Update the DEX factory address in LiquidityMigrator
cast send [LIQUIDITY_MIGRATOR_ADDRESS] "updateDEXFactory(address)" [DEX_FACTORY_ADDRESS] --private-key $PRIVATE_KEY --rpc-url https://testnet.rpc.intuition.systems
```

### 2. Deploy Initial Meme Tokens

```bash
# Deploy your first meme tokens
forge script script/DeployInitialTokens.s.sol --rpc-url https://testnet.rpc.intuition.systems --private-key $PRIVATE_KEY --broadcast
```

### 3. Set Up Frontend

Update your frontend configuration:
```javascript
const CONTRACT_ADDRESSES = {
  LAUNCHPAD_FACTORY: "[LAUNCHPAD_FACTORY_ADDRESS]",
  LIQUIDITY_MIGRATOR: "[LIQUIDITY_MIGRATOR_ADDRESS]",
  TRUST_TOKEN: "0x4200000000000000000000000000000000000006",
  TREASURY_WALLET: "0xD4F79436a2a69C70127570749dc39Ae5D5C0c646"
};
```

## 🔒 Security Considerations

1. **Private Keys**: Never commit your `.env` file to version control
2. **Testnet Only**: This deployment is for testnet - use separate keys for mainnet
3. **Contract Verification**: Always verify contracts on the block explorer
4. **Access Control**: Ensure only authorized addresses can update critical parameters

## 📞 Support

If you encounter issues:

1. Check the troubleshooting section above
2. Verify your network configuration
3. Ensure all environment variables are set correctly
4. Check that your deployer address has sufficient TTRUST tokens

## 🎉 Success!

Your MemeLaunchpad is now deployed on Intuition Testnet! You can:

- ✅ Create meme tokens with various supply ranges
- ✅ Use the bonding curve pricing mechanism
- ✅ Collect creation fees in the treasury
- ✅ Migrate tokens to DEX when threshold is reached
- ✅ Update treasury wallet and other parameters

**Happy deploying! 🚀**