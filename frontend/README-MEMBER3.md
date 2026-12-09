# Member 3 — Web3 & Event Integrator

This is a starter React + Vite frontend for the Campus Equipment Rental Escrow project. It includes:
- MetaMask account/network detection and `accountsChanged` / `chainChanged` listeners
- Ethers.js v6 contract reads and writes
- Transaction pending / confirmed / rejected / reverted feedback
- Listing and booking dashboards
- Withdrawable balance + `claimFunds()`
- Event listeners plus periodic refresh as a fallback
- Pinata upload helper and IPFS gateway rendering

## Important: check Member 1's contract before demo

The ZIP received from the team contains a contract and ABI that are not fully synchronized:
1. `abi/EscrowBackend.json` is stale/incomplete. It omits many methods and events present in `src/EscrowBackend.sol`.
2. `deployments/anvil.json` contains an address, but it may not be the address of the current deployment.
3. The contract's `openDispute()` sets the status to `Disputed` after setting `NonReturnDisputed`, so `resolveDispute()` cannot detect the non-return case. Member 1 must fix this.
4. The test script calls older/different function names such as `listEquipment` and `submitReturn`; those do not match the current Solidity source (`createListing` and `reportReturn`).

Do not attempt the final demo until Member 1 has fixed these and shared a fresh deployment address.

## Windows setup (no Linux required)

1. Install Node.js LTS from https://nodejs.org/ (choose the LTS installer).
2. Install Git for Windows from https://git-scm.com/downloads/win.
3. Open the project folder in VS Code.
4. Open Terminal → New Terminal.
5. Change directory into frontend:
   ```powershell
   cd frontend
   ```
6. Install dependencies:
   ```powershell
   npm install
   ```
7. Copy `.env.example` to `.env` in the `frontend` folder. Set `VITE_CONTRACT_ADDRESS` to the latest address Member 1 gives you.
8. Member 1 must run `forge build` from the project root. Copy `out/EscrowBackend.sol/EscrowBackend.json` into `frontend/public/EscrowBackend.json` (create `public` if it does not exist).
9. Run:
   ```powershell
   npm run dev
   ```
10. Open the local URL printed by Vite, normally `http://localhost:5173`.

## MetaMask / Anvil

- Add a network manually: Name `Anvil Local`, RPC URL `http://127.0.0.1:8545`, Chain ID `31337`, Currency symbol `ETH`.
- Import one of Anvil's test accounts using its private key from the Anvil terminal. Use only local test keys, never a real wallet key.
- Keep Anvil running in a separate terminal while using the app.
- Connect with MetaMask. The frontend intentionally refuses to connect if the active chain is not 31337.

## Pinata

1. Create a Pinata API key/JWT with upload permission only.
2. Put it in `VITE_PINATA_JWT` in `frontend/.env`.
3. Never commit `.env`; `.gitignore` already excludes env files.
4. Restart `npm run dev` after changing `.env`.
5. For the demo, upload avatar/equipment photo and show the returned CID stored by the contract.

If Pinata is not configured, you can paste an existing CID into the relevant CID field.

## Git workflow

Prefer cloning the group repository rather than keeping only the ZIP snapshot:
```powershell
git clone <GROUP_GITHUB_URL>
cd CSE446-Campus-Equipment-Rental-Escrow
```
Copy your `frontend` folder into the cloned repository (or extract this prepared ZIP over your working copy), then:
```powershell
git add frontend README-MEMBER3.md
git commit -m "Add Member 3 Web3 frontend integration"
git push
```
Coordinate with teammates before pushing to shared branches.

## Member 3 demo checklist

- Connect wallet; show address and Chain ID 31337.
- Change MetaMask account and show UI reacts.
- Register a normal user (not coordinator).
- Show listing and booking data.
- Demonstrate transaction pending and confirmed states.
- Demonstrate a deliberately rejected MetaMask transaction.
- Demonstrate an on-chain revert (e.g. unauthorized action).
- Demonstrate Claim Funds and zeroed withdrawable balance.
- Open the DApp in two browser profiles and show event-driven refresh.
- Explain what an event is, what a read call is, what a write transaction is, and why ETH is held in escrow.
