"use client";

import { DevWallet } from "@/components/DevWallet";

export function ConnectPrompt() {
  return (
    <div className="border border-zinc-800 rounded-xl p-8 space-y-6">
      <div className="text-center space-y-2">
        <h2 className="text-lg font-semibold">Connect Your Wallet</h2>
        <p className="text-zinc-400 text-sm">
          Connect MetaMask (or any injected wallet) to view your GAS balance, send payments, and claim rewards.
        </p>
      </div>
      <div className="max-w-sm mx-auto">
        <DevWallet />
      </div>
      <p className="text-xs text-zinc-600 text-center">
        Don&apos;t have MetaMask?{" "}
        <a href="https://metamask.io/download/" target="_blank" rel="noreferrer" className="underline text-zinc-500">
          Install here
        </a>
        , then add Custom RPC: http://localhost:8545 (Chain ID 31337)
      </p>
    </div>
  );
}
