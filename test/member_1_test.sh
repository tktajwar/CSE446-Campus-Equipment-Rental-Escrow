#!/usr/bin/env bash

RPC=http://127.0.0.1:8545
CONTRACT=0x5FbDB2315678afecb367f032d93F642f64180aa3
OWNER_KEY=0x59c6995e998f97a5a0044966f0945389dc9e86dae88c7a8412f4603b6b78690d
BORROWER_KEY=0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a
DEPLOYER_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
OWNER_ADDR=0x70997970C51812dc3A010C7d01b50e0d17dc79C8
BORROWER_ADDR=0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC
COORD_ADDR=0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266

forge build
forge test -vvv
forge test --gas-report
forge snapshot

forge create src/EscrowBackend.sol:EscrowBackend --rpc-url $RPC --private-key $DEPLOYER_KEY --broadcast

cast send $CONTRACT "register(string,string)" "Owner" "ipfs://owner" --private-key $OWNER_KEY --rpc-url $RPC
cast send $CONTRACT "register(string,string)" "Borrower" "ipfs://borrower" --private-key $BORROWER_KEY --rpc-url $RPC

cast send $CONTRACT "createListing(uint256,uint256,string)" 20000000000000000 80000000000000000 "ipfs://camera" --private-key $OWNER_KEY --rpc-url $RPC

cast send $CONTRACT "bookEquipment(uint256,uint256,uint256)" 0 $(($(date +%s)+3600)) $(($(date +%s)+7200)) --value 100000000000000000 --private-key $BORROWER_KEY --rpc-url $RPC

cast send $CONTRACT "bookEquipment(uint256,uint256,uint256)" 0 $(($(date +%s)+3600)) $(($(date +%s)+7200)) --value 90000000000000000 --private-key $BORROWER_KEY --rpc-url $RPC

cast send $CONTRACT "confirmPickup(uint256)" 0 --private-key $BORROWER_KEY --rpc-url $RPC
cast send $CONTRACT "reportReturn(uint256,string)" 0 "ipfs://return" --private-key $BORROWER_KEY --rpc-url $RPC
cast send $CONTRACT "approveReturn(uint256)" 0 --private-key $OWNER_KEY --rpc-url $RPC

cast send $CONTRACT "approveReturn(uint256)" 0 --private-key $BORROWER_KEY --rpc-url $RPC

cast call $CONTRACT "withdrawableBalances(address)(uint256)" $COORD_ADDR --rpc-url $RPC
cast call $CONTRACT "withdrawableBalances(address)(uint256)" $OWNER_ADDR --rpc-url $RPC
cast call $CONTRACT "withdrawableBalances(address)(uint256)" $BORROWER_ADDR --rpc-url $RPC

cast send $CONTRACT "claimFunds()" --private-key $OWNER_KEY --rpc-url $RPC
