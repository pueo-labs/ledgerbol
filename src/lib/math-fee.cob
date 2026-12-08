>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. MATH-FEE.
*> Exact flat + basis-point fee calculation with single integer
*> quotient-and-remainder half-even rounding and [min, max] clamping
*> (see docs/math.md section 4.1).

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-AMT-CENTS              PIC S9(15) COMP-3 VALUE 0.
01  WS-ABS-AMT-CENTS          PIC 9(15) COMP-3 VALUE 0.
01  WS-NUM-CENTS              PIC S9(31) COMP-3 VALUE 0.
01  WS-DENOM                  PIC 9(5) COMP-3 VALUE 10000.
01  WS-VAR-CENTS              PIC 9(15) COMP-3 VALUE 0.
01  WS-REM-CENTS              PIC 9(5) COMP-3 VALUE 0.
01  WS-TWICE-REM-CENTS        PIC 9(6) COMP-3 VALUE 0.
01  WS-PAR-Q                  PIC 9(15) COMP-3 VALUE 0.
01  WS-PAR-R                  PIC 9(1) COMP-3 VALUE 0.
01  WS-MNY-VAR-FEE            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TOTAL-FEE          PIC S9(13)V99 COMP-3 VALUE 0.

LINKAGE SECTION.
01  LK-MNY-AMOUNT             PIC S9(13)V99 COMP-3.
01  LK-MNY-FLAT-FEE           PIC S9(13)V99 COMP-3.
01  LK-BPS-RATE               PIC 9(4) COMP-3.
01  LK-MNY-MIN-FEE            PIC S9(13)V99 COMP-3.
01  LK-MNY-MAX-FEE            PIC S9(13)V99 COMP-3.
01  LK-MNY-OUT-FEE            PIC S9(13)V99 COMP-3.
01  LK-ERR-FLAG               PIC 9.

PROCEDURE DIVISION USING LK-MNY-AMOUNT LK-MNY-FLAT-FEE LK-BPS-RATE
                         LK-MNY-MIN-FEE LK-MNY-MAX-FEE
                         LK-MNY-OUT-FEE LK-ERR-FLAG.
MAIN-PARA.
    MOVE 0 TO LK-ERR-FLAG
    MOVE 0 TO LK-MNY-OUT-FEE
    MOVE 0 TO WS-MNY-VAR-FEE

    IF LK-MNY-AMOUNT = 0
        GOBACK
    END-IF

    IF LK-BPS-RATE > 0
        MULTIPLY LK-MNY-AMOUNT BY 100 GIVING WS-AMT-CENTS
            ROUNDED MODE IS NEAREST-EVEN
            ON SIZE ERROR
                MOVE 1 TO LK-ERR-FLAG
                GOBACK
        END-MULTIPLY

        IF WS-AMT-CENTS < 0
            SUBTRACT WS-AMT-CENTS FROM 0 GIVING WS-ABS-AMT-CENTS
                ON SIZE ERROR
                    MOVE 1 TO LK-ERR-FLAG
                    GOBACK
            END-SUBTRACT
        ELSE
            MOVE WS-AMT-CENTS TO WS-ABS-AMT-CENTS
        END-IF

        COMPUTE WS-NUM-CENTS ROUNDED MODE IS NEAREST-EVEN =
            WS-ABS-AMT-CENTS * LK-BPS-RATE
            ON SIZE ERROR
                MOVE 1 TO LK-ERR-FLAG
                GOBACK
        END-COMPUTE

        DIVIDE WS-NUM-CENTS BY WS-DENOM
            GIVING WS-VAR-CENTS REMAINDER WS-REM-CENTS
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
                ADD 1 TO WS-VAR-CENTS
                    ON SIZE ERROR
                        MOVE 1 TO LK-ERR-FLAG
                        GOBACK
                END-ADD
            WHEN WS-TWICE-REM-CENTS = WS-DENOM
                DIVIDE WS-VAR-CENTS BY 2 GIVING WS-PAR-Q REMAINDER WS-PAR-R
                    ON SIZE ERROR
                        MOVE 1 TO LK-ERR-FLAG
                        GOBACK
                END-DIVIDE
                IF WS-PAR-R NOT = 0
                    ADD 1 TO WS-VAR-CENTS
                        ON SIZE ERROR
                            MOVE 1 TO LK-ERR-FLAG
                            GOBACK
                    END-ADD
                END-IF
        END-EVALUATE

        DIVIDE WS-VAR-CENTS BY 100 GIVING WS-MNY-VAR-FEE
            ROUNDED MODE IS NEAREST-EVEN
            ON SIZE ERROR
                MOVE 1 TO LK-ERR-FLAG
                GOBACK
        END-DIVIDE
    END-IF

    ADD LK-MNY-FLAT-FEE WS-MNY-VAR-FEE GIVING WS-MNY-TOTAL-FEE
        ON SIZE ERROR
            MOVE 1 TO LK-ERR-FLAG
            GOBACK
    END-ADD

    IF LK-MNY-MIN-FEE > 0 AND WS-MNY-TOTAL-FEE < LK-MNY-MIN-FEE
        MOVE LK-MNY-MIN-FEE TO WS-MNY-TOTAL-FEE
    END-IF
    IF LK-MNY-MAX-FEE > 0 AND WS-MNY-TOTAL-FEE > LK-MNY-MAX-FEE
        MOVE LK-MNY-MAX-FEE TO WS-MNY-TOTAL-FEE
    END-IF

    MOVE WS-MNY-TOTAL-FEE TO LK-MNY-OUT-FEE
    GOBACK.
