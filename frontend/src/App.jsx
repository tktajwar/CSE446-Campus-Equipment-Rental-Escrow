import React, { useCallback, useEffect, useRef, useState } from "react";
import { eth, loadContract, STATUS, wei } from "./contract";
import { uploadToIPFS, ipfsUrl } from "./ipfs";

const blank = { name: "", file: null, fee: "", deposit: "", description: "", listingId: "", pickup: "60", duration: "3600", bookingId: "", cid: "", award: "" };
const short = (s) => s ? `${s.slice(0, 6)}…${s.slice(-4)}` : "—";

export default function App() {
  const [ctx, setCtx] = useState(null);
  const [account, setAccount] = useState("");
  const [balance, setBalance] = useState("0");
  const [profile, setProfile] = useState(null);
  const [listings, setListings] = useState([]);
  const [bookings, setBookings] = useState([]);
  const [form, setForm] = useState(blank);
  const [busy, setBusy] = useState(false);
  const [status, setStatus] = useState("Connect MetaMask to begin.");
  const [error, setError] = useState("");
  const [logs, setLogs] = useState([]);
  const refreshRef = useRef(() => {});
  const set = (key, value) => setForm(v => ({ ...v, [key]: value }));
  const note = (message) => { setStatus(message); setLogs(v => [`${new Date().toLocaleTimeString()} — ${message}`, ...v].slice(0, 8)); };

  const refresh = useCallback(async (activeCtx = ctx) => {
    if (!activeCtx) return;
    const { contract, signer } = activeCtx;
    const who = await signer.getAddress();
    const [bal, user, listingCount, bookingCount] = await Promise.all([
      contract.withdrawableBalances(who),
      contract.users(who),
      contract.nextListingId(),
      contract.nextBookingId()
    ]);
    setBalance(eth(bal));
    setProfile(user.registered ? user : null);
    const lCount = Number(listingCount), bCount = Number(bookingCount);
    const [ls, bs] = await Promise.all([
      Promise.all(Array.from({ length: lCount }, (_, i) => contract.listings(i))),
      Promise.all(Array.from({ length: bCount }, (_, i) => contract.bookings(i)))
    ]);
    setListings(ls.map((x, i) => ({ id: i, owner: x.owner, fee: x.rentalFee, deposit: x.deposit, cid: x.ipfsDetailsCID, status: Number(x.status) })));
    setBookings(bs.map((x, i) => ({ id: i, listingId: x.listingId, borrower: x.borrower, owner: x.owner, fee: x.rentalFee, deposit: x.deposit, pickup: x.pickupDeadline, returnAt: x.returnDeadline, status: Number(x.status), returnCID: x.ipfsReturnCID, evidenceCID: x.ipfsEvidenceCID, award: x.ownerDepositAward })));
  }, [ctx]);
  useEffect(() => { refreshRef.current = refresh; }, [refresh]);

  const connect = async () => {
    setError(""); setBusy(true);
    try {
      await window.ethereum?.request({ method: "eth_requestAccounts" });
      const next = await loadContract();
      setCtx(next); setAccount(await next.signer.getAddress());
      note(`Connected ${await next.signer.getAddress()} on Anvil (Chain ID 31337).`);
      await refresh(next);
    } catch (e) { setError(e.shortMessage || e.message || String(e)); }
    finally { setBusy(false); }
  };

  useEffect(() => {
    if (!window.ethereum) return;
    const onAccounts = async (accounts) => {
      if (!accounts.length) { setCtx(null); setAccount(""); note("Wallet disconnected."); return; }
      try { await connect(); } catch {}
    };
    const onChain = () => { setCtx(null); setAccount(""); note("Network changed. Reconnect and select Anvil Local (31337)."); };
    window.ethereum.on("accountsChanged", onAccounts);
    window.ethereum.on("chainChanged", onChain);
    return () => { window.ethereum.removeListener("accountsChanged", onAccounts); window.ethereum.removeListener("chainChanged", onChain); };
  }, []);

  useEffect(() => {
    if (!ctx) return;
    const names = ["UserRegistered","ListingCreated","EquipmentBooked","PickupConfirmed","ReturnReported","BookingCancelled","BookingExpired","ReturnApproved","DisputeOpened","DisputeResolved","FundsWithdrawn"];
    const handlers = [];
    for (const name of names) {
      if (!ctx.contract.interface.getEvent(name)) continue;
      const handler = (...args) => { note(`On-chain event: ${name}`); refreshRef.current(ctx).catch(e => setError(e.message)); };
      ctx.contract.on(name, handler); handlers.push([name, handler]);
    }
    const timer = setInterval(() => refreshRef.current(ctx).catch(() => {}), 12000);
    return () => { clearInterval(timer); for (const [name, handler] of handlers) ctx.contract.off(name, handler); };
  }, [ctx]);

  async function tx(label, action) {
    if (!ctx) return setError("Connect MetaMask first.");
    setBusy(true); setError("");
    try {
      note(`${label}: waiting for MetaMask approval…`);
      const transaction = await action();
      note(`${label}: transaction submitted (${short(transaction.hash)}). Waiting for confirmation…`);
      await transaction.wait();
      note(`${label}: confirmed.`);
      await refresh(ctx);
    } catch (e) {
      const msg = e.code === 4001 ? "You rejected the transaction in MetaMask." : (e.shortMessage || e.reason || e.message || String(e));
      setError(msg); note(`${label}: failed — ${msg}`);
    } finally { setBusy(false); }
  }

  const register = async () => {
    try {
      let cid = "";
      if (form.file) cid = await uploadToIPFS(form.file);
      else if (form.cid.trim()) cid = form.cid.trim();
      else throw new Error("Choose an avatar file or enter an existing IPFS CID.");
      await tx("Register", () => ctx.contract.register(form.name, cid));
    } catch (e) { setError(e.message); }
  };
  const createListing = async () => {
    try {
      let cid = form.cid.trim();
      if (form.file) cid = await uploadToIPFS({ description: form.description, imageCID: await uploadToIPFS(form.file) }, "equipment.json");
      if (!cid) throw new Error("Upload an equipment photo or enter an existing metadata CID.");
      await tx("Create listing", () => ctx.contract.createListing(wei(form.fee), wei(form.deposit), cid));
    } catch (e) { setError(e.message); }
  };
  const book = () => tx("Book equipment", async () => {
    const block = await ctx.provider.getBlock("latest");
    const pickup = BigInt(block.timestamp + Number(form.pickup));
    const ret = BigInt(block.timestamp + Number(form.duration));
    const l = listings[Number(form.listingId)];
    if (!l) throw new Error("Enter an existing listing ID.");
    return ctx.contract.bookEquipment(Number(form.listingId), pickup, ret, { value: l.fee + l.deposit });
  });
  const action = (label, fn, id = form.bookingId) => tx(label, () => ctx.contract[fn](Number(id), ...(fn === "reportReturn" ? [form.cid] : fn === "openDispute" ? [form.cid] : fn === "resolveDispute" ? [wei(form.award || "0")] : [])));

  return <main className="wrap">
    <header><div><p className="eyebrow">WEB3 · CAMPUS EQUIPMENT</p><h1>Rental Escrow Dashboard</h1><p className="muted">Member 3 integration workspace · MetaMask + Ethers.js v6</p></div><button onClick={connect} disabled={busy}>{account ? short(account) : "Connect MetaMask"}</button></header>
    {error && <div className="alert"><b>Something needs attention:</b> {error}</div>}
    <div className="status"><span className="dot"/>{status}</div>
    <section className="stats">
      <article><span>Connected wallet</span><b>{account ? short(account) : "Not connected"}</b></article>
      <article><span>Withdrawable balance</span><b>{balance} ETH</b><button className="small" disabled={!ctx || busy} onClick={() => tx("Claim funds", () => ctx.contract.claimFunds())}>Claim funds</button></article>
      <article><span>Listings / Bookings</span><b>{listings.length} / {bookings.length}</b><button className="small" disabled={!ctx || busy} onClick={() => refresh()}>Refresh</button></article>
    </section>
    <section className="grid">
      <article className="panel"><h2>1 · Register</h2><p className="muted">Upload a profile avatar to Pinata, or paste an existing CID.</p>
        <input placeholder="Your display name" value={form.name} onChange={e=>set("name",e.target.value)}/>
        <input type="file" accept="image/*" onChange={e=>set("file",e.target.files?.[0] || null)}/>
        <input placeholder="Existing avatar CID (optional)" value={form.cid} onChange={e=>set("cid",e.target.value)}/>
        <button disabled={!ctx || busy || !!profile} onClick={register}>{profile ? "Already registered" : "Register wallet"}</button>
      </article>
      <article className="panel"><h2>2 · Create equipment listing</h2>
        <input placeholder="Rental fee (ETH)" value={form.fee} onChange={e=>set("fee",e.target.value)}/>
        <input placeholder="Security deposit (ETH)" value={form.deposit} onChange={e=>set("deposit",e.target.value)}/>
        <input placeholder="Equipment description" value={form.description} onChange={e=>set("description",e.target.value)}/>
        <input type="file" accept="image/*" onChange={e=>set("file",e.target.files?.[0] || null)}/>
        <input placeholder="Or existing details CID" value={form.cid} onChange={e=>set("cid",e.target.value)}/>
        <button disabled={!ctx || busy || !profile} onClick={createListing}>Create listing</button>
      </article>
      <article className="panel"><h2>3 · Book equipment</h2>
        <input placeholder="Listing ID" value={form.listingId} onChange={e=>set("listingId",e.target.value)}/>
        <input placeholder="Pickup deadline offset (seconds)" value={form.pickup} onChange={e=>set("pickup",e.target.value)}/>
        <input placeholder="Return deadline offset (seconds)" value={form.duration} onChange={e=>set("duration",e.target.value)}/>
        <button disabled={!ctx || busy || !profile} onClick={book}>Book & escrow exact amount</button>
        <p className="hint">The app calculates rental fee + deposit from the selected listing and sends the exact amount.</p>
      </article>
      <article className="panel"><h2>4 · Booking actions</h2>
        <input placeholder="Booking ID" value={form.bookingId} onChange={e=>set("bookingId",e.target.value)}/>
        <input placeholder="Return / evidence IPFS CID" value={form.cid} onChange={e=>set("cid",e.target.value)}/>
        <input placeholder="Owner deposit award (ETH)" value={form.award} onChange={e=>set("award",e.target.value)}/>
        <div className="buttonGrid">
          <button disabled={!ctx || busy} onClick={()=>action("Confirm pickup","confirmPickup")}>Confirm pickup</button>
          <button disabled={!ctx || busy} onClick={()=>action("Report return","reportReturn")}>Report return</button>
          <button disabled={!ctx || busy} onClick={()=>action("Approve return","approveReturn")}>Approve return</button>
          <button disabled={!ctx || busy} onClick={()=>action("Open dispute","openDispute")}>Open dispute</button>
          <button disabled={!ctx || busy} onClick={()=>action("Resolve dispute","resolveDispute")}>Resolve dispute</button>
          <button disabled={!ctx || busy} onClick={()=>action("Cancel booking","cancelBooking")}>Cancel booking</button>
          <button disabled={!ctx || busy} onClick={()=>action("Expire booking","expireBooking")}>Expire booking</button>
        </div>
        <p className="hint">The contract enforces who may perform each action. Coordinator-only resolution requires the coordinator wallet.</p>
      </article>
    </section>
    <section className="panel"><h2>Equipment listings</h2>{!listings.length ? <p className="muted">No listings loaded yet.</p> : <div className="tableWrap"><table><thead><tr><th>ID</th><th>Owner</th><th>Rental fee</th><th>Deposit</th><th>Status</th><th>Details</th></tr></thead><tbody>{listings.map(x=><tr key={x.id}><td>{x.id}</td><td>{short(x.owner)}</td><td>{eth(x.fee)} ETH</td><td>{eth(x.deposit)} ETH</td><td>{STATUS.listing[x.status] || x.status}</td><td>{x.cid ? <a href={ipfsUrl(x.cid)} target="_blank" rel="noreferrer">Open IPFS</a> : "—"}</td></tr>)}</tbody></table></div>}</section>
    <section className="panel"><h2>Bookings</h2>{!bookings.length ? <p className="muted">No bookings loaded yet.</p> : <div className="tableWrap"><table><thead><tr><th>ID</th><th>Listing</th><th>Borrower</th><th>Owner</th><th>Status</th><th>Deadlines</th><th>Evidence</th></tr></thead><tbody>{bookings.map(x=><tr key={x.id}><td>{x.id}</td><td>{String(x.listingId)}</td><td>{short(x.borrower)}</td><td>{short(x.owner)}</td><td>{STATUS.booking[x.status] || x.status}</td><td>{new Date(Number(x.pickup)*1000).toLocaleString()}<br/>{new Date(Number(x.returnAt)*1000).toLocaleString()}</td><td>{x.returnCID && <a href={ipfsUrl(x.returnCID)} target="_blank" rel="noreferrer">Return</a>} {x.evidenceCID && <a href={ipfsUrl(x.evidenceCID)} target="_blank" rel="noreferrer">Evidence</a>}</td></tr>)}</tbody></table></div>}</section>
    <section className="panel"><h2>Transaction & event activity</h2><ul className="logs">{logs.map((x,i)=><li key={i}>{x}</li>)}</ul></section>
    <footer>Local development only · Anvil Chain ID 31337 · Do not use real funds or publish your Pinata JWT.</footer>
  </main>;
}