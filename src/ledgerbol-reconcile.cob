>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-RECONCILE.
*> 100% Pure-COBOL Dual-Ledger Synthetic Settlement Reconciler (Wave 19 / Issue #5).
*> Independently inspects two offline COBOL clearinghouse nodes settling distinct
*> synthetic units (per-asset conservation; never offsets unit A against unit B),
*> classifies each swap into FINAL, REFUNDED, or UNRESOLVED, and emits a secret-free
*> human or schema-versioned --json dual receipt.
*>
*> Usage:
*>   bin/ledgerbol-reconcile <node-a> <unit-a> <node-b> <unit-b> <swap-id> [--json]

ENVIRONMENT DIVISION.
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

WORKING-STORAGE SECTION.
COPY "hold-rec.cpy".

01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-NODE-A                 PIC X(192) VALUE SPACES.
01  WS-UNIT-A                 PIC X(16) VALUE SPACES.
01  WS-NODE-B                 PIC X(192) VALUE SPACES.
01  WS-UNIT-B                 PIC X(16) VALUE SPACES.
01  WS-SWAP-ID                PIC X(12) VALUE SPACES.
01  WS-OPT                    PIC X(16) VALUE SPACES.
01  WS-JSON-MODE              PIC 9 VALUE 0.

01  WS-CUR-DIR                PIC X(192) VALUE SPACES.
01  WS-CTRL-PATH              PIC X(256) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-HOLD-PATH              PIC X(256) VALUE SPACES.
01  WS-HTLC-PATH              PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

*> Per-node inspected state
01  WS-G-GEN                  PIC 9(4) VALUE 0.
01  WS-G-SEAL                 PIC X(64) VALUE SPACES.
01  WS-G-MNY-TB               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-G-HSTAT                PIC X(1) VALUE "?".
01  WS-G-MNY-AMT              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-G-LOCK                 PIC X(64) VALUE SPACES.
01  WS-G-OK                   PIC 9 VALUE 0.

01  WS-A-GEN                  PIC 9(4) VALUE 0.
01  WS-A-SEAL                 PIC X(64) VALUE SPACES.
01  WS-A-MNY-TB               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-A-HSTAT                PIC X(1) VALUE "?".
01  WS-A-MNY-AMT              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-A-LOCK                 PIC X(64) VALUE SPACES.
01  WS-A-OK                   PIC 9 VALUE 0.

01  WS-B-GEN                  PIC 9(4) VALUE 0.
01  WS-B-SEAL                 PIC X(64) VALUE SPACES.
01  WS-B-MNY-TB               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-B-HSTAT                PIC X(1) VALUE "?".
01  WS-B-MNY-AMT              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-B-LOCK                 PIC X(64) VALUE SPACES.
01  WS-B-OK                   PIC 9 VALUE 0.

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
    ACCEPT WS-NODE-A  FROM ARGUMENT-VALUE
    ACCEPT WS-UNIT-A  FROM ARGUMENT-VALUE
    ACCEPT WS-NODE-B  FROM ARGUMENT-VALUE
    ACCEPT WS-UNIT-B  FROM ARGUMENT-VALUE
    ACCEPT WS-SWAP-ID FROM ARGUMENT-VALUE
    IF WS-ARGC = 6
        ACCEPT WS-OPT FROM ARGUMENT-VALUE
        IF FUNCTION UPPER-CASE(FUNCTION TRIM(WS-OPT)) = "--JSON"
            MOVE 1 TO WS-JSON-MODE
        ELSE
            DISPLAY "RECONCILE USAGE ERROR: Unknown option " FUNCTION TRIM(WS-OPT) UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
    END-IF

    *> Inspect Node A independently (per-asset conservation for UNIT-A)
    MOVE FUNCTION TRIM(WS-NODE-A) TO WS-CUR-DIR
    PERFORM INSPECT-ONE-NODE
    MOVE WS-G-GEN     TO WS-A-GEN
    MOVE WS-G-SEAL    TO WS-A-SEAL
    MOVE WS-G-MNY-TB  TO WS-A-MNY-TB
    MOVE WS-G-HSTAT   TO WS-A-HSTAT
    MOVE WS-G-MNY-AMT TO WS-A-MNY-AMT
    MOVE WS-G-LOCK    TO WS-A-LOCK
    MOVE WS-G-OK      TO WS-A-OK

    *> Inspect Node B independently (per-asset conservation for UNIT-B)
    MOVE FUNCTION TRIM(WS-NODE-B) TO WS-CUR-DIR
    PERFORM INSPECT-ONE-NODE
    MOVE WS-G-GEN     TO WS-B-GEN
    MOVE WS-G-SEAL    TO WS-B-SEAL
    MOVE WS-G-MNY-TB  TO WS-B-MNY-TB
    MOVE WS-G-HSTAT   TO WS-B-HSTAT
    MOVE WS-G-MNY-AMT TO WS-B-MNY-AMT
    MOVE WS-G-LOCK    TO WS-B-LOCK
    MOVE WS-G-OK      TO WS-B-OK

    *> Classify dual-ledger settlement verdict (never auto-credits unresolved leg!)
    MOVE "UNRESOLVED" TO WS-VERDICT
    MOVE "false" TO WS-LOCK-MATCH
    IF WS-A-LOCK NOT = SPACES AND WS-A-LOCK = WS-B-LOCK
        MOVE "true" TO WS-LOCK-MATCH
    END-IF

    EVALUATE TRUE
        WHEN WS-SIZE-ERR NOT = 0
            MOVE "UNRESOLVED" TO WS-VERDICT
            MOVE "Arithmetic overflow detected while computing per-asset trial balance" TO WS-REASON
        WHEN WS-A-OK = 0 OR WS-B-OK = 0
            MOVE "UNRESOLVED" TO WS-VERDICT
            MOVE "One or both offline node snapshots are unreadable or missing" TO WS-REASON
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

INSPECT-ONE-NODE.
    MOVE 0 TO WS-G-OK WS-G-GEN WS-G-MNY-TB WS-G-MNY-AMT
    MOVE "?" TO WS-G-HSTAT
    MOVE SPACES TO WS-G-SEAL WS-G-LOCK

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
    CLOSE CTRL-FILE
    MOVE CTRL-GEN-NUM    TO WS-G-GEN
    MOVE CTRL-CHAIN-HASH TO WS-G-SEAL

    MOVE SPACES TO WS-MAST-PATH WS-HOLD-PATH WS-HTLC-PATH
    STRING FUNCTION TRIM(WS-CUR-DIR) "/master/master.g" WS-G-GEN DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING FUNCTION TRIM(WS-CUR-DIR) "/master/holds.g"  WS-G-GEN DELIMITED BY SIZE INTO WS-HOLD-PATH
    STRING FUNCTION TRIM(WS-CUR-DIR) "/master/htlc.g"   WS-G-GEN DELIMITED BY SIZE INTO WS-HTLC-PATH

    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD MAST-BALANCE TO WS-G-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    MOVE 1 TO WS-G-OK

    OPEN INPUT HOLD-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ HOLD-FILE INTO HOLD-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FUNCTION TRIM(HOLD-ID) = FUNCTION TRIM(WS-SWAP-ID)
                        MOVE HOLD-STATUS TO WS-G-HSTAT
                        MOVE HOLD-AMOUNT TO WS-G-MNY-AMT
                    END-IF
            END-READ
        END-PERFORM
        CLOSE HOLD-FILE
    END-IF

    OPEN INPUT HTLC-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ HTLC-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FUNCTION TRIM(FD-HTLC-REC(1:12)) = FUNCTION TRIM(WS-SWAP-ID)
                        MOVE FD-HTLC-REC(13:64) TO WS-G-LOCK
                    END-IF
            END-READ
        END-PERFORM
        CLOSE HTLC-FILE
    END-IF
    .
