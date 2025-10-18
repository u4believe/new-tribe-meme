// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import "./LiquidityMigrator.sol";

/**
 * @title MemeLaunchpadFactory
 * @dev Factory contract for creating meme tokens with TRUST-based bonding curve
 */
contract MemeLaunchpadFactory is Ownable, ReentrancyGuard {
    // TRUST token contract
    IERC20 public trustToken;

    // Treasury wallet for collecting fees
    address public treasuryWallet;

    // Liquidity migrator contract
    LiquidityMigrator public liquidityMigrator;

    // Creation fee (10 TRUST)
    uint256 public constant CREATION_FEE = 10 * 10**18;

    // Slippage fee (1%)
    uint256 public constant SLIPPAGE_FEE = 100; // 1% in basis points

    // Bonding curve slope constant
    uint256 public constant SLOPE = 15330; // 0.00000000001533 * 10^18 (scaled for precision)

    // Supply range constraints
    uint256 public constant MIN_SUPPLY = 1_000_000 * 10**18;      // 1M tokens
    uint256 public constant MAX_SUPPLY = 1_000_000_000 * 10**18;  // 1B tokens

    // Base fees for different supply ranges (scaled by 10^18 for precision)
    struct BaseFeeRange {
        uint256 maxSupply;
        uint256 baseFee; // Scaled by 10^18
    }

    BaseFeeRange[] public baseFeeRanges;

    // Token information struct
    struct TokenInfo {
        address tokenAddress;
        address creator;
        string name;
        string symbol;
        uint256 maxSupply;
        uint256 baseFee;
        uint256 tokensSold;
        uint256 creationTime;
        bool exists;
    }

    // Mapping of token address to token info
    mapping(address => TokenInfo) public tokenInfo;

    // Array of all created tokens
    address[] public allTokens;

    // Events
    event MemeTokenCreated(
        address indexed tokenAddress,
        address indexed creator,
        string name,
        string symbol,
        uint256 maxSupply,
        uint256 baseFee
    );

    event TokensBought(
        address indexed tokenAddress,
        address indexed buyer,
        uint256 trustAmount,
        uint256 tokensReceived,
        uint256 slippageFee,
        uint256 newPrice
    );

    event TokenMigrated(
        address indexed tokenAddress,
        address indexed dexPair,
        uint256 finalMarketCap
    );

    event MigratedToDEX(
        address indexed token,
        address indexed pairAddress
    );

    event FeePaid(address indexed creator, uint256 feeAmount);

    // Custom errors
    error InvalidSupplyRange();
    error CreationFeeNotPaid();
    error InsufficientAllowance();
    error TokenAlreadyExists();
    error TokenDoesNotExist();
    error InsufficientTRUST();
    error TransferFailed();
    error MigrationFailed();
    error SlippageCalculationError();

    constructor(
        address _trustToken,
        address _treasuryWallet,
        address _liquidityMigrator
    ) Ownable(msg.sender) {
        require(_trustToken != address(0), "Invalid TRUST token");
        require(_treasuryWallet != address(0), "Invalid treasury wallet");
        require(_liquidityMigrator != address(0), "Invalid liquidity migrator");

        trustToken = IERC20(_trustToken);
        treasuryWallet = _treasuryWallet;
        liquidityMigrator = LiquidityMigrator(_liquidityMigrator);

        // Initialize base fee ranges
        _initializeBaseFeeRanges();
    }

    /**
     * @dev Initialize base fee ranges for different supply tiers
     */
    function _initializeBaseFeeRanges() internal {
        // 1M supply: 0.1 TRUST base fee
        baseFeeRanges.push(BaseFeeRange(1_000_000 * 10**18, 0.1 * 10**18));
        // 10M supply: 0.01 TRUST base fee
        baseFeeRanges.push(BaseFeeRange(10_000_000 * 10**18, 0.01 * 10**18));
        // 100M supply: 0.001 TRUST base fee
        baseFeeRanges.push(BaseFeeRange(100_000_000 * 10**18, 0.001 * 10**18));
        // 1B supply: 0.0001 TRUST base fee
        baseFeeRanges.push(BaseFeeRange(1_000_000_000 * 10**18, 0.0001 * 10**18));
    }

    /**
     * @dev Deploy a new meme token
     * @param name Token name
     * @param symbol Token symbol
     * @param maxSupply Maximum token supply (must be 1M to 1B)
     * @return tokenAddress Address of deployed token
     */
    function deployMemeToken(
        string calldata name,
        string calldata symbol,
        uint256 maxSupply
    ) external nonReentrant returns (address tokenAddress) {
        // Validate supply range
        if (maxSupply < MIN_SUPPLY || maxSupply > MAX_SUPPLY) {
            revert InvalidSupplyRange();
        }

        // Check creation fee payment
        if (trustToken.balanceOf(msg.sender) < CREATION_FEE) {
            revert CreationFeeNotPaid();
        }

        if (trustToken.allowance(msg.sender, address(this)) < CREATION_FEE) {
            revert InsufficientAllowance();
        }

        // Transfer creation fee to treasury
        bool feeTransferred = trustToken.transferFrom(msg.sender, treasuryWallet, CREATION_FEE);
        if (!feeTransferred) {
            revert TransferFailed();
        }

        // Get base fee for this supply range
        uint256 baseFee = getBaseFee(maxSupply);

        // Deploy new meme token
        MemeToken newToken = new MemeToken(
            name,
            symbol,
            maxSupply,
            msg.sender,
            address(this)
        );

        tokenAddress = address(newToken);

        // Set liquidity migrator in token contract
        newToken.setLiquidityMigrator(address(liquidityMigrator));

        // Store token information
        tokenInfo[tokenAddress] = TokenInfo({
            tokenAddress: tokenAddress,
            creator: msg.sender,
            name: name,
            symbol: symbol,
            maxSupply: maxSupply,
            baseFee: baseFee,
            tokensSold: 0,
            creationTime: block.timestamp,
            exists: true
        });

        allTokens.push(tokenAddress);

        emit MemeTokenCreated(tokenAddress, msg.sender, name, symbol, maxSupply, baseFee);
        emit FeePaid(msg.sender, CREATION_FEE);
    }

    /**
     * @dev Buy tokens using TRUST with bonding curve
     * @param tokenAddress Address of token to buy
     * @param trustAmount Amount of TRUST to spend
     * @return tokensReceived Amount of tokens received
     */
    function buyTokens(
        address tokenAddress,
        uint256 trustAmount
    ) external nonReentrant returns (uint256 tokensReceived) {
        TokenInfo storage token = tokenInfo[tokenAddress];

        if (!token.exists) {
            revert TokenDoesNotExist();
        }

        if (trustToken.balanceOf(msg.sender) < trustAmount) {
            revert InsufficientTRUST();
        }

        if (trustToken.allowance(msg.sender, address(this)) < trustAmount) {
            revert InsufficientAllowance();
        }

        // Calculate current price using bonding curve formula
        uint256 currentPrice = getCurrentPrice(tokenAddress);

        // Calculate tokens to receive (before slippage)
        uint256 tokensBeforeSlippage = (trustAmount * 10**18) / currentPrice;

        // Apply 1% slippage fee
        uint256 slippageFee = (trustAmount * SLIPPAGE_FEE) / 10000;
        uint256 trustAfterSlippage = trustAmount - slippageFee;

        // Calculate final tokens received
        tokensReceived = (trustAfterSlippage * 10**18) / currentPrice;

        // Ensure we don't exceed max supply
        uint256 remainingSupply = token.maxSupply - token.tokensSold;
        if (tokensReceived > remainingSupply) {
            tokensReceived = remainingSupply;
            // Recalculate TRUST needed for actual tokens received
            trustAfterSlippage = (tokensReceived * currentPrice) / 10**18;
            slippageFee = (trustAfterSlippage * SLIPPAGE_FEE) / (10000 - SLIPPAGE_FEE);
            trustAmount = trustAfterSlippage + slippageFee;
        }

        // Transfer TRUST from buyer
        bool trustTransferred = trustToken.transferFrom(msg.sender, address(this), trustAmount);
        if (!trustTransferred) {
            revert TransferFailed();
        }

        // Send slippage fee to treasury
        if (slippageFee > 0) {
            trustToken.transfer(treasuryWallet, slippageFee);
        }

        // Mint tokens to buyer
        MemeToken(tokenAddress).mintForBondingCurve(msg.sender, tokensReceived);

        // Update token info
        token.tokensSold += tokensReceived;

        // Check if migration threshold reached
        uint256 currentMarketCap = getMarketCap(tokenAddress);
        if (liquidityMigrator.shouldMigrate(currentMarketCap)) {
            _migrateToken(tokenAddress);
        }

        emit TokensBought(
            tokenAddress,
            msg.sender,
            trustAmount,
            tokensReceived,
            slippageFee,
            currentPrice
        );
    }

    /**
      * @dev Get current token price using bonding curve formula
      * @param tokenAddress Address of token
      * @return Current price in TRUST (scaled by 10^18)
      */
    function getCurrentPrice(address tokenAddress) public view returns (uint256) {
        TokenInfo memory token = tokenInfo[tokenAddress];

        if (!token.exists) {
            revert TokenDoesNotExist();
        }

        // P = a + b * S
        // Where: P = token price, a = baseFee, b = SLOPE, S = tokensSold
        // b = 0.00000000001533, scaled = 15330 for 18 decimals precision
        uint256 price = token.baseFee + ((SLOPE * token.tokensSold) / 10**18);

        return price;
    }

    /**
      * @dev Get current market cap
      * @param tokenAddress Address of token
      * @return Current market cap in TRUST
      */
    function getMarketCap(address tokenAddress) public view returns (uint256) {
        TokenInfo memory token = tokenInfo[tokenAddress];

        if (!token.exists) {
            revert TokenDoesNotExist();
        }

        uint256 currentPrice = getCurrentPrice(tokenAddress);
        return (currentPrice * token.maxSupply) / 10**18;
    }

    /**
      * @dev Estimate TRUST cost for buying tokens (including slippage fee)
      * @param tokenAddress Address of token to buy
      * @param tokenAmount Amount of tokens to buy (without decimals)
      * @return trustNeeded Total TRUST needed including 1% slippage fee
      * @return slippageFee Amount of slippage fee included
      */
    function estimateBuyCost(
        address tokenAddress,
        uint256 tokenAmount
    ) public view returns (uint256 trustNeeded, uint256 slippageFee) {
        TokenInfo memory token = tokenInfo[tokenAddress];

        if (!token.exists) {
            revert TokenDoesNotExist();
        }

        // Get current price
        uint256 currentPrice = getCurrentPrice(tokenAddress);

        // Calculate tokens to receive for average price in bonding curve
        // For estimation, we use the current price as approximate
        uint256 estimatedTokensForCurrentPrice = tokenAmount;

        // Calculate TRUST needed before slippage (approximate)
        uint256 trustBeforeSlippage = (currentPrice * estimatedTokensForCurrentPrice) / 10**18;

        // Apply 1% slippage fee
        slippageFee = (trustBeforeSlippage * SLIPPAGE_FEE) / 10000;

        // Total TRUST needed
        trustNeeded = trustBeforeSlippage + slippageFee;

        // Ensure we don't exceed available supply
        uint256 availableSupply = token.maxSupply - token.tokensSold;
        if (estimatedTokensForCurrentPrice > availableSupply) {
            // Recalculate for actual available amount
            uint256 actualTokens = availableSupply;
            trustBeforeSlippage = (currentPrice * actualTokens) / 10**18;
            slippageFee = (trustBeforeSlippage * SLIPPAGE_FEE) / 10000;
            trustNeeded = trustBeforeSlippage + slippageFee;
        }
    }

    /**
     * @dev Get base fee for given max supply
     * @param maxSupply Maximum supply of token
     * @return Base fee in TRUST (scaled by 10^18)
     */
    function getBaseFee(uint256 maxSupply) public view returns (uint256) {
        // Validate supply range first
        if (maxSupply < MIN_SUPPLY || maxSupply > MAX_SUPPLY) {
            revert InvalidSupplyRange();
        }

        for (uint256 i = 0; i < baseFeeRanges.length; i++) {
            if (maxSupply <= baseFeeRanges[i].maxSupply) {
                return baseFeeRanges[i].baseFee;
            }
        }
        revert InvalidSupplyRange();
    }

    /**
     * @dev Get all created tokens
     * @return Array of token addresses
     */
    function getAllTokens() external view returns (address[] memory) {
        return allTokens;
    }

    /**
     * @dev Get token information
     * @param tokenAddress Address of token
     * @return TokenInfo struct
     */
    function getTokenInfo(address tokenAddress) external view returns (TokenInfo memory) {
        TokenInfo memory token = tokenInfo[tokenAddress];

        if (!token.exists) {
            revert TokenDoesNotExist();
        }

        return token;
    }


    /**
      * @dev Internal function to migrate token to DEX
      * @param tokenAddress Address of token to migrate
      */
    function _migrateToken(address tokenAddress) internal {
        TokenInfo memory token = tokenInfo[tokenAddress];

        try liquidityMigrator.migrateToken(
            tokenAddress,
            getCurrentPrice(tokenAddress),
            token.maxSupply
        ) returns (address dexPair) {
            emit TokenMigrated(tokenAddress, dexPair, getMarketCap(tokenAddress));
            emit MigratedToDEX(tokenAddress, dexPair);
        } catch {
            revert MigrationFailed();
        }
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