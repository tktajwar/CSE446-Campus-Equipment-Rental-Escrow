import http from "node:http";
import fs from "node:fs";
import path from "node:path";

// Read the non-VITE secret from frontend/.env for local development only.
const envPath = path.resolve(process.cwd(), ".env");
if (fs.existsSync(envPath)) {
  for (const line of fs.readFileSync(envPath, "utf8").split(/\r?\n/)) {
    const match = line.match(/^\s*PINATA_JWT\s*=\s*(.*)\s*$/);
    if (match && !process.env.PINATA_JWT) process.env.PINATA_JWT = match[1].replace(/^['"]|['"]$/g, "");
  }
}

const PORT = Number(process.env.IPFS_PROXY_PORT || 8787);
const MAX_BYTES = 15 * 1024 * 1024;
const server = http.createServer(async (req, res) => {
  res.setHeader("Access-Control-Allow-Origin", "http://localhost:5173");
  res.setHeader("Access-Control-Allow-Methods", "POST, OPTIONS");
  res.setHeader("Access-Control-Allow-Headers", "Content-Type");
  if (req.method === "OPTIONS") { res.writeHead(204).end(); return; }
  if (req.method !== "POST" || req.url !== "/api/ipfs/upload") {
    res.writeHead(404, { "Content-Type": "application/json" }).end(JSON.stringify({ error: "Not found" })); return;
  }
  if (!process.env.PINATA_JWT) {
    res.writeHead(503, { "Content-Type": "application/json" }).end(JSON.stringify({ error: "PINATA_JWT is missing from frontend/.env" })); return;
  }
  const chunks = []; let size = 0;
  try {
    for await (const chunk of req) {
      size += chunk.length;
      if (size > MAX_BYTES) { res.writeHead(413, { "Content-Type": "application/json" }).end(JSON.stringify({ error: "File is too large (15 MB maximum)." })); return; }
      chunks.push(chunk);
    }
    const contentType = req.headers["content-type"] || "";
    if (!contentType.toLowerCase().startsWith("multipart/form-data;")) {
      res.writeHead(400, { "Content-Type": "application/json" }).end(JSON.stringify({ error: "Expected a multipart file upload." })); return;
    }
    const pinata = await fetch("https://api.pinata.cloud/pinning/pinFileToIPFS", {
      method: "POST",
      headers: { Authorization: `Bearer ${process.env.PINATA_JWT}`, "Content-Type": contentType },
      body: Buffer.concat(chunks)
    });
    const text = await pinata.text();
    res.writeHead(pinata.status, { "Content-Type": "application/json" }).end(text);
  } catch (error) {
    res.writeHead(502, { "Content-Type": "application/json" }).end(JSON.stringify({ error: error.message || "Pinata proxy failed." }));
  }
});
server.listen(PORT, "127.0.0.1", () => console.log(`Local Pinata upload proxy listening on http://127.0.0.1:${PORT}`));
