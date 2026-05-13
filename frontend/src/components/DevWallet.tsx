"use client";

import { useState } from "react";
import { useConnect } from "wagmi";

export function DevWallet() {
  const { connect, connectors } = useConnect();
  const [show, setShow] = useState(false);

  // Find the injected connector
  const injected = connectors.find((c) => c.id === "injected" || c.id === "io.metamask");

  if (!injected) {
    return (
      <div className="border border-yellow-800 rounded-lg p-4 bg-yellow-900/20 text-sm">
        <p className="text-yellow-400 font-semibold mb-2">No injected wallet detected</p>
        <p className="text-yellow-300/70">
          Install{" "}
          <a
            href="https://metamask.io/download/"
            target="_blank"
            rel="noreferrer"
            className="underline"
          >
            MetaMask
          </a>{" "}
          and add localhost:8545 (Chain ID 31337) as a custom network.
        </p>
      </div>
    );
  }

  return (
    <div className="space-y-3">
      <button
        onClick={() => connect({ connector: injected })}
        className="w-full py-3 bg-orange-500 text-white font-semibold rounded-lg hover:bg-orange-400 transition-colors"
      >
        Connect MetaMask
      </button>
      <button
        onClick={() => setShow(!show)}
        className="w-full py-2 bg-zinc-800 text-zinc-400 text-sm rounded-lg hover:bg-zinc-700 transition-colors"
      >
        {show ? "Hide Dev Info" : "Dev: Anvil Account Info"}
      </button>
      {show && (
        <div className="bg-zinc-900 border border-zinc-700 rounded-lg p-3 text-xs font-mono text-zinc-400 space-y-2">
          <p className="text-zinc-500">Anvil default accounts:</p>
          {[
            { label: "Account #0", addr: "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266", pk: "0xac0...ff80" },
            { label: "Account #1", addr: "0x70997970C51812dc3A010C7d01b50e0d17dc79C8" },
            { label: "Account #2", addr: "0x3C44CdDdB6a900fa2b585dd299e03d12FA4293BC" },
          ].map((a) => (
            <div key={a.label} className="flex justify-between gap-2">
              <span className="text-zinc-500">{a.label}</span>
              <span className="truncate">{a.addr}</span>
            </div>
          ))}
          <p className="text-zinc-500 mt-2">
            RPC: http://localhost:8545 &middot; Chain ID: 31337
          </p>
        </div>
      )}
    </div>
  );
}
