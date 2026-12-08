>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-WAVE17-REDTEAM.
*> Pure-COBOL assertion program for Wave 17 (#2 + Beyond-CNSA Financial Red-Team):
*> Verifies E045 (revocation), E046 (cross-ledger/purpose/expiry), E047 (downgrade/
*> unsigned/dual-hash SHA-512 mismatch), and positive valid v2 dual-hash posting.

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

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  REJ-FILE.
01  FD-REJ-REC                PIC X(160).

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-ARG                    PIC X(32) VALUE SPACES.
01  WS-MODE                   PIC X(20) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-REJ-PATH               PIC X(64) VALUE SPACES.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-RES-SEQ                PIC 9(6) VALUE 0.
01  WS-HAS-E045               PIC 9 VALUE 0.
01  WS-HAS-E046               PIC 9 VALUE 0.
01  WS-HAS-E047               PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARG FROM COMMAND-LINE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG)) TO WS-MODE

    OPEN INPUT CTRL-FILE
    READ CTRL-FILE
    CLOSE CTRL-FILE
    MOVE CTRL-GEN-NUM TO WS-GEN-STR

    MOVE SPACES TO WS-MAST-PATH WS-REJ-PATH
    STRING "master/master.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/rejects.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-REJ-PATH

    MOVE 0 TO WS-EOF WS-RES-SEQ
    OPEN INPUT MAST-FILE
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF MAST-ACCT-ID = 20000001
                    MOVE MAST-LAST-SEQ TO WS-RES-SEQ
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    MOVE 0 TO WS-EOF WS-HAS-E045 WS-HAS-E046 WS-HAS-E047
    OPEN INPUT REJ-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ REJ-FILE INTO REJ-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    EVALUATE REJ-CODE
                        WHEN "E045" MOVE 1 TO WS-HAS-E045
                        WHEN "E046" MOVE 1 TO WS-HAS-E046
                        WHEN "E047" MOVE 1 TO WS-HAS-E047
                    END-EVALUATE
            END-READ
        END-PERFORM
        CLOSE REJ-FILE
    END-IF

    EVALUATE WS-MODE
        WHEN "EXPECT-E047"
            IF WS-HAS-E047 = 1 AND WS-RES-SEQ = 0
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Red-team downgrade/unsigned/SHA-512 tamper blocked (E047)"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Expected E047 with seq=0 (e047=" WS-HAS-E047 " seq=" WS-RES-SEQ ")"
            END-IF
        WHEN "EXPECT-E046"
            IF WS-HAS-E046 = 1 AND WS-RES-SEQ = 0
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Red-team cross-ledger/purpose/expiry replay blocked (E046)"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Expected E046 with seq=0 (e046=" WS-HAS-E046 " seq=" WS-RES-SEQ ")"
            END-IF
        WHEN "V2-PASS"
            IF WS-HAS-E045 = 0 AND WS-HAS-E046 = 0 AND WS-HAS-E047 = 0 AND WS-RES-SEQ = 1
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Valid v2 dual-hash (SHA-256 + SHA-512) envelope accepted (seq=1)"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Valid v2 envelope rejected (seq=" WS-RES-SEQ ")"
            END-IF
        WHEN "EXPECT-E045"
            IF WS-HAS-E045 = 1 AND WS-RES-SEQ = 1
                ADD 1 TO WS-PASS
                DISPLAY "PASS: Revoked key root blocked fail-closed (E045, seq unchanged)"
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Expected E045 revocation (e045=" WS-HAS-E045 " seq=" WS-RES-SEQ ")"
            END-IF
        WHEN OTHER
            ADD 1 TO WS-FAIL
            DISPLAY "FAIL: Unknown TEST-WAVE17-REDTEAM mode"
    END-EVALUATE

    DISPLAY "TEST-WAVE17-REDTEAM [" FUNCTION TRIM(WS-MODE) "] pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
