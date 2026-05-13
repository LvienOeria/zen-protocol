"use client";

import { useState } from "react";
import { useAccount, useWriteContract, useSimulateContract, useReadContract } from "wagmi";
import { parseEther, formatEther } from "viem";
import { GASTOKEN_ADDRESS, gastokenABI } from "@/lib/contracts";

export function SendForm() {
  const { address, isConnected } = useAccount();
  const [to, setTo] = useState("");
  const [amount, setAmount] = useState("");

  const amountWei = (() => {
    try { return parseEther(amount || "0"); } catch { return BigInt(0); }
  })();

  const { data: fee } = useReadContract({
    address: GASTOKEN_ADDRESS,
    abi: gastokenABI,
    functionName: "calculateFee",
    args: [amountWei],
    query: { enabled: amountWei > BigInt(0) },
  });

  const { data: sim } = useSimulateContract({
    address: GASTOKEN_ADDRESS,
    abi: gastokenABI,
    functionName: "transfer",
    args: [to as `0x${string}`, amountWei],
    query: { enabled: amountWei > BigInt(0) && to.length === 42 },
  });

  const { writeContract, isPending, data: txHash } = useWriteContract();

  const send = () => {
    if (!sim?.request) return;
    writeContract(sim.request);
  };

  const feeBN = fee as unknown as bigint;
  const feeDisplay = fee ? formatEther(feeBN) : "—";
  const netDisplay = fee ? formatEther(amountWei - feeBN) : "—";

  return (
    <div className="space-y-4">
      <div>
        <label className="text-sm text-zinc-400">Recipient Address</label>
        <input
          value={to}
          onChange={(e) => setTo(e.target.value)}
          placeholder="0x..."
          className="w-full mt-1 px-3 py-2 bg-zinc-900 border border-zinc-700 rounded-lg text-sm font-mono"
        />
      </div>
      <div>
        <label className="text-sm text-zinc-400">Amount (GAS)</label>
        <input
          value={amount}
          onChange={(e) => setAmount(e.target.value)}
          placeholder="0.0"
          type="number"
          step="any"
          className="w-full mt-1 px-3 py-2 bg-zinc-900 border border-zinc-700 rounded-lg text-sm"
        />
      </div>

      {amountWei > 0n && (
        <div className="bg-zinc-900/50 border border-zinc-800 rounded-lg p-3 text-sm space-y-1">
          <div className="flex justify-between">
            <span className="text-zinc-400">Protocol fee (0.05%)</span>
            <span>{feeDisplay} GAS</span>
          </div>
          <div className="flex justify-between">
            <span className="text-zinc-400">Recipient receives</span>
            <span className="text-emerald-400">{netDisplay} GAS</span>
          </div>
          <div className="text-xs text-zinc-500 mt-2">
            40% of fee is burned &bull; 60% enters reward pool
          </div>
        </div>
      )}

      <button
        onClick={send}
        disabled={!sim?.request || isPending}
        className="w-full py-3 bg-white text-black font-semibold rounded-lg disabled:opacity-30 disabled:cursor-not-allowed hover:bg-zinc-200 transition-colors"
      >
        {isPending ? "Sending..." : "Send"}
      </button>

      {txHash && (
        <p className="text-xs text-emerald-400 break-all">
          Sent! Tx: {txHash}
        </p>
      )}
    </div>
  );
}
