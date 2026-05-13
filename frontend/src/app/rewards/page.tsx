"use client";

import { useAccount } from "wagmi";
import { RewardsPanel } from "@/components/RewardsPanel";

export default function RewardsPage() {
  const { isConnected } = useAccount();

  return (
    <div className="max-w-lg mx-auto px-4 py-8 space-y-6">
      <div>
        <h1 className="text-2xl font-bold">Rewards</h1>
        <p className="text-zinc-400 text-sm mt-1">
          90% of fee pool is distributed proportionally by weight. 10% is a VRF lottery.
        </p>
      </div>
      {isConnected ? (
        <RewardsPanel />
      ) : (
        <p className="text-zinc-500 text-center py-12">Connect your wallet to view rewards</p>
      )}
    </div>
  );
}
