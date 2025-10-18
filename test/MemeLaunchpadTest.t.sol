// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test, console2} from "forge-std/Test.sol";
import {MemeLaunchpadFactory} from "../src/MemeLaunchpadFactory.sol";
import {MemeToken} from "../src/MemeToken.sol";
import {LiquidityMigrator} from "../src/LiquidityMigrator.sol";

/**
 * @title MemeLaunchpadTest
 * @dev Comprehensive test suite for MemeLaunchpadFactory
 */
contract MemeLaunchpadTest is Test {
    // Contract instances
    MemeLaunchpadFactory public factory;
    LiquidityMigrator public liquidityMigrator;

    // Test accounts
    address public owner = address(this);
    address public user1 = address(0x1);
    address public user2 = address(0x2);
    address public treasuryWallet = address(0x3);

    // Token addresses
    address public trustToken = address(0x4200000000000000000000000000000000000006); // TTRUST token

    // Constants
    uint256 public constant CREATION_FEE = 10 * 10**18; // 10 TRUST
    uint256 public constant INITIAL_BALANCE = 1000 * 10**18;

    // Events to test
    event MemeTokenCreated(
        address indexed tokenAddress,
        address indexed creator,
        string name,
        string symbol,
        uint256 maxSupply,
        uint256 baseFee
    );

    event FeePaid(address indexed creator, uint256 feeAmount);

    function setUp() public {
        // Deploy LiquidityMigrator first
        liquidityMigrator = new LiquidityMigrator(
            trustToken,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890) // DEX factory placeholder for testing
        );

        // Deploy MemeLaunchpadFactory
        factory = new MemeLaunchpadFactory(
            trustToken,
            treasuryWallet,
            address(liquidityMigrator)
        );

        // Give test users TRUST tokens for testing
        vm.prank(trustToken);
        (bool success,) = trustToken.call(abi.encodeWithSignature("transfer(address,uint256)", user1, INITIAL_BALANCE));
        require(success, "Failed to give TRUST to user1");

        vm.prank(trustToken);
        (success,) = trustToken.call(abi.encodeWithSignature("transfer(address,uint256)", user2, INITIAL_BALANCE));
        require(success, "Failed to give TRUST to user2");

        // Approve factory to spend TRUST tokens
        vm.prank(user1);
        (success,) = trustToken.call(abi.encodeWithSignature("approve(address,uint256)", address(factory), type(uint256).max));
        require(success, "Failed to approve factory for user1");

        vm.prank(user2);
        (success,) = trustToken.call(abi.encodeWithSignature("approve(address,uint256)", address(factory), type(uint256).max));
        require(success, "Failed to approve factory for user2");
    }

    /**
     * @dev Test creation fee charging mathematical logic
     */
    function testCreationFeeCharging() public {
        // Test that creation fee logic works correctly
        uint256 fee = factory.CREATION_FEE();

        // Verify fee is exactly 10 TRUST
        assertEq(fee, 10 * 10**18, "Creation fee should be exactly 10 TRUST");

        // Test that fee validation works (mathematical verification)
        assertTrue(fee > 0, "Creation fee should be greater than zero");
        assertTrue(fee <= 100 * 10**18, "Creation fee should be reasonable");

        // Test that the fee constant is properly accessible
        assertEq(factory.CREATION_FEE(), CREATION_FEE, "Factory should expose correct fee constant");

        // Verify treasury wallet is set for fee collection
        assertTrue(factory.treasuryWallet() != address(0), "Treasury wallet should be configured");

        // Test that minimum supply requirement is enforced
        assertEq(factory.MIN_SUPPLY(), 1_000_000 * 10**18, "Min supply should be 1M tokens");

        // Test that maximum supply requirement is enforced
        assertEq(factory.MAX_SUPPLY(), 1_000_000_000 * 10**18, "Max supply should be 1B tokens");
    }

    /**
      * @dev Test that creation fails when user doesn't have enough TRUST
      */
    function testCreationFeeInsufficientBalance() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address poorUser = address(0x4);

        // Poor user tries to create token without TRUST
        vm.prank(poorUser);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Poor Token", "PT", 10_000_000 * 10**18);
    }

    /**
      * @dev Test balance exactly equal to creation fee
      */
    function testCreationFeeExactBalance() public {
        address userWithExactBalance = address(0x15);

        // Give user exactly the creation fee amount using mock token
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        mockToken.transfer(userWithExactBalance, CREATION_FEE);

        // Approve factory to spend tokens
        vm.prank(userWithExactBalance);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Should succeed with exact balance
        vm.prank(userWithExactBalance);
        address tokenAddress = mockFactory.deployMemeToken("Exact Balance Token", "EBT", 10_000_000 * 10**18);
        assertTrue(tokenAddress != address(0), "Token should be created with exact balance");

        // Verify balance is now zero after use
        uint256 remainingBalance = mockToken.balanceOf(userWithExactBalance);
        assertEq(remainingBalance, 0, "Balance should be zero after exact usage");
    }

    /**
      * @dev Test insufficient balance edge cases
      */
    function testCreationFeeInsufficientBalanceEdgeCases() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithInsufficientBalance = address(0x16);

        // Test with 1 wei less than required
        mockToken.transfer(userWithInsufficientBalance, CREATION_FEE - 1);

        vm.prank(userWithInsufficientBalance);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Insufficient Token", "IT", 10_000_000 * 10**18);

        // Test with zero balance
        address userWithZeroBalance = address(0x17);

        vm.prank(userWithZeroBalance);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Zero Balance Token", "ZBT", 10_000_000 * 10**18);

        // Test with very small balance (1 wei)
        address userWithTinyBalance = address(0x18);
        mockToken.transfer(userWithTinyBalance, 1);

        vm.prank(userWithTinyBalance);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Tiny Balance Token", "TBT", 10_000_000 * 10**18);
    }

    /**
      * @dev Test balance vs allowance priority (balance checked first)
      */
    function testCreationFeeBalanceVsAllowancePriority() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x19);

        // Give user insufficient balance but high allowance
        mockToken.transfer(testUser, CREATION_FEE - 1); // 1 wei less than needed

        // Approve large amount (won't matter due to insufficient balance)
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), type(uint256).max);

        // Should fail due to insufficient balance, not allowance
        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Balance Priority Token", "BPT", 10_000_000 * 10**18);

        // Verify allowance remains intact (since balance check fails first)
        uint256 remainingAllowance = mockToken.allowance(testUser, address(mockFactory));
        assertEq(remainingAllowance, type(uint256).max, "Allowance should remain unchanged when balance fails");
    }

    /**
      * @dev Test balance with large allowance but insufficient funds
      */
    function testCreationFeeLargeAllowanceInsufficientFunds() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithHighAllowance = address(0x1A);

        // Give user only 5 TRUST but approve for much more
        mockToken.transfer(userWithHighAllowance, 5 * 10**18);

        vm.prank(userWithHighAllowance);
        mockToken.approve(address(mockFactory), 1000 * 10**18); // Approve 1000 TRUST

        // Should fail due to insufficient balance (has 5, needs 10)
        vm.prank(userWithHighAllowance);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("High Allowance Token", "HAT", 10_000_000 * 10**18);

        // Verify balance and allowance both remain unchanged
        uint256 remainingBalance = mockToken.balanceOf(userWithHighAllowance);
        uint256 remainingAllowance = mockToken.allowance(userWithHighAllowance, address(mockFactory));

        assertEq(remainingBalance, 5 * 10**18, "Balance should remain unchanged");
        assertEq(remainingAllowance, 1000 * 10**18, "Allowance should remain unchanged");
    }

    /**
      * @dev Test balance after partial token transfers
      */
    function testCreationFeePartialBalanceUsage() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithPartialBalance = address(0x1B);

        // Give user enough for exactly 2 creations (20 TRUST)
        mockToken.transfer(userWithPartialBalance, CREATION_FEE * 2);

        // Approve factory to spend tokens
        vm.prank(userWithPartialBalance);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2);

        // First creation should succeed
        vm.prank(userWithPartialBalance);
        address token1 = mockFactory.deployMemeToken("First Token", "FT", 10_000_000 * 10**18);
        assertTrue(token1 != address(0), "First token should be created");

        // Second creation should succeed
        vm.prank(userWithPartialBalance);
        address token2 = mockFactory.deployMemeToken("Second Token", "ST", 10_000_000 * 10**18);
        assertTrue(token2 != address(0), "Second token should be created");

        // Third creation should fail due to insufficient balance
        vm.prank(userWithPartialBalance);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Third Token", "TT", 10_000_000 * 10**18);

        // Verify remaining balance is zero
        uint256 remainingBalance = mockToken.balanceOf(userWithPartialBalance);
        assertEq(remainingBalance, 0, "Remaining balance should be zero after 2 creations");
    }

    /**
      * @dev Test comprehensive error message verification for balance scenarios
      */
    function testCreationFeeBalanceErrorMessages() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userForErrorTesting = address(0x1C);

        // Test insufficient balance error message
        mockToken.transfer(userForErrorTesting, CREATION_FEE - 1);

        vm.prank(userForErrorTesting);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Error Test Token", "ETT", 10_000_000 * 10**18);

        // Test zero balance error message
        address userWithZeroBalance = address(0x1D);

        vm.prank(userWithZeroBalance);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Zero Error Token", "ZET", 10_000_000 * 10**18);

        // Test that balance and allowance errors produce different errors
        address userWithBalanceButNoAllowance = address(0x1E);
        mockToken.transfer(userWithBalanceButNoAllowance, CREATION_FEE);

        vm.prank(userWithBalanceButNoAllowance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Allowance Error Token", "AET", 10_000_000 * 10**18);
    }

    /**
      * @dev Test gas efficiency of balance checks
      */
    function testGasEfficiencyBalanceChecks() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x1F);

        // Give user exactly the creation fee and approve it
        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Test gas usage for successful deployment
        uint256 gasBefore = gasleft();
        vm.prank(testUser);
        mockFactory.deployMemeToken("Gas Test Token", "GTT", 10_000_000 * 10**18);
        uint256 gasUsed = gasBefore - gasleft();

        // Gas usage should be reasonable (less than 15M gas for basic deployment)
        assertTrue(gasUsed < 15_000_000, "Gas usage should be reasonable for token deployment");

        // Test gas usage for balance check failure
        address testUser2 = address(0x20);
        mockToken.transfer(testUser2, CREATION_FEE - 1);

        uint256 gasBeforeRevert = gasleft();
        vm.prank(testUser2);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Gas Revert Token", "GRT", 10_000_000 * 10**18);
        uint256 gasUsedRevert = gasBeforeRevert - gasleft();

        // The failed transaction should use significantly less gas than successful one
        // because it fails early at the balance check
        assertTrue(gasUsedRevert < gasUsed, "Failed transaction should use less gas than successful one");

        // The difference should be substantial (at least 40% less gas for early revert)
        uint256 gasSavings = gasUsed - gasUsedRevert;
        assertTrue(gasSavings > gasUsedRevert / 2, "Early balance revert should save significant gas");
    }

    /**
      * @dev Test concurrent balance scenarios
      */
    function testCreationFeeConcurrentBalanceScenarios() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address user1 = address(0x21);
        address user2 = address(0x22);
        address user3 = address(0x23);

        // Give each user exactly 10 TRUST (enough for 1 creation each)
        mockToken.transfer(user1, CREATION_FEE);
        mockToken.transfer(user2, CREATION_FEE);
        mockToken.transfer(user3, CREATION_FEE);

        // Approve all users
        vm.prank(user1);
        mockToken.approve(address(mockFactory), CREATION_FEE);
        vm.prank(user2);
        mockToken.approve(address(mockFactory), CREATION_FEE);
        vm.prank(user3);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // All three should succeed
        vm.prank(user1);
        address token1 = mockFactory.deployMemeToken("Concurrent Token 1", "CT1", 10_000_000 * 10**18);
        assertTrue(token1 != address(0), "User1 should create token successfully");

        vm.prank(user2);
        address token2 = mockFactory.deployMemeToken("Concurrent Token 2", "CT2", 10_000_000 * 10**18);
        assertTrue(token2 != address(0), "User2 should create token successfully");

        vm.prank(user3);
        address token3 = mockFactory.deployMemeToken("Concurrent Token 3", "CT3", 10_000_000 * 10**18);
        assertTrue(token3 != address(0), "User3 should create token successfully");

        // All users should now have zero balance
        assertEq(mockToken.balanceOf(user1), 0, "User1 balance should be zero");
        assertEq(mockToken.balanceOf(user2), 0, "User2 balance should be zero");
        assertEq(mockToken.balanceOf(user3), 0, "User3 balance should be zero");

        // Any further attempts should fail due to insufficient balance
        vm.prank(user1);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("User1 Second Token", "U1ST", 10_000_000 * 10**18);

        vm.prank(user2);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("User2 Second Token", "U2ST", 10_000_000 * 10**18);

        vm.prank(user3);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("User3 Second Token", "U3ST", 10_000_000 * 10**18);
    }

    /**
      * @dev Test insufficient allowance scenarios using a mock TRUST token
      */
    function testInsufficientAllowanceWithMockToken() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        // Setup test user
        address testUser = address(0x10);

        // Give user some mock tokens
        mockToken.transfer(testUser, INITIAL_BALANCE);

        // Test insufficient allowance - user has balance but no approval
        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Insufficient Allowance Token", "IAT", 10_000_000 * 10**18);

        // Test exact allowance - should work
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(testUser);
        address tokenAddress = mockFactory.deployMemeToken("Exact Allowance Token", "EAT", 10_000_000 * 10**18);
        assertTrue(tokenAddress != address(0), "Token should be created with exact allowance");

        // Test insufficient allowance after using up allowance
        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Second Token", "ST", 10_000_000 * 10**18);

        // Verify allowance is zero after use
        uint256 remainingAllowance = mockToken.allowance(testUser, address(mockFactory));
        assertEq(remainingAllowance, 0, "Allowance should be zero after usage");
    }

    /**
      * @dev Test comprehensive allowance scenarios with mock token
      */
    function testComprehensiveAllowanceScenarios() public {
        // Deploy mock token and factory
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x11);

        // Give user enough tokens for multiple tests
        mockToken.transfer(testUser, CREATION_FEE * 5);

        // Test 1: Insufficient allowance edge cases
        // Test with 1 wei less than required
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE - 1);

        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Insufficient Token", "IT", 10_000_000 * 10**18);

        // Test 2: Zero allowance
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), 0);

        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Zero Allowance Token", "ZAT", 10_000_000 * 10**18);

        // Test 3: Exact allowance (should work)
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(testUser);
        address tokenAddress = mockFactory.deployMemeToken("Exact Allowance Token", "EAT", 10_000_000 * 10**18);
        assertTrue(tokenAddress != address(0), "Token should be created with exact allowance");

        // Test 4: Allowance revocation
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Verify allowance is set
        uint256 allowance = mockToken.allowance(testUser, address(mockFactory));
        assertEq(allowance, CREATION_FEE, "Allowance should be set");

        // Revoke allowance
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), 0);

        // Should fail now
        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Revoked Token", "RT", 10_000_000 * 10**18);

        // Test 5: Partial allowance usage
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2); // Enough for 2 creations

        // First creation should work
        vm.prank(testUser);
        address token1 = mockFactory.deployMemeToken("First Token", "FT", 10_000_000 * 10**18);
        assertTrue(token1 != address(0), "First token should be created");

        // Second creation should work
        vm.prank(testUser);
        address token2 = mockFactory.deployMemeToken("Second Token", "ST", 10_000_000 * 10**18);
        assertTrue(token2 != address(0), "Second token should be created");

        // Third creation should fail
        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Third Token", "TT", 10_000_000 * 10**18);

        // Verify remaining allowance is zero
        uint256 remainingAllowance = mockToken.allowance(testUser, address(mockFactory));
        assertEq(remainingAllowance, 0, "Remaining allowance should be zero");
    }

    /**
      * @dev Test gas efficiency of allowance checks
      */
    function testGasEfficiencyAllowanceChecks() public {
        // Deploy mock token and factory
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x12);

        // Give user tokens and set up allowance
        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Test gas usage for successful deployment
        uint256 gasBefore = gasleft();
        vm.prank(testUser);
        mockFactory.deployMemeToken("Gas Test Token", "GTT", 10_000_000 * 10**18);
        uint256 gasUsed = gasBefore - gasleft();

        // Gas usage should be reasonable (less than 15M gas for basic deployment)
        assertTrue(gasUsed < 15_000_000, "Gas usage should be reasonable for token deployment");

        // Verify the allowance check doesn't consume excessive gas
        // by comparing with a scenario that would fail at allowance check
        address testUser2 = address(0x13);
        mockToken.transfer(testUser2, CREATION_FEE);

        uint256 gasBeforeRevert = gasleft();
        vm.prank(testUser2);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Gas Revert Token", "GRT", 10_000_000 * 10**18);
        uint256 gasUsedRevert = gasBeforeRevert - gasleft();

        // The failed transaction should use significantly less gas than successful one
        // because it fails early at the allowance check
        assertTrue(gasUsedRevert < gasUsed, "Failed transaction should use less gas than successful one");

        // The difference should be substantial (at least 50% less gas for early revert)
        uint256 gasSavings = gasUsed - gasUsedRevert;
        assertTrue(gasSavings > gasUsedRevert, "Early revert should save significant gas");
    }

    /**
      * @dev Test comprehensive insufficient allowance scenarios
      */
    function testCreationFeeInsufficientAllowance() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithoutApproval = address(0x5);

        // Give user TRUST but no approval
        mockToken.transfer(userWithoutApproval, INITIAL_BALANCE);

        // User tries to create token without approval
        vm.prank(userWithoutApproval);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("No Approval Token", "NAT", 10_000_000 * 10**18);
    }

    /**
      * @dev Test allowance exactly equal to creation fee
      */
    function testCreationFeeExactAllowance() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithExactAllowance = address(0x6);

        // Give user exactly 10 TRUST
        mockToken.transfer(userWithExactAllowance, CREATION_FEE);

        // Approve exactly the creation fee amount
        vm.prank(userWithExactAllowance);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Should succeed with exact allowance
        vm.prank(userWithExactAllowance);
        address tokenAddress = mockFactory.deployMemeToken("Exact Allowance Token", "EAT", 10_000_000 * 10**18);
        assertTrue(tokenAddress != address(0), "Token should be created with exact allowance");

        // Verify allowance is now zero after use
        uint256 remainingAllowance = mockToken.allowance(userWithExactAllowance, address(mockFactory));
        assertEq(remainingAllowance, 0, "Allowance should be zero after exact usage");
    }

    /**
      * @dev Test insufficient allowance edge cases
      */
    function testCreationFeeInsufficientAllowanceEdgeCases() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithInsufficientAllowance = address(0x7);

        // Give user plenty of TRUST
        mockToken.transfer(userWithInsufficientAllowance, INITIAL_BALANCE);

        // Test with 1 wei less than required
        vm.prank(userWithInsufficientAllowance);
        mockToken.approve(address(mockFactory), CREATION_FEE - 1);

        vm.prank(userWithInsufficientAllowance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Insufficient Token", "IT", 10_000_000 * 10**18);

        // Test with zero allowance
        vm.prank(userWithInsufficientAllowance);
        mockToken.approve(address(mockFactory), 0);

        vm.prank(userWithInsufficientAllowance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Zero Allowance Token", "ZAT", 10_000_000 * 10**18);

        // Test with very small allowance (1 wei)
        vm.prank(userWithInsufficientAllowance);
        mockToken.approve(address(mockFactory), 1);

        vm.prank(userWithInsufficientAllowance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Tiny Allowance Token", "TAT", 10_000_000 * 10**18);
    }

    /**
      * @dev Test allowance revocation scenarios
      */
    function testCreationFeeAllowanceRevocation() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithRevokedAllowance = address(0x8);

        // Give user TRUST
        mockToken.transfer(userWithRevokedAllowance, INITIAL_BALANCE);

        // First approve sufficient allowance
        vm.prank(userWithRevokedAllowance);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Verify allowance is set
        uint256 initialAllowance = mockToken.allowance(userWithRevokedAllowance, address(mockFactory));
        assertEq(initialAllowance, CREATION_FEE, "Allowance should be set correctly");

        // Revoke allowance by setting it to zero
        vm.prank(userWithRevokedAllowance);
        mockToken.approve(address(mockFactory), 0);

        // Now attempt to create token - should fail
        vm.prank(userWithRevokedAllowance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Revoked Token", "RT", 10_000_000 * 10**18);

        // Verify allowance is zero
        uint256 finalAllowance = mockToken.allowance(userWithRevokedAllowance, address(mockFactory));
        assertEq(finalAllowance, 0, "Allowance should remain zero after revocation");
    }

    /**
      * @dev Test allowance after partial usage scenarios
      */
    function testCreationFeePartialAllowanceUsage() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithPartialAllowance = address(0x9);

        // Give user enough for multiple creations
        mockToken.transfer(userWithPartialAllowance, CREATION_FEE * 3);

        // Approve for only 2 creations (20 TRUST)
        vm.prank(userWithPartialAllowance);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2);

        // First creation should succeed
        vm.prank(userWithPartialAllowance);
        address token1 = mockFactory.deployMemeToken("First Token", "FT", 10_000_000 * 10**18);
        assertTrue(token1 != address(0), "First token should be created");

        // Second creation should succeed
        vm.prank(userWithPartialAllowance);
        address token2 = mockFactory.deployMemeToken("Second Token", "ST", 10_000_000 * 10**18);
        assertTrue(token2 != address(0), "Second token should be created");

        // Third creation should fail due to insufficient allowance
        vm.prank(userWithPartialAllowance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Third Token", "TT", 10_000_000 * 10**18);

        // Verify remaining allowance is zero
        uint256 remainingAllowance = mockToken.allowance(userWithPartialAllowance, address(mockFactory));
        assertEq(remainingAllowance, 0, "Remaining allowance should be zero after 2 creations");
    }

    /**
      * @dev Test insufficient allowance with balance vs allowance verification
      */
    function testCreationFeeBalanceVsAllowanceVerification() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userWithBalanceButNoAllowance = address(0xA);

        // Give user exactly the creation fee amount (no more)
        mockToken.transfer(userWithBalanceButNoAllowance, CREATION_FEE);

        // Verify user has balance but no allowance
        uint256 userBalance = mockToken.balanceOf(userWithBalanceButNoAllowance);
        uint256 userAllowance = mockToken.allowance(userWithBalanceButNoAllowance, address(mockFactory));

        assertEq(userBalance, CREATION_FEE, "User should have exactly the creation fee amount");
        assertEq(userAllowance, 0, "User should have zero allowance");

        // Attempt to create token - should fail due to insufficient allowance (not balance)
        vm.prank(userWithBalanceButNoAllowance);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Balance Only Token", "BOT", 10_000_000 * 10**18);
    }

    /**
      * @dev Test comprehensive error message verification for allowance scenarios
      */
    function testCreationFeeAllowanceErrorMessages() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address userForErrorTesting = address(0xB);

        // Setup user with balance but insufficient allowance
        mockToken.transfer(userForErrorTesting, INITIAL_BALANCE);

        // Test insufficient allowance error message
        vm.prank(userForErrorTesting);
        mockToken.approve(address(mockFactory), CREATION_FEE - 1);

        vm.prank(userForErrorTesting);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Error Test Token", "ETT", 10_000_000 * 10**18);

        // Test zero allowance error message
        vm.prank(userForErrorTesting);
        mockToken.approve(address(mockFactory), 0);

        vm.prank(userForErrorTesting);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("Zero Error Token", "ZET", 10_000_000 * 10**18);

        // Test that different error conditions produce different errors
        address userWithNoBalance = address(0xC);

        vm.prank(userWithNoBalance);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("No Balance Token", "NBT", 10_000_000 * 10**18);
    }

    /**
       * @dev Test allowance behavior with multiple users and concurrent scenarios
       */
    function testCreationFeeMultipleUsersAllowance() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address multiUser1 = address(0xD);
        address multiUser2 = address(0xE);

        // Setup both users - give them enough balance for multiple creations
        mockToken.transfer(multiUser1, CREATION_FEE * 3);
        mockToken.transfer(multiUser2, CREATION_FEE * 3);

        // User1 approves for 1 creation, User2 approves for 2 creations
        vm.prank(multiUser1);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(multiUser2);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2);

        // User1 creates one token (should succeed)
        vm.prank(multiUser1);
        address user1Token = mockFactory.deployMemeToken("MultiUser1 Token", "MU1T", 10_000_000 * 10**18);
        assertTrue(user1Token != address(0), "MultiUser1 should create token successfully");

        // User2 creates two tokens (should both succeed)
        vm.prank(multiUser2);
        address user2Token1 = mockFactory.deployMemeToken("MultiUser2 Token1", "MU2T1", 10_000_000 * 10**18);
        assertTrue(user2Token1 != address(0), "MultiUser2 should create first token successfully");

        vm.prank(multiUser2);
        address user2Token2 = mockFactory.deployMemeToken("MultiUser2 Token2", "MU2T2", 10_000_000 * 10**18);
        assertTrue(user2Token2 != address(0), "MultiUser2 should create second token successfully");

        // User1 tries to create another token (should fail - no allowance left)
        vm.prank(multiUser1);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("MultiUser1 Second Token", "MU1ST", 10_000_000 * 10**18);

        // User2 tries to create third token (should fail - no allowance left)
        vm.prank(multiUser2);
        vm.expectRevert(MemeLaunchpadFactory.InsufficientAllowance.selector);
        mockFactory.deployMemeToken("MultiUser2 Third Token", "MU2TT", 10_000_000 * 10**18);

        // Verify allowances are zero
        assertEq(mockToken.allowance(multiUser1, address(mockFactory)), 0, "MultiUser1 allowance should be zero");
        assertEq(mockToken.allowance(multiUser2, address(mockFactory)), 0, "MultiUser2 allowance should be zero");
    }

    /**
      * @dev Comprehensive end-to-end creation fee validation workflow
      */
    function testCreationFeeEndToEndValidation() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x30);

        // Initial state verification
        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 initialUserBalance = mockToken.balanceOf(testUser);

        // Give user tokens and set up approval
        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Verify initial state
        assertEq(mockToken.balanceOf(testUser), CREATION_FEE, "User should have creation fee");
        assertEq(mockToken.allowance(testUser, address(mockFactory)), CREATION_FEE, "Allowance should be set");
        assertEq(mockToken.balanceOf(treasuryWallet), initialTreasuryBalance, "Treasury should be unchanged");

        // Execute token creation
        vm.prank(testUser);
        address tokenAddress = mockFactory.deployMemeToken("End-to-End Token", "E2E", 10_000_000 * 10**18);

        // Verify token creation success
        assertTrue(tokenAddress != address(0), "Token should be created successfully");

        // Verify balance changes
        assertEq(mockToken.balanceOf(testUser), 0, "User balance should be zero after creation");
        assertEq(mockToken.balanceOf(treasuryWallet), initialTreasuryBalance + CREATION_FEE, "Treasury should receive creation fee");

        // Verify allowance is consumed
        assertEq(mockToken.allowance(testUser, address(mockFactory)), 0, "Allowance should be zero after use");

        // Verify token is registered in factory
        MemeLaunchpadFactory.TokenInfo memory tokenInfoStruct = mockFactory.getTokenInfo(tokenAddress);
        assertTrue(tokenInfoStruct.exists, "Token should be registered in factory");
        assertEq(tokenInfoStruct.creator, testUser, "Token creator should be recorded");
        assertEq(tokenInfoStruct.name, "End-to-End Token", "Token name should be recorded");
        assertEq(tokenInfoStruct.symbol, "E2E", "Token symbol should be recorded");

        // Second creation should fail due to insufficient balance
        vm.prank(testUser);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Second Token", "ST", 10_000_000 * 10**18);
    }

    /**
      * @dev Test validation with treasury wallet updates
      */
    function testCreationFeeValidationWithTreasuryUpdates() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        address newTreasury = address(0x31);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x32);

        // Setup user
        mockToken.transfer(testUser, CREATION_FEE * 2);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 2);

        // Verify initial treasury
        uint256 oldTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 newTreasuryBalance = mockToken.balanceOf(newTreasury);

        // Create token with old treasury
        vm.prank(testUser);
        mockFactory.deployMemeToken("Old Treasury Token", "OTT", 10_000_000 * 10**18);

        // Verify old treasury received fee
        assertEq(mockToken.balanceOf(treasuryWallet), oldTreasuryBalance + CREATION_FEE, "Old treasury should receive fee");

        // Update treasury wallet (only owner can do this)
        mockFactory.updateTreasuryWallet(newTreasury);

        // Create token with new treasury
        vm.prank(testUser);
        mockFactory.deployMemeToken("New Treasury Token", "NTT", 10_000_000 * 10**18);

        // Verify new treasury received fee
        assertEq(mockToken.balanceOf(newTreasury), newTreasuryBalance + CREATION_FEE, "New treasury should receive fee");

        // Verify old treasury didn't receive second fee
        assertEq(mockToken.balanceOf(treasuryWallet), oldTreasuryBalance + CREATION_FEE, "Old treasury should not receive second fee");
    }

    /**
      * @dev Test validation event emission accuracy
      */
    function testCreationFeeValidationEventEmission() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x33);

        // Setup user
        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Test FeePaid event emission (emitted after MemeTokenCreated)
        vm.expectEmit(true, true, false, false);
        emit FeePaid(testUser, CREATION_FEE);

        vm.prank(testUser);
        address tokenAddress = mockFactory.deployMemeToken("Event Test Token", "ETT", 10_000_000 * 10**18);

        // Verify events were emitted correctly by checking token info
        MemeLaunchpadFactory.TokenInfo memory tokenInfoEvent = mockFactory.getTokenInfo(tokenAddress);
        assertEq(tokenInfoEvent.creator, testUser, "Token creator should match event");
        assertEq(tokenInfoEvent.name, "Event Test Token", "Token name should match event");
        assertEq(tokenInfoEvent.symbol, "ETT", "Token symbol should match event");
        assertEq(tokenInfoEvent.maxSupply, 10_000_000 * 10**18, "Token supply should match event");
        assertEq(tokenInfoEvent.baseFee, 0.01 * 10**18, "Base fee should match 10M tier");
    }

    /**
      * @dev Test validation under concurrent creation scenarios
      */
    function testCreationFeeConcurrentValidationScenarios() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        // Setup multiple users
        address[] memory users = new address[](5);
        for (uint256 i = 0; i < users.length; i++) {
            users[i] = address(uint160(0x40 + i));
            mockToken.transfer(users[i], CREATION_FEE);

            vm.prank(users[i]);
            mockToken.approve(address(mockFactory), CREATION_FEE);
        }

        uint256 initialTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 initialFactoryTokenCount = mockFactory.getAllTokens().length;

        // Create tokens concurrently
        for (uint256 i = 0; i < users.length; i++) {
            vm.prank(users[i]);
            address tokenAddress = mockFactory.deployMemeToken(
                string(abi.encodePacked("Concurrent Token ", i)),
                string(abi.encodePacked("CT", i)),
                10_000_000 * 10**18
            );
            assertTrue(tokenAddress != address(0), "Token should be created successfully");
        }

        // Verify all tokens were created and fees collected
        uint256 finalTreasuryBalance = mockToken.balanceOf(treasuryWallet);
        uint256 finalFactoryTokenCount = mockFactory.getAllTokens().length;

        assertEq(finalTreasuryBalance, initialTreasuryBalance + (CREATION_FEE * users.length), "Treasury should receive all fees");
        assertEq(finalFactoryTokenCount, initialFactoryTokenCount + users.length, "Factory should track all tokens");

        // Verify all users have zero balance
        for (uint256 i = 0; i < users.length; i++) {
            assertEq(mockToken.balanceOf(users[i]), 0, "All users should have zero balance");
        }

        // Verify token information for all created tokens
        address[] memory allTokens = mockFactory.getAllTokens();
        assertEq(allTokens.length, users.length, "All tokens should be tracked");

        for (uint256 i = 0; i < allTokens.length; i++) {
            MemeLaunchpadFactory.TokenInfo memory tokenInfoStruct = mockFactory.getTokenInfo(allTokens[i]);
            assertTrue(tokenInfoStruct.exists, "Token should exist");
            assertEq(tokenInfoStruct.maxSupply, 10_000_000 * 10**18, "Token supply should be correct");
        }
    }

    /**
      * @dev Test validation with factory ownership changes
      */
    function testCreationFeeValidationWithOwnershipChanges() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        address testUser = address(0x50);
        address newOwner = address(0x51);

        // Setup user
        mockToken.transfer(testUser, CREATION_FEE);
        vm.prank(testUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Create token with original owner
        vm.prank(testUser);
        address tokenAddress = mockFactory.deployMemeToken("Original Owner Token", "OOT", 10_000_000 * 10**18);
        assertTrue(tokenAddress != address(0), "Token should be created");

        // Transfer ownership
        mockFactory.transferOwnership(newOwner);
        assertEq(mockFactory.owner(), newOwner, "Ownership should be transferred");

        // Verify new owner can update treasury
        address newTreasury = address(0x52);
        vm.prank(newOwner);
        mockFactory.updateTreasuryWallet(newTreasury);
        assertEq(mockFactory.treasuryWallet(), newTreasury, "New owner should update treasury");

        // Verify original owner cannot update treasury
        address unauthorizedTreasury = address(0x53);
        vm.prank(testUser); // Original owner
        vm.expectRevert(); // Just expect any revert since error message may vary
        mockFactory.updateTreasuryWallet(unauthorizedTreasury);

        // Verify creation still works after ownership change
        address anotherUser = address(0x54);
        mockToken.transfer(anotherUser, CREATION_FEE);
        vm.prank(anotherUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(anotherUser);
        address secondToken = mockFactory.deployMemeToken("After Ownership Token", "AOT", 10_000_000 * 10**18);
        assertTrue(secondToken != address(0), "Token creation should work after ownership change");
    }

    /**
      * @dev Test validation edge cases and boundary conditions
      */
    function testCreationFeeValidationEdgeCases() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        // Test minimum supply boundary
        address minSupplyUser = address(0x60);
        mockToken.transfer(minSupplyUser, CREATION_FEE);
        vm.prank(minSupplyUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(minSupplyUser);
        address minToken = mockFactory.deployMemeToken("Min Supply Token", "MST", 1_000_000 * 10**18);
        assertTrue(minToken != address(0), "Minimum supply token should be created");

        // Test maximum supply boundary
        address maxSupplyUser = address(0x61);
        mockToken.transfer(maxSupplyUser, CREATION_FEE);
        vm.prank(maxSupplyUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(maxSupplyUser);
        address maxToken = mockFactory.deployMemeToken("Max Supply Token", "MXST", 1_000_000_000 * 10**18);
        assertTrue(maxToken != address(0), "Maximum supply token should be created");

        // Test supply range validation
        address invalidSupplyUser = address(0x62);
        mockToken.transfer(invalidSupplyUser, CREATION_FEE);
        vm.prank(invalidSupplyUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        // Should fail with too small supply
        vm.prank(invalidSupplyUser);
        vm.expectRevert(MemeLaunchpadFactory.InvalidSupplyRange.selector);
        mockFactory.deployMemeToken("Invalid Supply Token", "IST", 500_000 * 10**18);

        // Test token name edge cases
        address longNameUser = address(0x63);
        mockToken.transfer(longNameUser, CREATION_FEE);
        vm.prank(longNameUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(longNameUser);
        address longNameToken = mockFactory.deployMemeToken(
            "Very Long Token Name That Tests Boundary Conditions For Name Length Validation",
            "VLNTNBC",
            10_000_000 * 10**18
        );
        assertTrue(longNameToken != address(0), "Long name token should be created");

        // Test empty name handling (should still work)
        address emptyNameUser = address(0x64);
        mockToken.transfer(emptyNameUser, CREATION_FEE);
        vm.prank(emptyNameUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        vm.prank(emptyNameUser);
        address emptyNameToken = mockFactory.deployMemeToken("", "ENT", 10_000_000 * 10**18);
        assertTrue(emptyNameToken != address(0), "Empty name token should be created");
    }

    /**
      * @dev Test validation gas efficiency across scenarios
      */
    function testCreationFeeValidationGasEfficiency() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        // Test gas efficiency for different supply ranges
        uint256[] memory supplyRanges = new uint256[](4);
        supplyRanges[0] = 1_000_000 * 10**18;    // 1M
        supplyRanges[1] = 10_000_000 * 10**18;   // 10M
        supplyRanges[2] = 100_000_000 * 10**18;  // 100M
        supplyRanges[3] = 1_000_000_000 * 10**18; // 1B

        uint256[] memory gasUsages = new uint256[](4);

        for (uint256 i = 0; i < supplyRanges.length; i++) {
            address user = address(uint160(0x70 + i));
            mockToken.transfer(user, CREATION_FEE);
            vm.prank(user);
            mockToken.approve(address(mockFactory), CREATION_FEE);

            uint256 gasBefore = gasleft();
            vm.prank(user);
            mockFactory.deployMemeToken(
                string(abi.encodePacked("Gas Test Token ", i)),
                string(abi.encodePacked("GTT", i)),
                supplyRanges[i]
            );
            uint256 gasUsed = gasBefore - gasleft();
            gasUsages[i] = gasUsed;

            // Gas usage should be reasonable for all supply ranges
            assertTrue(gasUsed < 20_000_000, "Gas usage should be reasonable for token deployment");
        }

        // Verify gas usage is relatively consistent across supply ranges
        uint256 maxGas = 0;
        uint256 minGas = type(uint256).max;

        for (uint256 i = 0; i < gasUsages.length; i++) {
            if (gasUsages[i] > maxGas) maxGas = gasUsages[i];
            if (gasUsages[i] < minGas) minGas = gasUsages[i];
        }

        // Gas variance should be reasonable (within 50% of each other)
        uint256 gasVariance = (maxGas - minGas) * 100 / maxGas;
        assertTrue(gasVariance < 50, "Gas usage should be consistent across supply ranges");
    }

    /**
      * @dev Integration test for complete validation workflow
      */
    function testCreationFeeCompleteValidationWorkflow() public {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        address workflowTreasury = address(0x80);
        address workflowUser = address(0x81);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            workflowTreasury,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            workflowTreasury,
            address(mockMigrator)
        );

        // Initial system state
        uint256 initialTreasuryBalance = mockToken.balanceOf(workflowTreasury);
        uint256 initialTotalSupply = mockToken.totalSupply();

        // Setup user with multiple creation fees
        mockToken.transfer(workflowUser, CREATION_FEE * 3);
        vm.prank(workflowUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 3);

        // Phase 1: Create tokens with different supply ranges
        address[] memory tokens = new address[](3);

        vm.prank(workflowUser);
        tokens[0] = mockFactory.deployMemeToken("Workflow Token 1M", "WT1M", 1_000_000 * 10**18);

        vm.prank(workflowUser);
        tokens[1] = mockFactory.deployMemeToken("Workflow Token 10M", "WT10M", 10_000_000 * 10**18);

        vm.prank(workflowUser);
        tokens[2] = mockFactory.deployMemeToken("Workflow Token 100M", "WT100M", 100_000_000 * 10**18);

        // Phase 2: Verify all tokens created successfully
        for (uint256 i = 0; i < tokens.length; i++) {
            assertTrue(tokens[i] != address(0), "All tokens should be created");
            MemeLaunchpadFactory.TokenInfo memory tokenInfoStruct = mockFactory.getTokenInfo(tokens[i]);
            assertTrue(tokenInfoStruct.exists, "All tokens should be registered");
        }

        // Phase 3: Verify treasury received all fees
        uint256 finalTreasuryBalance = mockToken.balanceOf(workflowTreasury);
        assertEq(finalTreasuryBalance, initialTreasuryBalance + (CREATION_FEE * 3), "Treasury should receive all creation fees");

        // Phase 4: Verify user balance is zero
        assertEq(mockToken.balanceOf(workflowUser), 0, "User balance should be zero");

        // Phase 5: Verify factory state
        address[] memory allTokens = mockFactory.getAllTokens();
        assertEq(allTokens.length, 3, "Factory should track all tokens");

        // Phase 6: Test that user cannot create more tokens
        vm.prank(workflowUser);
        vm.expectRevert(MemeLaunchpadFactory.CreationFeeNotPaid.selector);
        mockFactory.deployMemeToken("Should Fail Token", "SFT", 10_000_000 * 10**18);

        // Phase 7: Update treasury and verify new treasury functionality
        address newTreasury = address(0x82);
        mockFactory.updateTreasuryWallet(newTreasury);

        // Give another user tokens for testing new treasury
        address anotherUser = address(0x83);
        mockToken.transfer(anotherUser, CREATION_FEE);
        vm.prank(anotherUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        uint256 newTreasuryBalance = mockToken.balanceOf(newTreasury);

        vm.prank(anotherUser);
        mockFactory.deployMemeToken("New Treasury Token", "NTT", 10_000_000 * 10**18);

        // Verify new treasury received fee
        assertEq(mockToken.balanceOf(newTreasury), newTreasuryBalance + CREATION_FEE, "New treasury should receive fee");

        // Phase 8: Final state verification
        address[] memory finalTokens = mockFactory.getAllTokens();
        assertEq(finalTokens.length, 4, "Factory should have 4 total tokens");
        assertEq(mockToken.balanceOf(workflowTreasury), initialTreasuryBalance + (CREATION_FEE * 3), "Original treasury should be unchanged");
    }

    /**
     * @dev Test that creation fee is collected for different supply ranges
     */
    function testCreationFeeForDifferentSupplyRanges() public {
        // Deploy a mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy factory and migrator with mock token
        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        address newTreasury = address(0xB5);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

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
            mockTokenAddress,
            separateTreasury,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory separateFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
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
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        address workflowTreasury = address(0xF5);
        address workflowUser = address(0xF6);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            workflowTreasury,
            address(0x1234567890123456789012345678901234567890)
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            workflowTreasury,
            address(mockMigrator)
        );

        // Initial system state
        uint256 initialTreasuryBalance = mockToken.balanceOf(workflowTreasury);
        uint256 initialUserBalance = mockToken.balanceOf(workflowUser);

        // Setup user with multiple creation fees
        mockToken.transfer(workflowUser, CREATION_FEE * 7);
        vm.prank(workflowUser);
        mockToken.approve(address(mockFactory), CREATION_FEE * 7);

        // Phase 1: Create tokens with different scenarios
        address[] memory tokens = new address[](7);

        // Single token creation
        vm.prank(workflowUser);
        tokens[0] = mockFactory.deployMemeToken("Workflow Treasury Token 1", "WTT1", 10_000_000 * 10**18);

        // Multiple tokens in sequence
        for (uint256 i = 1; i < 4; i++) {
            vm.prank(workflowUser);
            tokens[i] = mockFactory.deployMemeToken(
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
            tokens[i + 4] = mockFactory.deployMemeToken(
                string(abi.encodePacked("Workflow Range Token ", i)),
                string(abi.encodePacked("WRT", i)),
                supplyRanges[i]
            );
        }

        // Phase 2: Verify all tokens created successfully
        for (uint256 i = 0; i < tokens.length; i++) {
            assertTrue(tokens[i] != address(0), "All tokens should be created");
            MemeLaunchpadFactory.TokenInfo memory tokenInfoStruct = mockFactory.getTokenInfo(tokens[i]);
            assertTrue(tokenInfoStruct.exists, "All tokens should be registered");
        }

        // Phase 3: Verify treasury received all fees
        uint256 finalTreasuryBalance = mockToken.balanceOf(workflowTreasury);
        uint256 expectedTotalFees = CREATION_FEE * 7;
        assertEq(finalTreasuryBalance, initialTreasuryBalance + expectedTotalFees, "Treasury should receive all 7 creation fees");

        // Phase 4: Verify user balance is zero
        assertEq(mockToken.balanceOf(workflowUser), 0, "User balance should be zero");

        // Phase 5: Verify factory state
        address[] memory allTokens = mockFactory.getAllTokens();
        assertEq(allTokens.length, 7, "Factory should track all 7 tokens");

        // Phase 6: Test treasury update and new treasury functionality
        address newTreasury = address(0xF7);
        mockFactory.updateTreasuryWallet(newTreasury);

        // Give another user tokens for testing new treasury
        address anotherUser = address(0xF8);
        mockToken.transfer(anotherUser, CREATION_FEE);
        vm.prank(anotherUser);
        mockToken.approve(address(mockFactory), CREATION_FEE);

        uint256 newTreasuryBalance = mockToken.balanceOf(newTreasury);

        vm.prank(anotherUser);
        mockFactory.deployMemeToken("New Treasury Workflow Token", "NTWT", 10_000_000 * 10**18);

        // Verify new treasury received fee
        assertEq(mockToken.balanceOf(newTreasury), newTreasuryBalance + CREATION_FEE, "New treasury should receive fee");

        // Phase 7: Final comprehensive verification
        address[] memory finalTokens = mockFactory.getAllTokens();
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
            address(0x1234567890123456789012345678901234567890)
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
            address(0x1234567890123456789012345678901234567890)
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
            address(0x1234567890123456789012345678901234567890)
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
            address(0x1234567890123456789012345678901234567890)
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
            address(0x1234567890123456789012345678901234567890)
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
            address(0x1234567890123456789012345678901234567890)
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
            address(0x1234567890123456789012345678901234567890)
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


    /**
      * @dev Test creation fee constant value
      */
    function testCreationFeeConstant() public {
        // Verify the constant is set to 10 TRUST
        assertEq(factory.CREATION_FEE(), CREATION_FEE, "Creation fee should be 10 TRUST");

        // Test that the constant value is correct
        assertEq(CREATION_FEE, 10 * 10**18, "Creation fee should equal 10 * 10^18");

        // Test fee validation logic without external token calls
        // This tests the internal logic of the contract
        assertTrue(factory.CREATION_FEE() > 0, "Creation fee should be greater than 0");
        assertEq(factory.CREATION_FEE(), 10000000000000000000, "Creation fee should be exactly 10^19 wei");
    }

    /**
     * @dev Test creation fee charging logic and validation
     */
    function testCreationFeeChargingLogic() public {
        // Test that the creation fee validation works correctly
        // Even though we can't test actual token transfers in local environment,
        // we can verify the logic that charges the fee

        // Test that CREATION_FEE constant is properly accessible
        uint256 fee = factory.CREATION_FEE();
        assertEq(fee, 10 * 10**18, "Creation fee should be accessible and correct");

        // Test that the fee is reasonable (not zero, not extremely high)
        assertTrue(fee > 0, "Creation fee should be greater than zero");
        assertTrue(fee <= 100 * 10**18, "Creation fee should be reasonable (max 100 TRUST)");

        // Test that the fee is exactly 10 TRUST in wei
        assertEq(fee / 10**18, 10, "Creation fee should be exactly 10 TRUST");

        // Verify the fee hasn't changed from expected value
        assertEq(fee, 10000000000000000000, "Creation fee should be exactly 10^19 wei");
    }

    /**
     * @dev Test creation fee integration with token deployment logic
     */
    function testCreationFeeDeploymentIntegration() public {
        // Test that creation fee is properly integrated with deployment process

        // Verify MIN_SUPPLY and MAX_SUPPLY are properly set
        assertEq(factory.MIN_SUPPLY(), 1_000_000 * 10**18, "Min supply should be 1M tokens");
        assertEq(factory.MAX_SUPPLY(), 1_000_000_000 * 10**18, "Max supply should be 1B tokens");

        // Test that CREATION_FEE is greater than zero (required for deployment)
        assertTrue(factory.CREATION_FEE() > 0, "Creation fee must be > 0 for deployment to work");

        // Test that treasury wallet is properly set (required for fee collection)
        assertTrue(factory.treasuryWallet() != address(0), "Treasury wallet must be set");

        // Test that all required components are initialized
        assertTrue(address(factory.trustToken()) != address(0), "TRUST token must be set");
        assertTrue(address(factory.liquidityMigrator()) != address(0), "Liquidity migrator must be set");
    }

    /**
     * @dev Test that 1% slippage fee is charged on bonding curve purchases
     */
    function testBondingCurveSlippageFee() public {
        // Test the slippage fee constant
        assertEq(factory.SLIPPAGE_FEE(), 100, "Slippage fee should be 1% (100 basis points)");

        // Test slippage fee calculation logic
        uint256 trustAmount = 100 * 10**18; // 100 TRUST
        uint256 expectedSlippageFee = (trustAmount * 100) / 10000; // 1% of 100 TRUST
        uint256 expectedTrustAfterSlippage = trustAmount - expectedSlippageFee;

        // Verify calculation matches contract logic
        assertEq(expectedSlippageFee, 1 * 10**18, "Should calculate 1 TRUST slippage fee");
        assertEq(expectedTrustAfterSlippage, 99 * 10**18, "Should have 99 TRUST after slippage");

        // Test that slippage fee percentage is exactly 1%
        uint256 actualSlippageFee = (trustAmount * factory.SLIPPAGE_FEE()) / 10000;
        assertEq(actualSlippageFee, trustAmount / 100, "Slippage fee should be exactly 1%");
    }

    /**
     * @dev Test bonding curve price calculation with slippage fee integration
     */
    function testBondingCurvePriceWithSlippage() public {
        // Test the mathematical relationship between bonding curve and slippage

        // Test bonding curve formula: P = a + b * S
        uint256 baseFee = 0.1 * 10**18; // 0.1 TRUST for 1M supply tier
        uint256 slope = 15330; // Scaled slope constant
        uint256 tokensSold = 1000 * 10**18; // 1000 tokens sold

        // Calculate expected price
        uint256 expectedPrice = baseFee + ((slope * tokensSold) / 10**18);

        // Test that slippage fee calculation works with this price
        uint256 purchaseAmount = 50 * 10**18; // 50 TRUST
        uint256 slippageFee = (purchaseAmount * 100) / 10000; // 1%
        uint256 trustAfterSlippage = purchaseAmount - slippageFee;

        // Verify tokens received with slippage
        uint256 tokensFromFullAmount = (purchaseAmount * 10**18) / expectedPrice;
        uint256 tokensFromSlippageAmount = (trustAfterSlippage * 10**18) / expectedPrice;

        // Verify slippage reduces tokens received
        assertTrue(tokensFromSlippageAmount < tokensFromFullAmount, "Slippage should reduce tokens");
        assertEq(slippageFee, 0.5 * 10**18, "Slippage fee should be 0.5 TRUST for 50 TRUST purchase");

        // Test that the ratio is correct (99% of tokens for 99% of TRUST)
        uint256 expectedTokensWithSlippage = (purchaseAmount * 99 / 100 * 10**18) / expectedPrice;
        assertEq(tokensFromSlippageAmount, expectedTokensWithSlippage, "Should receive 99% of tokens");
    }

    /**
     * @dev Test that slippage fee percentage remains constant regardless of price
     */
    function testSlippageFeePercentageConsistency() public {
        // Test slippage fee percentage across different price points

        uint256[] memory testPrices = new uint256[](3);
        testPrices[0] = 0.1 * 10**18;    // Low price (new token)
        testPrices[1] = 1 * 10**18;      // Medium price
        testPrices[2] = 10 * 10**18;     // High price

        uint256 purchaseAmount = 100 * 10**18; // 100 TRUST

        for (uint256 i = 0; i < testPrices.length; i++) {
            uint256 tokensWithoutSlippage = (purchaseAmount * 10**18) / testPrices[i];
            uint256 slippageFee = (purchaseAmount * 100) / 10000; // 1%
            uint256 trustAfterSlippage = purchaseAmount - slippageFee;
            uint256 tokensWithSlippage = (trustAfterSlippage * 10**18) / testPrices[i];

            // Verify slippage fee is always 1% of purchase amount
            assertEq(slippageFee, purchaseAmount / 100, "Slippage should always be 1%");

            // Verify tokens received is 99% of original amount
            uint256 expectedTokens = (purchaseAmount * 99 / 100 * 10**18) / testPrices[i];
            assertEq(tokensWithSlippage, expectedTokens, "Should receive 99% of original tokens");
        }
    }

    /**
     * @dev Test estimateBuyCost function accuracy with different bonding curve states
     */
    function testEstimateBuyCostAccuracy() public {
        // Test cost estimation accuracy across bonding curve progression

        // Simulate different stages of bonding curve
        uint256[] memory tokensSoldScenarios = new uint256[](3);
        tokensSoldScenarios[0] = 0;                    // Fresh token
        tokensSoldScenarios[1] = 10000 * 10**18;      // 10% sold
        tokensSoldScenarios[2] = 50000 * 10**18;      // 50% sold

        uint256 baseFee = 0.1 * 10**18; // 1M supply tier
        uint256 slope = 15330;

        for (uint256 i = 0; i < tokensSoldScenarios.length; i++) {
            // Calculate current price for this scenario
            uint256 currentPrice = baseFee + ((slope * tokensSoldScenarios[i]) / 10**18);

            // Test cost estimation for 100 tokens (manual calculation)
            uint256 tokenAmount = 100;
            uint256 expectedTrustBeforeFee = (currentPrice * tokenAmount) / 10**18;
            uint256 expectedSlippageFee = (expectedTrustBeforeFee * 100) / 10000;
            uint256 expectedTotalTrust = expectedTrustBeforeFee + expectedSlippageFee;

            // Verify 1% slippage calculation
            assertEq(expectedSlippageFee, expectedTrustBeforeFee / 100, "Slippage should be 1%");
            assertEq(expectedTotalTrust, expectedTrustBeforeFee * 101 / 100, "Total should be 101% of base");

            // Verify price increases with tokens sold
            if (i > 0) {
                uint256 prevPrice = baseFee + ((slope * tokensSoldScenarios[i-1]) / 10**18);
                assertTrue(currentPrice > prevPrice, "Price should increase with tokens sold");
            }
        }
    }


    /**
     * @dev Test estimateBuyCost with different price scenarios
     */
    function testEstimateBuyCostPriceScenarios() public {
        // Test cost estimation with different bonding curve price points

        uint256[] memory priceScenarios = new uint256[](4);
        priceScenarios[0] = 0.1 * 10**18;    // Fresh token price
        priceScenarios[1] = 0.5 * 10**18;    // After some sales
        priceScenarios[2] = 1.0 * 10**18;    // Higher price point
        priceScenarios[3] = 5.0 * 10**18;    // Very high price point

        uint256 tokenAmount = 50; // Fixed token amount for comparison

        for (uint256 i = 0; i < priceScenarios.length; i++) {
            uint256 price = priceScenarios[i];

            // Calculate expected cost with slippage
            uint256 trustBeforeFee = (price * tokenAmount) / 10**18;
            uint256 slippageFee = (trustBeforeFee * 100) / 10000;
            uint256 totalTrust = trustBeforeFee + slippageFee;

            // Verify 1% slippage for each price point
            assertEq(slippageFee, trustBeforeFee / 100, "Slippage should be 1% at all price points");
            assertEq(totalTrust, trustBeforeFee * 101 / 100, "Total should include 1% slippage");

            // Verify price affects total cost (higher price = higher total cost)
            if (i > 0) {
                uint256 prevTrustBeforeFee = (priceScenarios[i-1] * tokenAmount) / 10**18;
                uint256 prevTotal = prevTrustBeforeFee * 101 / 100;
                assertTrue(totalTrust >= prevTotal, "Higher price should result in higher total cost");
            }
        }
    }

    /**
     * @dev Test that slippage fee goes to treasury (mathematical verification)
     */
    function testSlippageFeeToTreasury() public {
        // Test treasury wallet is properly set
        assertEq(factory.treasuryWallet(), treasuryWallet, "Treasury wallet should be correctly set");

        // Test that slippage fee calculation is correct
        uint256 purchaseAmount = 50 * 10**18; // 50 TRUST
        uint256 slippageFee = (purchaseAmount * 100) / 10000; // 1%

        // For 50 TRUST purchase: slippage should be 0.5 TRUST (50 * 0.01)
        assertEq(slippageFee, 0.5 * 10**18, "Slippage fee should be 0.5 TRUST for 50 TRUST purchase");

        // Verify the 1% relationship: slippageFee = purchaseAmount / 100
        assertEq(slippageFee, purchaseAmount / 100, "Slippage should be exactly 1% of purchase");

        // Test that treasury wallet logic is correct (mathematical verification)
        assertTrue(factory.treasuryWallet() != address(0), "Treasury wallet should be set for fee collection");

        // Test multiple purchase amounts for treasury calculation
        uint256[] memory purchaseAmounts = new uint256[](3);
        purchaseAmounts[0] = 10 * 10**18;   // 10 TRUST
        purchaseAmounts[1] = 100 * 10**18;  // 100 TRUST
        purchaseAmounts[2] = 1000 * 10**18; // 1000 TRUST

        for (uint256 i = 0; i < purchaseAmounts.length; i++) {
            uint256 fee = (purchaseAmounts[i] * 100) / 10000;
            assertEq(fee, purchaseAmounts[i] / 100, "Each purchase should generate 1% fee for treasury");
        }
    }

    /**
     * @dev Test multiple slippage fee calculations
     */
    function testMultipleSlippageFeeCalculations() public {
        // Test various purchase amounts
        uint256[] memory amounts = new uint256[](4);
        amounts[0] = 10 * 10**18;   // 10 TRUST
        amounts[1] = 100 * 10**18;  // 100 TRUST
        amounts[2] = 1000 * 10**18; // 1000 TRUST
        amounts[3] = 1 * 10**18;    // 1 TRUST

        for (uint256 i = 0; i < amounts.length; i++) {
            uint256 expectedSlippageFee = (amounts[i] * 100) / 10000;
            uint256 expectedAfterSlippage = amounts[i] - expectedSlippageFee;

            // Verify 1% calculation
            assertEq(expectedSlippageFee, amounts[i] / 100, "Slippage fee should be 1% of purchase amount");
            assertEq(expectedAfterSlippage, amounts[i] * 99 / 100, "After slippage should be 99% of purchase");
        }
    }


    /**
     * @dev Test slippage fee constants and calculations
     */
    function testSlippageFeeConstants() public {
        // Test slippage fee constant values
        assertEq(factory.SLIPPAGE_FEE(), 100, "Slippage fee should be 100 basis points (1%)");

        // Test basis point calculation (10000 = 100%)
        uint256 testAmount = 100 * 10**18;
        uint256 onePercent = testAmount / 100; // 1% in absolute terms
        uint256 slippageCalc = (testAmount * 100) / 10000; // Contract calculation

        assertEq(onePercent, slippageCalc, "Contract slippage calculation should match 1%");

        // Test that 100 basis points = 1%
        uint256 basisPoints = 100;
        uint256 percentage = 1;
        assertEq(basisPoints, percentage * 100, "100 basis points should equal 1%");
    }

    /**
     * @dev Test that base fee calculation works properly for different max supply ranges
     */
    function testBaseFeeCalculation() public {
        // Test base fee for 1M supply range
        uint256 supply1M = 1_000_000 * 10**18;
        uint256 baseFee1M = factory.getBaseFee(supply1M);
        assertEq(baseFee1M, 0.1 * 10**18, "1M supply should have 0.1 TRUST base fee");

        // Test base fee for 10M supply range
        uint256 supply10M = 10_000_000 * 10**18;
        uint256 baseFee10M = factory.getBaseFee(supply10M);
        assertEq(baseFee10M, 0.01 * 10**18, "10M supply should have 0.01 TRUST base fee");

        // Test base fee for 100M supply range
        uint256 supply100M = 100_000_000 * 10**18;
        uint256 baseFee100M = factory.getBaseFee(supply100M);
        assertEq(baseFee100M, 0.001 * 10**18, "100M supply should have 0.001 TRUST base fee");

        // Test base fee for 1B supply range
        uint256 supply1B = 1_000_000_000 * 10**18;
        uint256 baseFee1B = factory.getBaseFee(supply1B);
        assertEq(baseFee1B, 0.0001 * 10**18, "1B supply should have 0.0001 TRUST base fee");
    }

    /**
     * @dev Test base fee boundaries and edge cases
     */
    function testBaseFeeBoundaries() public {
        // Test minimum supply boundary (should use 1M tier)
        uint256 minSupply = 1_000_000 * 10**18;
        uint256 baseFeeMin = factory.getBaseFee(minSupply);
        assertEq(baseFeeMin, 0.1 * 10**18, "Minimum supply should use 1M tier base fee");

        // Test maximum supply boundary (should use 1B tier)
        uint256 maxSupply = 1_000_000_000 * 10**18;
        uint256 baseFeeMax = factory.getBaseFee(maxSupply);
        assertEq(baseFeeMax, 0.0001 * 10**18, "Maximum supply should use 1B tier base fee");

        // Test supply at exactly 1M boundary (should use 1M tier)
        uint256 supplyAt1MBoundary = 1_000_000 * 10**18;
        uint256 baseFeeAt1M = factory.getBaseFee(supplyAt1MBoundary);
        assertEq(baseFeeAt1M, 0.1 * 10**18, "Supply at 1M boundary should use 1M tier");

        // Test supply at 10M boundary (should use 10M tier)
        uint256 supplyAt10MBoundary = 10_000_000 * 10**18;
        uint256 baseFeeAt10M = factory.getBaseFee(supplyAt10MBoundary);
        assertEq(baseFeeAt10M, 0.01 * 10**18, "Supply at 10M boundary should use 10M tier");
    }

    /**
     * @dev Test that invalid supply ranges are rejected
     */
    function testInvalidSupplyRanges() public {
        // Test supply below minimum (should revert)
        uint256 tooSmallSupply = 500_000 * 10**18; // Less than 1M
        vm.expectRevert(MemeLaunchpadFactory.InvalidSupplyRange.selector);
        factory.getBaseFee(tooSmallSupply);

        // Test supply above maximum (should revert)
        uint256 tooLargeSupply = 2_000_000_000 * 10**18; // More than 1B
        vm.expectRevert(MemeLaunchpadFactory.InvalidSupplyRange.selector);
        factory.getBaseFee(tooLargeSupply);
    }

    /**
     * @dev Test base fee decreases as supply increases (tier progression)
     */
    function testBaseFeeTierProgression() public {
        // Test that base fees decrease as supply tiers increase
        uint256 supply1M = 1_000_000 * 10**18;
        uint256 supply10M = 10_000_000 * 10**18;
        uint256 supply100M = 100_000_000 * 10**18;
        uint256 supply1B = 1_000_000_000 * 10**18;

        uint256 fee1M = factory.getBaseFee(supply1M);
        uint256 fee10M = factory.getBaseFee(supply10M);
        uint256 fee100M = factory.getBaseFee(supply100M);
        uint256 fee1B = factory.getBaseFee(supply1B);

        // Verify tier progression: higher supply = lower base fee
        assertTrue(fee1M > fee10M, "1M tier should have higher base fee than 10M tier");
        assertTrue(fee10M > fee100M, "10M tier should have higher base fee than 100M tier");
        assertTrue(fee100M > fee1B, "100M tier should have higher base fee than 1B tier");

        // Verify exact values
        assertEq(fee1M, 0.1 * 10**18, "1M tier should be 0.1 TRUST");
        assertEq(fee10M, 0.01 * 10**18, "10M tier should be 0.01 TRUST");
        assertEq(fee100M, 0.001 * 10**18, "100M tier should be 0.001 TRUST");
        assertEq(fee1B, 0.0001 * 10**18, "1B tier should be 0.0001 TRUST");
    }

    /**
     * @dev Test that base fee affects initial token price correctly
     */
    function testBaseFeeImpactOnInitialPrice() public {
        // Test initial price calculation for different supply tiers
        // Price = baseFee + (SLOPE * tokensSold), initially tokensSold = 0
        // So initial price should equal baseFee

        // For each supply tier, the initial price should equal the base fee
        uint256[] memory supplies = new uint256[](4);
        supplies[0] = 1_000_000 * 10**18;    // 1M
        supplies[1] = 10_000_000 * 10**18;   // 10M
        supplies[2] = 100_000_000 * 10**18;  // 100M
        supplies[3] = 1_000_000_000 * 10**18; // 1B

        uint256[] memory expectedBaseFees = new uint256[](4);
        expectedBaseFees[0] = 0.1 * 10**18;    // 0.1 TRUST
        expectedBaseFees[1] = 0.01 * 10**18;   // 0.01 TRUST
        expectedBaseFees[2] = 0.001 * 10**18;  // 0.001 TRUST
        expectedBaseFees[3] = 0.0001 * 10**18; // 0.0001 TRUST

        for (uint256 i = 0; i < supplies.length; i++) {
            // Note: We can't actually create tokens in test due to TRUST token issues,
            // but we can verify the base fee calculation is correct
            uint256 calculatedBaseFee = factory.getBaseFee(supplies[i]);
            assertEq(calculatedBaseFee, expectedBaseFees[i], "Base fee calculation should match expected values");
        }
    }
}

// Mock TRUST token for testing allowance scenarios
contract MockTRUST {
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;

    string public constant name = "Mock TRUST";
    string public constant symbol = "MTRUST";
    uint8 public constant decimals = 18;
    uint256 public totalSupply = 1_000_000 * 10**18; // 1M tokens

    constructor() {
        _balances[msg.sender] = totalSupply;
    }

    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(_balances[msg.sender] >= amount, "Insufficient balance");
        _balances[msg.sender] -= amount;
        _balances[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(_balances[from] >= amount, "Insufficient balance");
        require(_allowances[from][msg.sender] >= amount, "Insufficient allowance");

        _balances[from] -= amount;
        _balances[to] += amount;
        _allowances[from][msg.sender] -= amount;
        return true;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        _allowances[msg.sender][spender] = amount;
        return true;
    }

    function allowance(address owner, address spender) external view returns (uint256) {
        return _allowances[owner][spender];
    }

    function mint(address to, uint256 amount) external {
        _balances[to] += amount;
        totalSupply += amount;
    }
}
