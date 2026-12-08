>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-WAVE15-ASSERT.
*> Pure-COBOL assertions for Wave 15 (Issue #1):
*>   Crash-safe writer lock, generation-scoped manifest/replay/metrics,
*>   identical replay (E003) vs conflicting retry (E044), external checkpoints.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT REJ-FILE ASSIGN TO WS-REJ-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MANIF-FILE ASSIGN TO WS-MANIF-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT METRIC-FILE ASSIGN TO WS-METRIC-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT LOCK-FILE ASSIGN TO "master/batch.lock"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  REJ-FILE.
01  FD-REJ-REC                PIC X(160).

FD  MANIF-FILE.
01  FD-MANIF-REC              PIC X(160).

FD  METRIC-FILE.
01  FD-METRIC-REC             PIC X(160).

FD  LOCK-FILE.
01  FD-LOCK-REC               PIC X(128).

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-ARG                    PIC X(32) VALUE SPACES.
01  WS-MODE                   PIC X(20) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-REJ-PATH               PIC X(64) VALUE SPACES.
01  WS-MANIF-PATH             PIC X(64) VALUE SPACES.
01  WS-METRIC-PATH            PIC X(64) VALUE SPACES.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-HAS-E003               PIC 9 VALUE 0.
01  WS-HAS-E044               PIC 9 VALUE 0.
01  WS-MF-SEAL-SEEN           PIC 9 VALUE 0.
01  WS-MET-MS-SEEN            PIC 9 VALUE 0.
01  WS-LOCK-FREE              PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARG FROM COMMAND-LINE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG)) TO WS-MODE

    OPEN INPUT CTRL-FILE
    READ CTRL-FILE
    CLOSE CTRL-FILE
    MOVE CTRL-GEN-NUM TO WS-GEN-STR

    MOVE SPACES TO WS-REJ-PATH WS-MANIF-PATH WS-METRIC-PATH
    STRING "master/rejects.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-REJ-PATH
    STRING "master/manifest.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MANIF-PATH
    STRING "master/metrics.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-METRIC-PATH

    MOVE 0 TO WS-EOF WS-HAS-E003 WS-HAS-E044
    OPEN INPUT REJ-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ REJ-FILE INTO REJ-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    EVALUATE REJ-CODE
                        WHEN "E003" MOVE 1 TO WS-HAS-E003
                        WHEN "E044" MOVE 1 TO WS-HAS-E044
                    END-EVALUATE
            END-READ
        END-PERFORM
        CLOSE REJ-FILE
    END-IF

    MOVE 0 TO WS-EOF WS-MF-SEAL-SEEN
    OPEN INPUT MANIF-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ MANIF-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-MANIF-REC(1:8) = "MF-SEAL|"
                        MOVE 1 TO WS-MF-SEAL-SEEN
                    END-IF
            END-READ
        END-PERFORM
        CLOSE MANIF-FILE
    END-IF

    MOVE 0 TO WS-EOF WS-MET-MS-SEEN
    OPEN INPUT METRIC-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ METRIC-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-METRIC-REC(1:7) = "MET-MS|"
                        MOVE 1 TO WS-MET-MS-SEEN
                    END-IF
            END-READ
        END-PERFORM
        CLOSE METRIC-FILE
    END-IF

    MOVE 0 TO WS-LOCK-FREE
    OPEN INPUT LOCK-FILE
    IF WS-FSTAT = "00"
        MOVE SPACES TO FD-LOCK-REC
        READ LOCK-FILE AT END CONTINUE END-READ
        CLOSE LOCK-FILE
        IF FD-LOCK-REC(1:5) = "FREE|"
            MOVE 1 TO WS-LOCK-FREE
        END-IF
    END-IF

    EVALUATE WS-MODE
        WHEN "COMMIT"
            IF WS-GEN-STR = 1 AND WS-MF-SEAL-SEEN = 1 AND WS-MET-MS-SEEN = 1
                AND WS-LOCK-FREE = 1
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Clean commit emitted manifest, metrics, and freed lock"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Commit artifacts missing (gen=" WS-GEN-STR
                        " mf=" WS-MF-SEAL-SEEN " met=" WS-MET-MS-SEEN
                        " free=" WS-LOCK-FREE ")"
            END-IF
        WHEN "REPLAY-OK"
            IF WS-HAS-E003 = 1 AND WS-HAS-E044 = 0
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Identical replay classified as idempotent skip (E003)"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Expected E003 only (e003=" WS-HAS-E003 " e044=" WS-HAS-E044 ")"
            END-IF
        WHEN "CONFLICT"
            IF WS-HAS-E044 = 1 AND WS-HAS-E003 = 0
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Conflicting retry (same seq, different digest) rejected as E044"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Expected E044 conflict (e003=" WS-HAS-E003 " e044=" WS-HAS-E044 ")"
            END-IF
        WHEN OTHER
            ADD 1 TO WS-FAIL
            DISPLAY "FAIL: Unknown TEST-WAVE15-ASSERT mode"
    END-EVALUATE

    DISPLAY "TEST-WAVE15-ASSERT [" FUNCTION TRIM(WS-MODE) "] pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
