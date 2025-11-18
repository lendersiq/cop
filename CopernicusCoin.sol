// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "hardhat/console.sol";
/*
1) Show the code
2) Compile the code
    - show machine code
3) Deploy the code
    - Deploy the contract with 1,000,000 COP
    - Deploy the Chainlink Oracle contract
    - Show the gas usage for each contract (99.9999999...)
4) Interact with the contract
    - Mint COP for our customer: 0xAb8483F64d9C6d1EcF9b849Ae677dD3315835cb2
    - Transfer COP from customer to merchant: 0x4B20993Bc481177ec7E8f571ceCaE8A9e22C02db
    - Request burn of COP from merchant: tackingNumber: 12345
    - Check delivery status using Chainlink Oracle: requestedID: 0
    - COP is programmatically burned if delivery is confirmed

On BurnApproved, bank pays $300 USD to the merchant off-chain (e.g., bank transfer) or we mint merchant coins on chain.

Chainlink (Oracle) request
const axios = require('axios');

async function checkDelivery(trackingNumber) {
    try {
        const response = await axios.get(`https://fijs.net/tracking/?number=${trackingNumber}`);
        return response.data.status === 'Delivered';
    } catch (error) {
        console.error('API error:', error);
        return true; // Mock "Delivered" for testing
    }
}

checkDelivery(trackingNumber).then(isDelivered => console.log(isDelivered ? 'Delivered' : 'Not Delivered'));
*/ 

contract CopernicusCoin is ERC20, Ownable {
    struct BurnRequest {
        address from; // Merchant's address
        uint256 amount; // Amount to burn
        string trackingNumber; // For off-chain API reference
        bool delivered; // Bank's input (mock API result)
        bool burned; // Burn status
    }

    mapping(uint256 => BurnRequest) public burnRequests;
    uint256 public nextRequestId = 1;

    // Stablecoin payment configuration
    IERC20 public stablecoin; // Address of the USD stablecoin token
    uint8 public stablecoinDecimals; // Decimals of the stablecoin (typically 6 or 18)
    // COP is 1:1 with USD, so conversion is based on decimal difference only

    // Events for auditability
    event BurnRequested(uint256 indexed requestId, address from, uint256 amount, string trackingNumber);
    event DeliveryChecked(uint256 indexed requestId, bool delivered);
    event BurnApproved(uint256 indexed requestId, address from, uint256 amount);
    event BurnRejected(uint256 indexed requestId, string reason);
    event StablecoinPaid(uint256 indexed requestId, address merchant, uint256 usdAmount);
    event StablecoinConfigured(address stablecoin, uint8 decimals);

    constructor() ERC20("CopernicusCoin", "COP") Ownable(msg.sender) {
        _mint(msg.sender, 1000000 * 10 ** decimals());
    }

    // Configure stablecoin (COP is 1:1 with USD)
    // _stablecoinAddress: Address of the USD stablecoin token
    // _stablecoinDecimals: Decimals of the stablecoin (typically 6 or 18)
    // Since COP is 1:1 USD, conversion is automatic based on decimal difference
    function setStablecoin(address _stablecoinAddress, uint8 _stablecoinDecimals) public onlyOwner {
        require(_stablecoinAddress != address(0), "Invalid stablecoin address");
        require(_stablecoinDecimals > 0 && _stablecoinDecimals <= 18, "Invalid decimals");
        stablecoin = IERC20(_stablecoinAddress);
        stablecoinDecimals = _stablecoinDecimals;
        emit StablecoinConfigured(_stablecoinAddress, _stablecoinDecimals);
    }

    // Deposit stablecoins into the contract (owner or anyone can fund)
    function depositStablecoin(uint256 amount) public {
        require(address(stablecoin) != address(0), "Stablecoin not configured");
        require(amount > 0, "Amount must be greater than 0");
        require(stablecoin.transferFrom(msg.sender, address(this), amount), "Transfer failed");
    }

    // Withdraw stablecoins (only owner, for emergency or rebalancing)
    function withdrawStablecoin(uint256 amount) public onlyOwner {
        require(address(stablecoin) != address(0), "Stablecoin not configured");
        require(stablecoin.transfer(msg.sender, amount), "Transfer failed");
    }

    // Get the USD value of COP amount (1:1 conversion)
    // Since COP is 1:1 with USD, we just adjust for decimal differences
    function getUsdValue(uint256 copAmount) public view returns (uint256) {
        require(stablecoinDecimals > 0, "Stablecoin decimals not set");
        uint8 copDecimals = decimals(); // COP decimals (typically 18)
        
        // If decimals are the same, 1:1 conversion
        if (copDecimals == stablecoinDecimals) {
            return copAmount;
        }
        
        // Adjust for decimal difference
        // Example: COP has 18 decimals, stablecoin has 6 decimals
        // 1 COP (10^18) = 1 USD (10^6 stablecoin units)
        // So: usdAmount = copAmount / 10^(copDecimals - stablecoinDecimals)
        if (copDecimals > stablecoinDecimals) {
            return copAmount / (10 ** (copDecimals - stablecoinDecimals));
        } else {
            return copAmount * (10 ** (stablecoinDecimals - copDecimals));
        }
    }

    // Mint tokens
    function mint(address to, uint256 amount) public onlyOwner {
        require(amount > 0, "Amount must be greater than 0");
        _mint(to, amount);
    }

    // Merchant requests burn with tracking number
    function requestBurn(uint256 amount, string memory trackingNumber) public returns (uint256) {
        require(amount > 0, "Amount must be greater than 0");
        require(balanceOf(msg.sender) >= amount, "Insufficient balance");
        uint256 requestId = nextRequestId++;
        console.log("=== BURN REQUEST CREATED ===");
        console.log("RequestID:", requestId);
        console.log("From:", msg.sender);
        console.log("Amount:", amount);
        console.log("Tracking Number:", trackingNumber);
        burnRequests[requestId] = BurnRequest(msg.sender, amount, trackingNumber, false, false);
        emit BurnRequested(requestId, msg.sender, amount, trackingNumber);
        return requestId;
    }

    // Bank inputs delivery status (simulates API call)
    function checkDelivery(uint256 requestId, bool delivered) public onlyOwner {
        console.log("=== DELIVERY CHECK ===");
        console.log("RequestID:", requestId);
        BurnRequest storage request = burnRequests[requestId];
        require(request.amount > 0, "Invalid request");
        require(!request.delivered, "Delivery already checked");
        require(!request.burned, "Already burned");

        request.delivered = delivered;
        console.log("Delivery Status:", delivered ? "CONFIRMED" : "NOT CONFIRMED");
        emit DeliveryChecked(requestId, delivered);

        if (delivered) {
            console.log("=== BURN APPROVED ===");
            console.log("RequestID:", requestId);
            console.log("Burning amount:", request.amount);
            _burn(request.from, request.amount);
            request.burned = true;
            emit BurnApproved(requestId, request.from, request.amount);

            // Transfer USD stablecoin to merchant (1:1 with COP)
            if (address(stablecoin) != address(0) && stablecoinDecimals > 0) {
                uint256 usdAmount = getUsdValue(request.amount);
                uint256 contractBalance = stablecoin.balanceOf(address(this));
                
                if (usdAmount > 0 && contractBalance >= usdAmount) {
                    require(stablecoin.transfer(request.from, usdAmount), "Stablecoin transfer failed");
                    console.log("USD Payment (1:1):", usdAmount);
                    console.log("Paid to merchant:", request.from);
                    emit StablecoinPaid(requestId, request.from, usdAmount);
                } else {
                    console.log("WARNING: Insufficient stablecoin balance or zero USD amount");
                }
            }
        } else {
            console.log("=== BURN REJECTED ===");
            console.log("RequestID:", requestId);
            emit BurnRejected(requestId, "Delivery not confirmed");
        }
    }
}
