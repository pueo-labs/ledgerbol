>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-RECONCILE.
*> 100% Pure-COBOL Dual-Ledger Synthetic Settlement Reconciler (Wave 19 / Issue #5).
*> Independently inspects two offline COBOL clearinghouse nodes settling distinct
*> synthetic units (per-asset conservation; never offsets unit A against unit B),
*> classifies each swap into FINAL, REFUNDED, or UNRESOLVED, and emits a secret-free
*> human or schema-versioned --json dual receipt.
*>
*> FINAL and REFUNDED need two different ledgers, each with a VERIFIED-MANIFEST newest
*> generation, and exactly one hold and one hashlock for the swap in each. Everything
*> else is UNRESOLVED. History before the newest generation is not replayed: run
*> ledgerbol-verify on both nodes for that.
*>
*> Usage:
*>   bin/ledgerbol-reconcile <node-a> <unit-a> <node-b> <unit-b> <swap-id> [--json]

ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS PLAIN-TEXT IS " " THRU "!" "#" THRU "[" "]" THRU "~".
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO WS-CTRL-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT HOLD-FILE ASSIGN TO WS-HOLD-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT HTLC-FILE ASSIGN TO WS-HTLC-PATH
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

FD  HOLD-FILE.
01  FD-HOLD-REC               PIC X(128).

FD  HTLC-FILE.
01  FD-HTLC-REC               PIC X(80).

FD  SUM-FILE.
COPY "summary-rec.cpy".

WORKING-STORAGE SECTION.
COPY "hold-rec.cpy".

01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-NODE-A                 PIC X(192) VALUE SPACES.
01  WS-UNIT-A                 PIC X(16) VALUE SPACES.
01  WS-NODE-B                 PIC X(192) VALUE SPACES.
01  WS-UNIT-B                 PIC X(16) VALUE SPACES.
01  WS-SWAP-ID                PIC X(12) VALUE SPACES.
01  WS-LONG-ARG               PIC X(4096) VALUE SPACES.
01  WS-MAX                    PIC 9(4) COMP-5 VALUE 0.
01  WS-JSON-MODE              PIC 9 VALUE 0.

01  WS-CUR-DIR                PIC X(192) VALUE SPACES.
01  WS-CTRL-PATH              PIC X(256) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-HOLD-PATH              PIC X(256) VALUE SPACES.
01  WS-HTLC-PATH              PIC X(256) VALUE SPACES.
01  WS-SUM-PATH               PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-SNAP-STATE             PIC X(24) VALUE SPACES.
01  WS-SNAP-REASON            PIC X(32) VALUE SPACES.
01  WS-SNAP-SEAL              PIC X(64) VALUE SPACES.
01  WS-CTRL                   PIC X(160) VALUE SPACES.
01  WS-ROWS                   PIC 9(9) COMP-5 VALUE 0.
01  WS-LOW-GEN                PIC 9(4) VALUE 0.
01  WS-LOW-SEAL               PIC X(64) VALUE SPACES.
01  WS-SAME-LEDGER            PIC 9 VALUE 0.
01  WS-HEX-MODE               PIC X(1) VALUE "D".
01  WS-HEX-BYTES              PIC X(4096) VALUE SPACES.
01  WS-HEX-LEN                PIC 9(4) COMP-5 VALUE 32.
01  WS-HEX-TEXT               PIC X(8192) VALUE SPACES.
01  WS-HEX-ERR                PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

*> Per-node inspected state
01  WS-G-GEN                  PIC 9(4) VALUE 0.
01  WS-G-SEAL                 PIC X(64) VALUE SPACES.
01  WS-G-MNY-TB               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-G-HSTAT                PIC X(1) VALUE "?".
01  WS-G-MNY-AMT              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-G-LOCK                 PIC X(64) VALUE SPACES.
01  WS-G-OK                   PIC 9 VALUE 0.
01  WS-G-NOTE                 PIC X(80) VALUE SPACES.

01  WS-A-GEN                  PIC 9(4) VALUE 0.
01  WS-A-SEAL                 PIC X(64) VALUE SPACES.
01  WS-A-MNY-TB               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-A-HSTAT                PIC X(1) VALUE "?".
01  WS-A-MNY-AMT              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-A-LOCK                 PIC X(64) VALUE SPACES.
01  WS-A-OK                   PIC 9 VALUE 0.
01  WS-A-NOTE                 PIC X(80) VALUE SPACES.

01  WS-B-GEN                  PIC 9(4) VALUE 0.
01  WS-B-SEAL                 PIC X(64) VALUE SPACES.
01  WS-B-MNY-TB               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-B-HSTAT                PIC X(1) VALUE "?".
01  WS-B-MNY-AMT              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-B-LOCK                 PIC X(64) VALUE SPACES.
01  WS-B-OK                   PIC 9 VALUE 0.
01  WS-B-NOTE                 PIC X(80) VALUE SPACES.

01  WS-VERDICT                PIC X(16) VALUE "UNRESOLVED".
01  WS-REASON                 PIC X(96) VALUE SPACES.
01  WS-LOCK-MATCH             PIC X(5) VALUE "false".
01  WS-MNY-EDIT               PIC -(13)9.99.
01  WS-AMT-A-S                PIC X(20) VALUE SPACES.
01  WS-AMT-B-S                PIC X(20) VALUE SPACES.
01  WS-TB-A-S                 PIC X(20) VALUE SPACES.
01  WS-TB-B-S                 PIC X(20) VALUE SPACES.
01  WS-OUT-LINE               PIC X(1024) VALUE SPACES.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC < 5 OR WS-ARGC > 6
        DISPLAY "USAGE: ledgerbol-reconcile <node-a> <unit-a> <node-b> <unit-b> <swap-id> [--json]"
            UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE 192 TO WS-MAX
    PERFORM TAKE-ARGUMENT
    MOVE WS-LONG-ARG TO WS-NODE-A
    MOVE 16 TO WS-MAX
    PERFORM TAKE-ARGUMENT
    MOVE WS-LONG-ARG TO WS-UNIT-A
    MOVE 192 TO WS-MAX
    PERFORM TAKE-ARGUMENT
    MOVE WS-LONG-ARG TO WS-NODE-B
    MOVE 16 TO WS-MAX
    PERFORM TAKE-ARGUMENT
    MOVE WS-LONG-ARG TO WS-UNIT-B
    MOVE 12 TO WS-MAX
    PERFORM TAKE-ARGUMENT
    MOVE WS-LONG-ARG TO WS-SWAP-ID
    IF WS-ARGC = 6
        MOVE SPACES TO WS-LONG-ARG
        ACCEPT WS-LONG-ARG FROM ARGUMENT-VALUE
        IF FUNCTION UPPER-CASE(WS-LONG-ARG) = "--JSON"
            MOVE 1 TO WS-JSON-MODE
        ELSE
            DISPLAY "RECONCILE USAGE ERROR: Unknown option " FUNCTION TRIM(WS-LONG-ARG) UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
    END-IF

    *> Inspect Node A independently (per-asset conservation for UNIT-A)
    MOVE WS-NODE-A TO WS-CUR-DIR
    PERFORM INSPECT-ONE-NODE
    MOVE WS-G-GEN     TO WS-A-GEN
    MOVE WS-G-SEAL    TO WS-A-SEAL
    MOVE WS-G-MNY-TB  TO WS-A-MNY-TB
    MOVE WS-G-HSTAT   TO WS-A-HSTAT
    MOVE WS-G-MNY-AMT TO WS-A-MNY-AMT
    MOVE WS-G-LOCK    TO WS-A-LOCK
    MOVE WS-G-OK      TO WS-A-OK
    MOVE WS-G-NOTE    TO WS-A-NOTE

    *> Inspect Node B independently (per-asset conservation for UNIT-B)
    MOVE WS-NODE-B TO WS-CUR-DIR
    PERFORM INSPECT-ONE-NODE
    MOVE WS-G-GEN     TO WS-B-GEN
    MOVE WS-G-SEAL    TO WS-B-SEAL
    MOVE WS-G-MNY-TB  TO WS-B-MNY-TB
    MOVE WS-G-HSTAT   TO WS-B-HSTAT
    MOVE WS-G-MNY-AMT TO WS-B-MNY-AMT
    MOVE WS-G-LOCK    TO WS-B-LOCK
    MOVE WS-G-OK      TO WS-B-OK
    MOVE WS-G-NOTE    TO WS-B-NOTE

    *> Classify dual-ledger settlement verdict (never auto-credits unresolved leg!)
    MOVE "UNRESOLVED" TO WS-VERDICT
    MOVE "false" TO WS-LOCK-MATCH
    IF WS-A-LOCK NOT = SPACES AND WS-A-LOCK = WS-B-LOCK
        MOVE "true" TO WS-LOCK-MATCH
    END-IF
    IF WS-A-OK = 1 AND WS-B-OK = 1 PERFORM CHECK-DIFFERENT-LEDGERS END-IF

    EVALUATE TRUE
        WHEN WS-SIZE-ERR NOT = 0
            MOVE "UNRESOLVED" TO WS-VERDICT
            MOVE "Arithmetic overflow detected while computing per-asset trial balance" TO WS-REASON
        WHEN WS-A-OK = 0
            MOVE "UNRESOLVED" TO WS-VERDICT
            STRING "Node A: " FUNCTION TRIM(WS-A-NOTE) DELIMITED BY SIZE INTO WS-REASON
        WHEN WS-B-OK = 0
            MOVE "UNRESOLVED" TO WS-VERDICT
            STRING "Node B: " FUNCTION TRIM(WS-B-NOTE) DELIMITED BY SIZE INTO WS-REASON
        WHEN WS-SAME-LEDGER = 1
            MOVE "UNRESOLVED" TO WS-VERDICT
            MOVE "Both nodes are the same ledger or copies of it, so one leg would count twice" TO WS-REASON
        WHEN WS-A-MNY-TB NOT = 0 OR WS-B-MNY-TB NOT = 0
            MOVE "UNRESOLVED" TO WS-VERDICT
            MOVE "Per-asset trial balance violation on one or both nodes" TO WS-REASON
        WHEN WS-LOCK-MATCH = "false"
            MOVE "UNRESOLVED" TO WS-VERDICT
            MOVE "HTLC hashlocks missing or mismatched across Node A and Node B" TO WS-REASON
        WHEN WS-A-HSTAT = "C" AND WS-B-HSTAT = "C"
            MOVE "FINAL" TO WS-VERDICT
            MOVE "Both synthetic legs captured under matching hashlock with 0.00 per-asset TB" TO WS-REASON
        WHEN (WS-A-HSTAT = "E" OR WS-A-HSTAT = "R")
             AND (WS-B-HSTAT = "E" OR WS-B-HSTAT = "R")
            MOVE "REFUNDED" TO WS-VERDICT
            MOVE "Both synthetic legs expired or released cleanly back to original payers" TO WS-REASON
        WHEN OTHER
            MOVE "UNRESOLVED" TO WS-VERDICT
            MOVE "Asymmetric or in-flight swap state; manual reconciliation or timeout wait required" TO WS-REASON
    END-EVALUATE

    MOVE WS-A-MNY-AMT TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-AMT-A-S
    MOVE WS-B-MNY-AMT TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-AMT-B-S
    MOVE WS-A-MNY-TB  TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-TB-A-S
    MOVE WS-B-MNY-TB  TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-TB-B-S

    IF WS-JSON-MODE = 1
        MOVE SPACES TO WS-OUT-LINE
        STRING '{"schema":"ledgerbol.dual_receipt.v1","syntheticOnly":true,'
               '"swapId":"' FUNCTION TRIM(WS-SWAP-ID) '",'
               '"verdict":"' FUNCTION TRIM(WS-VERDICT) '",'
               '"hashlockMatch":' FUNCTION TRIM(WS-LOCK-MATCH) ','
               '"reason":"' FUNCTION TRIM(WS-REASON) '",'
               '"nodeA":{"unit":"' FUNCTION TRIM(WS-UNIT-A) '","gen":"g' WS-A-GEN
               '","holdStatus":"' WS-A-HSTAT '","amount":"' FUNCTION TRIM(WS-AMT-A-S)
               '","trialBalance":"' FUNCTION TRIM(WS-TB-A-S)
               '","chainSeal":"' WS-A-SEAL '"},'
               '"nodeB":{"unit":"' FUNCTION TRIM(WS-UNIT-B) '","gen":"g' WS-B-GEN
               '","holdStatus":"' WS-B-HSTAT '","amount":"' FUNCTION TRIM(WS-AMT-B-S)
               '","trialBalance":"' FUNCTION TRIM(WS-TB-B-S)
               '","chainSeal":"' WS-B-SEAL '"}}'
            DELIMITED BY SIZE INTO WS-OUT-LINE
        END-STRING
        DISPLAY FUNCTION TRIM(WS-OUT-LINE)
    ELSE
        DISPLAY "LEDGERBOL DUAL-LEDGER RECONCILIATION RECEIPT (SYNTHETIC UNITS ONLY)"
        DISPLAY "  Swap ID        : " FUNCTION TRIM(WS-SWAP-ID)
        DISPLAY "  Verdict        : " FUNCTION TRIM(WS-VERDICT)
        DISPLAY "  Hashlock Match : " FUNCTION TRIM(WS-LOCK-MATCH)
        DISPLAY "  Explanation    : " FUNCTION TRIM(WS-REASON)
        DISPLAY "  Node A [" FUNCTION TRIM(WS-UNIT-A) "] : gen=g" WS-A-GEN
                " status=" WS-A-HSTAT " amt=" FUNCTION TRIM(WS-AMT-A-S)
                " tb=" FUNCTION TRIM(WS-TB-A-S) " seal=" WS-A-SEAL(1:16) "..."
        DISPLAY "  Node B [" FUNCTION TRIM(WS-UNIT-B) "] : gen=g" WS-B-GEN
                " status=" WS-B-HSTAT " amt=" FUNCTION TRIM(WS-AMT-B-S)
                " tb=" FUNCTION TRIM(WS-TB-B-S) " seal=" WS-B-SEAL(1:16) "..."
    END-IF

    IF WS-VERDICT = "UNRESOLVED"
        MOVE 3 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

*> An argument that is cut names another ledger or swap. A quote, a backslash or a
*> control character in a unit or swap ID would break the JSON.
TAKE-ARGUMENT.
    MOVE SPACES TO WS-LONG-ARG
    ACCEPT WS-LONG-ARG FROM ARGUMENT-VALUE
    IF WS-LONG-ARG(1:1) = SPACE OR WS-LONG-ARG(WS-MAX + 1:) NOT = SPACES
        OR (WS-MAX < 192 AND WS-LONG-ARG IS NOT PLAIN-TEXT)
        DISPLAY "RECONCILE USAGE ERROR: a node path has 1 to 192 characters, a unit 1 to 16 and a "
                "swap ID 1 to 12. None begins with a space, and units and swap IDs are plain ASCII "
                "without quotes or backslashes" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    .

*> The seal of a generation binds everything before it. If both nodes have the same seal
*> at the newest generation that both reached, one is a copy of the other. Generation 0
*> cannot tell: every ledger that starts on the same date has the same one.
CHECK-DIFFERENT-LEDGERS.
    MOVE SPACES TO WS-SUM-PATH
    IF WS-A-GEN <= WS-B-GEN
        MOVE WS-A-GEN  TO WS-LOW-GEN
        MOVE WS-A-SEAL TO WS-LOW-SEAL
        STRING FUNCTION TRIM(WS-NODE-B) "/master/summary.g" WS-LOW-GEN DELIMITED BY SIZE INTO WS-SUM-PATH
    ELSE
        MOVE WS-B-GEN  TO WS-LOW-GEN
        MOVE WS-B-SEAL TO WS-LOW-SEAL
        STRING FUNCTION TRIM(WS-NODE-A) "/master/summary.g" WS-LOW-GEN DELIMITED BY SIZE INTO WS-SUM-PATH
    END-IF
    MOVE SPACES TO SUM-CHAIN-HASH
    OPEN INPUT SUM-FILE
    IF WS-FSTAT = "00"
        READ SUM-FILE END-READ
        IF WS-FSTAT NOT = "00" MOVE SPACES TO SUM-CHAIN-HASH END-IF
        CLOSE SUM-FILE
    END-IF
    EVALUATE TRUE
        WHEN SUM-CHAIN-HASH = WS-LOW-SEAL
            MOVE 1 TO WS-SAME-LEDGER
        WHEN SUM-CHAIN-HASH = SPACES AND WS-A-GEN <= WS-B-GEN
            MOVE 0 TO WS-B-OK
            MOVE "an older summary that shows it is another ledger cannot be read" TO WS-B-NOTE
        WHEN SUM-CHAIN-HASH = SPACES
            MOVE 0 TO WS-A-OK
            MOVE "an older summary that shows it is another ledger cannot be read" TO WS-A-NOTE
    END-EVALUATE
    .

*> WS-G-OK is 1 only for verified evidence with exactly one hold and one hashlock for
*> the swap. Else WS-G-NOTE has the reason. Of unverified evidence no figure is used.
INSPECT-ONE-NODE.
    MOVE 0 TO WS-G-OK WS-G-GEN WS-G-MNY-TB WS-G-MNY-AMT
    MOVE "?" TO WS-G-HSTAT
    MOVE SPACES TO WS-G-SEAL WS-G-LOCK WS-CTRL
    MOVE "the control file cannot be read" TO WS-G-NOTE

    MOVE SPACES TO WS-CTRL-PATH
    STRING FUNCTION TRIM(WS-CUR-DIR) "/master/control.dat" DELIMITED BY SIZE INTO WS-CTRL-PATH
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        EXIT PARAGRAPH
    END-IF
    READ CTRL-FILE
        AT END
            CLOSE CTRL-FILE
            EXIT PARAGRAPH
    END-READ
    MOVE CTRL-REC TO WS-CTRL
    CLOSE CTRL-FILE
    CALL "SNAP-CHECK" USING WS-CUR-DIR WS-SNAP-STATE WS-SNAP-REASON WS-SNAP-SEAL WS-CTRL
    IF WS-SNAP-STATE NOT = "VERIFIED-MANIFEST"
        MOVE SPACES TO WS-G-NOTE
        STRING FUNCTION TRIM(WS-SNAP-STATE) " (" FUNCTION TRIM(WS-SNAP-REASON) ")"
            DELIMITED BY SIZE INTO WS-G-NOTE
        EXIT PARAGRAPH
    END-IF
    MOVE WS-CTRL(1:4)   TO WS-G-GEN
    MOVE WS-CTRL(77:64) TO WS-G-SEAL

    MOVE SPACES TO WS-MAST-PATH WS-HOLD-PATH WS-HTLC-PATH
    STRING FUNCTION TRIM(WS-CUR-DIR) "/master/master.g" WS-G-GEN DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING FUNCTION TRIM(WS-CUR-DIR) "/master/holds.g"  WS-G-GEN DELIMITED BY SIZE INTO WS-HOLD-PATH
    STRING FUNCTION TRIM(WS-CUR-DIR) "/master/htlc.g"   WS-G-GEN DELIMITED BY SIZE INTO WS-HTLC-PATH

    MOVE "a ledger file cannot be read" TO WS-G-NOTE
    OPEN INPUT MAST-FILE
    PERFORM UNTIL WS-FSTAT NOT = "00"
        READ MAST-FILE
            NOT AT END
                ADD MAST-BALANCE TO WS-G-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
        END-READ
    END-PERFORM
    IF WS-FSTAT NOT = "10" EXIT PARAGRAPH END-IF
    CLOSE MAST-FILE

    MOVE 0 TO WS-ROWS
    OPEN INPUT HOLD-FILE
    PERFORM UNTIL WS-FSTAT NOT = "00"
        READ HOLD-FILE INTO HOLD-REC
            NOT AT END
                IF HOLD-ID = WS-SWAP-ID
                    ADD 1 TO WS-ROWS
                    MOVE HOLD-STATUS TO WS-G-HSTAT
                    IF HOLD-AMOUNT IS NUMERIC
                        MOVE HOLD-AMOUNT TO WS-G-MNY-AMT
                    ELSE
                        MOVE "?" TO WS-G-HSTAT
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    IF WS-FSTAT NOT = "10" EXIT PARAGRAPH END-IF
    CLOSE HOLD-FILE
    IF WS-ROWS NOT = 1 OR (WS-G-HSTAT NOT = "O" AND WS-G-HSTAT NOT = "C"
        AND WS-G-HSTAT NOT = "R" AND WS-G-HSTAT NOT = "E")
        MOVE "?" TO WS-G-HSTAT
        MOVE 0 TO WS-G-MNY-AMT
        MOVE "it needs exactly one well-formed hold for this swap" TO WS-G-NOTE
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-ROWS WS-HEX-ERR
    OPEN INPUT HTLC-FILE
    PERFORM UNTIL WS-FSTAT NOT = "00"
        READ HTLC-FILE
            NOT AT END
                IF FD-HTLC-REC(1:12) = WS-SWAP-ID
                    ADD 1 TO WS-ROWS
                    MOVE FD-HTLC-REC(13:64) TO WS-G-LOCK WS-HEX-TEXT
                    CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
                    IF FD-HTLC-REC(77:) NOT = SPACES MOVE 1 TO WS-HEX-ERR END-IF
                END-IF
        END-READ
    END-PERFORM
    IF WS-FSTAT NOT = "10" EXIT PARAGRAPH END-IF
    CLOSE HTLC-FILE
    IF WS-ROWS NOT = 1 OR WS-HEX-ERR NOT = 0
        MOVE SPACES TO WS-G-LOCK
        MOVE "it needs exactly one well-formed hashlock for this swap" TO WS-G-NOTE
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-G-OK
    .
