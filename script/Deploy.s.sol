// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console2} from "forge-std/Script.sol";
import {MemeLaunchpadFactory} from "../src/MemeLaunchpadFactoryDeploy.sol";
import {MemeToken} from "../src/MemeToken.sol";
import {LiquidityMigrator} from "../src/LiquidityMigrator.sol";

/**
 * @title Deploy
 * @dev Deployment script for Meme Launchpad system on Intuition Testnet
 */
contract Deploy is Script {
    // Intuition Testnet Configuration
    address constant TRUST_TOKEN = 0x4200000000000000000000000000000000000006; // TTRUST token address
    address constant TREASURY_WALLET = 0xD4F79436a2a69C70127570749dc39Ae5D5C0c646;
    address constant DEX_FACTORY = 0x1111111111111111111111111111111111111111; // Temporary DEX factory placeholder

    // Deployed contract addresses
    MemeLaunchpadFactory public launchpad;
    LiquidityMigrator public liquidityMigrator;

    function setUp() public {}

    /**
     * @dev Deploy all contracts to Intuition Testnet
     */
    function run() public {
        // Get private key for deployment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        console2.log("Starting deployment to Intuition Testnet...");
        console2.log("Chain ID:", block.chainid);
        console2.log("Deployer:", vm.addr(deployerPrivateKey));

        vm.startBroadcast(deployerPrivateKey);

        // Deploy LiquidityMigrator first
        liquidityMigrator = new LiquidityMigrator(
            TRUST_TOKEN,
            TREASURY_WALLET,
            DEX_FACTORY
        );

        console2.log("LiquidityMigrator deployed at:", address(liquidityMigrator));

        // Deploy MemeLaunchpadFactory
        launchpad = new MemeLaunchpadFactory(
            TRUST_TOKEN,
            TREASURY_WALLET,
            address(liquidityMigrator)
        );

        console2.log("MemeLaunchpadFactory deployed at:", address(launchpad));

        vm.stopBroadcast();

        console2.log("\n=== Deployment Summary ===");
        console2.log("Network: Intuition Testnet");
        console2.log("Chain ID: 13579");
        console2.log("TRUST Token:", TRUST_TOKEN);
        console2.log("Treasury Wallet:", TREASURY_WALLET);
        console2.log("Liquidity Migrator:", address(liquidityMigrator));
        console2.log("Launchpad Factory:", address(launchpad));

        console2.log("\n=== Next Steps ===");
        console2.log("1. Verify contracts on block explorer");
        console2.log("2. Update DEX_FACTORY address when available");
        console2.log("3. Test token creation and bonding curve");
        console2.log("4. Deploy initial meme tokens");
    }

    /**
     * @dev Deploy using Intuition Testnet profile
     */
    function deploy() public {
        // Use the intuition_testnet profile
        vm.createSelectFork("intuition_testnet");

        // Get private key for deployment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        console2.log("Starting deployment using Intuition Testnet profile...");
        console2.log("Chain ID:", block.chainid);
        console2.log("Deployer:", vm.addr(deployerPrivateKey));

        vm.startBroadcast(deployerPrivateKey);

        // Deploy LiquidityMigrator first
        liquidityMigrator = new LiquidityMigrator(
            TRUST_TOKEN,
            TREASURY_WALLET,
            DEX_FACTORY
        );

        console2.log("LiquidityMigrator deployed at:", address(liquidityMigrator));

        // Deploy MemeLaunchpadFactory
        launchpad = new MemeLaunchpadFactory(
            TRUST_TOKEN,
            TREASURY_WALLET,
            address(liquidityMigrator)
        );

        console2.log("MemeLaunchpadFactory deployed at:", address(launchpad));

        vm.stopBroadcast();

        console2.log("\n=== Deployment Summary ===");
        console2.log("Network: Intuition Testnet");
        console2.log("Chain ID: 13579");
        console2.log("TRUST Token:", TRUST_TOKEN);
        console2.log("Treasury Wallet:", TREASURY_WALLET);
        console2.log("Liquidity Migrator:", address(liquidityMigrator));
        console2.log("Launchpad Factory:", address(launchpad));

        console2.log("\n=== Verification Commands ===");
        console2.log("Verify LiquidityMigrator:");
        console2.log("forge verify-contract", address(liquidityMigrator), "src/LiquidityMigrator.sol:LiquidityMigrator --chain intuition_testnet");
        console2.log("Verify MemeLaunchpadFactory:");
        console2.log("forge verify-contract", address(launchpad), "src/MemeLaunchpadFactory.sol:MemeLaunchpadFactory --chain intuition_testnet");

        console2.log("\n=== Next Steps ===");
        console2.log("1. Test token creation and bonding curve");
        console2.log("2. Deploy initial meme tokens");
        console2.log("3. Update DEX_FACTORY address when DEX is available");
    }

    /**
     * @dev Deploy a test meme token
     */
    function deployTestToken() public {
        // Get private key for deployment
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        // Deploy contracts first if not already deployed
        if (address(launchpad) == address(0)) {
            vm.startBroadcast(deployerPrivateKey);

            liquidityMigrator = new LiquidityMigrator(
                TRUST_TOKEN,
                TREASURY_WALLET,
                DEX_FACTORY
            );

            launchpad = new MemeLaunchpadFactory(
                TRUST_TOKEN,
                TREASURY_WALLET,
                address(liquidityMigrator)
            );

            vm.stopBroadcast();
        }

        console2.log("Deploying test meme token...");

        vm.startBroadcast(deployerPrivateKey);

        // Deploy a test token with 10M max supply
        address testToken = launchpad.deployMemeToken(
            "Test Meme Token",
            "TMT",
            10_000_000 * 10**18
        );

        vm.stopBroadcast();

        console2.log("Test token deployed at:", testToken);

        // Log token info
        MemeLaunchpadFactory.TokenInfo memory tokenInfo = launchpad.getTokenInfo(testToken);

        console2.log("\n=== Test Token Info ===");
        console2.log("Address:", tokenInfo.tokenAddress);
        console2.log("Creator:", tokenInfo.creator);
        console2.log("Name:", tokenInfo.name);
        console2.log("Symbol:", tokenInfo.symbol);
        console2.log("Max Supply:", tokenInfo.maxSupply);
        console2.log("Base Fee:", tokenInfo.baseFee);
        console2.log("Tokens Sold:", tokenInfo.tokensSold);
        console2.log("Creation Time:", tokenInfo.creationTime);
        console2.log("Exists:", tokenInfo.exists);

        // Log current price and market cap
        uint256 currentPrice = launchpad.getCurrentPrice(testToken);
        uint256 marketCap = launchpad.getMarketCap(testToken);

        console2.log("Current Price:", currentPrice);
        console2.log("Current Market Cap:", marketCap);
    }
}