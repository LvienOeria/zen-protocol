"use client";

import { useAccount, useReadContract, useWriteContract, useSimulateContract } from "wagmi";
import { formatEther } from "viem";
import { ENGINE_ADDRESS, engineABI, GASTOKEN_ADDRESS, gastokenABI } from "@/lib/contracts";

export function RewardsPanel() {
  const { address } = useAccount();

  const { data: pending, refetch } = useReadContract({
    address: ENGINE_ADDRESS,
    abi: engineABI,
    functionName: "pendingRewards",
    args: [address!],
    query: { refetchInterval: 10_000 },
  });

  const { data: weight } = useReadContract({
    address: ENGINE_ADDRESS,
    abi: engineABI,
    functionName: "getWeight",
    args: [address!],
    query: { refetchInterval: 10_000 },
  });

  const { data: sim } = useSimulateContract({
    address: ENGINE_ADDRESS,
    abi: engineABI,
    functionName: "claimRewards",
    query: { enabled: Boolean(pending && (pending as bigint) > BigInt(0)) },
  });

  const { writeContract, isPending } = useWriteContract();

  const claim = () => {
    if (!sim?.request) return;
    writeContract(sim.request, { onSuccess: () => refetch() });
  };

  const pendingDisplay = pending ? formatEther(pending as bigint) : "0";
  const weightDisplay = weight ? (Number(weight as bigint) / 1e9).toFixed(4) : "0";

  return (
    <div className="space-y-4">
      <div className="grid grid-cols-2 gap-4">
        <div className="border border-zinc-800 rounded-lg p-4 bg-zinc-900/30">
          <p className="text-xs text-zinc-500 uppercase tracking-wider">Pending Rewards</p>
          <p className="text-xl font-bold mt-1">{Number(pendingDisplay).toLocaleString()} GAS</p>
        </div>
        <div className="border border-zinc-800 rounded-lg p-4 bg-zinc-900/30">
          <p className="text-xs text-zinc-500 uppercase tracking-wider">Your Weight</p>
          <p className="text-xl font-bold mt-1">{weightDisplay}</p>
        </div>
      </div>

      <button
        onClick={claim}
        disabled={!sim?.request || isPending || !pending || (pending as bigint) === BigInt(0)}
        className="w-full py-3 bg-emerald-600 text-white font-semibold rounded-lg disabled:opacity-30 disabled:cursor-not-allowed hover:bg-emerald-500 transition-colors"
      >
        {isPending ? "Claiming..." : "Claim Rewards"}
      </button>
    </div>
  );
}
