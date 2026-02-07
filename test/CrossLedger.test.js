const { expect } = require("chai");
const { ethers } = require("hardhat");

describe("CrossLedgerRegistry", function () {
  let registry;
  let owner, relayer, user1, user2;
  const XRPL_ADDRESS_1 = "rN7n3473SaZBCG4dFL83w7a1RXtXtbk2D9";
  const XRPL_ADDRESS_2 = "rPT1Sjq2YGrBMTttX4GZHjKu9dyfzbpAYe";
  const DUMMY_SIGNATURE = "0x1234567890abcdef";
  const REQUEST_FEE = ethers.parseEther("0.01");

  beforeEach(async function () {
    [owner, relayer, user1, user2] = await ethers.getSigners();
    
    const CrossLedgerRegistry = await ethers.getContractFactory("CrossLedgerRegistry");
    registry = await CrossLedgerRegistry.deploy(relayer.address);
    await registry.waitForDeployment();
  });

  describe("Deployment", function () {
    it("Should deploy with correct relayer", async function () {
      expect(await registry.relayer()).to.equal(relayer.address);
    });

    it("Should have zero agents initially", async function () {
      expect(await registry.agentCount()).to.equal(0);
    });
  });

  describe("Registration", function () {
    it("Should register cross-ledger addresses", async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
      
      const agent = await registry.getAgent(user1.address);
      expect(agent.evmAddress).to.equal(user1.address);
      expect(agent.xrplAddress).to.equal(XRPL_ADDRESS_1);
      expect(await registry.agentCount()).to.equal(1);
    });

    it("Should prevent duplicate registration", async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
      
      await expect(
        registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_2, DUMMY_SIGNATURE)
      ).to.be.revertedWith("Already registered");
    });

    it("Should prevent duplicate XRPL address", async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
      
      await expect(
        registry.connect(user2).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE)
      ).to.be.revertedWith("XRPL address already linked");
    });

    it("Should unregister correctly", async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
      await registry.connect(user1).unregister();
      
      expect(await registry.isRegistered(user1.address)).to.be.false;
      expect(await registry.agentCount()).to.equal(0);
    });
  });

  describe("DEX Order Requests", function () {
    beforeEach(async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
    });

    it("Should create DEX order request", async function () {
      await registry.connect(user1).requestDEXOrder(
        "XRP", 1000000, "USD+rIssuer", 100,
        Math.floor(Date.now() / 1000) + 3600,
        { value: REQUEST_FEE }
      );
      
      expect(await registry.requestCount()).to.equal(1);
      const req = await registry.getRequest(0);
      expect(req.requester).to.equal(user1.address);
      expect(req.requestType).to.equal(0); // DEXOrder
    });

    it("Should revert without sufficient fee", async function () {
      await expect(
        registry.connect(user1).requestDEXOrder(
          "XRP", 1000000, "USD", 100, 0,
          { value: ethers.parseEther("0.001") }
        )
      ).to.be.revertedWith("Insufficient fee");
    });

    it("Should revert for unregistered user", async function () {
      await expect(
        registry.connect(user2).requestDEXOrder(
          "XRP", 1000000, "USD", 100, 0,
          { value: REQUEST_FEE }
        )
      ).to.be.revertedWith("Not registered");
    });
  });

  describe("Escrow Requests", function () {
    beforeEach(async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
    });

    it("Should create escrow request", async function () {
      const finishAfter = Math.floor(Date.now() / 1000) + 3600;
      const cancelAfter = finishAfter + 86400;
      
      await registry.connect(user1).requestEscrow(
        XRPL_ADDRESS_2, 10000000, finishAfter, cancelAfter,
        { value: REQUEST_FEE }
      );
      
      const req = await registry.getRequest(0);
      expect(req.requestType).to.equal(1); // Escrow
    });

    it("Should validate escrow timeframes", async function () {
      const time = Math.floor(Date.now() / 1000);
      
      await expect(
        registry.connect(user1).requestEscrow(
          XRPL_ADDRESS_2, 10000000, time + 1000, time + 500, // cancelAfter < finishAfter
          { value: REQUEST_FEE }
        )
      ).to.be.revertedWith("Invalid timeframe");
    });
  });

  describe("Payment Channel Requests", function () {
    beforeEach(async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
    });

    it("Should create payment channel request", async function () {
      await registry.connect(user1).requestPaymentChannel(
        XRPL_ADDRESS_2, 50000000, 3600,
        { value: REQUEST_FEE }
      );
      
      const req = await registry.getRequest(0);
      expect(req.requestType).to.equal(2); // PaymentChannel
    });

    it("Should validate settle delay", async function () {
      await expect(
        registry.connect(user1).requestPaymentChannel(
          XRPL_ADDRESS_2, 50000000, 0,
          { value: REQUEST_FEE }
        )
      ).to.be.revertedWith("Invalid settle delay");
    });
  });

  describe("Trust Line Requests", function () {
    beforeEach(async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
    });

    it("Should create trust line request", async function () {
      await registry.connect(user1).requestTrustLine(
        "USD", "rIssuerAddress", 1000000,
        { value: REQUEST_FEE }
      );
      
      const req = await registry.getRequest(0);
      expect(req.requestType).to.equal(3); // TrustLine
    });
  });

  describe("Relayer Functions", function () {
    beforeEach(async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
      await registry.connect(user1).requestDEXOrder(
        "XRP", 1000000, "USD", 100, 0,
        { value: REQUEST_FEE }
      );
    });

    it("Should only allow relayer to confirm", async function () {
      await expect(
        registry.connect(user1).confirmExecution(0, "XRPL_TX_HASH")
      ).to.be.revertedWith("Only relayer");
    });

    it("Should confirm execution correctly", async function () {
      await registry.connect(relayer).confirmExecution(0, "ABCD1234XRPLTXHASH");
      
      const req = await registry.getRequest(0);
      expect(req.status).to.equal(2); // Completed
      expect(req.xrplTxHash).to.equal("ABCD1234XRPLTXHASH");
    });

    it("Should fail request correctly", async function () {
      await registry.connect(relayer).failRequest(0, "Insufficient funds");
      
      const req = await registry.getRequest(0);
      expect(req.status).to.equal(3); // Failed
      expect(req.failReason).to.equal("Insufficient funds");
    });

    it("Should mark as executing", async function () {
      await registry.connect(relayer).markExecuting(0);
      
      const req = await registry.getRequest(0);
      expect(req.status).to.equal(1); // Executing
    });

    it("Should update agent completed count", async function () {
      await registry.connect(relayer).confirmExecution(0, "TX_HASH");
      
      const agent = await registry.getAgent(user1.address);
      expect(agent.completedCount).to.equal(1);
    });
  });

  describe("View Functions", function () {
    beforeEach(async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
    });

    it("Should get pending requests", async function () {
      await registry.connect(user1).requestDEXOrder("XRP", 100, "USD", 10, 0, { value: REQUEST_FEE });
      await registry.connect(user1).requestEscrow(XRPL_ADDRESS_2, 1000, 100, 200, { value: REQUEST_FEE });
      
      const pending = await registry.getPendingRequests();
      expect(pending.length).to.equal(2);
    });

    it("Should check registration status", async function () {
      expect(await registry.isRegistered(user1.address)).to.be.true;
      expect(await registry.isRegistered(user2.address)).to.be.false;
    });
  });

  describe("Admin Functions", function () {
    it("Should update relayer", async function () {
      await registry.setRelayer(user2.address);
      expect(await registry.relayer()).to.equal(user2.address);
    });

    it("Should verify agent", async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
      await registry.verifyAgent(user1.address, true);
      
      const agent = await registry.getAgent(user1.address);
      expect(agent.verified).to.be.true;
    });

    it("Should withdraw fees", async function () {
      await registry.connect(user1).registerCrossLedger(XRPL_ADDRESS_1, DUMMY_SIGNATURE);
      await registry.connect(user1).requestDEXOrder("XRP", 100, "USD", 10, 0, { value: REQUEST_FEE });
      
      const balanceBefore = await ethers.provider.getBalance(owner.address);
      const tx = await registry.withdrawFees();
      const receipt = await tx.wait();
      const gasCost = receipt.gasUsed * receipt.gasPrice;
      const balanceAfter = await ethers.provider.getBalance(owner.address);
      
      expect(balanceAfter - balanceBefore + gasCost).to.equal(REQUEST_FEE);
    });
  });
});
