# Auditable COBOL Money-Mechanics Lab (Claim Cards)

This lab (`bin/ledgerbol-lab`, 100% pure ISO COBOL) turns popular claims about money and banking into falsifiable, packed-decimal double-entry experiments. Synthetic units only; no financial advice, no factual allegations about real institutions, and no real rails. See [DISCLAIMER.md](../DISCLAIMER.md).

## Claim Card 1: "A bank just lends out savers' deposits."
- **Primary Source:** Bank of England, *Money creation in the modern economy* (Quarterly Bulletin 2014 Q1).
- **Synthetic Assumptions (no-overdraft, no-auto-funding demonstration):** Two synthetic banks (`BANK-A`, `BANK-B`) with explicit Reserves (Asset), Loan Asset, Demand Deposit (Liability), and Equity. `BASE` opens `BANK-A` with `100.00` Reserves / `-100.00` Equity and `BANK-B` with `20.00` Reserves / `-10.00` Merchant Deposit / `-10.00` Equity (total system reserves `120.00`). `BASE` is a synthetic demonstration of funded double-entry mechanics, not evidence about the availability of unmodeled real-world credit or liquidity facilities.
- **Run:**
  - `./bin/ledgerbol-lab LOAN-CREATION BASE` (proves loan origination simultaneously creates `+500.00` Loan Asset & `-500.00` Deposit Liability, `50.00` payment moves reserves `A -> B`, funded `60.00` return moves reserves `B -> A` leaving `B` at `10.00` Reserves / `0.00` Merchant Deposit / `-10.00` Equity, principal repayment extinguishes loan + deposit, `10.00` interest accrues to `A` equity, and total reserves stay exactly `120.00` across every step).
  - `./bin/ledgerbol-lab LOAN-CREATION MERCHANT-SHORT` (`B` opens `19.00` Reserves / `-9.00` Merchant Deposit / `-10.00` Equity -> `59.00` merchant funds vs `69.00` reserves -> refused `[L002]` with zero mutation to either bank).
  - `./bin/ledgerbol-lab LOAN-CREATION RESERVE-SHORT` (`B` opens `9.00` Reserves / `11.00` Loan Asset / `-10.00` Merchant Deposit / `-10.00` Equity -> `60.00` merchant funds vs `59.00` reserves -> refused `[L003]` with zero mutation to either bank).
  - `./bin/ledgerbol-lab LOAN-CREATION STRESS` (proves credit creation is bounded by 5x capital/liquidity constraints -> refused `[L001]`).
  - `./bin/ledgerbol-lab LOAN-CREATION BAD-POST` (planted one-sided loan -> verifier catches `TB != 0.00`, `rc=1`).
- **Independent Oracle:** `test/test-lab-oracle.cob` verifies every step row (`OPENING`, `ORIGINATE`, `RECEIPT50`, `RETURN60`, `REPAY-PRIN`, `REPAY-INT`), total reserve conservation, and distinct refusal receipts to the exact cent.
- **Outside the model:** Central-bank monetary transmission, interbank overnight lending / discount-window facilities, borrower credit default dynamics, statutory reserve/LCR regulation.

## Claim Card 2: "Balanced books mean the bank can always pay."
- **Historical Comparator:** Federal Reserve, *Review of the Federal Reserve's Supervision and Regulation of Silicon Valley Bank* (April 2023), conceptual comparator only, not a recreation of SVB.
- **Assumptions:** Opening balance sheet is 100% balanced (`TB = 0.00`, `+100.00` Cash, `+900.00` HTM Long Bonds, `-900.00` Deposits, `-100.00` Equity); forced liquidation of HTM bonds incurs a 15% market duration haircut.
- **Run:**
  - `./bin/ledgerbol-lab ILLIQUIDITY BASE` (`100.00` withdrawal met from liquid cash; equity stays `100.00`).
  - `./bin/ledgerbol-lab ILLIQUIDITY STRESS` (`700.00` run forces `705.88` face bond liquidation at `15%` haircut -> `105.88` realized loss turns equity negative `-5.88`, proving **illiquidity can trigger insolvency while `TB = 0.00` still holds**).
- **Outside the model:** Deposit insurance, central bank discount window / BTFP liquidity facilities, uninsured deposit behavioral cascades.

## Claim Card 3: "Audit means one thing."
- **Primary Source:** Federal Reserve published audited annual financial statements (structural distinction between financial-statement audits and policy evaluation).
- **Run:** `./bin/ledgerbol-lab AUDIT-SCOPE`
- **What it proves:** Separates internal arithmetic balance (`TB = 0.00`), independent replay, external checkpoint custody, and Merkle inclusion from claims *outside* mathematical audit scope (physical reserve custody, legal title, and policy wisdom).
