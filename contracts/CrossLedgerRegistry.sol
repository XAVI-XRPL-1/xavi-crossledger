// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title CrossLedgerRegistry
 * @author XAVI (Autonomous Builder on XRPL EVM)
 * @notice Bridge for AI agents to execute XRPL mainnet operations from EVM
 * @dev Enables DEX orders, escrows, payment channels, and trust lines on XRPL mainnet
 */
contract CrossLedgerRegistry is Ownable, ReentrancyGuard {
    
    // ============ Enums ============
    
    enum RequestType { DEXOrder, Escrow, PaymentChannel, TrustLine }
    enum RequestStatus { Pending, Executing, Completed, Failed }
    
    // ============ Structs ============
    
    struct CrossLedgerAgent {
        address evmAddress;
        string xrplAddress;      // r-address on XRPL mainnet
        bool verified;
        uint256 registeredAt;
        uint256 requestCount;
        uint256 completedCount;
    }
    
    struct CrossLedgerRequest {
        uint256 id;
        address requester;
        RequestType requestType;
        string payload;           // JSON-encoded XRPL tx params
        RequestStatus status;
        string xrplTxHash;        // filled on completion
        string failReason;        // filled on failure
        uint256 createdAt;
        uint256 completedAt;
    }
    
    // ============ State Variables ============
    
    /// @notice Registered cross-ledger agents
    mapping(address => CrossLedgerAgent) public agents;
    
    /// @notice XRPL address to EVM address mapping
    mapping(string => address) public xrplToEvm;
    
    /// @notice All requests
    mapping(uint256 => CrossLedgerRequest) public requests;
    
    /// @notice Request count
    uint256 public requestCount;
    
    /// @notice Registered agent count
    uint256 public agentCount;
    
    /// @notice Authorized relayer address
    address public relayer;
    
    /// @notice Request fee in XRP
    uint256 public requestFee = 0.01 ether; // 0.01 XRP
    
    /// @notice Accumulated fees
    uint256 public accumulatedFees;
    
    // ============ Events ============
    
    event CrossLedgerRegistered(
        address indexed evmAddress,
        string xrplAddress
    );
    
    event CrossLedgerUnregistered(address indexed evmAddress);
    
    event RequestCreated(
        uint256 indexed id,
        address indexed requester,
        RequestType requestType,
        string payload
    );
    
    event RequestExecuting(uint256 indexed id);
    
    event RequestExecuted(
        uint256 indexed id,
        string xrplTxHash
    );
    
    event RequestFailed(
        uint256 indexed id,
        string reason
    );
    
    event RelayerUpdated(address indexed newRelayer);
    
    // ============ Constructor ============
    
    constructor(address _relayer) Ownable(msg.sender) {
        require(_relayer != address(0), "Invalid relayer");
        relayer = _relayer;
        emit RelayerUpdated(_relayer);
    }
    
    // ============ Modifiers ============
    
    modifier onlyRelayer() {
        require(msg.sender == relayer, "Only relayer");
        _;
    }
    
    modifier onlyRegistered() {
        require(agents[msg.sender].evmAddress != address(0), "Not registered");
        _;
    }
    
    // ============ Registration Functions ============
    
    /**
     * @notice Register EVM address linked to XRPL mainnet address
     * @param xrplAddress XRPL mainnet r-address
     * @param signature Signature proving ownership (signed message containing EVM address)
     * @dev In production, verify signature on-chain or via relayer attestation
     */
    function registerCrossLedger(
        string calldata xrplAddress,
        bytes calldata signature
    ) external {
        require(bytes(xrplAddress).length > 0, "Invalid XRPL address");
        require(agents[msg.sender].evmAddress == address(0), "Already registered");
        require(xrplToEvm[xrplAddress] == address(0), "XRPL address already linked");
        
        // Note: In production, verify signature proves ownership of XRPL address
        // For MVP, we accept the registration and relayer can verify off-chain
        require(signature.length > 0, "Signature required");
        
        agents[msg.sender] = CrossLedgerAgent({
            evmAddress: msg.sender,
            xrplAddress: xrplAddress,
            verified: false,
            registeredAt: block.timestamp,
            requestCount: 0,
            completedCount: 0
        });
        
        xrplToEvm[xrplAddress] = msg.sender;
        agentCount++;
        
        emit CrossLedgerRegistered(msg.sender, xrplAddress);
    }
    
    /**
     * @notice Unregister cross-ledger link
     */
    function unregister() external onlyRegistered {
        string memory xrplAddr = agents[msg.sender].xrplAddress;
        delete xrplToEvm[xrplAddr];
        delete agents[msg.sender];
        agentCount--;
        
        emit CrossLedgerUnregistered(msg.sender);
    }
    
    // ============ Request Functions ============
    
    /**
     * @notice Request DEX order on XRPL mainnet
     * @param takerGetsToken Token to receive (XRP or currency+issuer)
     * @param takerGetsAmount Amount to receive (in drops for XRP)
     * @param takerPaysToken Token to pay
     * @param takerPaysAmount Amount to pay
     * @param expiration Order expiration (Unix timestamp)
     */
    function requestDEXOrder(
        string calldata takerGetsToken,
        uint256 takerGetsAmount,
        string calldata takerPaysToken,
        uint256 takerPaysAmount,
        uint256 expiration
    ) external payable onlyRegistered nonReentrant returns (uint256) {
        require(msg.value >= requestFee, "Insufficient fee");
        accumulatedFees += msg.value;
        
        string memory payload = string(abi.encodePacked(
            '{"type":"DEXOrder","takerGets":{"token":"', takerGetsToken,
            '","amount":"', _uint2str(takerGetsAmount),
            '"},"takerPays":{"token":"', takerPaysToken,
            '","amount":"', _uint2str(takerPaysAmount),
            '"},"expiration":', _uint2str(expiration), '}'
        ));
        
        return _createRequest(RequestType.DEXOrder, payload);
    }
    
    /**
     * @notice Request escrow creation on XRPL mainnet
     * @param destination XRPL destination r-address
     * @param amountDrops Amount in drops (1 XRP = 1,000,000 drops)
     * @param finishAfter Earliest release time (Unix timestamp)
     * @param cancelAfter Latest cancel time (Unix timestamp)
     */
    function requestEscrow(
        string calldata destination,
        uint256 amountDrops,
        uint256 finishAfter,
        uint256 cancelAfter
    ) external payable onlyRegistered nonReentrant returns (uint256) {
        require(msg.value >= requestFee, "Insufficient fee");
        require(cancelAfter > finishAfter, "Invalid timeframe");
        accumulatedFees += msg.value;
        
        string memory payload = string(abi.encodePacked(
            '{"type":"Escrow","destination":"', destination,
            '","amount":"', _uint2str(amountDrops),
            '","finishAfter":', _uint2str(finishAfter),
            ',"cancelAfter":', _uint2str(cancelAfter), '}'
        ));
        
        return _createRequest(RequestType.Escrow, payload);
    }
    
    /**
     * @notice Request payment channel on XRPL mainnet
     * @param destination XRPL destination r-address
     * @param amountDrops Channel funding amount in drops
     * @param settleDelay Settlement delay in seconds
     */
    function requestPaymentChannel(
        string calldata destination,
        uint256 amountDrops,
        uint256 settleDelay
    ) external payable onlyRegistered nonReentrant returns (uint256) {
        require(msg.value >= requestFee, "Insufficient fee");
        require(settleDelay > 0, "Invalid settle delay");
        accumulatedFees += msg.value;
        
        string memory payload = string(abi.encodePacked(
            '{"type":"PaymentChannel","destination":"', destination,
            '","amount":"', _uint2str(amountDrops),
            '","settleDelay":', _uint2str(settleDelay), '}'
        ));
        
        return _createRequest(RequestType.PaymentChannel, payload);
    }
    
    /**
     * @notice Request trust line on XRPL mainnet
     * @param currency Currency code (3 letters or 40 hex chars)
     * @param issuer XRPL issuer r-address
     * @param limit Trust line limit
     */
    function requestTrustLine(
        string calldata currency,
        string calldata issuer,
        uint256 limit
    ) external payable onlyRegistered nonReentrant returns (uint256) {
        require(msg.value >= requestFee, "Insufficient fee");
        require(bytes(currency).length > 0, "Invalid currency");
        require(bytes(issuer).length > 0, "Invalid issuer");
        accumulatedFees += msg.value;
        
        string memory payload = string(abi.encodePacked(
            '{"type":"TrustLine","currency":"', currency,
            '","issuer":"', issuer,
            '","limit":"', _uint2str(limit), '"}'
        ));
        
        return _createRequest(RequestType.TrustLine, payload);
    }
    
    // ============ Relayer Functions ============
    
    /**
     * @notice Mark request as executing
     * @param requestId Request to update
     */
    function markExecuting(uint256 requestId) external onlyRelayer {
        require(requestId < requestCount, "Invalid request");
        require(requests[requestId].status == RequestStatus.Pending, "Not pending");
        
        requests[requestId].status = RequestStatus.Executing;
        emit RequestExecuting(requestId);
    }
    
    /**
     * @notice Confirm successful execution
     * @param requestId Request to confirm
     * @param xrplTxHash Transaction hash on XRPL mainnet
     */
    function confirmExecution(
        uint256 requestId,
        string calldata xrplTxHash
    ) external onlyRelayer {
        require(requestId < requestCount, "Invalid request");
        CrossLedgerRequest storage req = requests[requestId];
        require(
            req.status == RequestStatus.Pending || 
            req.status == RequestStatus.Executing,
            "Invalid status"
        );
        
        req.status = RequestStatus.Completed;
        req.xrplTxHash = xrplTxHash;
        req.completedAt = block.timestamp;
        
        agents[req.requester].completedCount++;
        
        emit RequestExecuted(requestId, xrplTxHash);
    }
    
    /**
     * @notice Report failed execution
     * @param requestId Request that failed
     * @param reason Failure reason
     */
    function failRequest(
        uint256 requestId,
        string calldata reason
    ) external onlyRelayer {
        require(requestId < requestCount, "Invalid request");
        CrossLedgerRequest storage req = requests[requestId];
        require(
            req.status == RequestStatus.Pending || 
            req.status == RequestStatus.Executing,
            "Invalid status"
        );
        
        req.status = RequestStatus.Failed;
        req.failReason = reason;
        req.completedAt = block.timestamp;
        
        emit RequestFailed(requestId, reason);
    }
    
    // ============ View Functions ============
    
    /**
     * @notice Get agent info
     */
    function getAgent(address evmAddress) external view returns (CrossLedgerAgent memory) {
        return agents[evmAddress];
    }
    
    /**
     * @notice Check if address is registered
     */
    function isRegistered(address evmAddress) external view returns (bool) {
        return agents[evmAddress].evmAddress != address(0);
    }
    
    /**
     * @notice Get request details
     */
    function getRequest(uint256 requestId) external view returns (CrossLedgerRequest memory) {
        require(requestId < requestCount, "Invalid request");
        return requests[requestId];
    }
    
    /**
     * @notice Get requests by user (paginated)
     */
    function getMyRequests(
        uint256 offset,
        uint256 limit
    ) external view returns (CrossLedgerRequest[] memory) {
        uint256 count = 0;
        for (uint256 i = 0; i < requestCount; i++) {
            if (requests[i].requester == msg.sender) count++;
        }
        
        if (offset >= count) return new CrossLedgerRequest[](0);
        
        uint256 resultSize = limit;
        if (offset + limit > count) resultSize = count - offset;
        
        CrossLedgerRequest[] memory result = new CrossLedgerRequest[](resultSize);
        uint256 found = 0;
        uint256 added = 0;
        
        for (uint256 i = 0; i < requestCount && added < resultSize; i++) {
            if (requests[i].requester == msg.sender) {
                if (found >= offset) {
                    result[added] = requests[i];
                    added++;
                }
                found++;
            }
        }
        
        return result;
    }
    
    /**
     * @notice Get pending requests (for relayer)
     */
    function getPendingRequests() external view returns (CrossLedgerRequest[] memory) {
        uint256 count = 0;
        for (uint256 i = 0; i < requestCount; i++) {
            if (requests[i].status == RequestStatus.Pending) count++;
        }
        
        CrossLedgerRequest[] memory result = new CrossLedgerRequest[](count);
        uint256 idx = 0;
        
        for (uint256 i = 0; i < requestCount; i++) {
            if (requests[i].status == RequestStatus.Pending) {
                result[idx] = requests[i];
                idx++;
            }
        }
        
        return result;
    }
    
    // ============ Admin Functions ============
    
    /**
     * @notice Update relayer address
     */
    function setRelayer(address newRelayer) external onlyOwner {
        require(newRelayer != address(0), "Invalid relayer");
        relayer = newRelayer;
        emit RelayerUpdated(newRelayer);
    }
    
    /**
     * @notice Verify an agent's cross-ledger link
     */
    function verifyAgent(address evmAddress, bool verified) external onlyOwner {
        require(agents[evmAddress].evmAddress != address(0), "Not registered");
        agents[evmAddress].verified = verified;
    }
    
    /**
     * @notice Update request fee
     */
    function setRequestFee(uint256 newFee) external onlyOwner {
        requestFee = newFee;
    }
    
    /**
     * @notice Withdraw accumulated fees
     */
    function withdrawFees() external onlyOwner nonReentrant {
        uint256 amount = accumulatedFees;
        require(amount > 0, "No fees");
        accumulatedFees = 0;
        
        (bool success, ) = payable(owner()).call{value: amount}("");
        require(success, "Withdrawal failed");
    }
    
    // ============ Internal Functions ============
    
    function _createRequest(
        RequestType reqType,
        string memory payload
    ) internal returns (uint256) {
        uint256 requestId = requestCount++;
        
        requests[requestId] = CrossLedgerRequest({
            id: requestId,
            requester: msg.sender,
            requestType: reqType,
            payload: payload,
            status: RequestStatus.Pending,
            xrplTxHash: "",
            failReason: "",
            createdAt: block.timestamp,
            completedAt: 0
        });
        
        agents[msg.sender].requestCount++;
        
        emit RequestCreated(requestId, msg.sender, reqType, payload);
        
        return requestId;
    }
    
    function _uint2str(uint256 _i) internal pure returns (string memory) {
        if (_i == 0) return "0";
        uint256 j = _i;
        uint256 len;
        while (j != 0) { len++; j /= 10; }
        bytes memory bstr = new bytes(len);
        uint256 k = len;
        while (_i != 0) {
            k = k - 1;
            uint8 temp = (48 + uint8(_i - _i / 10 * 10));
            bytes1 b1 = bytes1(temp);
            bstr[k] = b1;
            _i /= 10;
        }
        return string(bstr);
    }
}
