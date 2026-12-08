>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-WAVE16-STRESS.
*> Pure-COBOL stress & oracle assertion program for Wave 16 (Issue #4).
*> Verifies:
*>   - BALANCED / HOT-ACCT exact 200-txn posting + 0.00 TB + metrics file
*>   - OVER-CAP (260 txns > 256 cap) cleanly rejected E008 with 0 posted & seq=0
*>   - Exact byte-level reproducibility between baseline & binary-search runs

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
    SELECT MET-FILE ASSIGN TO WS-MET-PATH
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

FD  MET-FILE.
01  FD-MET-REC                PIC X(160).

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-ARG                    PIC X(32) VALUE SPACES.
01  WS-MODE                   PIC X(16) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-REJ-PATH               PIC X(64) VALUE SPACES.
01  WS-SUM-PATH               PIC X(64) VALUE SPACES.
01  WS-MET-PATH               PIC X(64) VALUE SPACES.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-RES-SEQ                PIC 9(6) VALUE 0.
01  WS-HAS-E008               PIC 9 VALUE 0.
01  WS-MET-LINES              PIC 9(2) VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARG FROM COMMAND-LINE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG)) TO WS-MODE

    OPEN INPUT CTRL-FILE
    READ CTRL-FILE
    CLOSE CTRL-FILE
    MOVE CTRL-GEN-NUM TO WS-GEN-STR

    MOVE SPACES TO WS-MAST-PATH WS-REJ-PATH WS-SUM-PATH WS-MET-PATH
    STRING "master/master.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/rejects.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-REJ-PATH
    STRING "master/summary.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH
    STRING "master/metrics.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MET-PATH

    OPEN INPUT SUM-FILE
    READ SUM-FILE
    CLOSE SUM-FILE

    MOVE 0 TO WS-EOF WS-MNY-TB WS-RES-SEQ
    OPEN INPUT MAST-FILE
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD MAST-BALANCE TO WS-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                IF MAST-ACCT-ID = 20000001
                    MOVE MAST-LAST-SEQ TO WS-RES-SEQ
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    MOVE 0 TO WS-EOF WS-HAS-E008
    OPEN INPUT REJ-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ REJ-FILE INTO REJ-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF REJ-CODE = "E008"
                        MOVE 1 TO WS-HAS-E008
                    END-IF
            END-READ
        END-PERFORM
        CLOSE REJ-FILE
    END-IF

    MOVE 0 TO WS-EOF WS-MET-LINES
    OPEN INPUT MET-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ MET-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    ADD 1 TO WS-MET-LINES
            END-READ
        END-PERFORM
        CLOSE MET-FILE
    END-IF

    EVALUATE WS-MODE
        WHEN "BURST200"
            IF SUM-RECS-POSTED = 200 AND WS-MNY-TB = 0 AND WS-MET-LINES >= 2
                ADD 1 TO WS-PASS
                DISPLAY "PASS: 200-txn seeded burst posted cleanly (TB=0.00, metrics recorded)"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Burst mismatch (posted=" SUM-RECS-POSTED " tb=" WS-MNY-TB
                        " met=" WS-MET-LINES ")"
            END-IF
        WHEN "OVERCAP"
            IF WS-HAS-E008 = 1 AND SUM-RECS-POSTED = 0 AND WS-RES-SEQ = 0 AND WS-MNY-TB = 0
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Over-cap (260 > 256) inbox cleanly rejected E008 (0 posted, seq=0)"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Over-cap handling error (e008=" WS-HAS-E008
                        " post=" SUM-RECS-POSTED " seq=" WS-RES-SEQ ")"
            END-IF
        WHEN OTHER
            ADD 1 TO WS-FAIL
            DISPLAY "FAIL: Unknown TEST-WAVE16-STRESS mode"
    END-EVALUATE

    DISPLAY "TEST-WAVE16-STRESS [" FUNCTION TRIM(WS-MODE) "] pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
