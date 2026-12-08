# Auditable COBOL Money-Mechanics Lab (Claim Cards)

This lab (`bin/ledgerbol-lab`, 100% pure ISO COBOL) turns popular claims about money and banking into falsifiable, packed-decimal double-entry experiments. Synthetic units only; no financial advice, no factual allegations about real institutions, and no real rails. See [DISCLAIMER.md](../DISCLAIMER.md).

## Claim Card 1: "A bank just lends out savers' deposits."
- **Primary Source:** Bank of England, *Money creation in the modern economy* (Quarterly Bulletin 2014 Q1).
- **Assumptions:** Two synthetic banks (`BANK-A`, `BANK-B`) with Reserves (Asset), Loan Asset, Demand Deposit (Liability), and Equity; explicit 5x equity capital/liquidity lending cap.
- **Run:**
  - `./bin/ledgerbol-lab LOAN-CREATION BASE` (proves loan origination simultaneously creates Loan Asset `+500.00` and Deposit Liability `-500.00`, interbank payment drains Reserves, principal repayment extinguishes both loan and deposit, and `10.00` interest accrues to equity).
  - `./bin/ledgerbol-lab LOAN-CREATION STRESS` (proves credit creation is bounded by capital/liquidity constraints -> refused `[L001]`).
  - `./bin/ledgerbol-lab LOAN-CREATION BAD-POST` (planted one-sided loan -> verifier catches `TB != 0.00`, `rc=1`).
- **Outside the model:** Central-bank monetary transmission, borrower credit default dynamics, statutory reserve/LCR regulation.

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
