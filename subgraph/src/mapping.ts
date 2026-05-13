import {
  Transfer as TransferEvent,
  FeeDeducted as FeeDeductedEvent,
} from "../generated/GASToken/GASToken";
import {
  Burned as BurnedEvent,
  DistributionTriggered as DistributionTriggeredEvent,
  RewardsClaimed as RewardsClaimedEvent,
} from "../generated/BurnSplitEngine/BurnSplitEngine";
import {
  Transfer,
  FeeDeducted,
  Burn,
  Distribution,
  RewardClaim,
  Account,
  ProtocolState,
} from "../generated/schema";
import { Bytes, BigInt } from "@graphprotocol/graph-ts";

function getOrCreateAccount(address: Bytes): Account {
  let id = address;
  let account = Account.load(id);
  if (!account) {
    account = new Account(id);
    account.totalReceived = BigInt.zero();
    account.totalSent = BigInt.zero();
    account.totalFeesPaid = BigInt.zero();
    account.totalRewardsClaimed = BigInt.zero();
    account.save();
  }
  return account;
}

function getOrCreateProtocolState(): ProtocolState {
  let id = "1";
  let state = ProtocolState.load(id);
  if (!state) {
    state = new ProtocolState(id);
    state.totalSupply = BigInt.zero();
    state.totalBurned = BigInt.zero();
    state.totalFeesCollected = BigInt.zero();
    state.totalRewardsDistributed = BigInt.zero();
    state.currentCycle = BigInt.zero();
    state.holderCount = BigInt.zero();
    state.save();
  }
  return state;
}

export function handleTransfer(event: TransferEvent): void {
  let entity = new Transfer(event.transaction.hash.concatI32(event.logIndex.toI32()));
  entity.from = getOrCreateAccount(event.params.from).id;
  entity.to = getOrCreateAccount(event.params.to).id;
  entity.amount = event.params.value;
  entity.block = event.block.number;
  entity.timestamp = event.block.timestamp;
  entity.save();

  // Update account totals
  let from = getOrCreateAccount(event.params.from);
  from.totalSent = from.totalSent.plus(event.params.value);
  from.save();

  let to = getOrCreateAccount(event.params.to);
  to.totalReceived = to.totalReceived.plus(event.params.value);
  to.save();

  // Update protocol state
  let state = getOrCreateProtocolState();
  state.totalSupply = state.totalSupply.plus(event.params.value);
  if (event.params.from == Bytes.fromHexString("0x0000000000000000000000000000000000000000")) {
    // mint — count new holders later
  }
  state.save();
}

export function handleFeeDeducted(event: FeeDeductedEvent): void {
  let entity = new FeeDeducted(event.transaction.hash.concatI32(event.logIndex.toI32()));
  entity.from = getOrCreateAccount(event.params.from).id;
  entity.to = getOrCreateAccount(event.params.to).id;
  entity.amount = event.params.amount;
  entity.fee = event.params.fee;
  entity.net = event.params.net;
  entity.block = event.block.number;
  entity.timestamp = event.block.timestamp;
  entity.save();

  let from = getOrCreateAccount(event.params.from);
  from.totalFeesPaid = from.totalFeesPaid.plus(event.params.fee);
  from.save();

  let state = getOrCreateProtocolState();
  state.totalFeesCollected = state.totalFeesCollected.plus(event.params.fee);
  state.save();
}

export function handleBurned(event: BurnedEvent): void {
  let entity = new Burn(event.transaction.hash.concatI32(event.logIndex.toI32()));
  entity.amount = event.params.amount;
  entity.totalBurned = event.params.totalBurned;
  entity.block = event.block.number;
  entity.timestamp = event.block.timestamp;
  entity.save();

  let state = getOrCreateProtocolState();
  state.totalBurned = event.params.totalBurned;
  state.save();
}

export function handleDistributionTriggered(event: DistributionTriggeredEvent): void {
  let entity = new Distribution(event.transaction.hash.concatI32(event.logIndex.toI32()));
  entity.cycle = event.params.cycle;
  entity.proportionalPool = event.params.proportionalPool;
  entity.lotteryPool = event.params.lotteryPool;
  entity.totalWeight = event.params.totalWeighted;
  entity.block = event.block.number;
  entity.timestamp = event.block.timestamp;
  entity.save();

  let state = getOrCreateProtocolState();
  state.currentCycle = event.params.cycle;
  state.totalRewardsDistributed = state.totalRewardsDistributed
    .plus(event.params.proportionalPool)
    .plus(event.params.lotteryPool);
  state.save();
}

export function handleRewardsClaimed(event: RewardsClaimedEvent): void {
  let entity = new RewardClaim(event.transaction.hash.concatI32(event.logIndex.toI32()));
  entity.account = getOrCreateAccount(event.params.holder).id;
  entity.amount = event.params.amount;
  entity.block = event.block.number;
  entity.timestamp = event.block.timestamp;
  entity.save();

  let acc = getOrCreateAccount(event.params.holder);
  acc.totalRewardsClaimed = acc.totalRewardsClaimed.plus(event.params.amount);
  acc.save();
}
