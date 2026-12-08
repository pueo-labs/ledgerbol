>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. MATH-INTEREST.
*> Exact integer quotient-and-remainder daily interest (actual/365).
*> Eliminates double rounding and uses half-even tie-breaking on both
*> positive and negative balances (see docs/math.md section 3).

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-BAL-CENTS              PIC S9(15) COMP-3 VALUE 0.
01  WS-ABS-BAL-CENTS          PIC 9(15) COMP-3 VALUE 0.
01  WS-RATE-MICRO             PIC 9(7) COMP-3 VALUE 0.
01  WS-NUM-CENTS              PIC S9(31) COMP-3 VALUE 0.
01  WS-DENOM                  PIC 9(12) COMP-3 VALUE 365000000.
01  WS-QUOT-CENTS             PIC S9(15) COMP-3 VALUE 0.
01  WS-REM-CENTS              PIC 9(12) COMP-3 VALUE 0.
01  WS-TWICE-REM-CENTS        PIC 9(13) COMP-3 VALUE 0.
01  WS-PAR-Q                  PIC 9(15) COMP-3 VALUE 0.
01  WS-PAR-R                  PIC 9(1) COMP-3 VALUE 0.
01  WS-NEG-FLAG               PIC 9 VALUE 0.

LINKAGE SECTION.
01  LK-MNY-BAL                PIC S9(13)V99 COMP-3.
01  LK-ANNUAL-RATE            PIC 9V9(6) COMP-3.
01  LK-DAYS                   PIC 9(3) COMP-3.
01  LK-MNY-INTEREST           PIC S9(13)V99 COMP-3.
01  LK-ERR-FLAG               PIC 9.

PROCEDURE DIVISION USING LK-MNY-BAL LK-ANNUAL-RATE LK-DAYS
                         LK-MNY-INTEREST LK-ERR-FLAG.
MAIN-PARA.
    MOVE 0 TO LK-ERR-FLAG
    MOVE 0 TO LK-MNY-INTEREST

    IF LK-MNY-BAL = 0 OR LK-ANNUAL-RATE = 0 OR LK-DAYS = 0
        GOBACK
    END-IF

    MULTIPLY LK-MNY-BAL BY 100 GIVING WS-BAL-CENTS
        ROUNDED MODE IS NEAREST-EVEN
        ON SIZE ERROR
            MOVE 1 TO LK-ERR-FLAG
            GOBACK
    END-MULTIPLY

    MULTIPLY LK-ANNUAL-RATE BY 1000000 GIVING WS-RATE-MICRO
        ROUNDED MODE IS NEAREST-EVEN
        ON SIZE ERROR
            MOVE 1 TO LK-ERR-FLAG
            GOBACK
    END-MULTIPLY

    IF WS-BAL-CENTS < 0
        MOVE 1 TO WS-NEG-FLAG
        SUBTRACT WS-BAL-CENTS FROM 0 GIVING WS-ABS-BAL-CENTS
            ON SIZE ERROR
                MOVE 1 TO LK-ERR-FLAG
                GOBACK
        END-SUBTRACT
    ELSE
        MOVE 0 TO WS-NEG-FLAG
        MOVE WS-BAL-CENTS TO WS-ABS-BAL-CENTS
    END-IF

    COMPUTE WS-NUM-CENTS ROUNDED MODE IS NEAREST-EVEN =
        WS-ABS-BAL-CENTS * WS-RATE-MICRO * LK-DAYS
        ON SIZE ERROR
            MOVE 1 TO LK-ERR-FLAG
            GOBACK
    END-COMPUTE

    DIVIDE WS-NUM-CENTS BY WS-DENOM
        GIVING WS-QUOT-CENTS REMAINDER WS-REM-CENTS
        ON SIZE ERROR
            MOVE 1 TO LK-ERR-FLAG
            GOBACK
    END-DIVIDE

    MULTIPLY WS-REM-CENTS BY 2 GIVING WS-TWICE-REM-CENTS
        ROUNDED MODE IS NEAREST-EVEN
        ON SIZE ERROR
            MOVE 1 TO LK-ERR-FLAG
            GOBACK
    END-MULTIPLY

    EVALUATE TRUE
        WHEN WS-TWICE-REM-CENTS > WS-DENOM
            ADD 1 TO WS-QUOT-CENTS
                ON SIZE ERROR
                    MOVE 1 TO LK-ERR-FLAG
                    GOBACK
            END-ADD
        WHEN WS-TWICE-REM-CENTS = WS-DENOM
            DIVIDE WS-QUOT-CENTS BY 2 GIVING WS-PAR-Q REMAINDER WS-PAR-R
                ON SIZE ERROR
                    MOVE 1 TO LK-ERR-FLAG
                    GOBACK
            END-DIVIDE
            IF WS-PAR-R NOT = 0
                ADD 1 TO WS-QUOT-CENTS
                    ON SIZE ERROR
                        MOVE 1 TO LK-ERR-FLAG
                        GOBACK
                END-ADD
            END-IF
    END-EVALUATE

    *> Restore sign only when nonzero (prevents negative zero x'0D')
    IF WS-NEG-FLAG = 1 AND WS-QUOT-CENTS > 0
        SUBTRACT WS-QUOT-CENTS FROM 0 GIVING WS-QUOT-CENTS
            ON SIZE ERROR
                MOVE 1 TO LK-ERR-FLAG
                GOBACK
        END-SUBTRACT
    END-IF

    DIVIDE WS-QUOT-CENTS BY 100 GIVING LK-MNY-INTEREST
        ROUNDED MODE IS NEAREST-EVEN
        ON SIZE ERROR
            MOVE 1 TO LK-ERR-FLAG
            GOBACK
    END-DIVIDE

    GOBACK.
