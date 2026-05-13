"use client";

import { useEffect, useState } from "react";
import { useAccount, useBlockNumber } from "wagmi";
import { useQuery } from "@tanstack/react-query";
import { createPublicClient, http, parseAbi, formatEther } from "viem";

const client = createPublicClient({
  transport: http("http://127.0.0.1:8545"),
});

const transferAbi = parseAbi([
  "event Transfer(address indexed from, address indexed to, uint256 value)",
]);
const feeAbi = parseAbi([
  "event FeeDeducted(address indexed from, address indexed to, uint256 amount, uint256 fee, uint256 net)",
]);
const claimAbi = parseAbi([
  "event RewardsClaimed(address indexed holder, uint256 amount)",
]);
const distAbi = parseAbi([
  "event DistributionTriggered(uint256 cycle, uint256 proportionalPool, uint256 lotteryPool, uint256 totalWeighted)",
]);

const GASTOKEN = (process.env.NEXT_PUBLIC_GASTOKEN_ADDRESS || "0x0") as `0x${string}`;
const ENGINE = (process.env.NEXT_PUBLIC_ENGINE_ADDRESS || "0x0") as `0x${string}`;

type SerialLog = {
  from?: string; to?: string; holder?: string;
  value?: string; amount?: string; fee?: string;
  cycle?: string; proportionalPool?: string; lotteryPool?: string;
  blockNumber: string; txHash: string;
};

function EventRow({ label, value, block }: { label: string; value: string; block: string }) {
  return (
    <div className="flex items-center justify-between py-3 px-4 border-b border-zinc-800/50 last:border-0">
      <div>
        <span className="text-xs text-zinc-500">{label}</span>
        <p className="text-sm text-zinc-200">{value}</p>
      </div>
      <span className="text-xs text-zinc-600">#{block}</span>
    </div>
  );
}

export default function HistoryPage() {
  const [mounted, setMounted] = useState(false);
  useEffect(() => setMounted(true), []);

  const { address, isConnected } = useAccount();
  const { data: blockNumber } = useBlockNumber({ watch: true, query: { enabled: mounted } });
  const bn = blockNumber?.toString() ?? "0";

  const { data: transfers } = useQuery({
    queryKey: ["transfers", address, bn],
    queryFn: async () => {
      if (!address) return [];
      const logs = await client.getLogs({
        address: GASTOKEN,
        event: transferAbi[0],
        fromBlock: 0n,
        args: { from: address },
      });
      const logs2 = await client.getLogs({
        address: GASTOKEN,
        event: transferAbi[0],
        fromBlock: 0n,
        args: { to: address },
      });
      return [...logs, ...logs2]
        .filter((l) => l.args.from !== "0x0000000000000000000000000000000000000000")
        .sort((a, b) => Number(b.blockNumber - a.blockNumber))
        .slice(0, 20)
        .map((l) => ({
          from: l.args.from,
          to: l.args.to,
          value: l.args.value?.toString(),
          blockNumber: l.blockNumber.toString(),
          txHash: l.transactionHash,
        }));
    },
    enabled: mounted && isConnected,
  });

  const { data: fees } = useQuery({
    queryKey: ["fees", address, bn],
    queryFn: async () => {
      if (!address) return [];
      const logs = await client.getLogs({
        address: GASTOKEN,
        event: feeAbi[0],
        fromBlock: 0n,
        args: { from: address },
      });
      return logs.map((l) => ({
        from: l.args.from,
        to: l.args.to,
        amount: l.args.amount?.toString(),
        fee: l.args.fee?.toString(),
        blockNumber: l.blockNumber.toString(),
        txHash: l.transactionHash,
      }));
    },
    enabled: mounted && isConnected,
  });

  const { data: claims } = useQuery({
    queryKey: ["claims", address, bn],
    queryFn: async () => {
      if (!address) return [];
      const logs = await client.getLogs({
        address: ENGINE,
        event: claimAbi[0],
        fromBlock: 0n,
        args: { holder: address },
      });
      return logs.map((l) => ({
        holder: l.args.holder,
        amount: l.args.amount?.toString(),
        blockNumber: l.blockNumber.toString(),
        txHash: l.transactionHash,
      }));
    },
    enabled: mounted && isConnected,
  });

  const { data: distributions } = useQuery({
    queryKey: ["distributions", bn],
    queryFn: async () => {
      const logs = await client.getLogs({
        address: ENGINE,
        event: distAbi[0],
        fromBlock: 0n,
      });
      return logs.map((l) => ({
        cycle: l.args.cycle?.toString(),
        proportionalPool: l.args.proportionalPool?.toString(),
        lotteryPool: l.args.lotteryPool?.toString(),
        blockNumber: l.blockNumber.toString(),
        txHash: l.transactionHash,
      }));
    },
    enabled: mounted && isConnected,
  });

  return (
    <div className="max-w-3xl mx-auto px-4 py-8 space-y-6">
      <div>
        <h1 className="text-2xl font-bold">History</h1>
        <p className="text-zinc-400 text-sm mt-1">
          On-chain events queried directly from the chain.
        </p>
      </div>

      {!mounted ? (
        <div className="border border-zinc-800 rounded-xl p-12 animate-pulse" />
      ) : !isConnected ? (
        <p className="text-zinc-500 text-center py-12">Connect your wallet to view history</p>
      ) : (
        <div className="space-y-6">
          <div className="border border-zinc-800 rounded-xl overflow-hidden">
            <h2 className="px-4 py-3 text-sm font-semibold bg-zinc-900/50 border-b border-zinc-800">
              Your Transfers
            </h2>
            {transfers?.length ? (
              transfers.map((l: SerialLog, i: number) => (
                <EventRow
                  key={l.txHash + String(i)}
                  label={l.from?.toLowerCase() === address?.toLowerCase() ? "Sent" : "Received"}
                  value={`${formatEther(BigInt(l.value ?? "0"))} GAS`}
                  block={l.blockNumber}
                />
              ))
            ) : (
              <p className="p-4 text-sm text-zinc-500">No transfers yet.</p>
            )}
          </div>

          <div className="border border-zinc-800 rounded-xl overflow-hidden">
            <h2 className="px-4 py-3 text-sm font-semibold bg-zinc-900/50 border-b border-zinc-800">
              Fees You Paid
            </h2>
            {fees?.length ? (
              fees.map((l: SerialLog, i: number) => (
                <EventRow
                  key={l.txHash + String(i)}
                  label={`To: ${(l.to ?? "0x").slice(0, 10)}...`}
                  value={`Fee: ${formatEther(BigInt(l.fee ?? "0"))} GAS`}
                  block={l.blockNumber}
                />
              ))
            ) : (
              <p className="p-4 text-sm text-zinc-500">No fees paid yet.</p>
            )}
          </div>

          <div className="border border-zinc-800 rounded-xl overflow-hidden">
            <h2 className="px-4 py-3 text-sm font-semibold bg-zinc-900/50 border-b border-zinc-800">
              Distributions
            </h2>
            {distributions?.length ? (
              distributions.map((l: SerialLog, i: number) => (
                <EventRow
                  key={l.txHash + String(i)}
                  label={`Cycle #${l.cycle ?? "0"}`}
                  value={`${formatEther(BigInt(l.proportionalPool ?? "0") + BigInt(l.lotteryPool ?? "0"))} GAS`}
                  block={l.blockNumber}
                />
              ))
            ) : (
              <p className="p-4 text-sm text-zinc-500">No distributions yet.</p>
            )}
          </div>

          <div className="border border-zinc-800 rounded-xl overflow-hidden">
            <h2 className="px-4 py-3 text-sm font-semibold bg-zinc-900/50 border-b border-zinc-800">
              Your Claims
            </h2>
            {claims?.length ? (
              claims.map((l: SerialLog, i: number) => (
                <EventRow
                  key={l.txHash + String(i)}
                  label="Reward Claimed"
                  value={`${formatEther(BigInt(l.amount ?? "0"))} GAS`}
                  block={l.blockNumber}
                />
              ))
            ) : (
              <p className="p-4 text-sm text-zinc-500">No claims yet.</p>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
