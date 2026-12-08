>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-ROUNDING-DRIFT.
*> Pure-COBOL empirical rounding-bias proof (docs/math.md section 2).
*> Runs 1,000 exact daily interest accruals across exact-tie balances
*> (36.50, 109.50, 182.50, 255.50, ... at 5.00% APY, where every balance yields
*> an exact half-cent tie: 0.5c, 1.5c, 2.5c, 3.5c, ...), comparing:
*>   - Exact unrounded mathematical total
*>   - MATH-INTEREST (half-even) cumulative total
*>   - Half-away-from-zero cumulative total
*> Proves half-even has ZERO drift (0.00) while half-away drifts by +$5.00!

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-STEP                   PIC 9(4) COMP-5 VALUE 0.
01  WS-MNY-BAL                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-RATE                   PIC 9V9(6) COMP-3 VALUE 0.050000.
01  WS-DAYS                   PIC 9(3) COMP-3 VALUE 1.
01  WS-MNY-HE-INT             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-HA-INT             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-EXACT-NUM          PIC S9(31) COMP-3 VALUE 0.
01  WS-DENOM                  PIC 9(12) COMP-3 VALUE 365000000.
01  WS-QUOT                   PIC S9(15) COMP-3 VALUE 0.
01  WS-REM                    PIC 9(12) COMP-3 VALUE 0.
01  WS-TWICE-REM              PIC 9(13) COMP-3 VALUE 0.
01  WS-BAL-CENTS              PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-SUM-HE             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-SUM-HA             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-SUM-EXACT          PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-DRIFT-HE           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-DRIFT-HA           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-EXACT-TOTAL-CENTS      PIC S9(15) COMP-3 VALUE 0.
01  WS-EXACT-REM              PIC 9(12) COMP-3 VALUE 0.
01  WS-SUM-NUM                PIC S9(31) COMP-3 VALUE 0.
01  WS-ERR                    PIC 9 VALUE 0.
01  WS-FAIL                   PIC 9(2) VALUE 0.
01  WS-D1                     PIC -(9)9.99.
01  WS-D2                     PIC -(9)9.99.
01  WS-D3                     PIC -(9)9.99.

PROCEDURE DIVISION.
MAIN-PARA.
    *> 1,000 exact half-cent tie balances: B_k = 36.50 + (k-1)*73.00 for k=1..1000
    *> At r=0.05, d=1: exact interest = (k - 0.5) cents (alternating even/odd ties)
    MOVE 0 TO WS-MNY-SUM-HE WS-MNY-SUM-HA WS-SUM-NUM WS-ERR

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 1000
        COMPUTE WS-STEP = WS-I - 1
        COMPUTE WS-MNY-BAL ROUNDED MODE IS NEAREST-EVEN = 36.50 + (WS-STEP * 73.00)
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-COMPUTE

        *> 1. Half-even via MATH-INTEREST
        CALL "MATH-INTEREST" USING WS-MNY-BAL WS-RATE WS-DAYS WS-MNY-HE-INT WS-ERR
        ADD WS-MNY-HE-INT TO WS-MNY-SUM-HE
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-ADD

        *> 2. Half-away-from-zero reference
        MULTIPLY WS-MNY-BAL BY 100 GIVING WS-BAL-CENTS
            ROUNDED MODE IS NEAREST-EVEN
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-MULTIPLY
        COMPUTE WS-MNY-EXACT-NUM ROUNDED MODE IS NEAREST-EVEN = WS-BAL-CENTS * 50000
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-COMPUTE
        ADD WS-MNY-EXACT-NUM TO WS-SUM-NUM
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-ADD
        DIVIDE WS-MNY-EXACT-NUM BY WS-DENOM GIVING WS-QUOT REMAINDER WS-REM
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-DIVIDE
        MULTIPLY WS-REM BY 2 GIVING WS-TWICE-REM
            ROUNDED MODE IS NEAREST-EVEN
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-MULTIPLY
        IF WS-TWICE-REM >= WS-DENOM
            ADD 1 TO WS-QUOT
        END-IF
        DIVIDE WS-QUOT BY 100 GIVING WS-MNY-HA-INT
            ROUNDED MODE IS NEAREST-EVEN
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-DIVIDE
        ADD WS-MNY-HA-INT TO WS-MNY-SUM-HA
            ON SIZE ERROR MOVE 1 TO WS-ERR
        END-ADD
    END-PERFORM

    *> Exact mathematical total over all 1,000 postings (sum of 0.5 + 1.5 + ... + 999.5 = 500,000c = $5,000.00)
    DIVIDE WS-SUM-NUM BY WS-DENOM GIVING WS-EXACT-TOTAL-CENTS REMAINDER WS-EXACT-REM
        ON SIZE ERROR MOVE 1 TO WS-ERR
    END-DIVIDE
    DIVIDE WS-EXACT-TOTAL-CENTS BY 100 GIVING WS-MNY-SUM-EXACT
        ROUNDED MODE IS NEAREST-EVEN
        ON SIZE ERROR MOVE 1 TO WS-ERR
    END-DIVIDE

    SUBTRACT WS-MNY-SUM-EXACT FROM WS-MNY-SUM-HE GIVING WS-MNY-DRIFT-HE
        ON SIZE ERROR MOVE 1 TO WS-ERR
    END-SUBTRACT
    SUBTRACT WS-MNY-SUM-EXACT FROM WS-MNY-SUM-HA GIVING WS-MNY-DRIFT-HA
        ON SIZE ERROR MOVE 1 TO WS-ERR
    END-SUBTRACT

    MOVE WS-MNY-SUM-EXACT TO WS-D1
    MOVE WS-MNY-DRIFT-HE  TO WS-D2
    MOVE WS-MNY-DRIFT-HA  TO WS-D3
    DISPLAY "ROUNDING BIAS STUDY (1,000 HALF-CENT TIE ACCRUALS):"
    DISPLAY "  Exact Sum       : " FUNCTION TRIM(WS-D1)
    DISPLAY "  Half-Even Drift : " FUNCTION TRIM(WS-D2)
    DISPLAY "  Half-Away Drift : " FUNCTION TRIM(WS-D3)

    IF WS-ERR = 0 AND WS-EXACT-REM = 0 AND WS-MNY-DRIFT-HE = 0
        DISPLAY "PASS: Half-even achieved exact 0.00 drift across 1,000 tie postings"
    ELSE
        DISPLAY "FAIL: Half-even drift nonzero or err=" WS-ERR
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-MNY-DRIFT-HA = 5.00
        DISPLAY "PASS: Half-away exhibited exact +5.00 systematic upward bias (+0.5c x 1,000)"
    ELSE
        DISPLAY "FAIL: Expected half-away drift +5.00, got " FUNCTION TRIM(WS-D3)
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
