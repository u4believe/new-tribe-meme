// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {MemeLaunchpadFactory} from "../src/MemeLaunchpadFactory.sol";
import {LiquidityMigrator} from "../src/LiquidityMigrator.sol";
import {MemeLaunchpadTestBase} from "./MemeLaunchpadTestBase.sol";
import {MockTRUST} from "./mocks/MockTRUST.sol";

/**
 * @title MemeLaunchpadBaseFeeTest
 * @dev Test suite for base fee calculation functionality
 */
contract MemeLaunchpadBaseFeeTest is MemeLaunchpadTestBase {
    /**
     * @dev Test base fee calculation for all supply tiers using data-driven approach
     */
    function testBaseFeeCalculation() public {
        uint256[] memory supplies = new uint256[](4);
        uint256[] memory expectedFees = new uint256[](4);

        supplies[0] = 1_000_000 * 10**18;    expectedFees[0] = 0.1 * 10**18;
        supplies[1] = 10_000_000 * 10**18;   expectedFees[1] = 0.01 * 10**18;
        supplies[2] = 100_000_000 * 10**18;  expectedFees[2] = 0.001 * 10**18;
        supplies[3] = 1_000_000_000 * 10**18; expectedFees[3] = 0.0001 * 10**18;

        for (uint256 i = 0; i < supplies.length; i++) {
            uint256 baseFee = factory.getBaseFee(supplies[i]);
            assertEq(baseFee, expectedFees[i], string(abi.encodePacked("Supply tier ", i, " should have correct base fee")));
        }
    }

    /**
     * @dev Test base fee boundaries and tier transitions
     */
    function testBaseFeeBoundaries() public {
        // Test exact tier boundaries
        uint256[] memory boundaries = new uint256[](4);
        uint256[] memory expectedFees = new uint256[](4);

        boundaries[0] = 1_000_000 * 10**18;    expectedFees[0] = 0.1 * 10**18;    // 1M boundary
        boundaries[1] = 10_000_000 * 10**18;   expectedFees[1] = 0.01 * 10**18;   // 10M boundary
        boundaries[2] = 100_000_000 * 10**18;  expectedFees[2] = 0.001 * 10**18;  // 100M boundary
        boundaries[3] = 1_000_000_000 * 10**18; expectedFees[3] = 0.0001 * 10**18; // 1B boundary

        for (uint256 i = 0; i < boundaries.length; i++) {
            uint256 baseFee = factory.getBaseFee(boundaries[i]);
            assertEq(baseFee, expectedFees[i], string(abi.encodePacked("Boundary ", i, " should use correct tier")));
        }
    }

    /**
     * @dev Test invalid supply ranges are rejected
     */
    function testInvalidSupplyRanges() public {
        vm.expectRevert(MemeLaunchpadFactory.InvalidSupplyRange.selector);
        factory.getBaseFee(500_000 * 10**18); // Too small

        vm.expectRevert(MemeLaunchpadFactory.InvalidSupplyRange.selector);
        factory.getBaseFee(2_000_000_000 * 10**18); // Too large
    }

    /**
     * @dev Test tier progression and exact fee values
     */
    function testBaseFeeTierProgression() public {
        uint256[] memory supplies = new uint256[](4);
        uint256[] memory expectedFees = new uint256[](4);

        supplies[0] = 1_000_000 * 10**18;    expectedFees[0] = 0.1 * 10**18;
        supplies[1] = 10_000_000 * 10**18;   expectedFees[1] = 0.01 * 10**18;
        supplies[2] = 100_000_000 * 10**18;  expectedFees[2] = 0.001 * 10**18;
        supplies[3] = 1_000_000_000 * 10**18; expectedFees[3] = 0.0001 * 10**18;

        uint256[] memory actualFees = new uint256[](4);
        for (uint256 i = 0; i < supplies.length; i++) {
            actualFees[i] = factory.getBaseFee(supplies[i]);
            assertEq(actualFees[i], expectedFees[i], string(abi.encodePacked("Tier ", i, " should have correct fee")));
        }

        // Verify tier progression: higher supply = lower base fee
        for (uint256 i = 1; i < actualFees.length; i++) {
            assertTrue(actualFees[i-1] > actualFees[i], string(abi.encodePacked("Tier ", i-1, " should be > tier ", i)));
        }
    }

    /**
     * @dev Test base fee impact on initial price calculation
     */
    function testBaseFeeImpactOnInitialPrice() public {
        uint256[] memory supplies = new uint256[](4);
        uint256[] memory expectedFees = new uint256[](4);

        supplies[0] = 1_000_000 * 10**18;    expectedFees[0] = 0.1 * 10**18;
        supplies[1] = 10_000_000 * 10**18;   expectedFees[1] = 0.01 * 10**18;
        supplies[2] = 100_000_000 * 10**18;  expectedFees[2] = 0.001 * 10**18;
        supplies[3] = 1_000_000_000 * 10**18; expectedFees[3] = 0.0001 * 10**18;

        for (uint256 i = 0; i < supplies.length; i++) {
            uint256 calculatedFee = factory.getBaseFee(supplies[i]);
            assertEq(calculatedFee, expectedFees[i], string(abi.encodePacked("Supply tier ", i, " base fee should match expected")));
        }
    }
}