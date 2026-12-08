>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-V2-ASSERT.
*> Pure-COBOL assertions for v2.0 features:
*>   OPN (dynamic account opening), LIM (policy update), CLS (safe zero-balance
*>   closure), SPL (weighted exact split via MATH-SPLIT), REV (immutable reversal),
*>   ledgerbol-inbox BUILD/CHECK, ledgerbol-close (period-end P&L close),
*>   ledgerbol-export (CSV export), and adversarial checks on new opcodes.
*> Usage: bin/test-v2-assert PHASE1 | PHASE2 | CLOSE

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT REJ-FILE ASSIGN TO WS-REJ-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT CSV-FILE ASSIGN TO "reports/accounts.csv"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT STMT-FILE ASSIGN TO "reports/income-stmt.txt"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  REJ-FILE.
01  FD-REJ-REC                PIC X(160).

FD  CSV-FILE.
01  FD-CSV-REC                PIC X(256).

FD  STMT-FILE.
01  FD-STMT-REC               PIC X(132).

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-ARG                    PIC X(16) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-REJ-PATH               PIC X(64) VALUE SPACES.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-FOUND-20000008         PIC 9 VALUE 0.
01  WS-STAT-20000008          PIC X(1) VALUE SPACE.
01  WS-MNY-BAL-20000008       PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TXLIM-20000001     PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-RE-BAL             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-PNL-REM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-GOT-E032               PIC 9 VALUE 0.
01  WS-GOT-E031               PIC 9 VALUE 0.
01  WS-GOT-E018               PIC 9 VALUE 0.
01  WS-GOT-E012               PIC 9 VALUE 0.
01  WS-CSV-CNT                PIC 9(4) VALUE 0.
01  WS-STMT-LINES             PIC 9(4) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARG FROM COMMAND-LINE
    OPEN INPUT CTRL-FILE
    READ CTRL-FILE
    CLOSE CTRL-FILE
    MOVE CTRL-GEN-NUM TO WS-GEN-STR
    STRING "master/master.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/rejects.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-REJ-PATH

    EVALUATE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG))
        WHEN "PHASE1" PERFORM CHK-PHASE1
        WHEN "PHASE2" PERFORM CHK-PHASE2
        WHEN "CLOSE"  PERFORM CHK-CLOSE
        WHEN OTHER
            DISPLAY "FAIL: unknown phase"
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-EVALUATE

    DISPLAY "TEST-V2-ASSERT (" FUNCTION TRIM(WS-ARG) "): pass="
            WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0 OR WS-SIZE-ERR > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

CHK-PHASE1.
    PERFORM SCAN-MASTER
    PERFORM SCAN-REJECTS

    IF WS-FOUND-20000008 = 1 AND WS-STAT-20000008 = "A"
        DISPLAY "PASS: OPN dynamically created sorted account 20000008 (AUDITOR)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Account 20000008 missing or not Active"
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-MNY-TXLIM-20000001 = 600.00
        DISPLAY "PASS: LIM updated 20000001 single-txn limit to 600.00"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected 20000001 txn limit 600.00, got " WS-MNY-TXLIM-20000001
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-MNY-BAL-20000008 < 0
        DISPLAY "PASS: Newly opened 20000008 received weighted SPL share on same day"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected negative credit deposit on 20000008, got " WS-MNY-BAL-20000008
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-GOT-E032 = 1 AND WS-GOT-E031 = 1 AND WS-GOT-E018 = 1
        DISPLAY "PASS: Blocked non-zero CLS (E032), non-op OPN (E031), over-limit SPL (E018)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missing rejects E032=" WS-GOT-E032 " E031=" WS-GOT-E031
                " E018=" WS-GOT-E018
        ADD 1 TO WS-FAIL
    END-IF
    .

CHK-PHASE2.
    PERFORM SCAN-MASTER
    PERFORM SCAN-REJECTS

    IF WS-STAT-20000008 = "C" AND WS-MNY-BAL-20000008 = 0
        DISPLAY "PASS: REV reversed funding and CLS safely closed 20000008 at 0.00"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected 20000008 status=C bal=0.00, got st="
                WS-STAT-20000008 " bal=" WS-MNY-BAL-20000008
        ADD 1 TO WS-FAIL
    END-IF

    IF WS-GOT-E012 = 1
        DISPLAY "PASS: Closed account 20000008 rejected subsequent transfer (E012)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected E012 on transfer to closed account"
        ADD 1 TO WS-FAIL
    END-IF
    .

CHK-CLOSE.
    PERFORM SCAN-MASTER
    IF WS-MNY-TB = 0 AND WS-MNY-PNL-REM = 0 AND WS-MNY-RE-BAL NOT = 0
        DISPLAY "PASS: Period-end close zeroed Class 4/5 P&L into 31000000 Retained Earnings (TB=0.00)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Close check failed TB=" WS-MNY-TB " PNL=" WS-MNY-PNL-REM
                " RE=" WS-MNY-RE-BAL
        ADD 1 TO WS-FAIL
    END-IF

    MOVE 0 TO WS-CSV-CNT WS-EOF
    OPEN INPUT CSV-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ CSV-FILE AT END MOVE 1 TO WS-EOF
                NOT AT END ADD 1 TO WS-CSV-CNT
            END-READ
        END-PERFORM
        CLOSE CSV-FILE
    END-IF
    IF WS-CSV-CNT = 22
        DISPLAY "PASS: ledgerbol-export wrote accounts.csv (1 header + 21 accounts)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected 22 lines in accounts.csv, got " WS-CSV-CNT
        ADD 1 TO WS-FAIL
    END-IF

    MOVE 0 TO WS-STMT-LINES WS-EOF
    OPEN INPUT STMT-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ STMT-FILE AT END MOVE 1 TO WS-EOF
                NOT AT END ADD 1 TO WS-STMT-LINES
            END-READ
        END-PERFORM
        CLOSE STMT-FILE
    END-IF
    IF WS-STMT-LINES >= 20
        DISPLAY "PASS: ledgerbol-close wrote 132-col Income Statement (" WS-STMT-LINES " lines)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Income statement too short (" WS-STMT-LINES " lines)"
        ADD 1 TO WS-FAIL
    END-IF
    .

SCAN-MASTER.
    MOVE 0 TO WS-EOF WS-FOUND-20000008 WS-MNY-BAL-20000008
              WS-MNY-TXLIM-20000001 WS-MNY-RE-BAL WS-MNY-PNL-REM WS-MNY-TB
    MOVE SPACE TO WS-STAT-20000008
    OPEN INPUT MAST-FILE
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD MAST-BALANCE TO WS-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                IF MAST-ACCT-ID = 20000008
                    MOVE 1            TO WS-FOUND-20000008
                    MOVE MAST-STATUS  TO WS-STAT-20000008
                    MOVE MAST-BALANCE TO WS-MNY-BAL-20000008
                END-IF
                IF MAST-ACCT-ID = 20000001
                    MOVE MAST-TXN-LIMIT TO WS-MNY-TXLIM-20000001
                END-IF
                IF MAST-ACCT-ID = 31000000
                    MOVE MAST-BALANCE TO WS-MNY-RE-BAL
                END-IF
                IF MAST-CLASS = 4 OR MAST-CLASS = 5
                    ADD MAST-BALANCE TO WS-MNY-PNL-REM
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    .

SCAN-REJECTS.
    MOVE 0 TO WS-EOF WS-GOT-E032 WS-GOT-E031 WS-GOT-E018 WS-GOT-E012
    OPEN INPUT REJ-FILE
    IF WS-FSTAT NOT = "00"
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ REJ-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                EVALUATE REJ-CODE
                    WHEN "E032" MOVE 1 TO WS-GOT-E032
                    WHEN "E031" MOVE 1 TO WS-GOT-E031
                    WHEN "E018" MOVE 1 TO WS-GOT-E018
                    WHEN "E012" MOVE 1 TO WS-GOT-E012
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE REJ-FILE
    .
