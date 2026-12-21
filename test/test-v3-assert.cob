>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-V3-ASSERT.
*> Pure-COBOL assertion suite for v3.0 post-quantum L-LMS-SHA256 auth,
*> ROT key rotation, M-of-N PQ operator quorum, Maxwell Merkle Sum Roots,
*> and air-gapped 2-bank HTLC atomic swap settlement.
*> Modes:
*>   PQ-FAIL | PQ-POST | PQ-ROT | PQ-ROT-POST | QUORUM-FAIL | QUORUM-PASS
*>   HTLC-BAD | HTLC-BANKA | HTLC-BANKB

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
    SELECT HOLD-FILE ASSIGN TO WS-HOLD-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MERK-FILE ASSIGN TO WS-MERK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT PQ-KEYS-FILE ASSIGN TO "schedules/pq-keys.dat"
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

FD  HOLD-FILE.
01  FD-HOLD-REC               PIC X(128).

FD  MERK-FILE.
01  FD-MERK-REC               PIC X(160).

FD  PQ-KEYS-FILE.
01  FD-PQ-REC                 PIC X(128).

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".
COPY "hold-rec.cpy".

01  WS-ARG                    PIC X(64) VALUE SPACES.
01  WS-MODE                   PIC X(20) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-REJ-PATH               PIC X(64) VALUE SPACES.
01  WS-HOLD-PATH              PIC X(64) VALUE SPACES.
01  WS-MERK-PATH              PIC X(64) VALUE SPACES.

01  WS-PASS-CNT               PIC 9(4) VALUE 0.
01  WS-FAIL-CNT               PIC 9(4) VALUE 0.

01  WS-MNY-RES-BAL            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-COD-BAL            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESC-BAL            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-RES-SEQ                PIC 9(6) VALUE 0.
01  WS-ROG-STAT               PIC X(1) VALUE SPACE.
01  WS-MNY-DIFF               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-HAS-E040               PIC 9 VALUE 0.
01  WS-HAS-E041               PIC 9 VALUE 0.
01  WS-HAS-E042               PIC 9 VALUE 0.
01  WS-HAS-E022               PIC 9 VALUE 0.
01  WS-HOLD-HTLC-STAT         PIC X(1) VALUE SPACE.
01  WS-MERK-OK                PIC 9 VALUE 0.
01  WS-PQ-FOUND               PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARG FROM COMMAND-LINE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG)) TO WS-MODE

    PERFORM READ-STATE

    EVALUATE WS-MODE
        WHEN "PQ-FAIL"     PERFORM CHECK-PQ-FAIL
        WHEN "PQ-POST"     PERFORM CHECK-PQ-POST
        WHEN "PQ-ROT"      PERFORM CHECK-PQ-ROT
        WHEN "PQ-ROT-POST" PERFORM CHECK-PQ-ROT-POST
        WHEN "QUORUM-FAIL" PERFORM CHECK-QUORUM-FAIL
        WHEN "QUORUM-PASS" PERFORM CHECK-QUORUM-PASS
        WHEN "HTLC-BAD"    PERFORM CHECK-HTLC-BAD
        WHEN "HTLC-BANKA"  PERFORM CHECK-HTLC-BANKA
        WHEN "HTLC-BANKB"  PERFORM CHECK-HTLC-BANKB
        WHEN OTHER
            DISPLAY "FAIL: Unknown TEST-V3-ASSERT mode " FUNCTION TRIM(WS-MODE)
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-EVALUATE

    DISPLAY "TEST-V3-ASSERT [" FUNCTION TRIM(WS-MODE) "] pass=" WS-PASS-CNT
            " fail=" WS-FAIL-CNT
    IF WS-FAIL-CNT > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

READ-STATE.
    OPEN INPUT CTRL-FILE
    READ CTRL-FILE
    CLOSE CTRL-FILE
    MOVE CTRL-GEN-NUM TO WS-GEN-STR

    MOVE SPACES TO WS-MAST-PATH WS-REJ-PATH WS-HOLD-PATH WS-MERK-PATH
    STRING "master/master.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/rejects.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-REJ-PATH
    STRING "master/holds.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-HOLD-PATH
    STRING "master/merkle.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-MERK-PATH

    MOVE 0 TO WS-MNY-TB WS-EOF
    OPEN INPUT MAST-FILE
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD MAST-BALANCE TO WS-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                EVALUATE MAST-ACCT-ID
                    WHEN 20000001
                        MOVE MAST-BALANCE  TO WS-MNY-RES-BAL
                        MOVE MAST-LAST-SEQ TO WS-RES-SEQ
                    WHEN 20000002
                        MOVE MAST-BALANCE  TO WS-MNY-COD-BAL
                    WHEN 20000007
                        MOVE MAST-STATUS   TO WS-ROG-STAT
                    WHEN 29000000
                        MOVE MAST-BALANCE  TO WS-MNY-ESC-BAL
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    MOVE 0 TO WS-EOF WS-HAS-E040 WS-HAS-E041 WS-HAS-E042 WS-HAS-E022
    OPEN INPUT REJ-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ REJ-FILE INTO REJ-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    EVALUATE REJ-CODE
                        WHEN "E040" MOVE 1 TO WS-HAS-E040
                        WHEN "E041" MOVE 1 TO WS-HAS-E041
                        WHEN "E042" MOVE 1 TO WS-HAS-E042
                        WHEN "E022" MOVE 1 TO WS-HAS-E022
                    END-EVALUATE
            END-READ
        END-PERFORM
        CLOSE REJ-FILE
    END-IF

    MOVE 0 TO WS-EOF
    MOVE SPACE TO WS-HOLD-HTLC-STAT
    OPEN INPUT HOLD-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ HOLD-FILE INTO HOLD-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF HOLD-ID = "SWAP-HTLC-01"
                        MOVE HOLD-STATUS TO WS-HOLD-HTLC-STAT
                    END-IF
            END-READ
        END-PERFORM
        CLOSE HOLD-FILE
    END-IF

    MOVE 0 TO WS-MERK-OK
    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "00"
        READ MERK-FILE
            NOT AT END
                IF FD-MERK-REC(1:9) = "MST-RTV2|" OR FD-MERK-REC(1:9) = "MST-ROOT|"
                    AND FD-MERK-REC(23:16) = "+000000000000000"
                    MOVE 1 TO WS-MERK-OK
                END-IF
        END-READ
        CLOSE MERK-FILE
    END-IF
    .

CHECK-PQ-FAIL.
    IF WS-HAS-E040 = 1
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Unsigned/forged agent inbox rejected with E040"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Expected E040 in rejects"
    END-IF
    IF WS-RES-SEQ = 0
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: RESEARCHER sequence remained 0 after E040 rejection"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: RESEARCHER sequence mutated on E040: " WS-RES-SEQ
    END-IF
    IF WS-MNY-TB = 0
        ADD 1 TO WS-PASS-CNT
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Nonzero trial balance"
    END-IF
    .

CHECK-PQ-POST.
    IF WS-HAS-E040 = 0 AND WS-RES-SEQ = 1
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Valid L-LMS-SHA256 signed inbox accepted (seq=1)"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Valid PQ inbox failed (e040=" WS-HAS-E040 " seq=" WS-RES-SEQ ")"
    END-IF
    SUBTRACT WS-MNY-COD-BAL FROM WS-MNY-RES-BAL GIVING WS-MNY-DIFF
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-MNY-DIFF >= 49.00
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Signed $25.00 transfer shifted RESEARCHER/CODER spread"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Transfer did not post (diff=" WS-MNY-DIFF ")"
    END-IF
    IF WS-MERK-OK = 1
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Maxwell Merkle Sum Root published with +0.00 solvency sum"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Missing or nonzero Merkle Sum Root file"
    END-IF
    .

CHECK-PQ-ROT.
    IF WS-HAS-E040 = 0 AND WS-RES-SEQ = 0
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: PQ key rotation (ROT) accepted and reset seq to 0"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: PQ ROT did not reset seq to 0 (seq=" WS-RES-SEQ ")"
    END-IF
    MOVE 0 TO WS-PQ-FOUND WS-EOF
    OPEN INPUT PQ-KEYS-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ PQ-KEYS-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-PQ-REC(1:10) = "RESEARCHER"
                        MOVE 1 TO WS-PQ-FOUND
                    END-IF
            END-READ
        END-PERFORM
        CLOSE PQ-KEYS-FILE
    END-IF
    IF WS-PQ-FOUND = 1
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: schedules/pq-keys.dat persisted rotated key"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: schedules/pq-keys.dat missing RESEARCHER"
    END-IF
    .

CHECK-PQ-ROT-POST.
    IF WS-HAS-E040 = 0 AND WS-RES-SEQ = 1
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Fresh batch signed with rotated PQ key leaf 0 accepted (seq=1)"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Rotated key leaf 0 rejected (e040=" WS-HAS-E040 " seq=" WS-RES-SEQ ")"
    END-IF
    .

CHECK-QUORUM-FAIL.
    IF WS-HAS-E041 = 1 AND WS-ROG-STAT = "A"
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Insufficient/duplicate M-of-N operator sigs rejected (E041), target stays Active"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Quorum enforcement failed (e041=" WS-HAS-E041 " rog=" WS-ROG-STAT ")"
    END-IF
    .

CHECK-QUORUM-PASS.
    IF WS-HAS-E041 = 0 AND WS-ROG-STAT = "F"
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: 2-of-3 distinct PQ operator signatures approved FRZ on ROGUE-BOT"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Valid 2-of-3 quorum did not freeze ROGUE-BOT (e041=" WS-HAS-E041 " rog=" WS-ROG-STAT ")"
    END-IF
    .

CHECK-HTLC-BAD.
    IF WS-HAS-E042 = 1
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Wrong HTLC preimage rejected with E042"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Expected E042 for wrong HTLC preimage"
    END-IF
    IF WS-HAS-E022 = 1
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Payer early REL cancel on active HTLC rejected with E022"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Payer was allowed to cancel HTLC before expiry!"
    END-IF
    IF WS-MNY-ESC-BAL = -100.00 AND WS-HOLD-HTLC-STAT = "O"
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: HTLC escrow remained locked (-100.00, status=O)"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: HTLC escrow corrupted (esc=" WS-MNY-ESC-BAL " stat=" WS-HOLD-HTLC-STAT ")"
    END-IF
    .

CHECK-HTLC-BANKA.
    IF WS-MNY-ESC-BAL = 0 AND WS-HOLD-HTLC-STAT = "C" AND WS-MNY-TB = 0
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Bank A HTLC settled atomically (escrow=0.00, status=C, TB=0.00)"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Bank A HTLC state invalid (esc=" WS-MNY-ESC-BAL " stat=" WS-HOLD-HTLC-STAT ")"
    END-IF
    SUBTRACT WS-MNY-COD-BAL FROM WS-MNY-RES-BAL GIVING WS-MNY-DIFF
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-MNY-DIFF >= 199.00
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Bank A transferred $100.00 RESEARCHER -> CODER via preimage"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Bank A balances wrong (diff=" WS-MNY-DIFF ")"
    END-IF
    .

CHECK-HTLC-BANKB.
    IF WS-MNY-ESC-BAL = 0 AND WS-HOLD-HTLC-STAT = "C" AND WS-MNY-TB = 0
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Bank B HTLC settled atomically (escrow=0.00, status=C, TB=0.00)"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Bank B HTLC state invalid (esc=" WS-MNY-ESC-BAL " stat=" WS-HOLD-HTLC-STAT ")"
    END-IF
    SUBTRACT WS-MNY-RES-BAL FROM WS-MNY-COD-BAL GIVING WS-MNY-DIFF
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    IF WS-MNY-DIFF >= 199.00
        ADD 1 TO WS-PASS-CNT
        DISPLAY "PASS: Bank B transferred $100.00 CODER -> RESEARCHER via preimage"
    ELSE
        ADD 1 TO WS-FAIL-CNT
        DISPLAY "FAIL: Bank B balances wrong (diff=" WS-MNY-DIFF ")"
    END-IF
    .
