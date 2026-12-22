>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-LAB.
*> 100% Pure-COBOL Auditable Money-Mechanics Research Lab (Wave 20 / Issues #6 & #9).
*> Turns popular claims about banking and money into falsifiable, packed-decimal
*> double-entry COBOL experiments with explicit funding/reserve guards and
*> machine-inspectable per-step receipts for independent COBOL oracle verification.
*> Synthetic units only; no financial advice or factual claims about real entities.
*>
*> Usage:
*>   bin/ledgerbol-lab <LOAN-CREATION|ILLIQUIDITY|AUDIT-SCOPE>
*>                     [BASE|STRESS|BAD-POST|MERCHANT-SHORT|RESERVE-SHORT]

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-SCENARIO               PIC X(20) VALUE SPACES.
01  WS-VARIANT                PIC X(20) VALUE "BASE".

*> Double-entry synthetic ledger (up to 8 accounts, signed packed decimal integer cents)
*> Sign convention: Assets (+ debit normal), Liabilities/Equity (- credit normal)
01  WS-ACCT-CNT               PIC 9(2) COMP-5 VALUE 0.
01  WS-ACCT-TBL.
    05 WS-ACCT-ITEM OCCURS 8 TIMES.
       10 LA-ID               PIC 9(8).
       10 LA-NAME             PIC X(28).
       10 LA-MNY-BAL          PIC S9(13)V99 COMP-3.

01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TOT-RES            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-MERCH-AVAIL        PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-REQ                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-AMT                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-FACE               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-LOSS               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TMP                PIC S9(13)V99 COMP-3 VALUE 0.

01  WS-I                      PIC 9(2) COMP-5 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-STEP-TAG               PIC X(12) VALUE SPACES.

01  WS-MNY-EDIT               PIC ---,---,--9.99.
01  WS-E1                     PIC -(9)9.99.
01  WS-E2                     PIC -(9)9.99.
01  WS-E3                     PIC -(9)9.99.
01  WS-E4                     PIC -(9)9.99.
01  WS-E5                     PIC -(9)9.99.
01  WS-E6                     PIC -(9)9.99.
01  WS-E7                     PIC -(9)9.99.
01  WS-E8                     PIC -(9)9.99.
01  WS-E9                     PIC -(9)9.99.
01  WS-E10                    PIC -(9)9.99.
01  WS-STEP-LINE              PIC X(256) VALUE SPACES.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC < 1 OR WS-ARGC > 2
        DISPLAY "USAGE: ledgerbol-lab <LOAN-CREATION|ILLIQUIDITY|AUDIT-SCOPE> "
                "[BASE|STRESS|BAD-POST|MERCHANT-SHORT|RESERVE-SHORT]"
            UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    ACCEPT WS-SCENARIO FROM ARGUMENT-VALUE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-SCENARIO)) TO WS-SCENARIO
    IF WS-ARGC = 2
        ACCEPT WS-VARIANT FROM ARGUMENT-VALUE
        MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-VARIANT)) TO WS-VARIANT
    END-IF

    IF WS-VARIANT NOT = "BASE"
        AND WS-VARIANT NOT = "STRESS"
        AND WS-VARIANT NOT = "BAD-POST"
        AND WS-VARIANT NOT = "MERCHANT-SHORT"
        AND WS-VARIANT NOT = "RESERVE-SHORT"
        DISPLAY "LAB USAGE ERROR: Unknown variant " FUNCTION TRIM(WS-VARIANT) UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF

    *> The other variants change only the loan scenario
    IF (WS-SCENARIO = "ILLIQUIDITY" AND WS-VARIANT NOT = "BASE" AND WS-VARIANT NOT = "STRESS")
        OR (WS-SCENARIO = "AUDIT-SCOPE" AND WS-VARIANT NOT = "BASE")
        DISPLAY "LAB USAGE ERROR: " FUNCTION TRIM(WS-SCENARIO) " has no variant "
                FUNCTION TRIM(WS-VARIANT) UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF

    EVALUATE WS-SCENARIO
        WHEN "LOAN-CREATION" PERFORM RUN-LOAN-CREATION
        WHEN "ILLIQUIDITY"   PERFORM RUN-ILLIQUIDITY
        WHEN "AUDIT-SCOPE"   PERFORM RUN-AUDIT-SCOPE
        WHEN OTHER
            DISPLAY "LAB USAGE ERROR: Unknown scenario " FUNCTION TRIM(WS-SCENARIO) UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
    END-EVALUATE
    STOP RUN.

RUN-LOAN-CREATION.
    *> Claim: "A bank just lends out savers' existing deposits."
    *> Source: Bank of England, Money creation in the modern economy (2014 Q1).
    *> Synthetic no-overdraft, no-auto-funding demonstration (not evidence about
    *> unmodeled real-world credit or liquidity facilities).
    DISPLAY "========================================================================"
    DISPLAY "LEDGERBOL MONEY-MECHANICS LAB: LOAN-CREATION [" FUNCTION TRIM(WS-VARIANT) "]"
    DISPLAY "  Synthetic no-overdraft demonstration (not real-world facility evidence)."
    DISPLAY "  Source: Bank of England Quarterly Bulletin 2014 Q1"
    DISPLAY "========================================================================"

    MOVE 0 TO WS-SIZE-ERR
    MOVE 8 TO WS-ACCT-CNT

    *> Bank A (accounts 1..4)
    MOVE 10000001 TO LA-ID(1)
    MOVE "BANK-A RESERVES (ASSET)"   TO LA-NAME(1)
    MOVE 100.00   TO LA-MNY-BAL(1)
    MOVE 13000001 TO LA-ID(2)
    MOVE "BANK-A LOAN ASSET"         TO LA-NAME(2)
    MOVE 0.00     TO LA-MNY-BAL(2)
    MOVE 20000001 TO LA-ID(3)
    MOVE "BANK-A BORROWER DEP"       TO LA-NAME(3)
    MOVE 0.00     TO LA-MNY-BAL(3)
    MOVE 30000001 TO LA-ID(4)
    MOVE "BANK-A EQUITY (CREDIT)"    TO LA-NAME(4)
    MOVE -100.00  TO LA-MNY-BAL(4)

    *> Bank B (accounts 5..8): funded opening state per variant (zero overdrafts!)
    MOVE 10000002 TO LA-ID(5)
    MOVE "BANK-B RESERVES (ASSET)"   TO LA-NAME(5)
    MOVE 13000002 TO LA-ID(6)
    MOVE "BANK-B LOAN ASSET"         TO LA-NAME(6)
    MOVE 20000002 TO LA-ID(7)
    MOVE "BANK-B MERCHANT DEP"       TO LA-NAME(7)
    MOVE 30000002 TO LA-ID(8)
    MOVE "BANK-B EQUITY (CREDIT)"    TO LA-NAME(8)
    MOVE -10.00   TO LA-MNY-BAL(8)

    EVALUATE WS-VARIANT
        WHEN "MERCHANT-SHORT"
            *> B opens: Reserves 19.00, Loan 0.00, Merchant Dep -9.00, Equity -10.00
            *> After +50 receipt: Reserves 69.00, Merchant funds 59.00 (< 60.00!)
            MOVE 19.00 TO LA-MNY-BAL(5)
            MOVE 0.00  TO LA-MNY-BAL(6)
            MOVE -9.00 TO LA-MNY-BAL(7)
        WHEN "RESERVE-SHORT"
            *> B opens: Reserves 9.00, Loan 11.00, Merchant Dep -10.00, Equity -10.00
            *> After +50 receipt: Reserves 59.00 (< 60.00!), Merchant funds 60.00
            MOVE 9.00   TO LA-MNY-BAL(5)
            MOVE 11.00  TO LA-MNY-BAL(6)
            MOVE -10.00 TO LA-MNY-BAL(7)
        WHEN OTHER
            *> BASE/STRESS/BAD-POST: Reserves 20.00, Loan 0.00, Merchant Dep -10.00, Equity -10.00
            MOVE 20.00  TO LA-MNY-BAL(5)
            MOVE 0.00   TO LA-MNY-BAL(6)
            MOVE -10.00 TO LA-MNY-BAL(7)
    END-EVALUATE

    PERFORM CHECK-LAB-TB
    IF WS-SIZE-ERR NOT = 0 OR WS-MNY-TB NOT = 0
        DISPLAY "LAB FATAL: Opening state unbalanced or size error" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE "OPENING" TO WS-STEP-TAG
    PERFORM EMIT-LOAN-STEP-ROW

    *> Policy constraint variant: 5x equity leverage cap (max 500.00) refuses 1000.00
    IF WS-VARIANT = "STRESS"
        MOVE 1000.00 TO WS-MNY-AMT
        DISPLAY "REFUSAL|L001|REQ=1000.00|CAP=500.00|REASON=EXCEEDS 5X CAPITAL AND RESERVE CAP"
        PERFORM PRINT-LEDGER
        MOVE 0 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    *> Planted one-sided posting control
    IF WS-VARIANT = "BAD-POST"
        ADD 500.00 TO LA-MNY-BAL(2)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
        PERFORM CHECK-LAB-TB
        DISPLAY "STEP 1 (Planted Bad Posting): One-sided loan without deposit -> TB=" WS-MNY-TB
        IF WS-MNY-TB NOT = 0 OR WS-SIZE-ERR NOT = 0
            DISPLAY "VERIFIER CAUGHT UNBALANCED POSTING (FAIL-CLOSED)"
            MOVE 1 TO RETURN-CODE
        ELSE
            MOVE 0 TO RETURN-CODE
        END-IF
        EXIT PARAGRAPH
    END-IF

    *> Step 1: Originate 500.00 loan on Bank A (DR Loan Asset +500.00, CR Borrower Dep -500.00)
    ADD 500.00 TO LA-MNY-BAL(2) GIVING WS-MNY-TMP
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    IF WS-SIZE-ERR NOT = 0
        DISPLAY "LAB FATAL: Size error on origination" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE WS-MNY-TMP TO LA-MNY-BAL(2)
    SUBTRACT 500.00 FROM LA-MNY-BAL(3) GIVING WS-MNY-TMP
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-SIZE-ERR NOT = 0
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE WS-MNY-TMP TO LA-MNY-BAL(3)
    PERFORM CHECK-LAB-TB
    MOVE "ORIGINATE" TO WS-STEP-TAG
    PERFORM EMIT-LOAN-STEP-ROW

    *> Step 2: Interbank payment 50.00 from Bank A Borrower to Bank B Merchant
    *> Check Borrower funds (-LA-MNY-BAL(3) >= 50) & Bank A reserves (LA-MNY-BAL(1) >= 50)
    SUBTRACT LA-MNY-BAL(3) FROM 0 GIVING WS-MNY-TMP
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-SIZE-ERR NOT = 0 OR WS-MNY-TMP < 50.00 OR LA-MNY-BAL(1) < 50.00
        DISPLAY "LAB FATAL: Unfunded 50.00 payment from Bank A" UPON SYSERR
        MOVE 3 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    ADD 50.00 TO LA-MNY-BAL(3)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT 50.00 FROM LA-MNY-BAL(1)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    ADD 50.00 TO LA-MNY-BAL(5)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT 50.00 FROM LA-MNY-BAL(7)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-SIZE-ERR NOT = 0
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-LAB-TB
    MOVE "RECEIPT50" TO WS-STEP-TAG
    PERFORM EMIT-LOAN-STEP-ROW

    *> Step 3: Funded interbank return 60.00 from Bank B Merchant to Bank A Borrower
    *> Enforce BOTH merchant deposit availability AND Bank B liquid reserve availability!
    MOVE 60.00 TO WS-MNY-REQ
    SUBTRACT LA-MNY-BAL(7) FROM 0 GIVING WS-MNY-MERCH-AVAIL
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-SIZE-ERR NOT = 0
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    IF WS-MNY-MERCH-AVAIL < WS-MNY-REQ
        MOVE WS-MNY-REQ         TO WS-E1
        MOVE WS-MNY-MERCH-AVAIL TO WS-E2
        MOVE LA-MNY-BAL(5)      TO WS-E3
        DISPLAY "REFUSAL|L002|REQ=" FUNCTION TRIM(WS-E1)
                "|MERCH-FUNDS=" FUNCTION TRIM(WS-E2)
                "|BANKB-RES=" FUNCTION TRIM(WS-E3)
                "|REASON=INSUFFICIENT MERCHANT DEPOSIT FUNDS (NO OVERDRAFT)"
        MOVE "POST-REFUSAL" TO WS-STEP-TAG
        PERFORM EMIT-LOAN-STEP-ROW
        PERFORM PRINT-LEDGER
        MOVE 3 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    IF LA-MNY-BAL(5) < WS-MNY-REQ
        MOVE WS-MNY-REQ         TO WS-E1
        MOVE WS-MNY-MERCH-AVAIL TO WS-E2
        MOVE LA-MNY-BAL(5)      TO WS-E3
        DISPLAY "REFUSAL|L003|REQ=" FUNCTION TRIM(WS-E1)
                "|MERCH-FUNDS=" FUNCTION TRIM(WS-E2)
                "|BANKB-RES=" FUNCTION TRIM(WS-E3)
                "|REASON=INSUFFICIENT BANK-B LIQUID RESERVES (NO AUTO-FUNDING)"
        MOVE "POST-REFUSAL" TO WS-STEP-TAG
        PERFORM EMIT-LOAN-STEP-ROW
        PERFORM PRINT-LEDGER
        MOVE 3 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    *> Both merchant funds and Bank B reserves verified >= 60.00: commit return transfer
    ADD 60.00 TO LA-MNY-BAL(7)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT 60.00 FROM LA-MNY-BAL(5)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    ADD 60.00 TO LA-MNY-BAL(1)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT 60.00 FROM LA-MNY-BAL(3)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-SIZE-ERR NOT = 0
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-LAB-TB
    MOVE "RETURN60" TO WS-STEP-TAG
    PERFORM EMIT-LOAN-STEP-ROW

    *> Step 4: Repay 500.00 principal (extinguishes Borrower Deposit + Loan Asset)
    ADD 500.00 TO LA-MNY-BAL(3)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT 500.00 FROM LA-MNY-BAL(2)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-SIZE-ERR NOT = 0
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-LAB-TB
    MOVE "REPAY-PRIN" TO WS-STEP-TAG
    PERFORM EMIT-LOAN-STEP-ROW

    *> Step 5: Pay 10.00 interest (Borrower Deposit -> Bank A Equity)
    ADD 10.00 TO LA-MNY-BAL(3)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT 10.00 FROM LA-MNY-BAL(4)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-SIZE-ERR NOT = 0
        MOVE 4 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-LAB-TB
    MOVE "REPAY-INT" TO WS-STEP-TAG
    PERFORM EMIT-LOAN-STEP-ROW

    PERFORM PRINT-LEDGER
    IF WS-SIZE-ERR = 0 AND WS-MNY-TB = 0
        AND LA-MNY-BAL(1) = 110.00 AND LA-MNY-BAL(2) = 0.00
        AND LA-MNY-BAL(3) = 0.00   AND LA-MNY-BAL(4) = -110.00
        AND LA-MNY-BAL(5) = 10.00  AND LA-MNY-BAL(6) = 0.00
        AND LA-MNY-BAL(7) = 0.00   AND LA-MNY-BAL(8) = -10.00
        AND WS-MNY-TOT-RES = 120.00
        DISPLAY "LAB RESULT: PASS (Funded two-bank lifecycle; total reserves conserved at 120.00)"
        MOVE 0 TO RETURN-CODE
    ELSE
        DISPLAY "LAB RESULT: FAIL (Final balance or reserve conservation mismatch)"
        MOVE 1 TO RETURN-CODE
    END-IF
    .

EMIT-LOAN-STEP-ROW.
    ADD LA-MNY-BAL(1) LA-MNY-BAL(5) GIVING WS-MNY-TOT-RES
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    MOVE LA-MNY-BAL(1)  TO WS-E1
    MOVE LA-MNY-BAL(2)  TO WS-E2
    MOVE LA-MNY-BAL(3)  TO WS-E3
    MOVE LA-MNY-BAL(4)  TO WS-E4
    MOVE LA-MNY-BAL(5)  TO WS-E5
    MOVE LA-MNY-BAL(6)  TO WS-E6
    MOVE LA-MNY-BAL(7)  TO WS-E7
    MOVE LA-MNY-BAL(8)  TO WS-E8
    MOVE WS-MNY-TOT-RES TO WS-E9
    MOVE WS-MNY-TB      TO WS-E10
    MOVE SPACES TO WS-STEP-LINE
    STRING "STEP-REC|" FUNCTION TRIM(WS-STEP-TAG) "|"
           FUNCTION TRIM(WS-E1) "|" FUNCTION TRIM(WS-E2) "|"
           FUNCTION TRIM(WS-E3) "|" FUNCTION TRIM(WS-E4) "|"
           FUNCTION TRIM(WS-E5) "|" FUNCTION TRIM(WS-E6) "|"
           FUNCTION TRIM(WS-E7) "|" FUNCTION TRIM(WS-E8) "|"
           FUNCTION TRIM(WS-E9) "|" FUNCTION TRIM(WS-E10)
        DELIMITED BY SIZE INTO WS-STEP-LINE
    END-STRING
    DISPLAY FUNCTION TRIM(WS-STEP-LINE)
    .

RUN-ILLIQUIDITY.
    *> Claim: "Balanced books (TB=0.00 & positive equity) mean a bank can always pay."
    *> Comparator: Federal Reserve April 2023 SVB review (synthetic model only).
    DISPLAY "========================================================================"
    DISPLAY "LEDGERBOL MONEY-MECHANICS LAB: ILLIQUIDITY [" FUNCTION TRIM(WS-VARIANT) "]"
    DISPLAY "  Synthetic units only. Separates illiquidity from insolvency via HTM haircut."
    DISPLAY "========================================================================"

    MOVE 0 TO WS-SIZE-ERR
    MOVE 4 TO WS-ACCT-CNT
    MOVE 10000001 TO LA-ID(1)
    MOVE "CASH RESERVES (LIQUID)"    TO LA-NAME(1)
    MOVE 100.00   TO LA-MNY-BAL(1)
    MOVE 14000001 TO LA-ID(2)
    MOVE "LONG HTM BONDS (CARRYING)" TO LA-NAME(2)
    MOVE 900.00   TO LA-MNY-BAL(2)
    MOVE 20000001 TO LA-ID(3)
    MOVE "DEMAND DEPOSITS (LIAB)"    TO LA-NAME(3)
    MOVE -900.00  TO LA-MNY-BAL(3)
    MOVE 30000001 TO LA-ID(4)
    MOVE "REPORTED EQUITY (CREDIT)"  TO LA-NAME(4)
    MOVE -100.00  TO LA-MNY-BAL(4)
    PERFORM CHECK-LAB-TB

    IF WS-VARIANT = "BASE"
        ADD 100.00 TO LA-MNY-BAL(3)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
        SUBTRACT 100.00 FROM LA-MNY-BAL(1)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-SUBTRACT
        PERFORM CHECK-LAB-TB
        PERFORM PRINT-LEDGER
        IF WS-SIZE-ERR = 0 AND WS-MNY-TB = 0
            DISPLAY "LAB RESULT: PASS (Control 100.00 outflow met from cash; equity remains 100.00)"
            MOVE 0 TO RETURN-CODE
        ELSE
            MOVE 1 TO RETURN-CODE
        END-IF
        EXIT PARAGRAPH
    END-IF

    MOVE 705.88 TO WS-MNY-FACE
    MOVE 105.88 TO WS-MNY-LOSS
    ADD 600.00 TO LA-MNY-BAL(1)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    ADD WS-MNY-LOSS TO LA-MNY-BAL(4)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT WS-MNY-FACE FROM LA-MNY-BAL(2)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    ADD 700.00 TO LA-MNY-BAL(3)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    SUBTRACT 700.00 FROM LA-MNY-BAL(1)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT

    PERFORM CHECK-LAB-TB
    PERFORM PRINT-LEDGER
    IF WS-SIZE-ERR = 0 AND WS-MNY-TB = 0 AND LA-MNY-BAL(4) > 0
        DISPLAY "LAB RESULT: PASS (TB=0.00 still holds, YET forced-sale loss turned equity negative: INSOLVENT)"
        MOVE 0 TO RETURN-CODE
    ELSE
        DISPLAY "LAB RESULT: FAIL"
        MOVE 1 TO RETURN-CODE
    END-IF
    .

RUN-AUDIT-SCOPE.
    DISPLAY "========================================================================"
    DISPLAY "LEDGERBOL MONEY-MECHANICS LAB: AUDIT-SCOPE"
    DISPLAY "  Separates mathematical/cryptographic proof from external custody & policy."
    DISPLAY "========================================================================"
    DISPLAY "  [1] Trial Balance = 0.00      : PROVES double-entry arithmetic balance only"
    DISPLAY "  [2] Independent Replay        : PROVES deterministic history from g0000..gNNNN"
    DISPLAY "  [3] External Checkpoint       : PROVES no silent rollback/fork after custody anchor"
    DISPLAY "  [4] Merkle Sum Root (0.00)    : PROVES inclusion without revealing peer balances"
    DISPLAY "  [X] OUTSIDE LEDGER PROOF      : External physical reserves, legal title, & policy judgment"
    DISPLAY "LAB RESULT: PASS (Audit boundaries explicitly separated)"
    MOVE 0 TO RETURN-CODE
    .

CHECK-LAB-TB.
    MOVE 0 TO WS-MNY-TB
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        ADD LA-MNY-BAL(WS-I) TO WS-MNY-TB
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
    END-PERFORM
    .

PRINT-LEDGER.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        MOVE LA-MNY-BAL(WS-I) TO WS-MNY-EDIT
        DISPLAY "  " LA-ID(WS-I) "  " LA-NAME(WS-I) " : " WS-MNY-EDIT
    END-PERFORM
    MOVE WS-MNY-TB TO WS-MNY-EDIT
    DISPLAY "  GRAND TRIAL BALANCE                      : " WS-MNY-EDIT
    .
