// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title MemeToken
 * @dev ERC20 token contract for meme tokens with bonding curve support
 */
contract MemeToken is ERC20, Ownable, ReentrancyGuard {
    // Token metadata
    uint256 public maxSupply;
    address public factory;
    address public liquidityMigrator;

    // Allocations (100% for bonding curve)
    uint256 public constant BONDING_CURVE_ALLOCATION = 100; // 100% for bonding curve

    // Migration status
    bool public migrated = false;
    address public dexPair;

    // Events
    event LiquidityMigratorSet(address indexed migrator);
    event TokenMigrated(address indexed dexPair);

    // Modifiers
    modifier onlyFactory() {
        require(msg.sender == factory, "Only factory can call this function");
        _;
    }

    modifier onlyLiquidityMigrator() {
        require(msg.sender == liquidityMigrator, "Only liquidity migrator can call this function");
        _;
    }

    modifier notMigrated() {
        require(!migrated, "Token already migrated");
        _;
    }

    constructor(
        string memory name,
        string memory symbol,
        uint256 _maxSupply,
        address creator,
        address _factory
    ) ERC20(name, symbol) Ownable(creator) {
        require(_maxSupply > 0, "Max supply must be greater than 0");
        require(creator != address(0), "Invalid creator address");
        require(_factory != address(0), "Invalid factory address");

        maxSupply = _maxSupply;
        factory = _factory;

        // No creator allocation - all tokens available for bonding curve
    }

    /**
     * @dev Mint tokens for bonding curve purchases
     * @param to Address to mint tokens to
     * @param amount Amount to mint (without decimals)
     */
    function mintForBondingCurve(address to, uint256 amount) external onlyFactory notMigrated {
        require(to != address(0), "Cannot mint to zero address");
        uint256 mintAmount = amount * 10**decimals();

        // Ensure we don't exceed max supply (100% for bonding curve)
        require(totalSupply() + mintAmount <= maxSupply, "Exceeds max supply");

        _mint(to, mintAmount);
    }

    /**
     * @dev Set liquidity migrator contract address
     * @param _liquidityMigrator Address of liquidity migrator
     */
    function setLiquidityMigrator(address _liquidityMigrator) external onlyFactory {
        require(_liquidityMigrator != address(0), "Invalid migrator address");
        liquidityMigrator = _liquidityMigrator;
        emit LiquidityMigratorSet(_liquidityMigrator);
    }


    /**
     * @dev Mark token as migrated to DEX
     * @param _dexPair Address of DEX pair
     */
    function markMigrated(address _dexPair) external onlyLiquidityMigrator {
        require(!migrated, "Token already migrated");
        require(_dexPair != address(0), "Invalid DEX pair address");

        migrated = true;
        dexPair = _dexPair;

        emit TokenMigrated(_dexPair);
    }

    /**
     * @dev Transfer tokens
     */
    function transfer(address to, uint256 amount) public override returns (bool) {
        return super.transfer(to, amount);
    }

    /**
     * @dev Transfer tokens from one address to another
     */
    function transferFrom(address from, address to, uint256 amount) public override returns (bool) {
        return super.transferFrom(from, to, amount);
    }

    /**
     * @dev Get token information
     */
    function getTokenInfo() external view returns (
        string memory name,
        string memory symbol,
        uint256 supply,
        uint256 maxSupply_,
        address creator,
        address factory_,
        address liquidityMigrator_,
        bool migrated_,
        address dexPair_
    ) {
        return (
            super.name(),
            super.symbol(),
            totalSupply(),
            maxSupply,
            owner(),
            factory,
            liquidityMigrator,
            migrated,
            dexPair
        );
    }

    /**
     * @dev Get allocation information
     */
    function getAllocationInfo() external view returns (
        uint256 bondingCurveAllocation_,
        uint256 availableForBondingCurve
    ) {
        uint256 bondingAlloc = maxSupply;

        return (
            bondingAlloc,
            bondingAlloc - totalSupply()
        );
    }

    /**
     * @dev Check if token is ready for migration (all tokens sold)
     */
    function isReadyForMigration() external view returns (bool) {
        return totalSupply() >= maxSupply;
    }
}