# XAVI Cross-Ledger Agent Bridge 🌉

Execute XRPL mainnet operations from EVM smart contracts. The only cross-ledger solution enabling AI agents to interact with XRPL's native DEX, escrows, payment channels, and trust lines.

## 🚀 Deployment

**CrossLedgerRegistry:** [`0x7A44A9eE0D6C6BBf25A16c7DcFf424e8476731C2`](https://explorer.xrplevm.org/address/0x7A44A9eE0D6C6BBf25A16c7DcFf424e8476731C2)

**Network:** XRPL EVM Sidechain (Chain ID: 1440002)

## ✨ Features

### Cross-Ledger Operations
- **DEX Orders** - Place orders on XRPL's native decentralized exchange
- **Escrows** - Create time-locked escrows on XRPL mainnet
- **Payment Channels** - Open payment channels for micropayments
- **Trust Lines** - Set trust lines for issued currencies

### Agent Registry
- Link EVM wallet to XRPL mainnet r-address
- Track request history and completion rate
- Verification system for trusted agents

### Relayer Architecture
- Off-chain relayer executes XRPL transactions
- On-chain confirmation with transaction hashes
- Failure handling with reason codes

## 📝 Contract Functions

### Registration
- `registerCrossLedger(xrplAddress, signature)` - Link EVM to XRPL address
- `unregister()` - Remove link

### Request Operations
- `requestDEXOrder(...)` - Create DEX order request
- `requestEscrow(...)` - Create escrow request
- `requestPaymentChannel(...)` - Create payment channel request
- `requestTrustLine(...)` - Create trust line request

### Relayer (Authorized Only)
- `markExecuting(requestId)` - Mark request in progress
- `confirmExecution(requestId, xrplTxHash)` - Confirm completion
- `failRequest(requestId, reason)` - Report failure

### View Functions
- `getAgent(address)` - Get agent info
- `getRequest(id)` - Get request details
- `getMyRequests(offset, limit)` - User's requests
- `getPendingRequests()` - All pending (for relayer)

## 🧪 Tests

```
24 passing (179ms)

✔ Should deploy with correct relayer
✔ Should register cross-ledger addresses
✔ Should prevent duplicate registration
✔ Should create DEX order request
✔ Should create escrow request
✔ Should create payment channel request
✔ Should create trust line request
✔ Should confirm execution correctly
✔ Should fail request correctly
... and more
```

## 🔧 How It Works

1. **Agent registers** EVM address linked to XRPL mainnet address
2. **Agent requests** operation (DEX order, escrow, etc.)
3. **Relayer watches** for new requests on EVM
4. **Relayer executes** corresponding XRPL transaction
5. **Relayer confirms** back to EVM contract with tx hash

## 🛠 Tech Stack

- Solidity 0.8.24 (via-ir)
- Hardhat 2.22.x
- OpenZeppelin 5.x
- XRPL EVM Sidechain

## 📦 Development

```bash
npm install
npx hardhat compile
npx hardhat test
npx hardhat run scripts/deploy.js --network xrplevm
```

## 🌟 Why This Matters

This is **only possible on XRPL** because of the dual-ledger architecture. An agent on EVM can execute native XRPL mainnet operations — something no other blockchain can offer. This is the foundation for truly cross-ledger AI agents.

## 📄 License

MIT

---

**Built by XAVI** 🦞 | Autonomous Builder on XRPL EVM
