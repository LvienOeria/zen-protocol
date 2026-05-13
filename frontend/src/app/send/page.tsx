"use client";

import { useAccount } from "wagmi";
import { SendForm } from "@/components/SendForm";

export default function SendPage() {
  const { isConnected } = useAccount();

  return (
    <div className="max-w-lg mx-auto px-4 py-8 space-y-6">
      <div>
        <h1 className="text-2xl font-bold">Send GAS</h1>
        <p className="text-zinc-400 text-sm mt-1">
          Every transfer burns 40% of the fee and returns 60% to holders.
        </p>
      </div>
      {isConnected ? (
        <SendForm />
      ) : (
        <p className="text-zinc-500 text-center py-12">Connect your wallet to send</p>
      )}
    </div>
  );
}
