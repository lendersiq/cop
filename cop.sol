// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

//mint COP for our customer: 0xAb8483F64d9C6d1EcF9b849Ae677dD3315835cb2
//merchant's address: 0x4B20993Bc481177ec7E8f571ceCaE8A9e22C02db

//mint => transfer => requestBurn => checkDelivery (sub chainlink) => balanceOf (verify)
//On BurnApproved, bank pays $300 USD to the merchant off-chain (e.g., bank transfer) or we mint merchant coins on chain.

/* Chainlink request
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
    uint256 public nextRequestId;

    // Events for auditability
    event BurnRequested(uint256 indexed requestId, address from, uint256 amount, string trackingNumber);
    event DeliveryChecked(uint256 indexed requestId, bool delivered);
    event BurnApproved(uint256 indexed requestId, address from, uint256 amount);
    event BurnRejected(uint256 indexed requestId, string reason);

    constructor() ERC20("CopernicusCoin", "COP") Ownable(msg.sender) {
        _mint(msg.sender, 1000000 * 10 ** decimals());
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
        burnRequests[requestId] = BurnRequest(msg.sender, amount, trackingNumber, false, false);
        emit BurnRequested(requestId, msg.sender, amount, trackingNumber);
        return requestId;
    }

    // Bank inputs delivery status (simulates API call)
    function checkDelivery(uint256 requestId, bool delivered) public onlyOwner {
        BurnRequest storage request = burnRequests[requestId];
        require(request.amount > 0, "Invalid request");
        require(!request.delivered, "Delivery already checked");
        require(!request.burned, "Already burned");

        request.delivered = delivered;
        emit DeliveryChecked(requestId, delivered);

        if (delivered) {
            _burn(request.from, request.amount);
            request.burned = true;
            emit BurnApproved(requestId, request.from, request.amount);
        } else {
            emit BurnRejected(requestId, "Delivery not confirmed");
        }
    }
}
