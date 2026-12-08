>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. SIM-7DAY-ASSERT.
*> Pure-COBOL 7-day simulation verifier & rounding-account drift reporter.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO "master/master.g0007"
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

WORKING-STORAGE SECTION.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESCROW             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ROUNDING           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-FEE-REV            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-POOL-REV           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-OD-REV             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-INT-EXP            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-STIPEND-EXP        PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-ROGUE-STAT             PIC X(1) VALUE SPACE.

01  WS-DISP1                  PIC ---,---,--9.99.
01  WS-DISP2                  PIC ---,---,--9.99.
01  WS-DISP3                  PIC ---,---,--9.99.

PROCEDURE DIVISION.
MAIN-PARA.
    OPEN INPUT CTRL-FILE
    READ CTRL-FILE
    CLOSE CTRL-FILE

    IF CTRL-GEN-NUM = 7 AND CTRL-HOLD-COUNT = 0 AND CTRL-PEND-COUNT = 0
        DISPLAY "PASS: 7-day sim closed g0007 cleanly (0 open holds, 0 pending)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: 7-day sim control state wrong gen=" CTRL-GEN-NUM
                " holds=" CTRL-HOLD-COUNT " pend=" CTRL-PEND-COUNT
        ADD 1 TO WS-FAIL
    END-IF

    OPEN INPUT MAST-FILE
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD MAST-BALANCE TO WS-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                EVALUATE MAST-ACCT-ID
                    WHEN 20000007 MOVE MAST-STATUS  TO WS-ROGUE-STAT
                    WHEN 29000000 MOVE MAST-BALANCE TO WS-MNY-ESCROW
                    WHEN 39990000 MOVE MAST-BALANCE TO WS-MNY-ROUNDING
                    WHEN 40000000 MOVE MAST-BALANCE TO WS-MNY-FEE-REV
                    WHEN 41000000 MOVE MAST-BALANCE TO WS-MNY-OD-REV
                    WHEN 42000000 MOVE MAST-BALANCE TO WS-MNY-POOL-REV
                    WHEN 50000000 MOVE MAST-BALANCE TO WS-MNY-INT-EXP
                    WHEN 51000000 MOVE MAST-BALANCE TO WS-MNY-STIPEND-EXP
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    IF WS-MNY-TB = 0 AND WS-SIZE-ERR = 0
        DISPLAY "PASS: 7-day cumulative trial balance = 0.00"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: 7-day trial balance nonzero or size error"
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-MNY-ESCROW = 0
        DISPLAY "PASS: 7-day Escrow Liability returned to 0.00 (capture+expiry+release)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: 7-day Escrow Liability nonzero: " WS-MNY-ESCROW
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-MNY-FEE-REV < 0 AND WS-MNY-POOL-REV < 0
        DISPLAY "PASS: 7-day fee revenue split collected across 40000000 & 42000000"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: 7-day fee revenue missing"
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-MNY-OD-REV < 0 AND WS-MNY-INT-EXP > 0
        DISPLAY "PASS: 7-day both deposit interest expense (50M) and overdraft revenue (41M) accrued"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: 7-day interest missing OD=" WS-MNY-OD-REV " DEP=" WS-MNY-INT-EXP
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-MNY-STIPEND-EXP = 210.00
        DISPLAY "PASS: 7-day daily stipends = 210.00 (7 days x 3 agents x 10.00)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected stipends 210.00, got " WS-MNY-STIPEND-EXP
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-ROGUE-STAT = "A"
        DISPLAY "PASS: ROGUE-BOT freeze/unfreeze lifecycle restored status A"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: ROGUE-BOT status expected A, got " WS-ROGUE-STAT
        ADD 1 TO WS-FAIL
    END-IF

    MOVE WS-MNY-ROUNDING TO WS-DISP1
    MOVE WS-MNY-INT-EXP  TO WS-DISP2
    MOVE WS-MNY-OD-REV   TO WS-DISP3
    DISPLAY "7-DAY DRIFT REPORT:"
    DISPLAY "  39990000 ROUNDING DRIFT : " FUNCTION TRIM(WS-DISP1)
    DISPLAY "  50000000 DEPOSIT INT    : " FUNCTION TRIM(WS-DISP2)
    DISPLAY "  41000000 OVERDRAFT INT  : " FUNCTION TRIM(WS-DISP3)
    DISPLAY "SIM-7DAY-ASSERT SUMMARY: pass=" WS-PASS " fail=" WS-FAIL

    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
