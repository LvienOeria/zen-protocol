# ZEN — Gen-Z Encryption Network

**Closed-Loop Burn & Split Protocol.** Turn transaction fees from pure cost into value that cycles back to the ecosystem.

Every transfer burns 40% of the protocol fee (permanent deflation) and pools 60% for periodic distribution to holders weighted by holding time. Use the network → create scarcity → value accrues to participants.

## Architecture

```
┌─────────────────┐     callback      ┌──────────────────────┐
│   GASToken.sol   │ ────────────────→ │  BurnSplitEngine.sol  │
│  ERC-20 + fee    │                   │  40% burn / 60% pool  │
│  embedded in     │                   │  weight = bal × √days │
│  _update()       │                   │  24h distribution     │
└─────────────────┘                   │  VRF lottery (10%)    │
                                       └──────────────────────┘
```

## Quick Start

### Prerequisites

- [Foundry](https://book.getfoundry.sh/) for contracts
- [pnpm](https://pnpm.io/) for frontend
- [MetaMask](https://metamask.io/) for local testing

### Local Dev

```bash
# Terminal 1: Start local chain
anvil

# Terminal 2: Deploy contracts
PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
  forge script script/Deploy.s.sol --rpc-url http://localhost:8545 --broadcast --legacy

# Terminal 3: Start frontend
cd frontend
cp .env.example .env.local
pnpm install && pnpm dev
```

### Tests

```bash
forge test        # 93 tests across 4 suites
forge coverage    # combined >95% line coverage
```

## Protocol Rules

| Rule | Mechanism | Purpose |
|------|-----------|---------|
| Fee | 0.05% of transfer, min 0.01, max 10 GAS | Predictable cost, large-transfer friendly |
| Split | 40% burned / 60% pooled | Deflation + holder rewards |
| Weight | `balance × √min(days_held, 365)` | Long-term holder advantage |
| Distribution | Every 24h, 90% proportional + 10% VRF lottery | Predictable baseline + gamified upside |
| Phases | Day 1-90 cap=20, 91-180 cap=15, 181+ cap=10 | Bootstrapping → steady state |
| Cooldown | Balance held <24h → weight = 0 | Discourages speculative cycling |

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Blockchain | Arbitrum One |
| Contracts | Solidity 0.8.24 + Foundry |
| VRF | Chainlink VRF v2.5 |
| Frontend | Next.js 16 + TypeScript + Tailwind |
| Web3 | wagmi v2 + viem + RainbowKit |
| Package | pnpm |

## License

MIT

## Disclaimer

Not audited. Use at your own risk. This is experimental software.
