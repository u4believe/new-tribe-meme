// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "../src/MemeToken.sol";


/**
 * @title LiquidityMigrator
 * @dev Handles migration of meme tokens to DEX when market cap threshold is reached
 */
contract LiquidityMigrator is Ownable, ReentrancyGuard {
    // TRUST token contract
    IERC20 public trustToken;

    // Treasury wallet for collecting fees
    address public treasuryWallet;

    // Migration threshold in TRUST (49,000 * 10^18)
    uint256 public constant MIGRATION_THRESHOLD = 49000 * 10**18;

    // DEX Factory interface (placeholder for Uniswap V2 style)
    address public dexFactory;

    // Struct to track token migration info
    struct MigrationInfo {
        address tokenAddress;
        address dexPair;
        uint256 migrationTime;
        uint256 finalMarketCap;
        bool migrated;
    }

    // Mapping of token to migration info
    mapping(address => MigrationInfo) public migrationInfo;

    // Events
    event TokenMigrated(
        address indexed tokenAddress,
        address indexed dexPair,
        uint256 finalMarketCap,
        uint256 migrationTime
    );

    event LiquidityAdded(
        address indexed tokenAddress,
        address indexed dexPair,
        uint256 tokenAmount,
        uint256 trustAmount
    );

    // Custom errors
    error AlreadyMigrated();
    error ThresholdNotReached();
    error InsufficientLiquidity();
    error MigrationFailed();
    error NotAuthorized();

    constructor(
        address _trustToken,
        address _treasuryWallet,
        address _dexFactory
    ) Ownable(msg.sender) {
        require(_trustToken != address(0), "Invalid TRUST token");
        require(_treasuryWallet != address(0), "Invalid treasury wallet");
        // Allow placeholder DEX factory during initial deployment
        // require(_dexFactory != address(0), "Invalid DEX factory");

        trustToken = IERC20(_trustToken);
        treasuryWallet = _treasuryWallet;
        dexFactory = _dexFactory;
    }

    /**
     * @dev Migrate token to DEX when threshold is reached
     * @param tokenAddress Address of token to migrate
     * @param currentPrice Current price of token in TRUST
     * @param maxSupply Maximum supply of token
     */
    function migrateToken(
        address tokenAddress,
        uint256 currentPrice,
        uint256 maxSupply
    ) external nonReentrant returns (address dexPair) {
        // Check if already migrated
        if (migrationInfo[tokenAddress].migrated) {
            revert AlreadyMigrated();
        }

        // Calculate current market cap
        uint256 currentMarketCap = currentPrice * maxSupply;
        if (currentMarketCap < MIGRATION_THRESHOLD) {
            revert ThresholdNotReached();
        }

        // Get token contract
        MemeToken token = MemeToken(tokenAddress);

        // Calculate liquidity to migrate (all tokens held by launchpad)
        uint256 tokenBalance = token.balanceOf(msg.sender);
        if (tokenBalance == 0) {
            revert InsufficientLiquidity();
        }

        // Calculate TRUST amount for liquidity (based on current price)
        uint256 trustAmount = currentPrice * tokenBalance;

        // Check if launchpad has enough TRUST for liquidity
        require(trustToken.balanceOf(msg.sender) >= trustAmount, "Insufficient TRUST for liquidity");

        // Create DEX pair (placeholder implementation)
        // In real implementation, this would call Uniswap V2 Factory.createPair()
        address pairAddress = _createDEXPair(tokenAddress);

        // Mark token as migrated
        migrationInfo[tokenAddress] = MigrationInfo({
            tokenAddress: tokenAddress,
            dexPair: pairAddress,
            migrationTime: block.timestamp,
            finalMarketCap: currentMarketCap,
            migrated: true
        });

        // Mark token as migrated in token contract
        token.markMigrated(pairAddress);

        emit TokenMigrated(tokenAddress, pairAddress, currentMarketCap, block.timestamp);

        return pairAddress;
    }

    /**
     * @dev Create DEX pair (placeholder implementation)
     * @param tokenAddress Address of token
     * @return pairAddress Address of created pair
     */
    function _createDEXPair(address tokenAddress) internal returns (address pairAddress) {
        // Placeholder implementation
        // In real deployment, this would integrate with actual DEX like Uniswap V2

        // For now, return a deterministic address based on token and TRUST
        pairAddress = address(uint160(uint256(keccak256(abi.encodePacked(
            tokenAddress,
            address(trustToken),
            block.timestamp
        )))));

        return pairAddress;
    }

    /**
     * @dev Get migration info for a token
     * @param tokenAddress Address of token
     * @return info MigrationInfo struct
     */
    function getMigrationInfo(address tokenAddress) external view returns (MigrationInfo memory) {
        return migrationInfo[tokenAddress];
    }

    /**
     * @dev Check if token should be migrated
     * @param currentMarketCap Current market cap of token
     * @return Whether token should be migrated
     */
    function shouldMigrate(uint256 currentMarketCap) external pure returns (bool) {
        return currentMarketCap >= MIGRATION_THRESHOLD;
    }

    /**
     * @dev Update DEX factory address (only owner)
     * @param _dexFactory New DEX factory address
     */
    function updateDEXFactory(address _dexFactory) external onlyOwner {
        require(_dexFactory != address(0), "Invalid DEX factory");
        dexFactory = _dexFactory;
    }

    /**
     * @dev Update treasury wallet (only owner)
     * @param _treasuryWallet New treasury wallet address
     */
    function updateTreasuryWallet(address _treasuryWallet) external onlyOwner {
        require(_treasuryWallet != address(0), "Invalid treasury wallet");
        treasuryWallet = _treasuryWallet;
    }
}