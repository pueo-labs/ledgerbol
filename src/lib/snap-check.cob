>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. SNAP-CHECK.
*> Pure-COBOL evidence check for one committed generation (Issue #11).
*> Single source of truth for the evidence state shown by ledgerbol-mcp,
*> the ledgerbol CLI and the 3270-style cockpit. Opens files INPUT only.
*>
*> LK-STATE is VERIFIED-MANIFEST only when ALL of these hold:
*>   - control.dat is one well formed, committed record (status OK) and is
*>     byte for byte the record the caller loaded its own figures from
*>   - the manifest has exactly its 17 (v1), 20 (v2) or 22 (v3) lines, each key once, 64-hex digests
*>   - generation, date, chain and master digest agree with control.dat
*>   - all 10 (v1), 13 (v2) or 15 (v3) bound artifacts exist and re-hash to their manifest digests
*>   - the chain seal and the manifest self-seal recompute
*>   - the summary is well formed, committed, and reports all 7 invariants
*>   - the master has 1 to 256 whole records in ascending order of account, each
*>     with a valid balance, balances to 0.00, matches the control account count,
*>     and rebuilds the published Merkle Sum Root
*>   - open holds and pending approvals on file match the control counts
*> Other states: UNVERIFIED-NO-MANIFEST, INCOMPLETE, INVALID.
*>
*> Scope: one generation only. The digests are unkeyed, so this shows internal
*> consistency, not authorship and not history. Use ledgerbol-verify
*> --checkpoint with a separately held checkpoint for both of those.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MANIF-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MERK-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT ROW-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".
FD  MANIF-FILE.
01  FD-MANIF-REC              PIC X(160).
FD  SUM-FILE.
COPY "summary-rec.cpy".
FD  MERK-FILE.
01  FD-MERK-REC               PIC X(160).
FD  ROW-FILE.
01  FD-ROW-REC                PIC X(256).
FD  MAST-FILE.
COPY "mast-rec.cpy".

WORKING-STORAGE SECTION.
01  WS-PATH                   PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-K                      PIC 9(4) COMP-5 VALUE 0.
01  WS-LINES                  PIC 9(4) COMP-5 VALUE 0.
01  WS-KLEN                   PIC 9(4) COMP-5 VALUE 0.
01  WS-BAD-HEX                PIC 9(4) COMP-5 VALUE 0.
01  WS-ACCTS                  PIC 9(6) COMP-5 VALUE 0.
01  WS-PREV-ACCT              PIC X(8) VALUE SPACES.
01  WS-BLK-OP                 PIC X(1) VALUE "O".
01  WS-BLK-PATH               PIC X(512) VALUE SPACES.
01  WS-BLK-BUF                PIC X(4096) VALUE SPACES.
01  WS-BLK-LEN                USAGE BINARY-LONG UNSIGNED VALUE 0.
01  WS-BLK-ERR                PIC 9 VALUE 0.
01  WS-BYTES                  PIC 9(6) COMP-5 VALUE 0.
01  WS-REST                   PIC 9(6) COMP-5 VALUE 0.
01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-GEN-X                  PIC X(4) VALUE SPACES.
01  WS-CTRL-SAVE              PIC X(160) VALUE SPACES.
01  WS-OPEN-HOLDS             PIC 9(6) VALUE 0.
01  WS-OPEN-PENDS             PIC 9(6) VALUE 0.
COPY "hold-rec.cpy".
COPY "pend-rec.cpy".
01  WS-DATE-X                 PIC X(8) VALUE SPACES.

*> Bound artifacts in canonical manifest and seal order (10 in v1, 13 in v2, 15 in v3, 16 in v4)
01  WS-ART-RAW.
    05 FILLER                 PIC X(18) VALUE "MASTER  master.g  ".
    05 FILLER                 PIC X(18) VALUE "JOURNAL journal.g ".
    05 FILLER                 PIC X(18) VALUE "HOLDS   holds.g   ".
    05 FILLER                 PIC X(18) VALUE "PENDING pending.g ".
    05 FILLER                 PIC X(18) VALUE "REJECTS rejects.g ".
    05 FILLER                 PIC X(18) VALUE "HTLC    htlc.g    ".
    05 FILLER                 PIC X(18) VALUE "MERKLE  merkle.g  ".
    05 FILLER                 PIC X(18) VALUE "PQKEYS  pq-keys.g ".
    05 FILLER                 PIC X(18) VALUE "REPLAY  replay.g  ".
    05 FILLER                 PIC X(18) VALUE "SUMMARY summary.g ".
    05 FILLER                 PIC X(18) VALUE "RATES   rates.g   ".
    05 FILLER                 PIC X(18) VALUE "FEES    fees.g    ".
    05 FILLER                 PIC X(18) VALUE "STANDINGstanding.g".
    05 FILLER                 PIC X(18) VALUE "REPEAT  repeat.g  ".
    05 FILLER                 PIC X(18) VALUE "GROUPS  groups.g  ".
    05 FILLER                 PIC X(18) VALUE "INBOX   inbox.g   ".
01  WS-ART-TBL REDEFINES WS-ART-RAW.
    05 WS-ART OCCURS 16 TIMES.
       10 ART-KEY             PIC X(8).
       10 ART-FILE            PIC X(10).

*> Manifest line prefixes in the exact order the batch writes them
01  WS-PFX                    PIC X(20) VALUE SPACES.
01  WS-MF-VER                 PIC 9 VALUE 0.
01  WS-MF-EXP-LINES           PIC 9(4) COMP-5 VALUE 17.
01  WS-ART-CNT                PIC 9(4) COMP-5 VALUE 10.
01  WS-MF-VAL                 PIC X(64) OCCURS 23 TIMES VALUE SPACES.

01  WS-SHA-MODE               PIC X(1) VALUE "F".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-OUT                PIC X(64) VALUE SPACES.
01  WS-SHA-ERR                PIC 9 VALUE 0.

01  WS-MST-OP                 PIC X(1) VALUE "B".
01  WS-MST-TGT                PIC 9(4) COMP-5 VALUE 1.
01  WS-MST-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-MST-LEAVES.
    05 WS-MST-LEAF OCCURS 256 TIMES.
       10 WML-ACCT-ID         PIC 9(8).
       10 WML-AGENT-ID        PIC X(12).
       10 WML-STATUS          PIC X(1).
       10 WML-MNY-BAL         PIC S9(13)V99 COMP-3.
01  WS-MST-DEPTH              PIC 9(2) COMP-5 VALUE 0.
01  WS-MST-ROOT               PIC X(64) VALUE SPACES.
01  WS-MST-MNY-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MST-PROOF.
    05 WS-MST-P-STEP OCCURS 8 TIMES.
       10 WMP-DIR             PIC X(1).
       10 WMP-HASH            PIC X(64).
       10 WMP-MNY-SUM         PIC S9(13)V99 COMP-3.
01  WS-MST-STAT               PIC 9 VALUE 0.

LINKAGE SECTION.
01  LK-DIR                    PIC X(192).
01  LK-STATE                  PIC X(24).
01  LK-REASON                 PIC X(32).
01  LK-SEAL                   PIC X(64).
01  LK-CTRL                   PIC X(160).

PROCEDURE DIVISION USING LK-DIR LK-STATE LK-REASON LK-SEAL LK-CTRL.
MAIN-PARA.
    MOVE "INVALID" TO LK-STATE
    MOVE SPACES    TO LK-REASON
    MOVE "NONE"    TO LK-SEAL
    MOVE 0 TO WS-SIZE-ERR

    PERFORM CHECK-CONTROL
    IF LK-REASON = SPACES PERFORM CHECK-MANIFEST-FORM END-IF
    IF LK-REASON = SPACES PERFORM CHECK-MASTER-CAP END-IF
    IF LK-REASON = SPACES PERFORM CHECK-ARTIFACTS END-IF
    IF LK-REASON = SPACES PERFORM CHECK-SEALS END-IF
    IF LK-REASON = SPACES PERFORM CHECK-SUMMARY END-IF
    IF LK-REASON = SPACES PERFORM CHECK-MASTER-AND-MERKLE END-IF
    IF LK-REASON = SPACES PERFORM CHECK-OPEN-COUNTS END-IF

    IF LK-REASON = SPACES
        MOVE "VERIFIED-MANIFEST"      TO LK-STATE
        MOVE "NONE"                   TO LK-REASON
        MOVE WS-MF-VAL(WS-MF-EXP-LINES) TO LK-SEAL
    END-IF
    GOBACK.

CHECK-CONTROL.
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(LK-DIR) "/master/control.dat" DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "INCOMPLETE"      TO LK-STATE
        MOVE "MISSING_CONTROL" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO CTRL-REC
    READ CTRL-FILE
        AT END MOVE "MALFORMED_CONTROL" TO LK-REASON
    END-READ
    IF WS-FSTAT NOT = "00"
        MOVE "MALFORMED_CONTROL" TO LK-REASON
    END-IF
    MOVE CTRL-REC TO WS-CTRL-SAVE
    IF LK-REASON = SPACES
        READ CTRL-FILE
            AT END CONTINUE
            NOT AT END MOVE "MALFORMED_CONTROL" TO LK-REASON
        END-READ
    END-IF
    CLOSE CTRL-FILE
    MOVE WS-CTRL-SAVE TO CTRL-REC
    IF CTRL-GEN-NUM IS NOT NUMERIC OR CTRL-BUS-DATE IS NOT NUMERIC
        OR CTRL-ACCT-COUNT IS NOT NUMERIC OR CTRL-HOLD-COUNT IS NOT NUMERIC
        OR CTRL-PEND-COUNT IS NOT NUMERIC
        MOVE "MALFORMED_CONTROL" TO LK-REASON
    END-IF
    IF LK-REASON NOT = SPACES EXIT PARAGRAPH END-IF
    IF CTRL-STATUS NOT = "OK"
        MOVE "CONTROL_NOT_COMMITTED" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    IF CTRL-REC NOT = LK-CTRL
        MOVE "SNAPSHOT_CHANGED" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    MOVE CTRL-GEN-NUM  TO WS-GEN-X
    MOVE CTRL-BUS-DATE TO WS-DATE-X
    .

CHECK-MANIFEST-FORM.
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(LK-DIR) "/master/manifest.g" WS-GEN-X
        DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT MANIF-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "UNVERIFIED-NO-MANIFEST" TO LK-STATE
        MOVE "MISSING_MANIFEST"       TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-LINES WS-MF-VER
    MOVE 17 TO WS-MF-EXP-LINES
    MOVE 10 TO WS-ART-CNT
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO FD-MANIF-REC
        READ MANIF-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-LINES
                IF WS-FSTAT NOT = "00" OR (WS-LINES > 1 AND WS-LINES > WS-MF-EXP-LINES)
                    MOVE "MALFORMED_MANIFEST" TO LK-REASON
                    MOVE 1 TO WS-EOF
                ELSE
                    PERFORM PARSE-MANIFEST-LINE
                    IF LK-REASON NOT = SPACES MOVE 1 TO WS-EOF END-IF
                END-IF
        END-READ
        IF WS-FSTAT(1:1) NOT = "0" AND WS-FSTAT(1:1) NOT = "1"
            MOVE "MALFORMED_MANIFEST" TO LK-REASON
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE MANIF-FILE
    IF LK-REASON NOT = SPACES EXIT PARAGRAPH END-IF
    IF WS-LINES NOT = WS-MF-EXP-LINES
        MOVE "MALFORMED_MANIFEST" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    IF WS-MF-VAL(3) NOT = WS-GEN-X
        MOVE "GENERATION_MISMATCH" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    IF WS-MF-VAL(4) NOT = WS-DATE-X OR WS-MF-VAL(6) NOT = CTRL-MASTER-HASH
        OR WS-MF-VAL(WS-MF-EXP-LINES - 1) NOT = CTRL-CHAIN-HASH
        MOVE "CONTROL_MISMATCH" TO LK-REASON
    END-IF
    .

PARSE-MANIFEST-LINE.
    *> Line order is fixed, so position alone rejects duplicate or missing keys.
    MOVE SPACES TO WS-PFX
    EVALUATE TRUE
        WHEN WS-LINES = 1  MOVE "MF-VER|"    TO WS-PFX
        WHEN WS-LINES = 2  MOVE "MF-LEDGER|" TO WS-PFX
        WHEN WS-LINES = 3  MOVE "MF-GEN|"    TO WS-PFX
        WHEN WS-LINES = 4  MOVE "MF-DATE|"   TO WS-PFX
        WHEN WS-LINES = 5  MOVE "MF-PARENT|" TO WS-PFX
        WHEN WS-LINES = WS-MF-EXP-LINES - 1 MOVE "MF-CHAIN|"  TO WS-PFX
        WHEN WS-LINES = WS-MF-EXP-LINES     MOVE "MF-SEAL|"   TO WS-PFX
        WHEN OTHER
            COMPUTE WS-K = WS-LINES - 5
            STRING "MF-SHA|" FUNCTION TRIM(ART-KEY(WS-K)) "|"
                DELIMITED BY SIZE INTO WS-PFX
    END-EVALUATE
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PFX)) TO WS-KLEN
    IF FD-MANIF-REC(1:WS-KLEN) NOT = WS-PFX(1:WS-KLEN)
        OR FD-MANIF-REC(WS-KLEN + 65:) NOT = SPACES
        MOVE "MALFORMED_MANIFEST" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    MOVE FD-MANIF-REC(WS-KLEN + 1:64) TO WS-MF-VAL(WS-LINES)
    EVALUATE WS-LINES
        WHEN 1
            EVALUATE WS-MF-VAL(1)
                WHEN "1"
                    MOVE 1  TO WS-MF-VER
                    MOVE 17 TO WS-MF-EXP-LINES
                    MOVE 10 TO WS-ART-CNT
                WHEN "2"
                    MOVE 2  TO WS-MF-VER
                    MOVE 20 TO WS-MF-EXP-LINES
                    MOVE 13 TO WS-ART-CNT
                WHEN "3"
                    MOVE 3  TO WS-MF-VER
                    MOVE 22 TO WS-MF-EXP-LINES
                    MOVE 15 TO WS-ART-CNT
                WHEN "4"
                    MOVE 4  TO WS-MF-VER
                    MOVE 23 TO WS-MF-EXP-LINES
                    MOVE 16 TO WS-ART-CNT
                WHEN OTHER
                    MOVE "MALFORMED_MANIFEST" TO LK-REASON
            END-EVALUATE
        WHEN 2
            IF WS-MF-VAL(2) NOT = "LEDGERBOL-SYNTHETIC-V3"
                MOVE "MALFORMED_MANIFEST" TO LK-REASON
            END-IF
        WHEN 3 CONTINUE
        WHEN 4 CONTINUE
        WHEN OTHER
            MOVE 0 TO WS-BAD-HEX
            PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 64
                IF NOT ((WS-MF-VAL(WS-LINES)(WS-I:1) >= "0"
                         AND WS-MF-VAL(WS-LINES)(WS-I:1) <= "9")
                     OR (WS-MF-VAL(WS-LINES)(WS-I:1) >= "a"
                         AND WS-MF-VAL(WS-LINES)(WS-I:1) <= "f"))
                    ADD 1 TO WS-BAD-HEX
                END-IF
            END-PERFORM
            IF WS-BAD-HEX > 0
                IF WS-LINES = WS-MF-EXP-LINES
                    MOVE "MALFORMED_SEAL" TO LK-REASON
                ELSE
                    MOVE "MALFORMED_MANIFEST" TO LK-REASON
                END-IF
            END-IF
    END-EVALUATE
    .

CHECK-MASTER-CAP.
    *> Runs before hashing so an oversized master is reported as a cap problem.
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(LK-DIR) "/master/master.g" WS-GEN-X
        DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "INCOMPLETE"     TO LK-STATE
        MOVE "MISSING_MASTER" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-MASTER-SIZE
    IF LK-REASON NOT = SPACES
        CLOSE MAST-FILE
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-PREV-ACCT
    MOVE 0 TO WS-EOF WS-ACCTS WS-MNY-TB
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-ACCTS
                IF WS-ACCTS > 256
                    MOVE "INCOMPLETE"           TO LK-STATE
                    MOVE "ACCOUNT_CAP_EXCEEDED" TO LK-REASON
                    MOVE 1 TO WS-EOF
                ELSE
                    IF WS-FSTAT NOT = "00" OR MAST-ACCT-ID IS NOT NUMERIC
                        OR MAST-BALANCE IS NOT NUMERIC
                        OR (MAST-BALANCE = 0 AND MAST-REC(58:1) = X"0D")
                        MOVE "MALFORMED_MASTER" TO LK-REASON
                        MOVE 1 TO WS-EOF
                    ELSE
                        *> Two rows of one account could show two balances
                        IF MAST-ACCT-ID <= WS-PREV-ACCT
                            MOVE "ACCOUNTS_NOT_IN_ORDER" TO LK-REASON
                            MOVE 1 TO WS-EOF
                        END-IF
                        MOVE MAST-ACCT-ID  TO WS-PREV-ACCT
                        MOVE MAST-ACCT-ID  TO WML-ACCT-ID(WS-ACCTS)
                        MOVE MAST-AGENT-ID TO WML-AGENT-ID(WS-ACCTS)
                        MOVE MAST-STATUS   TO WML-STATUS(WS-ACCTS)
                        MOVE MAST-BALANCE  TO WML-MNY-BAL(WS-ACCTS)
                        ADD MAST-BALANCE TO WS-MNY-TB
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-ADD
                    END-IF
                END-IF
        END-READ
        IF WS-FSTAT(1:1) NOT = "0" AND WS-FSTAT(1:1) NOT = "1"
            MOVE "MALFORMED_MASTER" TO LK-REASON
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE MAST-FILE
    .

CHECK-MASTER-SIZE.
    *> COBOL does not report a last record that is cut off, and reads the next file in
    *> pieces of that size. So the bytes are counted first, up to one record over the cap.
    MOVE WS-PATH TO WS-BLK-PATH
    MOVE 0 TO WS-BYTES
    MOVE "O" TO WS-BLK-OP
    CALL "FILE-BLOCK" USING WS-BLK-OP WS-BLK-PATH WS-BLK-BUF WS-BLK-LEN WS-BLK-ERR
    MOVE "N" TO WS-BLK-OP
    PERFORM UNTIL WS-BLK-ERR NOT = 0 OR WS-BYTES >= 257 * 115
        CALL "FILE-BLOCK" USING WS-BLK-OP WS-BLK-PATH WS-BLK-BUF WS-BLK-LEN WS-BLK-ERR
        IF WS-BLK-LEN = 0 EXIT PERFORM END-IF
        ADD WS-BLK-LEN TO WS-BYTES
    END-PERFORM
    DIVIDE WS-BYTES BY 115 GIVING WS-I REMAINDER WS-REST
    IF WS-BLK-ERR NOT = 0 OR WS-BYTES = 0 OR (WS-REST NOT = 0 AND WS-BYTES < 257 * 115)
        MOVE "MALFORMED_MASTER" TO LK-REASON
    END-IF
    .

CHECK-ARTIFACTS.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WS-ART-CNT OR LK-REASON NOT = SPACES
        MOVE "F" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        STRING FUNCTION TRIM(LK-DIR) "/master/" FUNCTION TRIM(ART-FILE(WS-K)) WS-GEN-X
            DELIMITED BY SIZE INTO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA)) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            MOVE "INCOMPLETE" TO LK-STATE
            STRING "MISSING_" FUNCTION TRIM(ART-KEY(WS-K))
                DELIMITED BY SIZE INTO LK-REASON
        ELSE
            IF WS-SHA-OUT NOT = WS-MF-VAL(WS-K + 5)
                STRING "DIGEST_MISMATCH_" FUNCTION TRIM(ART-KEY(WS-K))
                    DELIMITED BY SIZE INTO LK-REASON
            END-IF
        END-IF
    END-PERFORM
    .

CHECK-SEALS.
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING WS-MF-VAL(5) "|" WS-GEN-X "|" WS-DATE-X "|" WS-MF-VAL(6) "|" WS-MF-VAL(7)
        DELIMITED BY SIZE INTO WS-SHA-DATA
    MOVE 208 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 OR WS-SHA-OUT NOT = WS-MF-VAL(WS-MF-EXP-LINES - 1)
        MOVE "CHAIN_SEAL_MISMATCH" TO LK-REASON
        EXIT PARAGRAPH
    END-IF

    MOVE SPACES TO WS-SHA-DATA
    IF WS-MF-VER = 1
        STRING "MF-V1|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-X "|" WS-DATE-X "|" WS-MF-VAL(5)
               "|" WS-MF-VAL(6)  "|" WS-MF-VAL(7)  "|" WS-MF-VAL(8)  "|" WS-MF-VAL(9)
               "|" WS-MF-VAL(10) "|" WS-MF-VAL(11) "|" WS-MF-VAL(12) "|" WS-MF-VAL(13)
               "|" WS-MF-VAL(14) "|" WS-MF-VAL(15) "|" WS-MF-VAL(16)
            DELIMITED BY SIZE INTO WS-SHA-DATA
        MOVE 822 TO WS-SHA-LEN
    ELSE
        IF WS-MF-VER = 2
            STRING "MF-V2|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-X "|" WS-DATE-X "|" WS-MF-VAL(5)
                   "|" WS-MF-VAL(6)  "|" WS-MF-VAL(7)  "|" WS-MF-VAL(8)  "|" WS-MF-VAL(9)
                   "|" WS-MF-VAL(10) "|" WS-MF-VAL(11) "|" WS-MF-VAL(12) "|" WS-MF-VAL(13)
                   "|" WS-MF-VAL(14) "|" WS-MF-VAL(15) "|" WS-MF-VAL(16) "|" WS-MF-VAL(17)
                   "|" WS-MF-VAL(18) "|" WS-MF-VAL(19)
                DELIMITED BY SIZE INTO WS-SHA-DATA
            MOVE 1017 TO WS-SHA-LEN
        ELSE
            IF WS-MF-VER = 3
                STRING "MF-V3|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-X "|" WS-DATE-X "|" WS-MF-VAL(5)
                       "|" WS-MF-VAL(6)  "|" WS-MF-VAL(7)  "|" WS-MF-VAL(8)  "|" WS-MF-VAL(9)
                       "|" WS-MF-VAL(10) "|" WS-MF-VAL(11) "|" WS-MF-VAL(12) "|" WS-MF-VAL(13)
                       "|" WS-MF-VAL(14) "|" WS-MF-VAL(15) "|" WS-MF-VAL(16) "|" WS-MF-VAL(17)
                       "|" WS-MF-VAL(18) "|" WS-MF-VAL(19) "|" WS-MF-VAL(20) "|" WS-MF-VAL(21)
                    DELIMITED BY SIZE INTO WS-SHA-DATA
                MOVE 1147 TO WS-SHA-LEN
            ELSE
                STRING "MF-V4|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-X "|" WS-DATE-X "|" WS-MF-VAL(5)
                       "|" WS-MF-VAL(6)  "|" WS-MF-VAL(7)  "|" WS-MF-VAL(8)  "|" WS-MF-VAL(9)
                       "|" WS-MF-VAL(10) "|" WS-MF-VAL(11) "|" WS-MF-VAL(12) "|" WS-MF-VAL(13)
                       "|" WS-MF-VAL(14) "|" WS-MF-VAL(15) "|" WS-MF-VAL(16) "|" WS-MF-VAL(17)
                       "|" WS-MF-VAL(18) "|" WS-MF-VAL(19) "|" WS-MF-VAL(20) "|" WS-MF-VAL(21)
                       "|" WS-MF-VAL(22)
                    DELIMITED BY SIZE INTO WS-SHA-DATA
                MOVE 1212 TO WS-SHA-LEN
            END-IF
        END-IF
    END-IF
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 OR WS-SHA-OUT NOT = WS-MF-VAL(WS-MF-EXP-LINES)
        MOVE "MANIFEST_SEAL_MISMATCH" TO LK-REASON
    END-IF
    .

CHECK-SUMMARY.
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(LK-DIR) "/master/summary.g" WS-GEN-X
        DELIMITED BY SIZE INTO WS-PATH
    MOVE SPACES TO SUMMARY-REC
    OPEN INPUT SUM-FILE
    IF WS-FSTAT = "00"
        READ SUM-FILE
            AT END MOVE "MALFORMED_SUMMARY" TO LK-REASON
        END-READ
        IF WS-FSTAT NOT = "00" MOVE "MALFORMED_SUMMARY" TO LK-REASON END-IF
        CLOSE SUM-FILE
    ELSE
        MOVE "MALFORMED_SUMMARY" TO LK-REASON
    END-IF
    IF SUM-RECS-POSTED IS NOT NUMERIC OR SUM-RECS-HELD IS NOT NUMERIC
        OR SUM-RECS-REJECTED IS NOT NUMERIC OR SUM-RECS-SKIPPED IS NOT NUMERIC
        OR SUM-MNY-TRIAL-BAL IS NOT NUMERIC
        MOVE "MALFORMED_SUMMARY" TO LK-REASON
    END-IF
    IF LK-REASON NOT = SPACES EXIT PARAGRAPH END-IF
    IF SUM-GEN-NUM NOT = CTRL-GEN-NUM OR SUM-BUS-DATE NOT = CTRL-BUS-DATE
        OR SUM-CHAIN-HASH NOT = CTRL-CHAIN-HASH OR SUM-DRY-RUN NOT = "N"
        MOVE "SUMMARY_MISMATCH" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    IF SUM-INV-TXN-OK NOT = "Y" OR SUM-INV-TB-OK NOT = "Y"
        OR SUM-INV-ROLL-OK NOT = "Y" OR SUM-INV-CTRL-OK NOT = "Y"
        OR SUM-INV-ESCR-OK NOT = "Y" OR SUM-INV-HASH-OK NOT = "Y"
        OR SUM-INV-ZERO-OK NOT = "Y" OR SUM-MNY-TRIAL-BAL NOT = 0
        MOVE "INVARIANT_FAILED" TO LK-REASON
    END-IF
    .

CHECK-MASTER-AND-MERKLE.
    IF WS-SIZE-ERR NOT = 0 OR WS-MNY-TB NOT = 0
        MOVE "TRIAL_BALANCE_NONZERO" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    IF WS-ACCTS NOT = CTRL-ACCT-COUNT
        MOVE "ACCOUNT_COUNT_MISMATCH" TO LK-REASON
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-PATH FD-MERK-REC
    STRING FUNCTION TRIM(LK-DIR) "/master/merkle.g" WS-GEN-X
        DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "00"
        READ MERK-FILE
            AT END MOVE "MALFORMED_MERKLE" TO LK-REASON
        END-READ
        CLOSE MERK-FILE
    ELSE
        MOVE "MALFORMED_MERKLE" TO LK-REASON
    END-IF
    IF LK-REASON NOT = SPACES EXIT PARAGRAPH END-IF
    MOVE WS-ACCTS TO WS-MST-CNT
    MOVE "B" TO WS-MST-OP
    IF FD-MERK-REC(1:9) = "MST-ROOT|" MOVE "L" TO WS-MST-OP END-IF
    MOVE 1   TO WS-MST-TGT
    CALL "MERKLE-SUM" USING WS-MST-OP WS-MST-CNT WS-MST-TGT WS-MST-LEAVES
                            WS-MST-DEPTH WS-MST-ROOT WS-MST-MNY-SUM
                            WS-MST-PROOF WS-MST-STAT
    IF WS-MST-STAT NOT = 0 OR WS-MST-MNY-SUM NOT = 0
        OR (FD-MERK-REC(1:9) NOT = "MST-RTV2|" AND FD-MERK-REC(1:9) NOT = "MST-ROOT|")
        OR FD-MERK-REC(10:4) NOT = WS-GEN-X
        OR FD-MERK-REC(40:64) NOT = WS-MST-ROOT
        MOVE "MERKLE_ROOT_MISMATCH" TO LK-REASON
    END-IF
    .

CHECK-OPEN-COUNTS.
    MOVE 0 TO WS-OPEN-HOLDS WS-OPEN-PENDS
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(LK-DIR) "/master/holds.g" WS-GEN-X
        DELIMITED BY SIZE INTO WS-PATH
    MOVE 0 TO WS-EOF
    OPEN INPUT ROW-FILE
    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-EOF END-IF
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO HOLD-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF HOLD-REC NOT = SPACES AND HOLD-STATUS = "O"
                    ADD 1 TO WS-OPEN-HOLDS
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(LK-DIR) "/master/pending.g" WS-GEN-X
        DELIMITED BY SIZE INTO WS-PATH
    MOVE 0 TO WS-EOF
    OPEN INPUT ROW-FILE
    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-EOF END-IF
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO PEND-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF PEND-REC NOT = SPACES AND PEND-STATUS = "P"
                    ADD 1 TO WS-OPEN-PENDS
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE
    IF WS-OPEN-HOLDS NOT = CTRL-HOLD-COUNT OR WS-OPEN-PENDS NOT = CTRL-PEND-COUNT
        MOVE "OPEN_ITEM_COUNT_MISMATCH" TO LK-REASON
    END-IF
    .
