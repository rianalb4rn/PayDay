# DoraHacks submission checklist — PayDay (Reactive Omni Buildathon)

Track: **Set It and Forget It** · Solo · Deadline: **6 Dec 2026 03:00 WIB**
(Dec 5, 20:00 UTC). Submission page: DoraHacks → Reactive Omni Buildathon.

## Required by the organizers

- [ ] **Public GitHub repo** with a clear README (this repo; push
      `~/workspace/reactive-buildathon/` — user creates the repo, Muse cannot
      create repos).
- [ ] **Deployed contract addresses**: PayDayReactive (Lasna) + PayDayVault
      (Base Sepolia). Status: NOT DEPLOYED YET — see `docs/DEPLOY.md`.
- [ ] **Transaction hashes of the full loop** (origin event → callback):
      deploy txs, `react()` tx on Lasna showing `CallbackRequest`, callback
      tx on Base Sepolia showing `PaymentReleased`. Status: NOT YET — they
      only exist after the live deploy + first payment (~4 min after setup).
- [ ] **Demo video under 3 minutes** showing the loop running. Status: NOT
      YET — record after the live deploy (screen record Basescan + Reactscan
      + a terminal showing the recipient balance before/after).
- [ ] Short description of the problem and the solution (in README + the
      DoraHacks form).

## Scoring (1–5 each, equal weight)

- **Execution** — must show reactive transactions and callbacks on-chain.
  Entries without them are not scored further. → Covered by the tx hashes
  above; this is the critical item.
- **Integration** — the reactive contract does real work (Cron subscription
  + rate-limited callback requests; the vault enforces due-ness). ✓
- **Usefulness** — recurring payments anyone would leave running. ✓
- **Craft** — readable code, working demo, docs someone else could follow. ✓
  (README + DEPLOY.md + 18 tests.)

## Ground rules (organizer)

- Built during the event (Nov 5 – Dec 5). ✓ (built Dec 2.)
- Repo public and open-source by submit time.
- "Set It and Forget It" may use mainnet or Lasna — this build uses Lasna
  testnet + Base Sepolia, no mainnet funds anywhere.
- On Base Sepolia, timers use timestamps, not block counts. ✓
  (`nextDue` is a timestamp; the reactive side rate-limits on Lasna time.)
