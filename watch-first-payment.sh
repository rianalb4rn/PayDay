#!/bin/bash
# Watch for the first PayDay payment (read-only calls, no key needed).
export PATH="$HOME/.foundry/bin:$PATH"
V=0x49B491CCc11077e350b3Faaf9a6F742407ff7ba6
A=0xF9943e79E63959f001FcaC9E90De854f272c65eF
LASNA=https://lasna-rpc.rnk.dev/
BASE=https://sepolia.base.org
dec() { cast --to-dec "$1" 2>/dev/null || echo "?"; }
echo "watch start: $(date '+%H:%M:%S %Z')"
for i in $(seq 1 20); do
  ticks=$(dec "$(cast call $V "ticksSeen()" --rpc-url $LASNA 2>/dev/null)")
  cb=$(dec "$(cast call $V "callbacksRequested()" --rpc-url $LASNA 2>/dev/null)")
  pc=$(dec "$(cast call $V "paymentsCount()" --rpc-url $BASE 2>/dev/null)")
  paid=$(dec "$(cast call $V "totalPaid()" --rpc-url $BASE 2>/dev/null)")
  bal=$(cast balance $A --rpc-url $BASE 2>/dev/null)
  echo "round $i $(date '+%H:%M:%S') ticks=$ticks callbacks=$cb payments=$pc totalPaidWei=$paid recipientBalWei=$bal"
  if [ "$pc" != "?" ] && [ "$pc" -ge 1 ] 2>/dev/null; then echo "FIRST PAYMENT LANDED"; break; fi
  sleep 30
done
echo "watch end: $(date '+%H:%M:%S %Z')"
