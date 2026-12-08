>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-BATCH-ASSERT.
*> Pure-COBOL assertions for Wave 3 integration tests.
*> Usage: bin/test-batch-assert DRYRUN | DAY1 | RERUN | DAY2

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
    SELECT SUM-FILE ASSIGN TO WS-SUM-PATH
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

FD  SUM-FILE.
COPY "summary-rec.cpy".

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-ARG                    PIC X(16) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-REJ-PATH               PIC X(64) VALUE SPACES.
01  WS-SUM-PATH               PIC X(64) VALUE SPACES.

01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESC-BAL            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ROGUE-BAL          PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-ROGUE-STAT             PIC X(1) VALUE SPACE.
01  WS-FOUND-E006             PIC 9 VALUE 0.
01  WS-FOUND-E018             PIC 9 VALUE 0.
01  WS-FOUND-H001             PIC 9 VALUE 0.
01  WS-FOUND-E003             PIC 9 VALUE 0.
01  WS-FOUND-E011             PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARG FROM COMMAND-LINE
    OPEN INPUT CTRL-FILE
    READ CTRL-FILE
    CLOSE CTRL-FILE

    EVALUATE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG))
        WHEN "DRYRUN"
            PERFORM CHECK-DRYRUN
        WHEN "DAY1"
            PERFORM CHECK-DAY1
        WHEN "RERUN"
            PERFORM CHECK-RERUN
        WHEN "DAY2"
            PERFORM CHECK-DAY2
        WHEN OTHER
            DISPLAY "FAIL: unknown assert phase"
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-EVALUATE

    DISPLAY "TEST-BATCH-ASSERT (" FUNCTION TRIM(WS-ARG) "): pass="
            WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

CHECK-DRYRUN.
    IF CTRL-GEN-NUM = 0
        DISPLAY "PASS: DRY-RUN left control.dat at genesis g0000"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: DRY-RUN mutated control.dat to gen " CTRL-GEN-NUM
        ADD 1 TO WS-FAIL
    END-IF
    .

CHECK-DAY1.
    IF CTRL-GEN-NUM = 1
        DISPLAY "PASS: Day 1 committed generation g0001"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected gen 1, got " CTRL-GEN-NUM
        ADD 1 TO WS-FAIL
    END-IF

    IF CTRL-HOLD-COUNT = 1 AND CTRL-PEND-COUNT = 1
        DISPLAY "PASS: Day 1 created 1 open escrow hold and 1 HITL pending item"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected 1 hold & 1 pending, got holds="
                CTRL-HOLD-COUNT " pend=" CTRL-PEND-COUNT
        ADD 1 TO WS-FAIL
    END-IF

    MOVE "master/master.g0001" TO WS-MAST-PATH
    PERFORM SCAN-MASTER
    IF WS-MNY-TB = 0
        DISPLAY "PASS: Day 1 trial balance = 0.00"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Day 1 trial balance nonzero"
        ADD 1 TO WS-FAIL
    END-IF
    IF WS-MNY-ESC-BAL = -50.00
        DISPLAY "PASS: Day 1 Escrow Liability 29000000 = -50.00"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected Escrow Liability -50.00, got " WS-MNY-ESC-BAL
        ADD 1 TO WS-FAIL
    END-IF

    MOVE "master/rejects.g0001" TO WS-REJ-PATH
    PERFORM SCAN-REJECTS
    IF WS-FOUND-E006 = 1 AND WS-FOUND-E018 = 1 AND WS-FOUND-H001 = 1
        DISPLAY "PASS: Day 1 recorded E006 (bad trailer), E018 (bad CMP), H001 (HITL)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missing expected Day 1 codes E006=" WS-FOUND-E006
                " E018=" WS-FOUND-E018 " H001=" WS-FOUND-H001
        ADD 1 TO WS-FAIL
    END-IF
    .

CHECK-RERUN.
    IF CTRL-GEN-NUM = 2
        DISPLAY "PASS: Re-run committed g0002"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected gen 2 on re-run"
        ADD 1 TO WS-FAIL
    END-IF
    MOVE "master/summary.g0002" TO WS-SUM-PATH
    OPEN INPUT SUM-FILE
    READ SUM-FILE
    CLOSE SUM-FILE
    IF SUM-RECS-POSTED = 0 AND SUM-FILES-SKIPPED >= 2
        DISPLAY "PASS: Idempotent re-run posted 0 inbox records and skipped prior batches"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Re-run posted=" SUM-RECS-POSTED " skipped=" SUM-FILES-SKIPPED
        ADD 1 TO WS-FAIL
    END-IF
    MOVE "master/rejects.g0002" TO WS-REJ-PATH
    PERFORM SCAN-REJECTS
    IF WS-FOUND-E003 = 1
        DISPLAY "PASS: Re-run logged E003 idempotent skip"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Re-run missing E003"
        ADD 1 TO WS-FAIL
    END-IF
    .

CHECK-DAY2.
    IF CTRL-GEN-NUM = 3 AND CTRL-HOLD-COUNT = 0 AND CTRL-PEND-COUNT = 0
        DISPLAY "PASS: Day 2 captured escrow (0 holds) and approved HITL (0 pending)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Day 2 counts wrong gen=" CTRL-GEN-NUM
                " holds=" CTRL-HOLD-COUNT " pend=" CTRL-PEND-COUNT
        ADD 1 TO WS-FAIL
    END-IF
    MOVE "master/master.g0003" TO WS-MAST-PATH
    PERFORM SCAN-MASTER
    IF WS-MNY-TB = 0 AND WS-MNY-ESC-BAL = 0 AND WS-ROGUE-STAT = "F"
        DISPLAY "PASS: Day 2 TB=0.00, Escrow=0.00, ROGUE-BOT frozen (F)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Day 2 master state wrong TB=" WS-MNY-TB
                " ESC=" WS-MNY-ESC-BAL " ROGUE=" WS-ROGUE-STAT
        ADD 1 TO WS-FAIL
    END-IF
    MOVE "master/rejects.g0003" TO WS-REJ-PATH
    PERFORM SCAN-REJECTS
    IF WS-FOUND-E011 = 1
        DISPLAY "PASS: Day 2 rejected frozen ROGUE-BOT debit with E011"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Day 2 missing E011 for frozen ROGUE-BOT"
        ADD 1 TO WS-FAIL
    END-IF
    .

SCAN-MASTER.
    MOVE 0 TO WS-EOF WS-MNY-TB WS-MNY-ESC-BAL WS-MNY-ROGUE-BAL
    MOVE SPACE TO WS-ROGUE-STAT
    OPEN INPUT MAST-FILE
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD MAST-BALANCE TO WS-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                IF MAST-ACCT-ID = 29000000
                    MOVE MAST-BALANCE TO WS-MNY-ESC-BAL
                END-IF
                IF MAST-ACCT-ID = 20000007
                    MOVE MAST-BALANCE TO WS-MNY-ROGUE-BAL
                    MOVE MAST-STATUS  TO WS-ROGUE-STAT
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    .

SCAN-REJECTS.
    MOVE 0 TO WS-EOF WS-FOUND-E006 WS-FOUND-E018 WS-FOUND-H001
              WS-FOUND-E003 WS-FOUND-E011
    OPEN INPUT REJ-FILE
    IF WS-FSTAT NOT = "00"
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ REJ-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                EVALUATE REJ-CODE
                    WHEN "E006" MOVE 1 TO WS-FOUND-E006
                    WHEN "E018" MOVE 1 TO WS-FOUND-E018
                    WHEN "H001" MOVE 1 TO WS-FOUND-H001
                    WHEN "E003" MOVE 1 TO WS-FOUND-E003
                    WHEN "E011" MOVE 1 TO WS-FOUND-E011
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE REJ-FILE
    .
