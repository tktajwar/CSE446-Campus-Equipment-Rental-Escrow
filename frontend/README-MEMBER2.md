# Member 2 — Frontend & IPFS Developer

This contribution builds on the group's existing React + Vite + Ethers.js v6 frontend. It implements the frontend and IPFS responsibilities without changing the Solidity contract or taking ownership of Member 3's wallet/event integration.

## What Member 2 implemented

- Role-aware interface: visitors see registration, registered users can list and book, owners/borrowers see actions relevant to their bookings, and the coordinator sees disputed bookings for resolution.
- Registration form uploads a profile avatar to IPFS and sends its CID to `register(name, avatarCID)`.
- Equipment listing form uploads the equipment image first, then uploads JSON metadata containing the image CID, name, description, category and timestamp. The JSON metadata CID is passed to `createListing`.
- IPFS gateway helper for profile images, equipment images, metadata and evidence links.
- Marketplace cards with availability filtering, text search and rental-fee sorting. These are client-side operations and do not send blockchain transactions or consume gas.
- Borrower return-proof and dispute-evidence upload workflows. Each file is pinned first and its CID is then sent to the corresponding contract function.
- Owner's listing filter and a role-specific booking dashboard.
- A small local Pinata proxy so the Pinata JWT is not bundled into browser JavaScript.

## Run the frontend

Prerequisites: Node.js 18+ (Node 20 LTS recommended), npm, MetaMask, Foundry/Anvil and a Pinata account.

1. In the project root, start the local chain in one terminal:
   ```bash
   anvil
   ```
2. Build the contract from the project root after Member 1 has finalized it:
   ```bash
   forge build
   ```
3. Copy the latest artifact to the frontend's public folder (PowerShell):
   ```powershell
   Copy-Item .\out\EscrowBackend.sol\EscrowBackend.json .\frontend\public\EscrowBackend.json -Force
   ```
4. In `frontend`, install packages and create `.env` from `.env.example`:
   ```bash
   cd frontend
   npm install
   Copy-Item .env.example .env
   ```
5. Set `VITE_CONTRACT_ADDRESS` in `frontend/.env` to the latest deployment address provided by Member 1. Set `PINATA_JWT` to a restricted upload-only Pinata JWT. Do not add `VITE_` to `PINATA_JWT`.
6. Start the local upload proxy in a terminal inside `frontend`:
   ```bash
   npm run ipfs-proxy
   ```
7. Start Vite in a second terminal, also inside `frontend`:
   ```bash
   npm run dev
   ```
8. Open the local URL printed by Vite (normally `http://localhost:5173`). Add Anvil Local to MetaMask using RPC `http://127.0.0.1:8545`, Chain ID `31337`, currency `ETH`; import only a disposable Anvil test account.

The local proxy reads `PINATA_JWT` from `frontend/.env` on the server side and forwards multipart uploads to Pinata. The JWT is not exposed through `import.meta.env`. For deployment, host an authenticated server-side upload endpoint and change the frontend upload endpoint accordingly; do not deploy the development proxy as a public unauthenticated service.

## Upload flow

1. User chooses an image or evidence file in the React form.
2. `uploadToIPFS()` sends it as `multipart/form-data` to `/api/ipfs/upload`.
3. `server.mjs` adds the server-side Pinata authorization header and forwards the file to Pinata.
4. Pinata returns `IpfsHash` (CID).
5. For equipment, `uploadEquipmentMetadata()` creates JSON metadata referencing the image CID, uploads that JSON, and returns the metadata CID.
6. The app passes the relevant CID to the Solidity function. Only the CID is stored on-chain.
7. `ipfsUrl()` builds a gateway URL for display; `readIPFSJson()` retrieves equipment metadata for marketplace cards.

## Member 2 files

- `src/App.jsx` — role-aware forms, marketplace, dashboards, filtering/sorting and CID-driven upload actions.
- `src/ipfs.js` — Pinata upload client, equipment metadata pipeline, gateway URL and metadata reader.
- `server.mjs` — local server-side Pinata JWT proxy.
- `vite.config.js` — development proxy from Vite to the local upload server.
- `src/styles.css` — responsive interface styling.
- `.env.example` — configuration template (contains no credentials).

## Integration notes / issues to confirm with Member 1

- The app expects the current ABI artifact at `frontend/public/EscrowBackend.json` and a deployed address in `VITE_CONTRACT_ADDRESS`.
- The supplied ZIP's `abi/EscrowBackend.json` is a short ABI that omits several contract functions. Use the full fresh Foundry artifact in `frontend/public/EscrowBackend.json` after Member 1 runs `forge build`.
- In the supplied `src/EscrowBackend.sol`, `openDispute()` assigns `NonReturnDisputed` and then unconditionally overwrites it with `Disputed`. Consequently, `resolveDispute()` cannot detect a non-return dispute and enforce the full-deposit award / retired-listing path. Member 1 should fix and redeploy this before the final demo.
- Confirm the final contract status enum and function/event signatures with Member 1 before the demonstration. The frontend status labels follow the enum order in the supplied Solidity source.
- `deployments/anvil.json` is only a prior local deployment record; Anvil addresses can change when redeployed. Always use the latest address.

## Suggested Member 2 viva explanation

**Why IPFS?** Photos and detailed metadata are files, so storing them directly on-chain would be expensive. IPFS stores the files off-chain and gives a CID. The contract stores the CID, which acts as the reference.

**Why upload the image and metadata separately?** The image is one file; the JSON metadata stores its descriptive fields and the image CID. The listing contract needs only the metadata CID.

**Why a proxy for Pinata?** Anything prefixed with `VITE_` is included in the browser bundle and is visible to users. The proxy keeps the Pinata JWT on the server side.

**Why client-side filtering and sorting?** Listing data is already read into the frontend. Filtering and sorting local JavaScript arrays do not change blockchain state and do not require gas.

**What is a CID?** A Content Identifier used to locate content in IPFS. The app turns it into a gateway URL for browser display.
