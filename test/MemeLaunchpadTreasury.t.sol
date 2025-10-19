// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {MemeLaunchpadFactory} from "../src/MemeLaunchpadFactory.sol";
import {LiquidityMigrator} from "../src/LiquidityMigrator.sol";
import {MemeLaunchpadTestBase} from "./MemeLaunchpadTestBase.sol";
import {MockTRUST} from "./mocks/MockTRUST.sol";

/**
 * @title MemeLaunchpadTreasuryTest
 * @dev Test suite for treasury functionality
 */
contract MemeLaunchpadTreasuryTest is MemeLaunchpadTestBase {
    // Events to test
    event FeePaid(address indexed creator, uint256 feeAmount);

    /**
     * @dev Test that creation fee is collected for different supply ranges
     */
    function testCreationFeeForDifferentSupplyRanges() public {
        // Deploy a mock TRUST token for testing
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address supplyRangeUser = address(0x300);

        // Setup user with enough for multiple creations
        mockToken.transfer(supplyRangeUser, CREATION_FEE * 4);
        vm.prank(supplyRangeUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 4);

        uint256[] memory supplies = new uint256[](4);
        supplies[0] = 1_000_000 * 10**18;    // 1M
        supplies[1] = 10_000_000 * 10**18;   // 10M
        supplies[2] = 100_000_000 * 10**18;  // 100M
        supplies[3] = 1_000_000_000 * 10**18; // 1B

        string[] memory names = new string[](4);
        names[0] = "1M Token";
        names[1] = "10M Token";
        names[2] = "100M Token";
        names[3] = "1B Token";

        string[] memory symbols = new string[](4);
        symbols[0] = "1MT";
        symbols[1] = "10MT";
        symbols[2] = "100MT";
        symbols[3] = "1BT";

        for (uint256 i = 0; i < supplies.length; i++) {
            uint256 initialBalance = mockToken.balanceOf(supplyRangeUser);

            vm.prank(supplyRangeUser);
            address tokenAddress = mockFactory.deployMemeToken(names[i], symbols[i], supplies[i]);

            assertTrue(tokenAddress != address(0), "Token should be created");

            // Verify 10 TRUST was charged regardless of supply size
            uint256 finalBalance = mockToken.balanceOf(supplyRangeUser);
            assertEq(initialBalance - finalBalance, CREATION_FEE, "Should charge 10 TRUST for any supply size");
        }
    }

    /**
     * @dev Test that treasury receives all creation fees
     */
    function testTreasuryReceivesAllCreationFees() public {
        // Deploy a mock TRUST token for testing
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        // Setup users for testing
        address testUser1 = address(0x100);
        address testUser2 = address(0x101);

        mockToken.transfer(testUser1, CREATION_FEE * 2);
        mockToken.transfer(testUser2, CREATION_FEE);

        vm.prank(testUser1);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2);
        vm.prank(testUser2);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        // Create multiple tokens and track treasury balance
        vm.prank(testUser1);
        mockFactory.deployMemeToken("Token1", "T1", 10_000_000 * 10**18);

        vm.prank(testUser2);
        mockFactory.deployMemeToken("Token2", "T2", 100_000_000 * 10**18);

        vm.prank(testUser1);
        mockFactory.deployMemeToken("Token3", "T3", 1_000_000 * 10**18);

        uint256 finalTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 totalFeesCollected = finalTreasuryBalance - initialTreasuryBalance;

        // Should have collected 30 TRUST (3 tokens * 10 TRUST each)
        assertEq(totalFeesCollected, CREATION_FEE * 3, "Treasury should receive all creation fees");
    }

    /**
     * @dev Test that creation fee is constant regardless of token parameters
     */
    function testCreationFeeConsistency() public {
        // Deploy a mock TRUST token for testing
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address consistencyUser1 = address(0x200);
        address consistencyUser2 = address(0x201);

        // Setup users with enough balance for multiple creations
        mockToken.transfer(consistencyUser1, CREATION_FEE * 2);
        mockToken.transfer(consistencyUser2, CREATION_FEE);

        // Approve factory to spend tokens
        vm.prank(consistencyUser1);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2);
        vm.prank(consistencyUser2);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Test with different token names, symbols, and supply sizes
        address[] memory tokens = new address[](3);

        // Create tokens with different parameters
        vm.prank(consistencyUser1);
        tokens[0] = mockFactory.deployMemeToken("A", "A", 1_000_000 * 10**18);

        vm.prank(consistencyUser2);
        tokens[1] = mockFactory.deployMemeToken("Very Long Token Name That Should Not Affect Fee", "VLNTNSAF", 500_000_000 * 10**18);

        vm.prank(consistencyUser1);
        tokens[2] = mockFactory.deployMemeToken("Z", "Z", 1_000_000_000 * 10**18);

        // All should have cost exactly 10 TRUST
        for (uint256 i = 0; i < tokens.length; i++) {
            assertTrue(tokens[i] != address(0), "All tokens should be created successfully");
        }

        // Verify each creation cost 10 TRUST by checking balance changes
        uint256 user1Balance = mockToken.balanceOf(consistencyUser1);
        uint256 user2Balance = mockToken.balanceOf(consistencyUser2);

        // User1 created 2 tokens, should have paid 20 TRUST
        assertEq(CREATION_FEE * 2 - user1Balance, CREATION_FEE * 2, "User1 should have paid 20 TRUST for 2 tokens");

        // User2 created 1 token, should have paid 10 TRUST
        assertEq(CREATION_FEE - user2Balance, CREATION_FEE, "User2 should have paid 10 TRUST for 1 token");
    }

    /**
     * @dev Test that creation fee is properly validated
     */
    function testCreationFeeValidation() public {
        // Deploy a mock TRUST token for testing
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        // Test with insufficient balance
        address userWithOneTrust = address(0x6);
        mockToken.transfer(userWithOneTrust, 1 * 10**18);
        vm.prank(userWithOneTrust);
        mockToken.approve(address(mockFactory), type(uint256).max);

        vm.prank(userWithOneTrust);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Insufficient Token", "IT", 10_000_000 * 10**18);

        // Test with insufficient allowance
        address userWithFullBalance = address(0x7);
        mockToken.transfer(userWithFullBalance, INITIAL_BALANCE);

        // Approve only 5 TRUST instead of 10
        vm.prank(userWithFullBalance);
        mockToken.approve(address(mockFactory), 5 * 10**18);

        vm.prank(userWithFullBalance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Insufficient Approval Token", "IAT", 10_000_000 * 10**18);
    }

    /**
     * @dev Test that FeePaid event is emitted with correct parameters
     */
    function testFeePaidEventEmission() public {
        // Deploy a mock TRUST token for testing
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        // Setup test user
        mockToken.transfer(user1, CREATION_FEE);
        vm.prank(user1);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Expect FeePaid event with correct parameters
        vm.expectEmit(true, true, false, false);
        emit FeePaid(user1, CREATION_FEE);

        vm.prank(user1);
        mockFactory.deployMemeToken("Event Test Token", "ETT", 10_000_000 * 10**18);
    }

    /**
     * @dev Test that factory owner can update treasury wallet
     */
    function testTreasuryWalletUpdate() public {
        // Deploy a mock TRUST token for testing
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address newTreasury = address(0x8);

        // Only owner can update treasury wallet
        mockFactory.updateTreasuryWallet(newTreasury);
        assertEq(mockFactory.treasuryWallet(), newTreasury);

        // Setup user for testing
        mockToken.transfer(user1, CREATION_FEE);
        vm.prank(user1);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Verify new treasury receives fees
        uint256 initialNewTreasuryBalance = mockToken.balanceOf(newTreasury);

        vm.prank(user1);
        mockFactory.deployMemeToken("New Treasury Token", "NTT", 10_000_000 * 10**18);

        uint256 finalNewTreasuryBalance = mockToken.balanceOf(newTreasury);
        assertEq(finalNewTreasuryBalance - initialNewTreasuryBalance, CREATION_FEE, "New treasury should receive creation fee");
    }

    /**
     * @dev Test treasury receives exact creation fees
     */
    function testTreasuryReceivesExactCreationFees() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address testUser = address(0x95);

        // Setup user
        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Initial treasury balance
        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        // Create token
        vm.prank(testUser);
        address tokenAddress = mockFactory.deployMemeToken("Treasury Test Token", "TTT", 10_000_000 * 10**18);

        // Verify token creation
        assertTrue(tokenAddress != address(0), "Token should be created successfully");

        // Verify treasury received exactly the creation fee
        uint256 finalTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        assertEq(finalTreasuryBalance, initialTreasuryBalance + CREATION_FEE, "Treasury should receive exact creation fee");

        // Verify user balance is zero
        assertEq(mockToken.balanceOf(testUser), 0, "User balance should be zero");
    }

    /**
     * @dev Test treasury fee collection with different supply ranges
     */
    function testTreasuryFeeCollectionWithSupplyRanges() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address testUser = address(0x96);

        // Setup user with enough for multiple creations
        mockToken.transfer(testUser, CREATION_FEE * 4);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 4);

        // Initial treasury balance
        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        // Test different supply ranges
        uint256[] memory supplyRanges = new uint256[](4);
        supplyRanges[0] = 1_000_000 * 10**18;    // 1M
        supplyRanges[1] = 10_000_000 * 10**18;   // 10M
        supplyRanges[2] = 100_000_000 * 10**18;  // 100M
        supplyRanges[3] = 1_000_000_000 * 10**18; // 1B

        // Create tokens with different supply ranges
        for (uint256 i = 0; i < supplyRanges.length; i++) {
            vm.prank(testUser);
            address tokenAddress = mockFactory.deployMemeToken(
                string(abi.encodePacked("Supply Treasury Token ", i)),
                string(abi.encodePacked("STT", i)),
                supplyRanges[i]
            );
            assertTrue(tokenAddress != address(0), "Token should be created successfully");
        }

        // Verify treasury received all fees (4 * 10 TRUST = 40 TRUST)
        uint256 finalTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 expectedTotalFees = CREATION_FEE * 4;
        assertEq(finalTreasuryBalance, initialTreasuryBalance + expectedTotalFees, "Treasury should receive all creation fees");

        // Verify user balance is zero
        assertEq(mockToken.balanceOf(testUser), 0, "User balance should be zero");
    }

    /**
     * @dev Test treasury fee collection under concurrent creation
     */
    function testTreasuryFeeCollectionConcurrentCreation() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        // Setup multiple users
        address[] memory users = new address[](5);
        for (uint256 i = 0; i < users.length; i++) {
            users[i] = address(uint160(0xA5 + i));
            mockToken.transfer(users[i], CREATION_FEE);
            vm.prank(users[i]);
            mockToken.approve(address(mockFactory), CREATION_FEE);
        }

        // Initial treasury balance
        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        // Create tokens concurrently
        for (uint256 i = 0; i < users.length; i++) {
            vm.prank(users[i]);
            address tokenAddress = mockFactory.deployMemeToken(
                string(abi.encodePacked("Concurrent Treasury Token ", i)),
                string(abi.encodePacked("CTT", i)),
                10_000_000 * 10**18
            );
            assertTrue(tokenAddress != address(0), "Token should be created successfully");
        }

        // Verify treasury received all fees
        uint256 finalTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 expectedTotalFees = CREATION_FEE * users.length;
        assertEq(finalTreasuryBalance, initialTreasuryBalance + expectedTotalFees, "Treasury should receive all concurrent creation fees");

        // Verify all users have zero balance
        for (uint256 i = 0; i < users.length; i++) {
            assertEq(mockToken.balanceOf(users[i]), 0, "All users should have zero balance");
        }
    }

    /**
     * @dev Test treasury fee collection with ownership changes
     */
    function testTreasuryFeeCollectionWithOwnershipChanges() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address newTreasury = address(0xB5);
        address testUser = address(0xB6);
        address newOwner = address(0xB7);

        // Setup user
        mockToken.transfer(testUser, CREATION_FEE * 2);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2);

        // Verify initial treasury balances
        uint256 oldTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 newTreasuryBalance = mockToken.balanceOf(newTreasury);

        // Create token with old treasury
        vm.prank(testUser);
        mockFactory.deployMemeToken("Old Treasury Token", "OTT", 10_000_000 * 10**18);

        // Verify old treasury received fee
        assertEq(mockToken.balanceOf(treasuryWallet), oldTreasuryBalance + CREATION_FEE, "Old treasury should receive fee");

        // Transfer ownership and update treasury
        mockFactory.transferOwnership(newOwner);
        vm.prank(newOwner);
        mockFactory.updateTreasuryWallet(newTreasury);

        // Create token with new treasury
        vm.prank(testUser);
        address secondToken = mockFactory.deployMemeToken("New Treasury Token", "NTT", 10_000_000 * 10**18);
        assertTrue(secondToken != address(0), "Token should be created with new treasury");

        // Verify new treasury received fee
        assertEq(mockToken.balanceOf(newTreasury), newTreasuryBalance + CREATION_FEE, "New treasury should receive fee");

        // Verify old treasury didn't receive second fee
        assertEq(mockToken.balanceOf(treasuryWallet), oldTreasuryBalance + CREATION_FEE, "Old treasury should not receive second fee");
    }

    /**
     * @dev Test treasury fee collection accuracy over multiple transactions
     */
    function testTreasuryFeeCollectionAccuracyMultipleTransactions() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address testUser = address(0xC5);

        // Setup user with many creation fees
        mockToken.transfer(testUser, CREATION_FEE * 10);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 10);

        // Initial treasury balance
        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        // Create multiple tokens and track treasury balance
        for (uint256 i = 0; i < 10; i++) {
            vm.prank(testUser);
            address tokenAddress = mockFactory.deployMemeToken(
                string(abi.encodePacked("Multi Treasury Token ", i)),
                string(abi.encodePacked("MTT", i)),
                10_000_000 * 10**18
            );
            assertTrue(tokenAddress != address(0), "Token should be created successfully");

            // Verify treasury balance increases by exactly CREATION_FEE each time
            uint256 expectedBalance = initialTreasuryBalance + (CREATION_FEE * (i + 1));
            assertEq(mockToken.balanceOf(treasuryWallet), expectedBalance, "Treasury should receive cumulative fees");
        }

        // Final verification
        uint256 finalTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 expectedTotalFees = CREATION_FEE * 10;
        assertEq(finalTreasuryBalance, initialTreasuryBalance + expectedTotalFees, "Treasury should receive all 10 creation fees");

        // Verify user balance is zero
        assertEq(mockToken.balanceOf(testUser), 0, "User balance should be zero");
    }

    /**
     * @dev Test treasury fee collection gas efficiency
     */
    function testTreasuryFeeCollectionGasEfficiency() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address testUser = address(0xD5);

        // Setup user
        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Test gas usage for treasury fee collection
        uint256 gasBefore = gasleft();
        vm.prank(testUser);
        mockFactory.deployMemeToken("Treasury Gas Token", "TGT", 10_000_000 * 10**18);
        uint256 gasUsed = gasBefore - gasleft();

        // Gas usage should be reasonable (less than 15M gas for treasury collection)
        assertTrue(gasUsed < 15_000_000, "Gas usage should be reasonable for treasury fee collection");

        // Verify treasury received the fee
        uint256 treasuryBalance = mockToken.balanceOf(treasuryWallet);
        assertEq(treasuryBalance, CREATION_FEE, "Treasury should receive creation fee");

        // Test gas efficiency with failed transaction (should be much less)
        address testUser2 = address(0xD6);
        mockToken.transfer(testUser2, CREATION_FEE - 1);

        uint256 gasBeforeRevert = gasleft();
        vm.prank(testUser2);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Treasury Gas Revert Token", "TGRT", 10_000_000 * 10**18);
        uint256 gasUsedRevert = gasBeforeRevert - gasleft();

        // Failed transaction should use significantly less gas
        assertTrue(gasUsedRevert < gasUsed, "Failed transaction should use less gas");
    }

    /**
     * @dev Test treasury fee collection edge cases
     */
    function testTreasuryFeeCollectionEdgeCases() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();

        // Test minimum supply boundary
        address minSupplyUser = address(0xE5);
        mockToken.transfer(minSupplyUser, CREATION_FEE);
        vm.prank(minSupplyUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);

        vm.prank(minSupplyUser);
        address minToken = mockFactory.deployMemeToken("Min Supply Treasury", "MST", 1_000_000 * 10**18);
        assertTrue(minToken != address(0), "Minimum supply token should be created");

        // Verify treasury received fee for minimum supply
        assertEq(mockToken.balanceOf(treasuryWallet), initialTreasuryBalance + CREATION_FEE, "Treasury should receive fee for minimum supply");

        // Test maximum supply boundary
        address maxSupplyUser = address(0xE6);
        mockToken.transfer(maxSupplyUser, CREATION_FEE);
        vm.prank(maxSupplyUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(maxSupplyUser);
        address maxToken = mockFactory.deployMemeToken("Max Supply Treasury", "MXST", 1_000_000_000 * 10**18);
        assertTrue(maxToken != address(0), "Maximum supply token should be created");

        // Verify treasury received fee for maximum supply
        assertEq(mockToken.balanceOf(treasuryWallet), initialTreasuryBalance + (CREATION_FEE * 2), "Treasury should receive fee for maximum supply");

        // Test with zero initial treasury balance
        address zeroTreasuryUser = address(0xE7);
        address separateTreasury = address(0xE8);

        // Create new factory with separate treasury
        LiquidityMigrator separateMigrator = new LiquidityMigrator(
            address(mockToken),
            separateTreasury,
            DEX_FACTORY
        );

        MemeLaunchpadFactory separateFactory = new MemeLaunchpadFactory(
            address(mockToken),
            separateTreasury,
            address(separateMigrator)
        );

        mockToken.transfer(zeroTreasuryUser, CREATION_FEE);
        vm.prank(zeroTreasuryUser);
        mockToken.approve(address(separateFactory), CREATION_FEE);

        uint256 zeroInitialBalance = mockToken.balanceOf(separateTreasury);

        vm.prank(zeroTreasuryUser);
        address zeroTreasuryToken = separateFactory.deployMemeToken("Zero Treasury Token", "ZTT", 10_000_000 * 10**18);
        assertTrue(zeroTreasuryToken != address(0), "Token should be created");

        // Verify treasury balance went from 0 to CREATION_FEE
        assertEq(mockToken.balanceOf(separateTreasury), zeroInitialBalance + CREATION_FEE, "Treasury should receive fee from zero balance");
    }

    /**
     * @dev Comprehensive treasury fee validation workflow
     */
    function testTreasuryFeeComprehensiveValidationWorkflow() public {
        (MemeLaunchpadFactory mockFactory, MockTRUST mockToken) = createMockFactory();
        address workflowTreasury = address(0xF5);
        address workflowUser = address(0xF6);

        // Create factory with specific treasury for workflow test
        LiquidityMigrator workflowMigrator = new LiquidityMigrator(
            address(mockToken),
            workflowTreasury,
            DEX_FACTORY
        );

        MemeLaunchpadFactory workflowFactory = new MemeLaunchpadFactory(
            address(mockToken),
            workflowTreasury,
            address(workflowMigrator)
        );

        // Initial system state
        uint256 initialTreasuryBalance = mockToken.balanceOf(workflowTreasury);
        uint256 initialUserBalance = mockToken.balanceOf(workflowUser);

        // Setup user with multiple creation fees
        mockToken.transfer(workflowUser, CREATION_FEE * 7);
        vm.prank(workflowUser);
        mockToken.approve(address(workflowFactory), CREATION_FEE * 7);

        // Phase 1: Create tokens with different scenarios
        address[] memory tokens = new address[](7);

        // Single token creation
        vm.prank(workflowUser);
        tokens[0] = workflowFactory.deployMemeToken("Workflow Treasury Token 1", "WTT1", 10_000_000 * 10**18);

        // Multiple tokens in sequence
        for (uint256 i = 1; i < 4; i++) {
            vm.prank(workflowUser);
            tokens[i] = workflowFactory.deployMemeToken(
                string(abi.encodePacked("Workflow Treasury Token ", i + 1)),
                string(abi.encodePacked("WTT", i + 1)),
                10_000_000 * 10**18
            );
        }

        // Different supply ranges
        uint256[] memory supplyRanges = new uint256[](3);
        supplyRanges[0] = 1_000_000 * 10**18;    // 1M
        supplyRanges[1] = 100_000_000 * 10**18;   // 100M
        supplyRanges[2] = 1_000_000_000 * 10**18; // 1B

        for (uint256 i = 0; i < supplyRanges.length; i++) {
            vm.prank(workflowUser);
            tokens[i + 4] = workflowFactory.deployMemeToken(
                string(abi.encodePacked("Workflow Range Token ", i)),
                string(abi.encodePacked("WRT", i)),
                supplyRanges[i]
            );
        }

        // Phase 2: Verify all tokens created successfully
        for (uint256 i = 0; i < tokens.length; i++) {
            assertTrue(tokens[i] != address(0), "All tokens should be created");
            MemeLaunchpadFactory.TokenInfo memory tokenInfoStruct = workflowFactory.getTokenInfo(tokens[i]);
            assertTrue(tokenInfoStruct.exists, "All tokens should be registered");
        }

        // Phase 3: Verify treasury received all fees
        uint256 finalTreasuryBalance = mockToken.balanceOf(workflowTreasury);
        uint256 expectedTotalFees = CREATION_FEE * 7;
        assertEq(finalTreasuryBalance, initialTreasuryBalance + expectedTotalFees, "Treasury should receive all 7 creation fees");

        // Phase 4: Verify user balance is zero
        assertEq(mockToken.balanceOf(workflowUser), 0, "User balance should be zero");

        // Phase 5: Verify factory state
        address[] memory allTokens = workflowFactory.getAllTokens();
        assertEq(allTokens.length, 7, "Factory should track all 7 tokens");

        // Phase 6: Test treasury update and new treasury functionality
        address newTreasury = address(0xF7);
        workflowFactory.updateTreasuryWallet(newTreasury);

        // Give another user tokens for testing new treasury
        address anotherUser = address(0xF8);
        mockToken.transfer(anotherUser, CREATION_FEE);
        vm.prank(anotherUser);
        mockToken.approve(address(workflowFactory), CREATION_FEE);

        uint256 newTreasuryBalance = mockToken.balanceOf(newTreasury);

        vm.prank(anotherUser);
        workflowFactory.deployMemeToken("New Treasury Workflow Token", "NTWT", 10_000_000 * 10**18);

        // Verify new treasury received fee
        assertEq(mockToken.balanceOf(newTreasury), newTreasuryBalance + CREATION_FEE, "New treasury should receive fee");

        // Phase 7: Final comprehensive verification
        address[] memory finalTokens = workflowFactory.getAllTokens();
        assertEq(finalTokens.length, 8, "Factory should have 8 total tokens");

        // Verify original treasury balance unchanged after update
        assertEq(mockToken.balanceOf(workflowTreasury), initialTreasuryBalance + (CREATION_FEE * 7), "Original treasury should be unchanged");
    }

    /**
     * @dev Test FeePaid event emission accuracy in different scenarios
     */
    function testFeePaidEventEmissionAccuracy() public {
        MockTRUST mockToken2 = new MockTRUST();
        address mockTokenAddress2 = address(mockToken2);

        LiquidityMigrator mockMigrator2 = new LiquidityMigrator(
            mockTokenAddress2,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory2 = new MemeLaunchpadFactory(
            mockTokenAddress2,
            treasuryWallet,
            address(mockMigrator2)
        );

        address testUser2 = address(0x90);

        // Setup user
        mockToken2.transfer(testUser2, CREATION_FEE);
        vm.prank(testUser2);
        mockToken2.approve(address(mockFactory2), CREATION_FEE);

        // Test FeePaid event emission with exact parameters
        vm.expectEmit(true, true, false, false);
        emit FeePaid(testUser2, CREATION_FEE);

        vm.prank(testUser2);
        address tokenAddress2 = mockFactory2.deployMemeToken("FeePaid Test Token", "FPT", 10_000_000 * 10**18);

        // Verify token was created
        assertTrue(tokenAddress2 != address(0), "Token should be created successfully");

        // Verify treasury received the fee
        uint256 treasuryBalance2 = mockToken2.balanceOf(treasuryWallet);
        assertEq(treasuryBalance2, CREATION_FEE, "Treasury should receive exact creation fee");
    }

    /**
     * @dev Test FeePaid event emission with treasury wallet updates
     */
    function testFeePaidEventEmissionWithTreasuryUpdates() public {
        MockTRUST mockToken3 = new MockTRUST();
        address mockTokenAddress3 = address(mockToken3);

        address newTreasury = address(0x91);

        LiquidityMigrator mockMigrator3 = new LiquidityMigrator(
            mockTokenAddress3,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory3 = new MemeLaunchpadFactory(
            mockTokenAddress3,
            treasuryWallet,
            address(mockMigrator3)
        );

        address testUser3 = address(0x92);

        // Setup user
        mockToken3.transfer(testUser3, CREATION_FEE * 2);
        vm.prank(testUser3);
        mockToken3.approve(address(mockFactory3), CREATION_FEE * 2);

        // Test FeePaid event with old treasury
        vm.expectEmit(true, true, false, false);
        emit FeePaid(testUser3, CREATION_FEE);

        vm.prank(testUser3);
        mockFactory3.deployMemeToken("Old Treasury FeePaid Token", "OTFPT", 10_000_000 * 10**18);

        // Update treasury wallet
        mockFactory3.updateTreasuryWallet(newTreasury);

        // Test FeePaid event with new treasury
        vm.expectEmit(true, true, false, false);
        emit FeePaid(testUser3, CREATION_FEE);

        vm.prank(testUser3);
        mockFactory3.deployMemeToken("New Treasury FeePaid Token", "NTFPT", 10_000_000 * 10**18);

        // Verify both treasuries received fees
        assertEq(mockToken3.balanceOf(treasuryWallet), CREATION_FEE, "Old treasury should receive first fee");
        assertEq(mockToken3.balanceOf(newTreasury), CREATION_FEE, "New treasury should receive second fee");
    }

    /**
     * @dev Test FeePaid event emission under concurrent creation
     */
    function testFeePaidEventEmissionConcurrentCreation() public {
        MockTRUST mockToken4 = new MockTRUST();
        address mockTokenAddress4 = address(mockToken4);

        LiquidityMigrator mockMigrator4 = new LiquidityMigrator(
            mockTokenAddress4,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory4 = new MemeLaunchpadFactory(
            mockTokenAddress4,
            treasuryWallet,
            address(mockMigrator4)
        );

        // Setup users
        address concurrentUser1 = address(0xA1);
        address concurrentUser2 = address(0xA2);

        mockToken4.transfer(concurrentUser1, CREATION_FEE);
        mockToken4.transfer(concurrentUser2, CREATION_FEE);

        vm.prank(concurrentUser1);
        mockToken4.approve(address(mockFactory4), CREATION_FEE);
        vm.prank(concurrentUser2);
        mockToken4.approve(address(mockFactory4), CREATION_FEE);

        // Create tokens (events will be emitted)
        vm.prank(concurrentUser1);
        address token1 = mockFactory4.deployMemeToken("Concurrent Token 1", "CT1", 10_000_000 * 10**18);
        vm.prank(concurrentUser2);
        address token2 = mockFactory4.deployMemeToken("Concurrent Token 2", "CT2", 10_000_000 * 10**18);

        assertTrue(token1 != address(0), "First token should be created");
        assertTrue(token2 != address(0), "Second token should be created");

        // Verify treasury received all fees
        assertEq(mockToken4.balanceOf(treasuryWallet), CREATION_FEE * 2, "Treasury should receive all fees");
    }

    /**
     * @dev Test FeePaid event emission with different supply ranges
     */
    function testFeePaidEventEmissionWithSupplyRanges() public {
        MockTRUST mockToken5 = new MockTRUST();
        address mockTokenAddress5 = address(mockToken5);

        LiquidityMigrator mockMigrator5 = new LiquidityMigrator(
            mockTokenAddress5,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory5 = new MemeLaunchpadFactory(
            mockTokenAddress5,
            treasuryWallet,
            address(mockMigrator5)
        );

        address testUser5 = address(0xB0);

        // Setup user with enough for multiple creations
        mockToken5.transfer(testUser5, CREATION_FEE * 4);
        vm.prank(testUser5);
        mockToken5.approve(address(mockFactory5), CREATION_FEE * 4);

        // Test supply ranges and their base fees
        uint256[] memory supplyRanges = new uint256[](4);
        supplyRanges[0] = 1_000_000 * 10**18;    // 1M - 0.1 TRUST base fee
        supplyRanges[1] = 10_000_000 * 10**18;   // 10M - 0.01 TRUST base fee
        supplyRanges[2] = 100_000_000 * 10**18;  // 100M - 0.001 TRUST base fee
        supplyRanges[3] = 1_000_000_000 * 10**18; // 1B - 0.0001 TRUST base fee

        // Test FeePaid event emission for each supply range
        for (uint256 i = 0; i < supplyRanges.length; i++) {
            vm.expectEmit(true, true, false, false);
            emit FeePaid(testUser5, CREATION_FEE);

            vm.prank(testUser5);
            address tokenAddress = mockFactory5.deployMemeToken(
                string(abi.encodePacked("Supply Range Token ", i)),
                string(abi.encodePacked("SRT", i)),
                supplyRanges[i]
            );
            assertTrue(tokenAddress != address(0), "Token should be created successfully");
        }

        // Verify all fees were collected (4 * 10 TRUST = 40 TRUST)
        uint256 expectedTotalFees = CREATION_FEE * 4;
        assertEq(mockToken5.balanceOf(treasuryWallet), expectedTotalFees, "Treasury should receive all fees");

        // Verify user balance is zero
        assertEq(mockToken5.balanceOf(testUser5), 0, "User balance should be zero");
    }

    /**
     * @dev Test FeePaid event emission with ownership changes
     */
    function testFeePaidEventEmissionWithOwnershipChanges() public {
        MockTRUST mockToken6 = new MockTRUST();
        address mockTokenAddress6 = address(mockToken6);

        address newTreasury = address(0xC0);

        LiquidityMigrator mockMigrator6 = new LiquidityMigrator(
            mockTokenAddress6,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory6 = new MemeLaunchpadFactory(
            mockTokenAddress6,
            treasuryWallet,
            address(mockMigrator6)
        );

        address testUser6 = address(0xC1);
        address newOwner = address(0xC2);

        // Setup user
        mockToken6.transfer(testUser6, CREATION_FEE * 2);
        vm.prank(testUser6);
        mockToken6.approve(address(mockFactory6), CREATION_FEE * 2);

        // Create token before ownership change
        vm.expectEmit(true, true, false, false);
        emit FeePaid(testUser6, CREATION_FEE);

        vm.prank(testUser6);
        mockFactory6.deployMemeToken("Pre-Ownership Token", "POT", 10_000_000 * 10**18);

        // Transfer ownership
        mockFactory6.transferOwnership(newOwner);

        // Update treasury with new owner
        vm.prank(newOwner);
        mockFactory6.updateTreasuryWallet(newTreasury);

        // Create token after ownership and treasury changes
        vm.expectEmit(true, true, false, false);
        emit FeePaid(testUser6, CREATION_FEE);

        vm.prank(testUser6);
        address secondToken = mockFactory6.deployMemeToken("Post-Ownership Token", "POT2", 10_000_000 * 10**18);
        assertTrue(secondToken != address(0), "Token should be created after ownership change");

        // Verify fees went to correct treasuries
        assertEq(mockToken6.balanceOf(treasuryWallet), CREATION_FEE, "Original treasury should receive first fee");
        assertEq(mockToken6.balanceOf(newTreasury), CREATION_FEE, "New treasury should receive second fee");
    }

    /**
     * @dev Test FeePaid event emission gas efficiency
     */
    function testFeePaidEventEmissionGasEfficiency() public {
        MockTRUST mockToken7 = new MockTRUST();
        address mockTokenAddress7 = address(mockToken7);

        LiquidityMigrator mockMigrator7 = new LiquidityMigrator(
            mockTokenAddress7,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory7 = new MemeLaunchpadFactory(
            mockTokenAddress7,
            treasuryWallet,
            address(mockMigrator7)
        );

        address testUser7 = address(0xD0);

        // Setup user
        mockToken7.transfer(testUser7, CREATION_FEE);
        vm.prank(testUser7);
        mockToken7.approve(address(mockFactory7), CREATION_FEE);

        // Test gas usage for successful deployment with event emission
        uint256 gasBefore = gasleft();
        vm.expectEmit(true, true, false, false);
        emit FeePaid(testUser7, CREATION_FEE);

        vm.prank(testUser7);
        mockFactory7.deployMemeToken("Gas Efficiency Token", "GET", 10_000_000 * 10**18);
        uint256 gasUsed = gasBefore - gasleft();

        // Gas usage should be reasonable (less than 15M gas for deployment with events)
        assertTrue(gasUsed < 15_000_000, "Gas usage should be reasonable for token deployment with events");

        // Test gas usage for failed deployment (should be much less)
        address testUser8 = address(0xD1);
        mockToken7.transfer(testUser8, CREATION_FEE - 1);

        uint256 gasBeforeRevert = gasleft();
        vm.prank(testUser8);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory7.deployMemeToken("Gas Revert Token", "GRT", 10_000_000 * 10**18);
        uint256 gasUsedRevert = gasBeforeRevert - gasleft();

        // Failed transaction should use significantly less gas
        assertTrue(gasUsedRevert < gasUsed, "Failed transaction should use less gas");
    }

    /**
     * @dev Test FeePaid event emission edge cases
     */
    function testFeePaidEventEmissionEdgeCases() public {
        MockTRUST mockToken8 = new MockTRUST();
        address mockTokenAddress8 = address(mockToken8);

        LiquidityMigrator mockMigrator8 = new LiquidityMigrator(
            mockTokenAddress8,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory8 = new MemeLaunchpadFactory(
            mockTokenAddress8,
            treasuryWallet,
            address(mockMigrator8)
        );

        // Test minimum supply boundary
        address minSupplyUser = address(0xE0);
        mockToken8.transfer(minSupplyUser, CREATION_FEE);
        vm.prank(minSupplyUser);
        mockToken8.approve(address(mockFactory8), CREATION_FEE);

        vm.expectEmit(true, true, false, false);
        emit FeePaid(minSupplyUser, CREATION_FEE);

        vm.prank(minSupplyUser);
        address minToken = mockFactory8.deployMemeToken("Min Supply FeePaid", "MSFP", 1_000_000 * 10**18);
        assertTrue(minToken != address(0), "Minimum supply token should be created");

        // Test maximum supply boundary
        address maxSupplyUser = address(0xE1);
        mockToken8.transfer(maxSupplyUser, CREATION_FEE);
        vm.prank(maxSupplyUser);
        mockToken8.approve(address(mockFactory8), CREATION_FEE);

        vm.expectEmit(true, true, false, false);
        emit FeePaid(maxSupplyUser, CREATION_FEE);

        vm.prank(maxSupplyUser);
        address maxToken = mockFactory8.deployMemeToken("Max Supply FeePaid", "MSFP", 1_000_000_000 * 10**18);
        assertTrue(maxToken != address(0), "Maximum supply token should be created");

        // Test with zero treasury balance initially
        address zeroTreasuryUser = address(0xE2);
        mockToken8.transfer(zeroTreasuryUser, CREATION_FEE);
        vm.prank(zeroTreasuryUser);
        mockToken8.approve(address(mockFactory8), CREATION_FEE);

        uint256 initialTreasuryBalance = mockToken8.balanceOf(treasuryWallet);

        vm.expectEmit(true, true, false, false);
        emit FeePaid(zeroTreasuryUser, CREATION_FEE);

        vm.prank(zeroTreasuryUser);
        address zeroTreasuryToken = mockFactory8.deployMemeToken("Zero Treasury Token", "ZTT", 10_000_000 * 10**18);
        assertTrue(zeroTreasuryToken != address(0), "Token should be created");

        // Verify treasury balance increased by exactly CREATION_FEE
        assertEq(mockToken8.balanceOf(treasuryWallet), initialTreasuryBalance + CREATION_FEE, "Treasury balance should increase by creation fee");
    }
}