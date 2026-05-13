"use client";

import { useAccount, useReadContracts } from "wagmi";
import { formatEther } from "viem";
import { GASTOKEN_ADDRESS, ENGINE_ADDRESS, gastokenABI, engineABI } from "@/lib/contracts";
import { StatCard } from "@/components/StatCard";
import { ConnectPrompt } from "@/components/ConnectPrompt";

export default function Dashboard() {
  const { address, isConnected } = useAccount();

  const { data: tokenData } = useReadContracts({
    contracts: [
      { address: GASTOKEN_ADDRESS, abi: gastokenABI, functionName: "totalSupply" },
      { address: GASTOKEN_ADDRESS, abi: gastokenABI, functionName: "maxFee" },
      { address: ENGINE_ADDRESS, abi: engineABI, functionName: "totalBurned" },
      { address: ENGINE_ADDRESS, abi: engineABI, functionName: "getCurrentPhase" },
      { address: ENGINE_ADDRESS, abi: engineABI, functionName: "holderCount" },
    ],
    query: { refetchInterval: 10_000 },
  });

  const { data: userData } = useReadContracts({
    contracts: [
      { address: GASTOKEN_ADDRESS, abi: gastokenABI, functionName: "balanceOf", args: [address!] },
      { address: ENGINE_ADDRESS, abi: engineABI, functionName: "getWeight", args: [address!] },
      { address: ENGINE_ADDRESS, abi: engineABI, functionName: "pendingRewards", args: [address!] },
    ],
    query: { enabled: isConnected, refetchInterval: 10_000 },
  });

  const t0 = tokenData?.[0]?.result as bigint | undefined;
  const t1 = tokenData?.[1]?.result as bigint | undefined;
  const t2 = tokenData?.[2]?.result as bigint | undefined;
  const t3 = tokenData?.[3]?.result as string | undefined;
  const t4 = tokenData?.[4]?.result as bigint | undefined;

  const totalSupply = t0 ? formatEther(t0) : "—";
  const maxFee = t1 ? formatEther(t1) : "—";
  const totalBurned = t2 ? formatEther(t2) : "—";
  const phase = t3 ?? "—";
  const holderCount = t4 ? String(t4) : "—";

  const burnedPct =
    t0 && t2
      ? ((Number(t2) / (Number(t0) + Number(t2))) * 100).toFixed(4) + "%"
      : "—";

  const u0 = userData?.[0]?.result as bigint | undefined;
  const u1 = userData?.[1]?.result as bigint | undefined;
  const u2 = userData?.[2]?.result as bigint | undefined;

  const userBalance = u0 ? formatEther(u0) : "—";
  const userWeight = u1 ? (Number(u1) / 1e9).toFixed(4) : "—";
  const pendingRewards = u2 ? formatEther(u2) : "—";

  return (
    <div className="max-w-6xl mx-auto px-4 py-8 space-y-8">
      <div>
        <h1 className="text-2xl font-bold">GAS Protocol Dashboard</h1>
        <p className="text-zinc-400 mt-1 text-sm">
          Phase: {phase} &middot; Fee cap: {maxFee} GAS &middot; Holders: {holderCount}
        </p>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <StatCard label="Total Supply" value={totalSupply === "—" ? "—" : `${Number(totalSupply).toLocaleString()} GAS`} />
        <StatCard label="Total Burned" value={totalBurned === "—" ? "—" : `${Number(totalBurned).toLocaleString()} GAS`} />
        <StatCard label="Burned %" value={burnedPct} />
        <StatCard label="Holders" value={holderCount} />
      </div>

      {isConnected ? (
        <div className="border border-zinc-800 rounded-xl p-6 space-y-4">
          <h2 className="text-lg font-semibold">Your Position</h2>
          <div className="grid grid-cols-2 md:grid-cols-3 gap-4">
            <StatCard label="Balance" value={userBalance === "—" ? "—" : `${Number(userBalance).toLocaleString()} GAS`} />
            <StatCard label="Weight" value={userWeight} />
            <StatCard label="Pending Rewards" value={pendingRewards === "—" ? "—" : `${Number(pendingRewards).toLocaleString()} GAS`} />
          </div>
        </div>
      ) : (
        <ConnectPrompt />
      )}
    </div>
  );
}
