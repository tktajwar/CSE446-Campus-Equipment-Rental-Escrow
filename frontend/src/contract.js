import { BrowserProvider, Contract, formatEther, parseEther } from "ethers";

export const STATUS = {
  listing: ["Available", "Booked", "Unavailable", "Retired"],
  booking: ["Booked", "InUse", "ReturnReported", "Released", "Cancelled", "Expired", "Disputed", "NonReturnDisputed", "Resolved"]
};

export function eth(value) {
  try { return formatEther(value ?? 0n); } catch { return "0"; }
}
export function wei(value) { return parseEther(String(value)); }

export async function loadContract() {
  if (!window.ethereum) throw new Error("MetaMask was not found. Install the MetaMask browser extension first.");
  const address = import.meta.env.VITE_CONTRACT_ADDRESS;
  if (!address || !/^0x[0-9a-fA-F]{40}$/.test(address) || /^0x0{40}$/i.test(address)) {
    throw new Error("Contract address is not configured. Copy frontend/.env.example to frontend/.env and paste the latest deployed address.");
  }
  const response = await fetch("/EscrowBackend.json");
  if (!response.ok) throw new Error("Missing frontend/public/EscrowBackend.json. Member 1 must run forge build; then copy out/EscrowBackend.sol/EscrowBackend.json into frontend/public/.");
  const artifact = await response.json();
  const abi = artifact.abi ?? artifact;
  const provider = new BrowserProvider(window.ethereum);
  const signer = await provider.getSigner();
  const network = await provider.getNetwork();
  if (network.chainId !== 31337n) throw new Error(`Wrong network (Chain ID ${network.chainId}). Switch MetaMask to Anvil Local, Chain ID 31337.`);
  return { provider, signer, contract: new Contract(address, abi, signer), address, network };
}