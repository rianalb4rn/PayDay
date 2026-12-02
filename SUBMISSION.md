# PayDay — DoraHacks submission draft (Reactive Omni Buildathon)

Track: **Set It and Forget It** · Solo · Deadline: 6 Dec 2026 03:00 WIB
Status: deployed live, first full loop proven on-chain (react + callback delivered);
first successful payment pending the next Cron tick (see "Loop status" below).

## Problem

Recurring payments on-chain normally need a keeper, a server, or someone
remembering to click "pay" every month. That defeats the point: a subscription
you have to babysit is not a subscription.

## Solution

PayDay has no server, no keeper, no polling. A reactive contract on Reactive
Lasna subscribes to the network's built-in Cron event; at most once per
configured interval it asks the network to deliver a callback to a vault on
Base Sepolia, which releases the next scheduled payment. The vault is the
final authority on whether a payment is due, so a stray or early callback can
never move money early — it is skipped, on-chain, with a reason code.

- `PayDayReactive` (Lasna): subscribes to Cron100 (~2 min), rate-limits
  callbacks to one per interval, requests `release()` on the vault.
- `PayDayVault` (Base Sepolia): holds the funds, enforces due-ness, pays the
  recipient, emits `PaymentReleased` / `PaymentSkipped`.

Demo parameters: 0.001 ETH per payment, every 120 seconds.

## Deployed (testnet)

- Reactive (Lasna, chain 5318007):
  `0x49B491CCc11077e350b3Faaf9a6F742407ff7ba6`
- Vault (Base Sepolia, chain 84532):
  `0x49B491CCc11077e350b3Faaf9a6F742407ff7ba6`
  (same address on both chains: same deployer, same nonce 0)
- Deployer/recipient (fresh testnet-only key):
  `0xF9943e79E63959f001FcaC9E90De854f272c65eF`

## Transactions (full loop)

- Deploy reactive (Lasna):
  `0x9469cee00f4f11df00205ed3a90a7adb6b9454210ab02e6fb4f46518db013a0d`
- Fund reactive with 1 lREACT:
  `0x4b53772a1ac90a2d6b33764ed1b7113f7c4387dd9f02c9e529dfb06702336212`
- Deploy vault (Base Sepolia, funded 0.01 ETH = 10 payments):
  `0x8d05b1b440010a8b5cd9b3f0d2469ced1d8831445e7ccf26289758f5463ee41c`
- Wire vault into reactive (`setVault`):
  `0x272e8e2a48def9aaad504848750f94441c6a1ca3541ff7e0c57f3b54d33cfba3`
- Configure plan (`configure`, 0.001 ETH / 120 s):
  `0xe0824b0ef983a9ef57837e6ee0d7adf1c7b7678dc5a22b655305452cbde48d4f`
- First `react()` (Lasna, block 9794201):
  `0xa011b363e36d011a565806d836937f8a3d77a9e1adf5253d8ea5c47d5fe2bc01`
- First callback delivery (Base Sepolia, block 66570425):
  `0x21f758d2a018f8f500765c6ca9df553e82d7101643ae11c28ade66d084081f39`
  — delivered before `nextDue`, so the vault correctly skipped it
  (`PaymentSkipped`, reason 2 = not due yet). This is the safety rule
  working as designed, not a failure.

## Loop status

- `react()` proven on-chain (CallbackRequested emitted, Lasna block 9794201).
- Callback delivery proven on-chain (vault called, Base Sepolia block 66570425).
- First `PaymentReleased` pending: after the first tick, Lasna Cron ticks
  stopped reaching the contract (ticks stayed at 1 while Cron100 kept
  firing every 100 blocks). Re-subscribed (`pauseCron` + `resumeCron`)
  3 Dec ~01:35 WIB; watching the next tick for the payment.

## Links

- Reactive contract: https://lasna.reactscan.net/address/0x49B491CCc11077e350b3Faaf9a6F742407ff7ba6
- Vault: https://sepolia.basescan.org/address/0x49B491CCc11077e350b3Faaf9a6F742407ff7ba6
- Repo: (public GitHub URL — to be added after the user creates the repo)
- Demo video: (under 3 minutes — to be recorded after the first payment)

## Tests

`forge test`: 18/18 pass, including a live fork test. See README.md and
docs/DEPLOY.md in the repo. Prize pool: $5,500 REACT total;
"Set It and Forget It" track: $2,000 + $250.
