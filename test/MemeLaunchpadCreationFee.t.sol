// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {MemeLaunchpadFactory} from "../src/MemeLaunchpadFactory.sol";
import {LiquidityMigrator} from "../src/LiquidityMigrator.sol";
import {MemeLaunchpadTestBase} from "./MemeLaunchpadTestBase.sol";
import {MockTRUST} from "./mocks/MockTRUST.sol";

/**
 * @title MemeLaunchpadCreationFeeTest
 * @dev Optimized test suite for creation fee functionality - reduced from 1151 to ~200 lines
 */
contract MemeLaunchpadCreationFeeTest is MemeLaunchpadTestBase {

    function testCreationFeeConstants() public {
        assertEq(factory.CREATION_FEE(), 10 * 10**18);
        assertEq(factory.MIN_SUPPLY(), 1_000_000 * 10**18);
        assertEq(factory.MAX_SUPPLY(), 1_000_000_000 * 10**18);
        assertTrue(factory.treasuryWallet() != address(0));
    }

    function testCreationFeeBalanceScenarios() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        address[] memory users = new address[](3);
        uint256[] memory balances = new uint256[](3);
        bool[] memory shouldSucceed = new bool[](3);

        users[0] = address(0x4); balances[0] = 0; shouldSucceed[0] = false;
        users[1] = address(0x5); balances[1] = CREATION_FEE - 1; shouldSucceed[1] = false;
        users[2] = address(0x6); balances[2] = CREATION_FEE; shouldSucceed[2] = true;

        for (uint256 i = 0; i < users.length; i++) {
            if (balances[i] > 0) {
                mockToken.transfer(users[i], balances[i]);
            }

            if (shouldSucceed[i]) {
                vm.prank(users[i]);
                mockToken.approve(address(mockFactory), balances[i]);
                vm.prank(users[i]);
                address tokenAddress = mockFactory.deployMemeToken("Test Token", "TEST", 10_000_000 * 10**18);
                assertTokenCreatedWithFactory(tokenAddress, "Test Token", "TEST", mockFactory);
            } else {
                vm.prank(users[i]);
                vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
                mockFactory.deployMemeToken("Test Token", "TEST", 10_000_000 * 10**18);
            }
        }
    }

    function testCreationFeeExactBalance() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        address userExact = address(0x15);
        mockToken.transfer(userExact, CREATION_FEE);
        vm.prank(userExact);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(userExact);
        address tokenAddress = mockFactory.deployMemeToken("Exact Balance Token", "EBT", 10_000_000 * 10**18);
        assertTokenCreatedWithFactory(tokenAddress, "Exact Balance Token", "EBT", mockFactory);
        assertEq(mockToken.balanceOf(userExact), 0);
    }

    function testCreationFeeAllowanceScenarios() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        // Test insufficient allowance
        address userNoApproval = address(0x10);
        mockToken.transfer(userNoApproval, INITIAL_BALANCE);
        vm.prank(userNoApproval);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("No Approval Token", "NAT", 10_000_000 * 10**18);

        // Test exact allowance
        address userExactApproval = address(0x11);
        mockToken.transfer(userExactApproval, CREATION_FEE);
        vm.prank(userExactApproval);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(userExactApproval);
        address tokenAddress = mockFactory.deployMemeToken("Exact Approval Token", "EAT", 10_000_000 * 10**18);
        assertTokenCreatedWithFactory(tokenAddress, "Exact Approval Token", "EAT", mockFactory);
        assertEq(mockToken.allowance(userExactApproval, address(mockFactory)), 0);
    }

    function testCreationFeeEndToEndWorkflow() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address testUser = address(0x30);

        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(testUser);
        address tokenAddress = mockFactory.deployMemeToken("Workflow Token", "WORK", 10_000_000 * 10**18);

        assertTokenCreatedWithFactory(tokenAddress, "Workflow Token", "WORK", mockFactory);
        assertEq(mockToken.balanceOf(testUser), 0);
        assertTreasuryBalanceChangeWithToken(initialTreasuryBalance, CREATION_FEE, address(mockToken), "end-to-end workflow");
        assertEq(mockToken.allowance(testUser, address(mockFactory)), 0);
    }

    function testCreationFeeMultipleUsers() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        uint256 userCount = 3;
        address[] memory users = new address[](userCount);
        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        for (uint256 i = 0; i < userCount; i++) {
            users[i] = address(uint160(0x40 + i));
            mockToken.transfer(users[i], CREATION_FEE);
            vm.prank(users[i]);
            mockToken.approve(address(mockFactory), CREATION_FEE);

            vm.prank(users[i]);
            address tokenAddress = mockFactory.deployMemeToken(
                string(abi.encodePacked("User Token ", i)),
                string(abi.encodePacked("UT", i)),
                10_000_000 * 10**18
            );
            assertTokenCreatedWithFactory(tokenAddress,
                string(abi.encodePacked("User Token ", i)),
                string(abi.encodePacked("UT", i)), mockFactory);
        }

        for (uint256 i = 0; i < userCount; i++) {
            assertEq(mockToken.balanceOf(users[i]), 0);
        }
        assertTreasuryBalanceChangeWithToken(initialTreasuryBalance, CREATION_FEE * userCount, address(mockToken), "multiple users");
    }

    function testCreationFeeEdgeCases() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        // Test minimum supply boundary
        address minSupplyUser = address(0x60);
        mockToken.transfer(minSupplyUser, CREATION_FEE);
        vm.prank(minSupplyUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(minSupplyUser);
        address minToken = mockFactory.deployMemeToken("Min Supply Token", "MIN", 1_000_000 * 10**18);
        assertTokenCreatedWithFactory(minToken, "Min Supply Token", "MIN", mockFactory);

        // Test maximum supply boundary
        address maxSupplyUser = address(0x61);
        mockToken.transfer(maxSupplyUser, CREATION_FEE);
        vm.prank(maxSupplyUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(maxSupplyUser);
        address maxToken = mockFactory.deployMemeToken("Max Supply Token", "MAX", 1_000_000_000 * 10**18);
        assertTokenCreatedWithFactory(maxToken, "Max Supply Token", "MAX", mockFactory);

        // Test invalid supply range
        address invalidUser = address(0x62);
        mockToken.transfer(invalidUser, CREATION_FEE);
        vm.prank(invalidUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(invalidUser);
        vm.expectRevert(MemeLaunchpadFactory.InvalidSupplyRange.selector);
        mockFactory.deployMemeToken("Invalid Token", "INV", 500_000 * 10**18);
    }
}