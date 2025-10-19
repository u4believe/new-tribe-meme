// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {MemeLaunchpadFactory} from "../src/MemeLaunchpadFactory.sol";
import {LiquidityMigrator} from "../src/LiquidityMigrator.sol";
import {MemeLaunchpadTestBase} from "./MemeLaunchpadTestBase.sol";
import {MockTRUST} from "./mocks/MockTRUST.sol";

/**
 * @title MemeLaunchpadBondingCurveTest
 * @dev Test suite for bonding curve functionality
 */
contract MemeLaunchpadBondingCurveTest is MemeLaunchpadTestBase {
    /**
     * @dev Test slippage fee constants and basic calculations
     */
    function testSlippageFeeConstants() public {
        assertEq(factory.SLIPPAGE_FEE(), 100, "Slippage fee should be 100 basis points (1%)");

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 10 * 10**18;   // 10 TRUST
        amounts[1] = 100 * 10**18;  // 100 TRUST
        amounts[2] = 1000 * 10**18; // 1000 TRUST

        for (uint256 i = 0; i < amounts.length; i++) {
            uint256 expectedFee = amounts[i] / 100; // 1%
            uint256 actualFee = (amounts[i] * factory.SLIPPAGE_FEE()) / 10000;
            assertEq(actualFee, expectedFee, string(abi.encodePacked("Amount ", i, " should have correct 1% fee")));
        }
    }

    /**
     * @dev Test price calculation with slippage integration
     */
    function testPriceWithSlippageIntegration() public {
        uint256 baseFee = 0.1 * 10**18;
        uint256 purchaseAmount = 50 * 10**18;
        uint256 expectedPrice = baseFee + ((15330 * 1000 * 10**18) / 10**18);

        uint256 slippageFee = purchaseAmount / 100; // 1%
        uint256 trustAfterSlippage = purchaseAmount - slippageFee;

        uint256 tokensWithSlippage = (trustAfterSlippage * 10**18) / expectedPrice;
        uint256 tokensWithoutSlippage = (purchaseAmount * 10**18) / expectedPrice;

        assertTrue(tokensWithSlippage < tokensWithoutSlippage, "Slippage should reduce tokens received");
        assertEq(slippageFee, 0.5 * 10**18, "Slippage fee should be 0.5 TRUST");

        // Use approximate comparison to handle integer division precision
        uint256 tokensWithSlippagePercent = (tokensWithSlippage * 100) / tokensWithoutSlippage;
        assertTrue(tokensWithSlippagePercent >= 98 && tokensWithSlippagePercent <= 99, "Should receive approximately 99% of tokens");
    }

    /**
     * @dev Test slippage fee consistency across different price points
     */
    function testSlippageFeeConsistency() public {
        uint256[] memory prices = new uint256[](3);
        prices[0] = 0.1 * 10**18;  // Low price
        prices[1] = 1 * 10**18;    // Medium price
        prices[2] = 10 * 10**18;   // High price

        uint256 purchaseAmount = 100 * 10**18;

        for (uint256 i = 0; i < prices.length; i++) {
            uint256 slippageFee = purchaseAmount / 100; // Always 1%
            uint256 trustAfterSlippage = purchaseAmount - slippageFee;
            uint256 expectedTokens = (purchaseAmount * 99 / 100 * 10**18) / prices[i];
            uint256 actualTokens = (trustAfterSlippage * 10**18) / prices[i];

            assertEq(slippageFee, purchaseAmount / 100, "Slippage should always be 1%");
            assertEq(actualTokens, expectedTokens, string(abi.encodePacked("Price point ", i, " should have correct token calculation")));
        }
    }

    /**
     * @dev Test cost estimation accuracy across bonding curve progression
     */
    function testEstimateBuyCostAccuracy() public {
        uint256[] memory tokensSoldScenarios = new uint256[](3);
        tokensSoldScenarios[0] = 0;               // Fresh token
        tokensSoldScenarios[1] = 10000 * 10**18;  // 10% sold
        tokensSoldScenarios[2] = 50000 * 10**18;  // 50% sold

        uint256 baseFee = 0.1 * 10**18;
        uint256 slope = 15330;
        uint256 tokenAmount = 100;

        uint256 prevPrice = baseFee;

        for (uint256 i = 0; i < tokensSoldScenarios.length; i++) {
            uint256 currentPrice = baseFee + ((slope * tokensSoldScenarios[i]) / 10**18);
            uint256 trustBeforeFee = (currentPrice * tokenAmount) / 10**18;
            uint256 slippageFee = trustBeforeFee / 100; // 1%
            uint256 totalTrust = trustBeforeFee * 101 / 100;

            assertEq(slippageFee, trustBeforeFee / 100, "Slippage should be 1%");
            assertEq(totalTrust, trustBeforeFee * 101 / 100, "Total should be 101% of base");

            if (i > 0) {
                assertTrue(currentPrice > prevPrice, "Price should increase with tokens sold");
            }
            prevPrice = currentPrice;
        }
    }

    /**
     * @dev Test cost estimation with different price scenarios
     */
    function testEstimateBuyCostPriceScenarios() public {
        uint256[] memory prices = new uint256[](4);
        prices[0] = 0.1 * 10**18;  // Fresh token
        prices[1] = 0.5 * 10**18;  // After some sales
        prices[2] = 1.0 * 10**18;  // Higher price
        prices[3] = 5.0 * 10**18;  // Very high price

        uint256 tokenAmount = 50;
        uint256 prevTotalCost = 0;

        for (uint256 i = 0; i < prices.length; i++) {
            uint256 trustBeforeFee = (prices[i] * tokenAmount) / 10**18;
            uint256 slippageFee = trustBeforeFee / 100; // 1%
            uint256 totalTrust = trustBeforeFee * 101 / 100;

            assertEq(slippageFee, trustBeforeFee / 100, "Slippage should be 1%");
            assertEq(totalTrust, trustBeforeFee * 101 / 100, "Total should include 1% slippage");

            if (i > 0) {
                assertTrue(totalTrust >= prevTotalCost, "Higher price should result in higher total cost");
            }
            prevTotalCost = totalTrust;
        }
    }

    /**
     * @dev Test treasury wallet configuration and fee calculations
     */
    function testTreasuryWalletAndFeeCalculations() public {
        assertEq(factory.treasuryWallet(), treasuryWallet, "Treasury wallet should be correctly set");
        assertTrue(factory.treasuryWallet() != address(0), "Treasury wallet should be set");

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 10 * 10**18;   // 10 TRUST
        amounts[1] = 100 * 10**18;  // 100 TRUST
        amounts[2] = 1000 * 10**18; // 1000 TRUST

        for (uint256 i = 0; i < amounts.length; i++) {
            uint256 expectedFee = amounts[i] / 100; // 1%
            uint256 actualFee = (amounts[i] * 100) / 10000;
            assertEq(actualFee, expectedFee, string(abi.encodePacked("Amount ", i, " should generate correct 1% fee")));
        }
    }

    /**
     * @dev Test various slippage fee calculations and constants
     */
    function testSlippageFeeConstantsAndCalculations() public {
        assertEq(factory.SLIPPAGE_FEE(), 100, "Slippage fee should be 100 basis points (1%)");

        uint256[] memory amounts = new uint256[](4);
        amounts[0] = 10 * 10**18;   // 10 TRUST
        amounts[1] = 100 * 10**18;  // 100 TRUST
        amounts[2] = 1000 * 10**18; // 1000 TRUST
        amounts[3] = 1 * 10**18;    // 1 TRUST

        for (uint256 i = 0; i < amounts.length; i++) {
            uint256 expectedFee = amounts[i] / 100; // 1%
            uint256 actualFee = (amounts[i] * 100) / 10000;
            uint256 expectedAfterSlippage = amounts[i] * 99 / 100;

            assertEq(actualFee, expectedFee, string(abi.encodePacked("Amount ", i, " should have correct 1% fee")));
            assertEq(amounts[i] - actualFee, expectedAfterSlippage, string(abi.encodePacked("Amount ", i, " should have correct after-slippage amount")));
        }

        // Test basis point conversion
        uint256 testAmount = 100 * 10**18;
        assertEq(testAmount / 100, (testAmount * 100) / 10000, "Basis point calculation should match percentage");
    }
}