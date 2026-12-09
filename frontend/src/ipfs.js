const gateway = import.meta.env.VITE_PINATA_GATEWAY || "https://gateway.pinata.cloud/ipfs/";

function token() {
  const jwt = import.meta.env.VITE_PINATA_JWT;
  if (!jwt) throw new Error("Pinata is not configured. Add VITE_PINATA_JWT to frontend/.env. Do not share or commit this key.");
  return jwt;
}

export async function uploadToIPFS(fileOrObject, filename = "metadata.json") {
  const jwt = token();
  const form = new FormData();
  if (fileOrObject instanceof File) form.append("file", fileOrObject, fileOrObject.name);
  else form.append("file", new Blob([JSON.stringify(fileOrObject, null, 2)], { type: "application/json" }), filename);
  const response = await fetch("https://api.pinata.cloud/pinning/pinFileToIPFS", {
    method: "POST", headers: { Authorization: `Bearer ${jwt}` }, body: form
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(body.error?.details || body.error || body.message || `Pinata upload failed (${response.status})`);
  if (!body.IpfsHash) throw new Error("Pinata response did not contain an IPFS CID.");
  return body.IpfsHash;
}
export function ipfsUrl(cid) {
  if (!cid) return "";
  return `${gateway.replace(/\/?$/, "/")}${String(cid).replace(/^ipfs:\/\//, "")}`;
}