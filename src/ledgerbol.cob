>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL.
*> Unified Safe Pure-COBOL CLI Front-Door (Issue #8).
*> - Zero args -> discoverable help (NEVER mutates workspace, NEVER runs init/close)
*> - Strict argument parsing via ARGUMENT-NUMBER/ARGUMENT-VALUE (paths with spaces OK!)
*> - Rejects unknown commands, misspelled flags, duplicates & extra operands (rc=2)
*> - Supports human and strict --json output (exact decimal strings, 0 chatter on stdout)
*>
*> Commands:
*>   ledgerbol help | version
*>   ledgerbol status  [--workspace <dir>] [--json]
*>   ledgerbol receipt [--workspace <dir>] [--out <file>] [--json]
*>   ledgerbol explain <reason-code>
*>   ledgerbol pending [--workspace <dir>]
*>   ledgerbol lookup  --agent <id> --seq <n> --ref <ref> [--workspace <dir>] [--json]

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO WS-CTRL-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO WS-SUM-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MERK-FILE ASSIGN TO WS-MERK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT PEND-FILE ASSIGN TO WS-PEND-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OUT-FILE ASSIGN TO WS-OUT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  SUM-FILE.
COPY "summary-rec.cpy".

FD  MERK-FILE.
01  FD-MERK-REC               PIC X(160).

FD  PEND-FILE.
01  FD-PEND-REC               PIC X(128).

FD  OUT-FILE.
01  FD-OUT-REC                PIC X(1024).

WORKING-STORAGE SECTION.
COPY "pend-rec.cpy".
01  WS-PEND-PATH              PIC X(256) VALUE SPACES.
01  WS-PEND-SHOWN             PIC 9(4) COMP-5 VALUE 0.
01  WS-PEND-HEX               PIC X(64) VALUE SPACES.
01  WS-PEND-ERR               PIC 9 VALUE 0.
01  WS-SAFE-TEXT              PIC X(56) VALUE SPACES.
01  WS-SAFE-I                 PIC 9(4) COMP-5 VALUE 0.
01  WS-UNSAFE                 PIC 9 VALUE 0.
01  WS-BARS                   PIC 9(4) COMP-5 VALUE 0.
01  WS-MNY-BAL                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ED                 PIC Z,ZZZ,ZZZ,ZZZ,ZZ9.99.
01  WS-MNY-PLAIN              PIC Z(12)9.99.
01  WS-BAL-TEXT               PIC X(32) VALUE SPACES.
01  WS-BAL-NOW                PIC X(32) VALUE SPACES.
01  WS-BAL-AFTER              PIC X(32) VALUE SPACES.
01  WS-OVER-LIMIT             PIC 9 VALUE 0.
01  WS-MAST-EOF               PIC 9 VALUE 0.
01  WS-LU-AGENT               PIC X(12) VALUE SPACES.
01  WS-LU-REF                 PIC X(12) VALUE SPACES.
01  WS-LU-SEQ                 PIC 9(6) VALUE 0.
01  WS-LU-TIP                 PIC 9(4) VALUE 0.
01  WS-LU-ANSWER              PIC X(8) VALUE SPACES.
01  WS-LU-GEN                 PIC 9(4) VALUE 0.
01  WS-LU-CODE                PIC X(4) VALUE SPACES.
01  WS-LU-NOTE                PIC X(200) VALUE SPACES.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-CMD                    PIC X(32) VALUE SPACES.
*> Wider than any path taken below, so that a longer one is seen and refused
01  WS-ARG-VAL                PIC X(1024) VALUE SPACES.
01  WS-ARG-UP                 PIC X(1024) VALUE SPACES.
01  WS-EXPECT                 PIC X(1) VALUE "N".

01  WS-WORKSPACE              PIC X(192) VALUE ".".
01  WS-WS-SEEN                PIC 9 VALUE 0.
01  WS-OUT-PATH               PIC X(256) VALUE SPACES.
01  WS-OUT-SEEN               PIC 9 VALUE 0.
01  WS-OUT-LEN                PIC 9(4) COMP-5 VALUE 0.
01  WS-LAST-LINE              PIC X(1024) VALUE SPACES.
01  WS-READ-BACK              PIC X(1024) VALUE SPACES.
01  WS-JSON-MODE              PIC 9 VALUE 0.
01  WS-EXPLAIN-CODE           PIC X(8) VALUE SPACES.

01  WS-CTRL-PATH              PIC X(256) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-SUM-PATH               PIC X(256) VALUE SPACES.
01  WS-MERK-PATH              PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-ACCT-CNT               PIC 9(4) VALUE 0.
01  WS-MST-ROOT               PIC X(64) VALUE "NONE".
01  WS-MF-SEAL                PIC X(64) VALUE "NONE".
01  WS-EVID-STATE             PIC X(24) VALUE "UNVERIFIED-NO-MANIFEST".
01  WS-EVID-REASON            PIC X(32) VALUE SPACES.
01  WS-SUM-OK                 PIC 9 VALUE 0.

01  WS-MNY-EDIT               PIC -(13)9.99.
01  WS-TB-STR                 PIC X(20) VALUE SPACES.
01  WS-TB-JSON                PIC X(24) VALUE SPACES.
01  WS-POST-D                 PIC Z(5)9.
01  WS-POST-S                 PIC X(6) VALUE SPACES.
01  WS-HELD-D                 PIC Z(5)9.
01  WS-HELD-S                 PIC X(6) VALUE SPACES.
01  WS-REJ-D                  PIC Z(5)9.
01  WS-REJ-S                  PIC X(6) VALUE SPACES.
01  WS-SKIP-D                 PIC Z(5)9.
01  WS-SKIP-S                 PIC X(6) VALUE SPACES.
01  WS-JSON-BUF               PIC X(1024) VALUE SPACES.

01  WS-HEX-IN                 PIC X(64) VALUE SPACES.
01  WS-HEX-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-IN-MASTER              PIC 9(4) COMP-5 VALUE 0.
01  WS-HEX-BAD                PIC 9(4) COMP-5 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC = 0
        PERFORM PRINT-HELP
        MOVE 0 TO RETURN-CODE
        STOP RUN
    END-IF

    ACCEPT WS-CMD FROM ARGUMENT-VALUE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-CMD)) TO WS-CMD

    IF WS-ARGC > 1 AND (WS-CMD = "HELP" OR WS-CMD = "--HELP" OR WS-CMD = "-H"
        OR WS-CMD = "VERSION" OR WS-CMD = "--VERSION")
        DISPLAY "USAGE ERROR: " FUNCTION LOWER-CASE(FUNCTION TRIM(WS-CMD))
                " takes no extra operands" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF

    EVALUATE WS-CMD
        WHEN "HELP"
            PERFORM PRINT-HELP
            MOVE 0 TO RETURN-CODE
            STOP RUN
        WHEN "--HELP"
            PERFORM PRINT-HELP
            MOVE 0 TO RETURN-CODE
            STOP RUN
        WHEN "-H"
            PERFORM PRINT-HELP
            MOVE 0 TO RETURN-CODE
            STOP RUN
        WHEN "VERSION"
            PERFORM PRINT-VERSION
            MOVE 0 TO RETURN-CODE
            STOP RUN
        WHEN "--VERSION"
            PERFORM PRINT-VERSION
            MOVE 0 TO RETURN-CODE
            STOP RUN
        WHEN "EXPLAIN"
            IF WS-ARGC NOT = 2
                DISPLAY "USAGE: ledgerbol explain <reason-code> (e.g. E014, E040, H001)"
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            END-IF
            ACCEPT WS-EXPLAIN-CODE FROM ARGUMENT-VALUE
            MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-EXPLAIN-CODE)) TO WS-EXPLAIN-CODE
            PERFORM DO-EXPLAIN
            STOP RUN
        WHEN "STATUS"
            PERFORM PARSE-SNAPSHOT-OPTIONS
            PERFORM LOAD-SNAPSHOT
            PERFORM EMIT-STATUS
            STOP RUN
        WHEN "RECEIPT"
            PERFORM PARSE-SNAPSHOT-OPTIONS
            PERFORM LOAD-SNAPSHOT
            PERFORM EMIT-RECEIPT
            STOP RUN
        WHEN "PENDING"
            PERFORM PARSE-SNAPSHOT-OPTIONS
            IF WS-JSON-MODE = 1
                DISPLAY "CLI USAGE ERROR: pending has no --json output" UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            END-IF
            PERFORM LOAD-SNAPSHOT
            PERFORM EMIT-PENDING
            STOP RUN
        WHEN "LOOKUP"
            PERFORM PARSE-SNAPSHOT-OPTIONS
            IF WS-LU-AGENT = SPACES OR WS-LU-REF = SPACES OR WS-LU-SEQ = 0
                DISPLAY "USAGE: ledgerbol lookup --agent <id> --seq <file-number> --ref <ref>" UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            END-IF
            PERFORM LOAD-SNAPSHOT
            PERFORM EMIT-LOOKUP
            STOP RUN
        WHEN OTHER
            DISPLAY "CLI USAGE ERROR: Unknown command '" FUNCTION TRIM(WS-CMD) "'"
                UPON SYSERR
            DISPLAY "Run 'ledgerbol help' to see safe commands and examples." UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
    END-EVALUATE
    STOP RUN.

PRINT-HELP.
    DISPLAY "ledgerbol 5.5.1 - 100% pure-COBOL post-quantum verifiable research ledger"
    DISPLAY "Synthetic units only. Read-only inspection never mutates authoritative state."
    DISPLAY " "
    DISPLAY "SAFE FRONT-DOOR COMMANDS:"
    DISPLAY "  ledgerbol help                               Show this help (no side effects)"
    DISPLAY "  ledgerbol version                            Show exact version & scope notice"
    DISPLAY "  ledgerbol status  [--workspace <dir>] [--json]  Read-only close cockpit summary"
    DISPLAY "  ledgerbol receipt [--workspace <dir>] [--out <file>] [--json]"
    DISPLAY "                                               Emit reproducible shift receipt"
    DISPLAY "  ledgerbol explain <code>                     Plain-English reason code lookup"
    DISPLAY "  ledgerbol pending [--workspace <dir>]        Every detail of each item awaiting approval"
    DISPLAY "  ledgerbol lookup --agent <id> --seq <file-number> --ref <ref> [--workspace <dir>] [--json]"
    DISPLAY "                                               What became of one payment"
    DISPLAY " "
    DISPLAY "CORE WORKFLOW BINARIES (explicit state transitions):"
    DISPLAY "  bin/ledgerbol-init [YYYYMMDD]                Initialize genesis g0000"
    DISPLAY "  bin/ledgerbol-inbox BUILD|CHECK ...          Package or preflight inbox"
    DISPLAY "  bin/ledgerbol-batch [YYYYMMDD] [DRY-RUN --out-dir <dir>]"
    DISPLAY "  bin/ledgerbol-verify [--checkpoint <file>]   Independent genesis-to-tip replay"
    DISPLAY "  bin/ledgerbol-witness COSIGN|RESUME|...      Sign checkpoints for somebody else's ledger"
    DISPLAY "  bin/ledgerbol-reconcile <A> <uA> <B> <uB> <swap> [--json]"
    DISPLAY "  bin/ledgerbol-inquiry                        3270-style green/amber/mono console"
    DISPLAY "  bin/ledgerbol-mcp --snapshot <dir> --principal <id>"
    DISPLAY "  bin/ledgerbol-lab <LOAN-CREATION|ILLIQUIDITY|AUDIT-SCOPE> [variant]"
    DISPLAY "                                               LOAN-CREATION: BASE STRESS BAD-POST"
    DISPLAY "                                               MERCHANT-SHORT RESERVE-SHORT"
    DISPLAY "                                               ILLIQUIDITY: BASE STRESS  AUDIT-SCOPE: BASE"
    DISPLAY " "
    DISPLAY "EXAMPLE:"
    DISPLAY "  ./bin/ledgerbol status --workspace ./my-bank --json"
    .

PRINT-VERSION.
    DISPLAY "ledgerbol 5.5.1 (100% pure COBOL, GnuCOBOL 3.2, synthetic research units only)"
    .

PARSE-SNAPSHOT-OPTIONS.
    MOVE "N" TO WS-EXPECT
    PERFORM VARYING WS-ARG-I FROM 2 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-ARG-VAL WS-ARG-UP
        ACCEPT WS-ARG-VAL FROM ARGUMENT-VALUE
        MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG-VAL)) TO WS-ARG-UP
        EVALUATE TRUE
            WHEN (WS-EXPECT = "W" OR WS-EXPECT = "O")
                AND (WS-ARG-VAL = SPACES OR WS-ARG-UP(1:2) = "--")
                DISPLAY "CLI USAGE ERROR: Missing value for option" UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            WHEN (WS-EXPECT = "W" AND WS-ARG-VAL(193:) NOT = SPACES)
                OR (WS-EXPECT = "O" AND WS-ARG-VAL(257:) NOT = SPACES)
                *> A path that is cut short can name another ledger
                DISPLAY "CLI USAGE ERROR: Path too long (192 characters for --workspace, 256 for --out)"
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            WHEN WS-EXPECT = "W"
                MOVE FUNCTION TRIM(WS-ARG-VAL) TO WS-WORKSPACE
                MOVE "N" TO WS-EXPECT
            WHEN WS-EXPECT = "O"
                MOVE FUNCTION TRIM(WS-ARG-VAL) TO WS-OUT-PATH
                MOVE "N" TO WS-EXPECT
            WHEN WS-EXPECT = "A" OR WS-EXPECT = "R" OR WS-EXPECT = "S"
                PERFORM TAKE-LOOKUP-VALUE
                MOVE "N" TO WS-EXPECT
            WHEN WS-CMD = "LOOKUP" AND WS-ARG-UP = "--AGENT" AND WS-LU-AGENT = SPACES
                MOVE "A" TO WS-EXPECT
            WHEN WS-CMD = "LOOKUP" AND WS-ARG-UP = "--REF" AND WS-LU-REF = SPACES
                MOVE "R" TO WS-EXPECT
            WHEN WS-CMD = "LOOKUP" AND WS-ARG-UP = "--SEQ" AND WS-LU-SEQ = 0
                MOVE "S" TO WS-EXPECT
            WHEN WS-ARG-UP = "--WORKSPACE"
                IF WS-WS-SEEN = 1
                    DISPLAY "CLI USAGE ERROR: Duplicate --workspace option" UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    STOP RUN
                END-IF
                MOVE 1 TO WS-WS-SEEN
                MOVE "W" TO WS-EXPECT
            WHEN WS-ARG-UP = "--OUT"
                IF WS-CMD NOT = "RECEIPT" OR WS-OUT-SEEN = 1
                    DISPLAY "CLI USAGE ERROR: Invalid or duplicate --out option" UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    STOP RUN
                END-IF
                MOVE 1 TO WS-OUT-SEEN
                MOVE "O" TO WS-EXPECT
            WHEN WS-ARG-UP = "--JSON"
                IF WS-JSON-MODE = 1
                    DISPLAY "CLI USAGE ERROR: Duplicate --json option" UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    STOP RUN
                END-IF
                MOVE 1 TO WS-JSON-MODE
            WHEN OTHER
                DISPLAY "CLI USAGE ERROR: Unrecognized option: " FUNCTION TRIM(WS-ARG-VAL)
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
        END-EVALUATE
    END-PERFORM
    IF WS-EXPECT NOT = "N"
        DISPLAY "CLI USAGE ERROR: Missing value for option" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    .

TAKE-LOOKUP-VALUE.
    IF WS-ARG-UP = "--AGENT" OR WS-ARG-UP = "--SEQ" OR WS-ARG-UP = "--REF"
        OR WS-ARG-UP = "--WORKSPACE" OR WS-ARG-UP = "--JSON"
        DISPLAY "CLI USAGE ERROR: Missing value for option" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    *> A value that would be cut short must not match something else
    IF WS-EXPECT = "S"
        IF FUNCTION TRIM(WS-ARG-VAL) IS NUMERIC AND WS-ARG-VAL(7:) = SPACES
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG-VAL)) TO WS-LU-SEQ
        END-IF
    ELSE
        IF WS-ARG-VAL(13:) = SPACES
            IF WS-EXPECT = "A"
                MOVE WS-ARG-VAL TO WS-LU-AGENT
            ELSE
                MOVE WS-ARG-VAL TO WS-LU-REF
            END-IF
        END-IF
    END-IF
    IF (WS-EXPECT = "S" AND WS-LU-SEQ = 0) OR (WS-EXPECT = "A" AND WS-LU-AGENT = SPACES)
        OR (WS-EXPECT = "R" AND WS-LU-REF = SPACES)
        DISPLAY "CLI USAGE ERROR: Invalid lookup value: " FUNCTION TRIM(WS-ARG-VAL) UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    .

LOAD-SNAPSHOT.
    MOVE SPACES TO WS-CTRL-PATH
    STRING FUNCTION TRIM(WS-WORKSPACE) "/master/control.dat"
        DELIMITED BY SIZE INTO WS-CTRL-PATH
    END-STRING
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SNAPSHOT ERROR: Cannot open " FUNCTION TRIM(WS-CTRL-PATH)
                " (status=" WS-FSTAT ")" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    READ CTRL-FILE
        AT END
            DISPLAY "SNAPSHOT ERROR: Empty " FUNCTION TRIM(WS-CTRL-PATH) UPON SYSERR
            CLOSE CTRL-FILE
            MOVE 4 TO RETURN-CODE
            STOP RUN
    END-READ
    CLOSE CTRL-FILE
    IF CTRL-GEN-NUM IS NOT NUMERIC OR CTRL-BUS-DATE IS NOT NUMERIC
        DISPLAY "SNAPSHOT ERROR: Malformed " FUNCTION TRIM(WS-CTRL-PATH) UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE CTRL-GEN-NUM  TO WS-GEN-STR
    MOVE CTRL-BUS-DATE TO WS-BUS-DATE

    MOVE SPACES TO WS-MAST-PATH WS-SUM-PATH WS-MERK-PATH
    STRING FUNCTION TRIM(WS-WORKSPACE) "/master/master.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING FUNCTION TRIM(WS-WORKSPACE) "/master/summary.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH
    STRING FUNCTION TRIM(WS-WORKSPACE) "/master/merkle.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-MERK-PATH

    *> A missing or malformed summary must never read as a genuine zero count
    MOVE 0 TO WS-SUM-OK
    MOVE SPACES TO SUMMARY-REC
    OPEN INPUT SUM-FILE
    IF WS-FSTAT = "00"
        READ SUM-FILE
            AT END CONTINUE
        END-READ
        IF WS-FSTAT = "00" AND SUM-RECS-POSTED IS NUMERIC
            AND SUM-RECS-HELD IS NUMERIC AND SUM-RECS-REJECTED IS NUMERIC
            AND SUM-RECS-SKIPPED IS NUMERIC
            MOVE 1 TO WS-SUM-OK
        END-IF
        CLOSE SUM-FILE
    END-IF

    MOVE 0 TO WS-EOF WS-MNY-TB WS-ACCT-CNT WS-SIZE-ERR
    MOVE SPACES TO MAST-REC WS-TB-JSON
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SNAPSHOT ERROR: Cannot open " FUNCTION TRIM(WS-MAST-PATH) UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-ACCT-CNT
                IF MAST-BALANCE IS NUMERIC
                    ADD MAST-BALANCE TO WS-MNY-TB
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                ELSE
                    MOVE 1 TO WS-SIZE-ERR
                END-IF
        END-READ
        IF WS-FSTAT(1:1) > "1" MOVE 1 TO WS-EOF WS-SIZE-ERR END-IF
        MOVE SPACES TO MAST-REC
    END-PERFORM
    CLOSE MAST-FILE
    *> A sum over missing or unreadable rows is unknown, never 0.00
    IF CTRL-ACCT-COUNT IS NOT NUMERIC
        MOVE 1 TO WS-SIZE-ERR
    ELSE
        IF WS-ACCT-CNT NOT = CTRL-ACCT-COUNT MOVE 1 TO WS-SIZE-ERR END-IF
    END-IF
    IF WS-SIZE-ERR = 1
        MOVE "UNKNOWN" TO WS-TB-STR
        MOVE "null"    TO WS-TB-JSON
    ELSE
        MOVE WS-MNY-TB TO WS-MNY-EDIT
        MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-TB-STR
        STRING '"' FUNCTION TRIM(WS-TB-STR) '"' DELIMITED BY SIZE INTO WS-TB-JSON
    END-IF

    MOVE "NONE" TO WS-MST-ROOT
    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "00"
        READ MERK-FILE
            NOT AT END
                IF FD-MERK-REC(1:9) = "MST-RTV2|" OR FD-MERK-REC(1:9) = "MST-ROOT|"
                    MOVE FD-MERK-REC(40:64) TO WS-MST-ROOT
                END-IF
        END-READ
        CLOSE MERK-FILE
    END-IF

    CALL "SNAP-CHECK" USING WS-WORKSPACE WS-EVID-STATE WS-EVID-REASON WS-MF-SEAL CTRL-REC
    PERFORM FORMAT-COUNTS
    *> Unverified files may hold any bytes: only real digests are printed
    IF FUNCTION TRIM(WS-EVID-STATE) NOT = "VERIFIED-MANIFEST"
        MOVE CTRL-CHAIN-HASH TO WS-HEX-IN
        PERFORM CHECK-HEX
        IF WS-HEX-BAD > 0 MOVE "MALFORMED" TO CTRL-CHAIN-HASH END-IF
        MOVE WS-MST-ROOT TO WS-HEX-IN
        PERFORM CHECK-HEX
        IF WS-HEX-BAD > 0 AND WS-MST-ROOT NOT = "NONE"
            MOVE "MALFORMED" TO WS-MST-ROOT
        END-IF
    END-IF
    .

CHECK-HEX.
    MOVE 0 TO WS-HEX-BAD
    PERFORM VARYING WS-HEX-I FROM 1 BY 1 UNTIL WS-HEX-I > 64
        IF NOT ((WS-HEX-IN(WS-HEX-I:1) >= "0" AND WS-HEX-IN(WS-HEX-I:1) <= "9")
             OR (WS-HEX-IN(WS-HEX-I:1) >= "a" AND WS-HEX-IN(WS-HEX-I:1) <= "f"))
            ADD 1 TO WS-HEX-BAD
        END-IF
    END-PERFORM
    .

FORMAT-COUNTS.
    IF WS-SUM-OK = 1
        MOVE SUM-RECS-POSTED   TO WS-POST-D
        MOVE SUM-RECS-HELD     TO WS-HELD-D
        MOVE SUM-RECS-REJECTED TO WS-REJ-D
        MOVE SUM-RECS-SKIPPED  TO WS-SKIP-D
        MOVE FUNCTION TRIM(WS-POST-D) TO WS-POST-S
        MOVE FUNCTION TRIM(WS-HELD-D) TO WS-HELD-S
        MOVE FUNCTION TRIM(WS-REJ-D)  TO WS-REJ-S
        MOVE FUNCTION TRIM(WS-SKIP-D) TO WS-SKIP-S
    ELSE
        MOVE "null" TO WS-POST-S WS-HELD-S WS-REJ-S WS-SKIP-S
    END-IF
    .

BUILD-JSON-PAYLOAD.
    MOVE SPACES TO WS-JSON-BUF
    STRING '{"schema":"ledgerbol.receipt.v1","syntheticOnly":true,"readOnly":true,'
           '"generation":"g' WS-GEN-STR '","businessDate":"' WS-BUS-DATE '",'
           '"evidenceState":"' FUNCTION TRIM(WS-EVID-STATE) '",'
           '"evidenceReason":"' FUNCTION TRIM(WS-EVID-REASON) '",'
           '"trialBalance":' FUNCTION TRIM(WS-TB-JSON) ','
           '"counts":{"posted":' FUNCTION TRIM(WS-POST-S)
           ',"held":' FUNCTION TRIM(WS-HELD-S)
           ',"rejected":' FUNCTION TRIM(WS-REJ-S)
           ',"skipped":' FUNCTION TRIM(WS-SKIP-S) '},'
           '"chainSeal":"' FUNCTION TRIM(CTRL-CHAIN-HASH) '",'
           '"merkleSumRoot":"' FUNCTION TRIM(WS-MST-ROOT) '",'
           '"manifestSeal":"' FUNCTION TRIM(WS-MF-SEAL) '"}'
        DELIMITED BY SIZE INTO WS-JSON-BUF
    END-STRING
    .

EMIT-STATUS.
    IF WS-JSON-MODE = 1
        PERFORM BUILD-JSON-PAYLOAD
        DISPLAY FUNCTION TRIM(WS-JSON-BUF)
    ELSE
        DISPLAY "LEDGERBOL CLOSE COCKPIT STATUS (SYNTHETIC UNITS ONLY - READ-ONLY)"
        DISPLAY "  Workspace       : " FUNCTION TRIM(WS-WORKSPACE)
        DISPLAY "  Generation      : g" WS-GEN-STR "   Business Date: " WS-BUS-DATE
        DISPLAY "  Evidence State  : " FUNCTION TRIM(WS-EVID-STATE)
                " (reason: " FUNCTION TRIM(WS-EVID-REASON) ")"
        DISPLAY "  Trial Balance   : " FUNCTION TRIM(WS-TB-STR)
        DISPLAY "  Posted/Held/Rej : " FUNCTION TRIM(WS-POST-S) " / " FUNCTION TRIM(WS-HELD-S)
                " / " FUNCTION TRIM(WS-REJ-S) " (Skipped=" FUNCTION TRIM(WS-SKIP-S) ")"
        DISPLAY "  Chain Seal      : " CTRL-CHAIN-HASH
        DISPLAY "  Merkle Sum Root : " FUNCTION TRIM(WS-MST-ROOT)
        DISPLAY "  Manifest Seal   : " FUNCTION TRIM(WS-MF-SEAL)
        DISPLAY "  Next Step       : Run bin/ledgerbol-verify to independently replay g0000..g" WS-GEN-STR
    END-IF
    MOVE 0 TO RETURN-CODE
    .

REQUIRE-EVIDENCE.
    IF FUNCTION TRIM(WS-EVID-STATE) NOT = "VERIFIED-MANIFEST"
        DISPLAY "WITHHELD: generation g" WS-GEN-STR " is not verified ("
                FUNCTION TRIM(WS-EVID-STATE) ": " FUNCTION TRIM(WS-EVID-REASON) ")" UPON SYSERR
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    .

EMIT-LOOKUP.
    IF WS-JSON-MODE = 1 AND FUNCTION TRIM(WS-EVID-STATE) NOT = "VERIFIED-MANIFEST"
        DISPLAY '{"schema":"ledgerbol.lookup.v1","syntheticOnly":true,"answer":"WITHHELD","generation":"g'
                WS-GEN-STR '","checkedUpTo":null,"reasonCode":"","note":"'
                FUNCTION TRIM(WS-EVID-STATE) ": " FUNCTION TRIM(WS-EVID-REASON) '"}'
    END-IF
    PERFORM REQUIRE-EVIDENCE
    MOVE WS-GEN-STR TO WS-LU-TIP
    CALL "ITEM-LOOKUP" USING WS-WORKSPACE WS-LU-TIP WS-LU-AGENT WS-LU-SEQ WS-LU-REF
        WS-LU-ANSWER WS-LU-GEN WS-LU-CODE WS-LU-NOTE
    IF WS-JSON-MODE = 1
        MOVE SPACES TO WS-JSON-BUF
        STRING '{"schema":"ledgerbol.lookup.v1","syntheticOnly":true,"answer":"'
               FUNCTION TRIM(WS-LU-ANSWER) '","generation":"g' WS-LU-GEN
               '","checkedUpTo":"g' WS-LU-TIP '","reasonCode":"' FUNCTION TRIM(WS-LU-CODE)
               '","note":"' FUNCTION TRIM(WS-LU-NOTE) '"}'
            DELIMITED BY SIZE INTO WS-JSON-BUF
        END-STRING
        IF WS-LU-CODE = SPACES
            MOVE FUNCTION SUBSTITUTE(WS-JSON-BUF, '"reasonCode":" "', '"reasonCode":""') TO WS-JSON-BUF
        END-IF
        IF WS-LU-NOTE = SPACES
            MOVE FUNCTION SUBSTITUTE(WS-JSON-BUF, '"note":" "', '"note":""') TO WS-JSON-BUF
        END-IF
        DISPLAY FUNCTION TRIM(WS-JSON-BUF)
    ELSE
        DISPLAY FUNCTION TRIM(WS-LU-ANSWER) " g" WS-LU-GEN " " WS-LU-CODE
        IF WS-LU-NOTE NOT = SPACES DISPLAY "  " FUNCTION TRIM(WS-LU-NOTE) END-IF
        DISPLAY "  Checked up to g" WS-LU-TIP
    END-IF
    MOVE 0 TO RETURN-CODE
    IF WS-LU-ANSWER = "UNKNOWN" MOVE 1 TO RETURN-CODE END-IF
    .

*> Everything an approver needs, and the line that approves exactly this
EMIT-PENDING.
    PERFORM REQUIRE-EVIDENCE
    MOVE SPACES TO WS-PEND-PATH
    STRING FUNCTION TRIM(WS-WORKSPACE) "/master/pending.g" WS-GEN-STR
        DELIMITED BY SIZE INTO WS-PEND-PATH
    OPEN INPUT PEND-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SNAPSHOT ERROR: Cannot open " FUNCTION TRIM(WS-PEND-PATH) UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    DISPLAY "ITEMS AWAITING APPROVAL in g" WS-GEN-STR " (SYNTHETIC UNITS ONLY)"
    MOVE 0 TO WS-EOF WS-PEND-SHOWN
    PERFORM UNTIL WS-EOF = 1
        READ PEND-FILE INTO PEND-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF PEND-REC NOT = SPACES AND PEND-STATUS = "P"
                    PERFORM SHOW-ONE-PENDING
                END-IF
        END-READ
    END-PERFORM
    CLOSE PEND-FILE
    IF WS-PEND-SHOWN = 0 DISPLAY "  None" END-IF
    MOVE 0 TO RETURN-CODE
    .

SHOW-ONE-PENDING.
    ADD 1 TO WS-PEND-SHOWN
    CALL "PEND-DIGEST" USING PEND-REC WS-PEND-HEX WS-PEND-ERR
    IF WS-PEND-ERR NOT = 0
        DISPLAY "SNAPSHOT ERROR: cannot compute an approval digest" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    PERFORM FIND-PAYER
    MOVE PEND-AMOUNT TO WS-MNY-ED
    DISPLAY " "
    MOVE 0 TO WS-UNSAFE WS-BARS
    MOVE PEND-ID TO WS-SAFE-TEXT
    PERFORM MAKE-SAFE
    DISPLAY "  Reference : " FUNCTION TRIM(WS-SAFE-TEXT TRAILING)
    IF PEND-ID(1:1) = SPACE
        DISPLAY "  WARNING   : the reference starts with a space"
        MOVE 1 TO WS-BARS
    END-IF
    DISPLAY "  Agent     : " PEND-AGENT-ID
    DISPLAY "  Pay from  : " PEND-DR-ACCT "   to: " PEND-CR-ACCT
    DISPLAY "  Amount    : " FUNCTION TRIM(WS-MNY-ED)
    DISPLAY "  Sent      : " PEND-CREATE-DATE "   expires: " PEND-EXPIRY-DATE
    MOVE PEND-MEMO TO WS-SAFE-TEXT
    PERFORM MAKE-SAFE
    DISPLAY "  Memo      : " FUNCTION TRIM(WS-SAFE-TEXT)
    IF PEND-MEMO(1:7) = "RPTGRP|"
        DISPLAY "  Group     : " PEND-MEMO(12:4) " payments held as one decision (rule K="
                PEND-MEMO(19:3) ")"
    END-IF
    IF WS-UNSAFE = 1
        DISPLAY "  WARNING   : a character that cannot be shown safely appears as ?"
    END-IF
    DISPLAY "  Payer has : " FUNCTION TRIM(WS-BAL-NOW) "   after this: " FUNCTION TRIM(WS-BAL-AFTER)
    IF WS-OVER-LIMIT = 1
        DISPLAY "  WARNING   : over the credit limit, would be refused with E016 today"
    END-IF
    DISPLAY "  Digest    : " WS-PEND-HEX
    *> A bar or a leading space in the reference would be lost in the line
    INSPECT PEND-ID TALLYING WS-BARS FOR ALL "|"
    IF WS-UNSAFE = 0 AND WS-BARS = 0
        MOVE PEND-AMOUNT TO WS-MNY-PLAIN
        DISPLAY "  To approve, add this line to the operator file:"
        DISPLAY "  D|" FUNCTION TRIM(PEND-ID TRAILING) "|APR|" PEND-DR-ACCT "|" PEND-CR-ACCT "| |"
                FUNCTION TRIM(WS-MNY-PLAIN) "|0|NONE|" WS-PEND-HEX
    END-IF
    .

*> Printable ASCII only. Other bytes can hide or reorder what a terminal shows.
MAKE-SAFE.
    PERFORM VARYING WS-SAFE-I FROM 1 BY 1 UNTIL WS-SAFE-I > 56
        IF WS-SAFE-TEXT(WS-SAFE-I:1) < " " OR WS-SAFE-TEXT(WS-SAFE-I:1) > "~"
            MOVE "?" TO WS-SAFE-TEXT(WS-SAFE-I:1)
            MOVE 1 TO WS-UNSAFE
        END-IF
    END-PERFORM
    .

FIND-PAYER.
    MOVE "UNKNOWN" TO WS-BAL-NOW WS-BAL-AFTER
    MOVE 0 TO WS-OVER-LIMIT WS-MAST-EOF
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    PERFORM UNTIL WS-MAST-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-MAST-EOF
            NOT AT END
                IF MAST-ACCT-ID = PEND-DR-ACCT
                    MOVE 1 TO WS-MAST-EOF
                    MOVE MAST-BALANCE TO WS-MNY-BAL
                    PERFORM FORMAT-BALANCE
                    MOVE WS-BAL-TEXT TO WS-BAL-NOW
                    ADD PEND-AMOUNT TO WS-MNY-BAL
                        ON SIZE ERROR
                            MOVE 1 TO WS-OVER-LIMIT
                        NOT ON SIZE ERROR
                            PERFORM FORMAT-BALANCE
                            MOVE WS-BAL-TEXT TO WS-BAL-AFTER
                            IF MAST-CLASS = 2 AND WS-MNY-BAL > MAST-CREDIT-LIMIT
                                MOVE 1 TO WS-OVER-LIMIT
                            END-IF
                    END-ADD
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    .

*> A credit balance is money in the account, a debit balance is overdrawn
FORMAT-BALANCE.
    MOVE SPACES TO WS-BAL-TEXT
    MOVE WS-MNY-BAL TO WS-MNY-ED
    IF WS-MNY-BAL > 0
        STRING FUNCTION TRIM(WS-MNY-ED) " OVERDRAWN" DELIMITED BY SIZE INTO WS-BAL-TEXT
    ELSE
        MOVE FUNCTION TRIM(WS-MNY-ED) TO WS-BAL-TEXT
    END-IF
    .

EMIT-RECEIPT.
    PERFORM BUILD-JSON-PAYLOAD
    IF WS-OUT-PATH NOT = SPACES
        *> Replace an earlier receipt or create a file, but nothing else: the
        *> path could name a sealed ledger file
        MOVE SPACES TO FD-OUT-REC
        MOVE 0 TO WS-IN-MASTER
        INSPECT WS-OUT-PATH TALLYING WS-IN-MASTER FOR ALL "master/"
        *> From inside master/ only the name shows a sealed file: holds.g0001
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-OUT-PATH)) TO WS-OUT-LEN
        IF WS-OUT-LEN > 6
            IF WS-OUT-PATH(WS-OUT-LEN - 5:2) = ".g" AND WS-OUT-PATH(WS-OUT-LEN - 3:4) IS NUMERIC
                ADD 1 TO WS-IN-MASTER
            END-IF
        END-IF
        IF WS-OUT-PATH(1:5) = "/dev/"
            *> A device such as /dev/stdout: never read from it
            MOVE "35" TO WS-FSTAT
        ELSE
            OPEN INPUT OUT-FILE
        END-IF
        IF WS-FSTAT NOT = "35"
            IF WS-FSTAT = "00"
                READ OUT-FILE
                    AT END
                        *> An empty file is free to use, unless a close sealed it
                        IF WS-IN-MASTER = 0
                            MOVE "LEDGERBOL REPRODUCIBLE SHIFT R" TO FD-OUT-REC
                        END-IF
                END-READ
                CLOSE OUT-FILE
            END-IF
            IF FD-OUT-REC(1:32) NOT = '{"schema":"ledgerbol.receipt.v1"'
                AND FD-OUT-REC(1:30) NOT = "LEDGERBOL REPRODUCIBLE SHIFT R"
                DISPLAY "RECEIPT ERROR: " FUNCTION TRIM(WS-OUT-PATH)
                        " exists and is not a receipt" UPON SYSERR
                MOVE 4 TO RETURN-CODE
                EXIT PARAGRAPH
            END-IF
        END-IF
        OPEN OUTPUT OUT-FILE
        IF WS-FSTAT NOT = "00"
            DISPLAY "RECEIPT ERROR: Cannot write " FUNCTION TRIM(WS-OUT-PATH) UPON SYSERR
            MOVE 4 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
        IF WS-JSON-MODE = 1
            MOVE WS-JSON-BUF TO FD-OUT-REC
        ELSE
            MOVE "LEDGERBOL REPRODUCIBLE SHIFT RECEIPT (SYNTHETIC UNITS ONLY)" TO FD-OUT-REC
            WRITE FD-OUT-REC
            MOVE SPACES TO FD-OUT-REC
            STRING "GENERATION=" WS-GEN-STR " DATE=" WS-BUS-DATE
                   " EVIDENCE=" FUNCTION TRIM(WS-EVID-STATE)
                   " REASON=" FUNCTION TRIM(WS-EVID-REASON)
                   " TB=" FUNCTION TRIM(WS-TB-STR)
                DELIMITED BY SIZE INTO FD-OUT-REC
            END-STRING
            WRITE FD-OUT-REC
            MOVE SPACES TO FD-OUT-REC
            STRING "CHAIN-SEAL=" CTRL-CHAIN-HASH DELIMITED BY SIZE INTO FD-OUT-REC
            WRITE FD-OUT-REC
            MOVE SPACES TO FD-OUT-REC
            STRING "MERKLE-SUM-ROOT=" FUNCTION TRIM(WS-MST-ROOT) DELIMITED BY SIZE INTO FD-OUT-REC
            WRITE FD-OUT-REC
            MOVE SPACES TO FD-OUT-REC
            STRING "MANIFEST-SEAL=" FUNCTION TRIM(WS-MF-SEAL) DELIMITED BY SIZE INTO FD-OUT-REC
        END-IF
        MOVE FD-OUT-REC TO WS-LAST-LINE
        WRITE FD-OUT-REC
        CLOSE OUT-FILE
        *> CLOSE does not report a full disk: read the last line back. A device
        *> cannot be read back.
        IF WS-OUT-PATH(1:5) NOT = "/dev/"
            MOVE SPACES TO WS-READ-BACK
            MOVE 0 TO WS-EOF
            OPEN INPUT OUT-FILE
            IF WS-FSTAT NOT = "00" MOVE 1 TO WS-EOF END-IF
            PERFORM UNTIL WS-EOF = 1
                READ OUT-FILE INTO WS-READ-BACK
                    AT END MOVE 1 TO WS-EOF
                END-READ
                IF WS-FSTAT(1:1) > "1" MOVE 1 TO WS-EOF END-IF
            END-PERFORM
            CLOSE OUT-FILE
            IF WS-READ-BACK NOT = WS-LAST-LINE
                DISPLAY "RECEIPT ERROR: Cannot write " FUNCTION TRIM(WS-OUT-PATH)
                        " completely" UPON SYSERR
                MOVE 4 TO RETURN-CODE
                EXIT PARAGRAPH
            END-IF
        END-IF
        IF WS-JSON-MODE = 1
            DISPLAY FUNCTION TRIM(WS-JSON-BUF)
        ELSE
            DISPLAY "Wrote reproducible receipt -> " FUNCTION TRIM(WS-OUT-PATH)
        END-IF
    ELSE
        IF WS-JSON-MODE = 1
            DISPLAY FUNCTION TRIM(WS-JSON-BUF)
        ELSE
            PERFORM EMIT-STATUS
        END-IF
    END-IF
    MOVE 0 TO RETURN-CODE
    .

DO-EXPLAIN.
    EVALUATE FUNCTION TRIM(WS-EXPLAIN-CODE)
        WHEN "E001"
            DISPLAY "E001: Missing, malformed or misplaced H header. Entire inbox file rejected."
        WHEN "E002"
            DISPLAY "E002: Header agent ID does not match the inbox file name. Entire file rejected."
        WHEN "E003"
            DISPLAY "E003: Identical replay skipped idempotently (same seq and exact inbox digest)."
        WHEN "E004"
            DISPLAY "E004: Missing or malformed T trailer, or a detail after it. Entire file rejected."
        WHEN "E005"
            DISPLAY "E005: Trailer detail count mismatch. Entire inbox file rejected; rebuild via ledgerbol-inbox."
        WHEN "E006"
            DISPLAY "E006: Trailer amount sum mismatch, or a sum too large to hold. Entire file rejected."
        WHEN "E007"
            DISPLAY "E007: Trailer account hash mismatch. Entire file rejected; rebuild via ledgerbol-inbox."
        WHEN "E008"
            DISPLAY "E008: Non-numeric field, unknown record type or over 256 details (file rejected), or unknown code (record)."
        WHEN "E010"
            DISPLAY "E010: Unknown debit or credit account. Check the account numbers."
        WHEN "E011"
            DISPLAY "E011: Debit account is frozen (status F). Operator must unfreeze (UFR) before debiting."
        WHEN "E012"
            DISPLAY "E012: Debit or credit account is suspended (S) or closed (C)."
        WHEN "E013"
            DISPLAY "E013: Debit account belongs to another agent, or a direct entry on escrow account 29000000."
        WHEN "E014"
            DISPLAY "E014: Single-transaction guardrail cap exceeded. Split payment or request operator LIM update."
        WHEN "E015"
            DISPLAY "E015: Daily velocity guardrail cap exceeded. Wait for next business day or update LIM."
        WHEN "E016"
            DISPLAY "E016: Insufficient funds or credit/overdraft limit exceeded."
        WHEN "E017"
            DISPLAY "E017: Amount must be greater than 0.00."
        WHEN "E018"
            DISPLAY "E018: Compound or split group refused as a whole: unbalanced, an invalid leg, or over a limit."
        WHEN "E020"
            DISPLAY "E020: Escrow hold not found or no longer open."
        WHEN "E021"
            DISPLAY "E021: Duplicate hold, approval or reversal ID, or 256 items already open."
        WHEN "E022"
            DISPLAY "E022: Unauthorized escrow capture/release, or payer attempted early cancel of active HTLC."
        WHEN "E030"
            DISPLAY "E030: Approval ID not found or no longer pending."
        WHEN "E031"
            DISPLAY "E031: Operator-only transaction code sent by another agent."
        WHEN "E032"
            DISPLAY "E032: Account cannot be closed: system account, balance not 0.00, or open holds."
        WHEN "E033"
            DISPLAY "E033: Entry cannot be reversed: not in the previous generation, an escrow entry, or over 64 legs."
        WHEN "E034"
            DISPLAY "E034: Approval digest missing or for other details. Look at the item again (ledgerbol pending)."
        WHEN "E035"
            DISPLAY "E035: This agent already used the reference for a payment (last 30 closes) or it waits for approval. Look it up before sending again."
        WHEN "E040"
            DISPLAY "E040: Missing or invalid post-quantum signature, unknown algorithm or leaf-index mismatch."
        WHEN "E041"
            DISPLAY "E041: Insufficient distinct valid M-of-N post-quantum operator signatures."
        WHEN "E042"
            DISPLAY "E042: HTLC preimage SHA-256 mismatch or malformed 64-hex hashlock."
        WHEN "E043"
            DISPLAY "E043: Invalid PQ key rotation height (must be 1..10) or malformed 64-hex root."
        WHEN "E044"
            DISPLAY "E044: Conflicting retry (same batch sequence reused with DIFFERENT inbox digest)."
        WHEN "E045"
            DISPLAY "E045: Principal or PQ key root is explicitly revoked in schedules/revoked.dat."
        WHEN "E046"
            DISPLAY "E046: PQ v2 cross-ledger replay, purpose mismatch, or expired signature envelope."
        WHEN "E047"
            DISPLAY "E047: POLICY|STRICT violation (unsigned principal, v1 downgrade, or SHA-512 dual-hash mismatch)."
        WHEN "H001"
            DISPLAY "H001: Held in HITL approval suspense queue. Awaiting operator APR or REJ in next batch."
        WHEN "H002"
            DISPLAY "H002: Repeating payment group held for approval (same payee/amount count > K). Decide once (ledgerbol pending)."
        WHEN "L001"
            DISPLAY "L001: Money-lab transfer refused: the loan is above the cap of 5 times the bank's capital."
        WHEN "L002"
            DISPLAY "L002: Money-lab interbank return refused: merchant funds insufficient at Bank B."
        WHEN "L003"
            DISPLAY "L003: Money-lab interbank return refused: Bank B settlement reserves insufficient."
        WHEN OTHER
            DISPLAY "Unknown reason code: " FUNCTION TRIM(WS-EXPLAIN-CODE) UPON SYSERR
            MOVE 2 TO RETURN-CODE
            EXIT PARAGRAPH
    END-EVALUATE
    MOVE 0 TO RETURN-CODE
    .
