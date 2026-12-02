# PayDay deploy runbook (testnet-only)

Target: `PayDayReactive` on Reactive Lasna (5318007) + `PayDayVault` on Base
Sepolia (84532). Demo parameters below pay 0.001 ETH every 120 seconds so
the first payment lands ~2–4 minutes after setup — good for the video.
For real use, set `INTERVAL_SECONDS=86400` (daily) or `604800` (weekly).

## 0. Key (user step)

Use a **fresh testnet-only key**. Never a mainnet key, never any existing
wallet.

```bash
cast wallet new   # save the address; this is the deployer on both chains
export PRIVATE_KEY=0x...   # the fresh key, never shared or committed
export LASNA_RPC=https://lasna-rpc.rnk.dev/
export BASE_SEPOLIA_RPC=https://sepolia.base.org
```

## 1. Base Sepolia ETH (~0.05 ETH)

Any public faucet, e.g. https://faucet.quicknode.com/base/sepolia or the
Alchemy Base Sepolia faucet. This pays for: vault deployment, `configure()`,
vault funding, and callback delivery fees.

## 2. Sepolia ETH (~0.1 ETH)

Any public faucet, e.g. https://sepoliafaucet.com (Alchemy). This is only
used to buy lREACT — it never touches the vault.

## 3. lREACT (10 lREACT for 0.1 Sepolia ETH)

Official faucet contracts (dev.reactive.network/reactive-mainnet):

```bash
# Ethereum Sepolia faucet: 0x9b9BB25f1A81078C544C829c5EB7822d747Cf434
cast send 0x9b9BB25f1A81078C544C829c5EB7822d747Cf434 \
  "request(address)" $DEPLOYER_ADDR \
  --value 0.1ether --rpc-url <ETH_SEPOLIA_RPC> --private-key $PRIVATE_KEY
```

Rate: 1 ETH → 100 lREACT. **Never send more than 5 ETH in one
transaction — the excess is lost.** Check the balance on
https://lasna.reactscan.net/ (address, balance in lREACT).

## 4. Deploy PayDayReactive on Lasna

```bash
cd ~/workspace/reactive-buildathon
DESTINATION_CHAIN_ID=84532 INTERVAL_SECONDS=120 \
forge script script/DeployReactive.s.sol \
  --rpc-url $LASNA_RPC --broadcast --private-key $PRIVATE_KEY \
  --value 1ether   # 1 lREACT funds the reactive contract
```

Save the address as `REACTIVE_ADDRESS`. Verify it on
https://lasna.reactscan.net/ and confirm `cronActive()` is true:

```bash
cast call $REACTIVE_ADDRESS "cronActive()" --rpc-url $LASNA_RPC
cast call $REACTIVE_ADDRESS "vault()" --rpc-url $LASNA_RPC   # 0x0 until step 6
```

## 5. Deploy PayDayVault on Base Sepolia

```bash
REACTIVE_ADDRESS=$REACTIVE_ADDRESS FUNDING_WEI=10000000000000000 \
forge script script/DeployVault.s.sol \
  --rpc-url $BASE_SEPOLIA_RPC --broadcast --private-key $PRIVATE_KEY
```

`FUNDING_WEI=10000000000000000` = 0.01 ETH = 10 demo payments of 0.001 ETH.
Save the address as `VAULT_ADDRESS`. Verify on
https://sepolia.basescan.org/.

## 6. Wire the vault into the reactive contract

```bash
cast send $REACTIVE_ADDRESS "setVault(address)" $VAULT_ADDRESS \
  --rpc-url $LASNA_RPC --private-key $PRIVATE_KEY
```

## 7. Configure the payment plan (demo values)

```bash
# recipient = your own address for the demo; amount 0.001 ETH; interval 120s
cast send $VAULT_ADDRESS "configure(address,uint256,uint256)" \
  $RECIPIENT 1000000000000000 120 \
  --rpc-url $BASE_SEPOLIA_RPC --private-key $PRIVATE_KEY
```

## 8. Watch the first payment (~2–4 minutes)

- Lasna: find the `react()` transaction on
  https://lasna.reactscan.net/address/$REACTIVE_ADDRESS (look for the
  `CallbackRequest` event from the system contract).
- Base Sepolia: find the callback transaction delivering `release()` to the
  vault, and the `PaymentReleased` event, on
  https://sepolia.basescan.org/address/$VAULT_ADDRESS.
- Check the recipient balance increased by 0.001 ETH.

Record every address + transaction hash in `deployments/testnet.json`
(create the file, format below). These hashes are **required** for the
DoraHacks submission — entries without on-chain reactive transactions and
callbacks are not scored.

```json
{
  "reactive": "<PayDayReactive on Lasna>",
  "vault": "<PayDayVault on Base Sepolia>",
  "txs": {
    "deployReactive": "<hash>",
    "deployVault": "<hash>",
    "setVault": "<hash>",
    "configure": "<hash>",
    "react": "<hash on Lasna>",
    "callback": "<hash on Base Sepolia>"
  }
}
```

## 9. Keep it funded

- Reactive side: if the contract goes quiet, check debt and top up lREACT:
  `cast call 0x8888888888888888888888888888888888888888 "debt(address)" $REACTIVE_ADDRESS --rpc-url $LASNA_RPC`
- Vault side: check debt on the proxy:
  `cast call 0x476F44b11F5C942c58f4c8E3d0300E5710743585 "debt(address)" $VAULT_ADDRESS --rpc-url $BASE_SEPOLIA_RPC`
- Pause the clock when idle: `cast send $REACTIVE_ADDRESS "pauseCron()" ...`
  (Lasna); resume with `resumeCron()`.
- Reclaim leftovers any time: `cast send $VAULT_ADDRESS "withdraw(uint256)" <wei> ...`
  (Base Sepolia).

## Costs (testnet, worthless tokens)

| Item | Approx |
| --- | --- |
| Vault deploy + configure | < 0.002 Base Sepolia ETH |
| Vault funding (demo) | 0.01 Base Sepolia ETH (10 × 0.001 payments) |
| Reactive deploy + 1 lREACT funding | 1 lREACT (from 0.1 Sepolia ETH → 10 lREACT) |
| One Cron tick (react) | small lREACT, billed per tick |
| One callback delivery | small Base Sepolia ETH, billed to the vault |
