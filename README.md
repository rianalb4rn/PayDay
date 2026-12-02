# PayDay — recurring payments that run themselves

**Reactive Omni Buildathon · track: Set It and Forget It · solo · testnet-only**

PayDay is a personal automation: deposit once, set a recipient, an amount and
an interval — and the money moves on schedule forever, with no server, no
keeper, no bot and no polling. A reactive contract on Reactive Lasna wakes up
on the network's own Cron tick and asks the network to deliver a callback to
a vault on Base Sepolia, which releases the next payment when it is due.

Use it for: a weekly allowance, a monthly payment to family, a recurring
donation, paying yourself a salary from a shared pot. Set it once, forget it.

## How it works

```
Base Sepolia (84532)              Reactive Lasna (5318007)            Base Sepolia (84532)
┌──────────────────┐   Cron100    ┌──────────────────────┐  callback ┌──────────────────┐
│  PayDayVault     │   ~2 min     │  PayDayReactive      │ ────────▶ │  PayDayVault     │
│  holds ETH       │ ◀──────────── │  subscribes to Cron  │  via proxy│  release() pays  │
│  recipient, amt, │  (network    │  rate-limits to 1    │           │  recipient when  │
│  interval, due   │   clock)     │  callback / interval │           │  due, else skips │
└──────────────────┘              └──────────────────────┘           └──────────────────┘
```

1. **User** deploys `PayDayVault` on Base Sepolia, deposits ETH, and calls
   `configure(recipient, amountPerPayment, intervalSeconds)`.
2. **User** deploys `PayDayReactive` on Lasna. Its constructor subscribes to
   the network's `Cron100` event (~every 2 minutes) and wires the vault
   address afterwards with `setVault()`.
3. **Every Cron tick**, the network calls `react()` on Lasna. At most once
   per interval the reactive contract requests a callback to
   `vault.release()`.
4. **The callback proxy** on Base Sepolia delivers the call. The vault checks
   the caller is the proxy, the injected sender is the authorized reactive
   contract, and the payment is actually due — then pays the recipient and
   arms the next due date. An early, paused, unfunded or unconfigured call
   is recorded as a skip, never a revert (a failed callback still bills
   the vault, so the vault never reverts as a filter).

## Contracts

| Contract | Chain | What it does |
| --- | --- | --- |
| `src/PayDayReactive.sol` | Reactive Lasna (5318007) | Subscribes to Cron, rate-limits callbacks to 1 per interval, requests `release()` callbacks |
| `src/PayDayVault.sol` | Base Sepolia (84532) | Holds ETH, enforces due date / auth / balance, pays recipient |
| `src/interfaces/ISystemContract.sol` | — | Minimal system-contract interface, written from the public docs |

Everything is dependency-free: no external libraries, no oracle, no
off-chain component. The only trust is the Reactive Network itself.

## Tests — evidence

```text
forge test            → 15 passed, 0 failed (unit + full-loop simulation)
forge test --match-contract PayDayForkTest
                      → 3 passed, 0 failed (forked live state, nothing broadcast)
```

The fork tests prove, against real chain state:
- the reactive contract deploys and subscribes against the **real Lasna
  system contract** (`0x8888…8888`), and a Cron tick makes the real system
  contract emit a `CallbackRequest`;
- the vault deploys against the **real Base Sepolia callback proxy**
  (`0x476F44b11F5C942c58f4c8E3d0300E5710743585`), reports zero debt, and a
  callback delivered through the proxy address pays the recipient.

The live Cron clock was also verified directly: 20 `Cron100` events in the
last ~2,000 Lasna blocks (~33 min), i.e. one tick per ~100 blocks as
documented.

## Deploy

See **[docs/DEPLOY.md](docs/DEPLOY.md)** for the full runbook (faucets,
funding, exact commands). Short version:

1. Fresh testnet-only key, Base Sepolia ETH + Sepolia ETH from public faucets.
2. Swap 0.1 Sepolia ETH for 10 lREACT via the official faucet contract.
3. Deploy `PayDayReactive` on Lasna (demo: interval 120s, Cron100).
4. Deploy `PayDayVault` on Base Sepolia, funded with 0.01 ETH.
5. `setVault()` on the reactive contract, `configure()` on the vault.
6. Wait ~4 minutes, watch the first `PaymentReleased` on Basescan.

**No live deployment has been done yet** — deployment needs a funded
testnet key, which is a user step (see DEPLOY.md). Nothing here has spent
any real money; everything is testnet-only.

## Submit

See **[SUBMIT_CHECKLIST.md](SUBMIT_CHECKLIST.md)**. Submission needs: public
GitHub repo, deployed addresses, transaction hashes of the full loop
(origin event → callback), and a demo video under 3 minutes.

## Limits (honest)

- Payments are in native ETH on Base Sepolia. ERC-20 support is a
  straightforward extension (`release()` + `transfer`), not built yet.
- One payment plan per vault. Multiple recipients = multiple vaults.
- The reactive contract bills lREACT on every Cron tick whether or not a
  callback is requested, so pick the longest Cron interval that fits and
  use `pauseCron()` when the plan is idle.
- Lasna and Base Sepolia clocks can drift by seconds; the vault is the
  final authority on due-ness, so a slightly early callback just skips.

## Sources

- https://dev.reactive.network/reactive-contracts
- https://dev.reactive.network/callback-contracts
- https://dev.reactive.network/reactive-mainnet (Lasna params, lREACT faucet)
- https://dev.reactive.network/origins-and-destinations (callback proxies)
- https://blog.reactive.network/reactive-omni-buildathon-thirty-days-to-find-out-what-one-second-buys/
  (tracks, prizes, submission requirements, scoring)
