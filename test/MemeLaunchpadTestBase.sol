// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import {MemeLaunchpadFactory} from "../src/MemeLaunchpadFactory.sol";
import {LiquidityMigrator} from "../src/LiquidityMigrator.sol";
import {MockTRUST} from "./mocks/MockTRUST.sol";

/**
 * @title MemeLaunchpadTestBase
 * @dev Base contract for MemeLaunchpad tests with shared setup and utilities
 */
contract MemeLaunchpadTestBase is Test {
    // Contract instances
    MemeLaunchpadFactory public factory;
    LiquidityMigrator public liquidityMigrator;

    // Test accounts
    address public owner = address(this);
    address public user1 = address(0x1);
    address public user2 = address(0x2);
    address public treasuryWallet = address(0x3);

    // Token addresses (will be set to mock token in setUp)
    address public trustToken;

    // Constants
    uint256 public constant CREATION_FEE = 10 * 10**18; // 10 TRUST
    uint256 public constant INITIAL_BALANCE = 1000 * 10**18;

    // Test helper addresses
    address constant DEX_FACTORY = address(0x1234567890123456789012345678901234567890);
    address constant NEW_TREASURY = address(0x31);

    function setUp() public virtual {
        // Deploy mock TRUST token for testing
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        // Deploy LiquidityMigrator first
        liquidityMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            DEX_FACTORY
        );

        // Deploy MemeLaunchpadFactory
        factory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(liquidityMigrator)
        );

        // Give test users TRUST tokens for testing
        IERC20(mockTokenAddress).transfer(user1, INITIAL_BALANCE);
        IERC20(mockTokenAddress).transfer(user2, INITIAL_BALANCE);

        // Approve factory to spend TRUST tokens
        vm.prank(user1);
        IERC20(mockTokenAddress).approve(address(factory), type(uint256).max);

        vm.prank(user2);
        IERC20(mockTokenAddress).approve(address(factory), type(uint256).max);
    }

    // Helper function to create a mock factory with mock token
    function createMockFactory() internal returns (MemeLaunchpadFactory, MockTRUST) {
        MockTRUST mockToken = new MockTRUST();
        address mockTokenAddress = address(mockToken);

        LiquidityMigrator mockMigrator = new LiquidityMigrator(
            mockTokenAddress,
            treasuryWallet,
            DEX_FACTORY
        );

        MemeLaunchpadFactory mockFactory = new MemeLaunchpadFactory(
            mockTokenAddress,
            treasuryWallet,
            address(mockMigrator)
        );

        return (mockFactory, mockToken);
    }

    // Helper function to setup user with tokens and approval
    function setupUserWithTokens(MockTRUST token, address user, uint256 amount) internal {
        token.transfer(user, amount);
        vm.prank(user);
        IERC20(address(token)).approve(address(factory), amount);
    }

    // Helper function to create token and return address
    function createToken(MemeLaunchpadFactory testFactory, string memory name, string memory symbol, uint256 maxSupply)
        internal returns (address) {
        return testFactory.deployMemeToken(name, symbol, maxSupply);
    }

    // Enhanced helper to setup user with balance and approval for testing
    function setupTestUser(address user, uint256 balance, uint256 approval) internal {
        IERC20(trustToken).transfer(user, balance);

        vm.prank(user);
        IERC20(trustToken).approve(address(factory), approval);
    }

    // Helper to setup mock user with MockTRUST token
    function setupMockUser(MockTRUST mockToken, address user, uint256 amount) internal {
        mockToken.transfer(user, amount);
        vm.prank(user);
        mockToken.approve(address(factory), amount);
    }

    // Helper to create multiple test users at once
    function createMultipleUsers(uint256 count, uint256 balanceEach) internal returns (address[] memory) {
        address[] memory users = new address[](count);
        for (uint256 i = 0; i < count; i++) {
            users[i] = address(uint160(0x1000 + i));
            setupTestUser(users[i], balanceEach, balanceEach);
        }
        return users;
    }

    // Helper to assert token creation success and basic properties
    function assertTokenCreated(address tokenAddress, string memory expectedName, string memory expectedSymbol) internal {
        assertTokenCreatedWithFactory(tokenAddress, expectedName, expectedSymbol, factory);
    }

    // Helper to assert token creation success with specific factory
    function assertTokenCreatedWithFactory(address tokenAddress, string memory expectedName, string memory expectedSymbol, MemeLaunchpadFactory testFactory) internal {
        assertTrue(tokenAddress != address(0), "Token should be created successfully");

        // Get token info from the specific factory
        MemeLaunchpadFactory.TokenInfo memory tokenInfo = testFactory.getTokenInfo(tokenAddress);
        assertTrue(tokenInfo.exists, "Token should be registered in factory");
        assertEq(tokenInfo.name, expectedName, "Token name should match");
        assertEq(tokenInfo.symbol, expectedSymbol, "Token symbol should match");
    }

    // Helper to test fee scenarios with less repetition
    function testFeeScenario(address user, uint256 balance, uint256 requiredFee, bool shouldSucceed, string memory scenario) internal {
        if (balance > 0) {
            IERC20(trustToken).transfer(user, balance);
        }

        vm.prank(user);
        IERC20(trustToken).approve(address(factory), balance);

        if (shouldSucceed) {
            vm.prank(user);
            address tokenAddress = factory.deployMemeToken("Test Token", "TEST", 10_000_000 * 10**18);
            assertTokenCreated(tokenAddress, "Test Token", "TEST");
        } else {
            vm.prank(user);
            vm.expectRevert();
            factory.deployMemeToken("Test Token", "TEST", 10_000_000 * 10**18);
        }
    }

    // Helper to verify treasury balance changes
    function assertTreasuryBalanceChange(uint256 initialBalance, uint256 expectedChange, string memory context) internal {
        uint256 finalBalance = IERC20(trustToken).balanceOf(treasuryWallet);
        assertEq(finalBalance, initialBalance + expectedChange,
            string(abi.encodePacked("Treasury balance should change by expected amount: ", context)));
    }

    // Helper to verify treasury balance changes with specific token
    function assertTreasuryBalanceChangeWithToken(uint256 initialBalance, uint256 expectedChange, address tokenAddress, string memory context) internal {
        uint256 finalBalance = IERC20(tokenAddress).balanceOf(treasuryWallet);
        assertEq(finalBalance, initialBalance + expectedChange,
            string(abi.encodePacked("Treasury balance should change by expected amount: ", context)));
    }
}