>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-MCP.
*> 100% Pure-COBOL Local Read-Only MCP Stdio Server (Issues #3 and #11).
*> Dual-era: stateless MCP 2026-07-28 (server/discover, per-request _meta) and
*> the legacy 2025-11-25 initialize handshake, scoped to this stdio process.
*> Receipts are returned only when SNAP-CHECK reports VERIFIED-MANIFEST. Any
*> other evidence state is returned explicitly as a tool error (isError true).
*> Strict newline-delimited JSON-RPC 2.0 on stdin/stdout; diagnostics on SYSERR only.
*> Never writes to the ledger, never reads inbox/schedules/keys, strictly scoped to
*> an explicit immutable snapshot directory and principal identity.
*>
*> Usage:
*>   bin/ledgerbol-mcp --snapshot <dir> --principal <agent-id|AUDITOR>

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT MCP-IN ASSIGN TO KEYBOARD
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-IN-STAT.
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
    SELECT REJ-FILE ASSIGN TO WS-REJ-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  MCP-IN.
01  MCP-IN-REC                PIC X(2048).

FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  SUM-FILE.
COPY "summary-rec.cpy".

FD  MERK-FILE.
01  FD-MERK-REC               PIC X(160).

FD  REJ-FILE.
01  FD-REJ-REC                PIC X(160).

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-VAL                PIC X(256) VALUE SPACES.
01  WS-LONG-ARG               PIC X(4096) VALUE SPACES.
01  WS-ARG-UP                 PIC X(256) VALUE SPACES.
01  WS-EXPECT                 PIC X(1) VALUE "N".
01  WS-SNAP-DIR               PIC X(192) VALUE SPACES.
01  WS-PRINCIPAL              PIC X(12) VALUE SPACES.

01  WS-IN-STAT                PIC XX VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-IN-EOF                 PIC 9 VALUE 0.
01  WS-SPLIT                  PIC 9 VALUE 0.
01  WS-SPLIT-SEEN             PIC 9 VALUE 0.
01  WS-ESC-IN                 PIC X(64) VALUE SPACES.
01  WS-ESC-OUT                PIC X(400) VALUE SPACES.
01  WS-ESC-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ESC-N                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ESC-P                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ESC-HEX                PIC X(2) VALUE SPACES.
01  WS-ESC-PRINC              PIC X(80) VALUE SPACES.
01  WS-ESC-DTL                PIC X(400) VALUE SPACES.

01  WS-CTRL-PATH              PIC X(256) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-SUM-PATH               PIC X(256) VALUE SPACES.
01  WS-MERK-PATH              PIC X(256) VALUE SPACES.
01  WS-REJ-PATH               PIC X(256) VALUE SPACES.

01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-CHAIN-SEAL             PIC X(64) VALUE SPACES.
01  WS-MST-ROOT               PIC X(64) VALUE "NONE".
01  WS-MF-SEAL                PIC X(64) VALUE "NONE".
01  WS-MF-SEAL-2              PIC X(64) VALUE "NONE".
01  WS-EVID-STATE             PIC X(24) VALUE "INVALID".
01  WS-EVID-REASON            PIC X(32) VALUE "NOT_CHECKED".
01  WS-REJ-TOTAL              PIC 9(6) VALUE 0.
01  WS-REJ-SCOPE              PIC X(8) VALUE "COMPLETE".
01  WS-REJ-CAP                PIC 9(4) COMP-5 VALUE 128.
01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-ACCT-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-ACCT-TBL.
    05 WS-ACCT-ITEM OCCURS 256 TIMES.
       10 MA-ACCT-ID          PIC 9(8).
       10 MA-AGENT-ID         PIC X(12).
       10 MA-STATUS           PIC X(1).
       10 MA-MNY-BAL          PIC S9(13)V99 COMP-3.
       10 MA-MNY-CR-LIM       PIC S9(13)V99 COMP-3.
       10 MA-LAST-SEQ         PIC 9(6).

01  WS-REJ-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-REJ-TBL.
    05 WS-REJ-ITEM OCCURS 128 TIMES.
       10 MR-AGENT-ID         PIC X(12).
       10 MR-REF              PIC X(12).
       10 MR-CODE             PIC X(4).
       10 MR-DETAIL           PIC X(64).

*> JSON-RPC frame parsing & response buffers
01  WS-LINE                   PIC X(2048) VALUE SPACES.
01  WS-LINE-LEN               PIC 9(4) COMP-5 VALUE 0.
01  WS-LEGACY-ERA             PIC 9 VALUE 0.

*> Values captured by the path-aware scanner. Each slot is matched on its full
*> JSON path, so a nested "name" (for example clientInfo.name) never matches.
01  WS-SLOT-TBL.
    05 WS-SLOT OCCURS 13 TIMES.
       10 SL-KIND             PIC X(1).
       10 SL-LEN              PIC 9(4) COMP-5.
       10 SL-VAL              PIC X(64).
01  WS-ESC-STATUS             PIC X(8) VALUE SPACES.
01  WS-ESC-CODE               PIC X(48) VALUE SPACES.
01  WS-U8-I                   PIC 9(4) COMP-5 VALUE 0.
01  WS-U8-NEED                PIC 9(4) COMP-5 VALUE 0.
01  WS-U8-LO                  PIC X(1) VALUE X"80".
01  WS-U8-HI                  PIC X(1) VALUE X"BF".
01  WS-U8-CH                  PIC X(1) VALUE SPACE.
01  WS-REQ-ID                 PIC X(66) VALUE "null".
01  WS-REQ-ACCT               PIC X(64) VALUE SPACES.
01  WS-REQ-PRINC              PIC X(64) VALUE SPACES.

01  JS-POS                    PIC 9(4) COMP-5 VALUE 0.
01  JS-BEG                    PIC 9(4) COMP-5 VALUE 0.
01  JS-LEN                    PIC 9(4) COMP-5 VALUE 0.
01  JS-DEPTH                  PIC 9(4) COMP-5 VALUE 0.
01  JS-ERR                    PIC 9 VALUE 0.
01  JS-DUP                    PIC 9 VALUE 0.
01  JS-DONE                   PIC 9 VALUE 0.
01  JS-ESC                    PIC 9 VALUE 0.
01  JS-KIND                   PIC X(1) VALUE SPACE.
01  JS-CH                     PIC X(1) VALUE SPACE.
01  JS-WANT                   PIC X(1) VALUE "V".
01  JS-IDX                    PIC 9(4) COMP-5 VALUE 0.
01  JS-DIGITS                 PIC 9(4) COMP-5 VALUE 0.
01  JS-STACK.
    05 JS-LVL OCCURS 16 TIMES.
       10 JS-TYPE             PIC X(1).
       10 JS-KEY              PIC X(48).

01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-SEL-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-REJ-MATCH              PIC 9(4) COMP-5 VALUE 0.
01  WS-REJ-CODE-OUT           PIC X(8) VALUE "NONE".
01  WS-REJ-DTL-OUT            PIC X(64) VALUE "No exceptions in generation".
01  WS-HAS-TRAVERSAL          PIC 9 VALUE 0.

01  WS-MNY-EDIT               PIC -(13)9.99.
01  WS-BAL-STR                PIC X(20) VALUE SPACES.
01  WS-LIM-STR                PIC X(20) VALUE SPACES.
01  WS-TB-STR                 PIC X(20) VALUE SPACES.
01  WS-SEQ-DISP               PIC Z(5)9.
01  WS-POST-DISP              PIC Z(5)9.
01  WS-HELD-DISP              PIC Z(5)9.
01  WS-REJ-DISP               PIC Z(5)9.
01  WS-SKIP-DISP              PIC Z(5)9.
01  WS-NOTICE-SCOPE           PIC X(8) VALUE "COMPLETE".
01  WS-REJ-TOT-DISP           PIC Z(5)9.
01  WS-RESP                   PIC X(4096) VALUE SPACES.
01  WS-RESULT-HEAD            PIC X(160) VALUE
    '"resultType":"complete","_meta":{"io.modelcontextprotocol/serverInfo":{"name":"ledgerbol-mcp","version":"5.4.0"}}'.

PROCEDURE DIVISION.
MAIN-PARA.
    PERFORM PARSE-ARGS
    PERFORM LOAD-IMMUTABLE-SNAPSHOT

    OPEN INPUT MCP-IN
    IF WS-IN-STAT NOT = "00"
        DISPLAY "LEDGERBOL-MCP FATAL: Cannot open stdin (status=" WS-IN-STAT ")"
            UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE 0 TO WS-IN-EOF
    PERFORM UNTIL WS-IN-EOF = 1
        MOVE SPACES TO MCP-IN-REC
        READ MCP-IN
            AT END
                MOVE 1 TO WS-IN-EOF
            NOT AT END
                *> The runtime splits a line longer than the record. Its pieces
                *> are one refused frame, never requests of their own.
                IF WS-IN-STAT = "06"
                    MOVE 1 TO WS-SPLIT
                    MOVE 1 TO WS-SPLIT-SEEN
                ELSE
                    MOVE 0 TO WS-SPLIT
                END-IF
                IF WS-SPLIT = 0
                    IF WS-SPLIT-SEEN = 1
                        PERFORM EMIT-ERR-OVERSIZED
                        MOVE 0 TO WS-SPLIT-SEEN
                    ELSE
                        MOVE MCP-IN-REC TO WS-LINE
                        IF FUNCTION TRIM(WS-LINE) NOT = SPACES
                            PERFORM HANDLE-JSONRPC-FRAME
                        END-IF
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    IF WS-SPLIT-SEEN = 1
        PERFORM EMIT-ERR-OVERSIZED
    END-IF
    CLOSE MCP-IN
    MOVE 0 TO RETURN-CODE
    STOP RUN.

PARSE-ARGS.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    MOVE "N" TO WS-EXPECT
    PERFORM VARYING WS-ARG-I FROM 1 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-LONG-ARG WS-ARG-UP
        ACCEPT WS-LONG-ARG FROM ARGUMENT-VALUE
        *> A path that is cut names another ledger
        IF WS-LONG-ARG(193:) NOT = SPACES
            DISPLAY "MCP USAGE ERROR: argument " WS-ARG-I " is longer than 192 characters" UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
        MOVE WS-LONG-ARG TO WS-ARG-VAL
        MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG-VAL)) TO WS-ARG-UP
        EVALUATE TRUE
            WHEN WS-EXPECT = "S"
                MOVE FUNCTION TRIM(WS-ARG-VAL) TO WS-SNAP-DIR
                MOVE "N" TO WS-EXPECT
            WHEN WS-EXPECT = "P"
                IF FUNCTION LENGTH(FUNCTION TRIM(WS-ARG-VAL)) > 12
                    DISPLAY "MCP USAGE ERROR: Principal is longer than 12 characters"
                        UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    STOP RUN
                END-IF
                MOVE WS-ARG-UP TO WS-PRINCIPAL
                MOVE "N" TO WS-EXPECT
            WHEN WS-ARG-UP = "--SNAPSHOT"
                MOVE "S" TO WS-EXPECT
            WHEN WS-ARG-UP = "--PRINCIPAL"
                MOVE "P" TO WS-EXPECT
            WHEN OTHER
                DISPLAY "MCP USAGE ERROR: Unknown argument: " FUNCTION TRIM(WS-ARG-VAL)
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
        END-EVALUATE
    END-PERFORM
    IF WS-EXPECT NOT = "N" OR WS-SNAP-DIR = SPACES OR WS-PRINCIPAL = SPACES
        DISPLAY "USAGE: ledgerbol-mcp --snapshot <dir> --principal <agent-id|AUDITOR>"
            UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    .

LOAD-IMMUTABLE-SNAPSHOT.
    MOVE SPACES TO WS-CTRL-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/control.dat"
        DELIMITED BY SIZE INTO WS-CTRL-PATH
    END-STRING
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "MCP FATAL: Cannot open snapshot control.dat (status=" WS-FSTAT ")"
            UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    READ CTRL-FILE
        AT END
            DISPLAY "MCP FATAL: Empty snapshot control.dat" UPON SYSERR
            CLOSE CTRL-FILE
            MOVE 4 TO RETURN-CODE
            STOP RUN
    END-READ
    CLOSE CTRL-FILE

    CALL "SNAP-CHECK" USING WS-SNAP-DIR WS-EVID-STATE WS-EVID-REASON WS-MF-SEAL CTRL-REC
    IF CTRL-GEN-NUM IS NUMERIC AND CTRL-BUS-DATE IS NUMERIC
        MOVE CTRL-GEN-NUM  TO WS-GEN-STR
        MOVE CTRL-BUS-DATE TO WS-BUS-DATE
    END-IF
    IF FUNCTION TRIM(WS-EVID-STATE) = "VERIFIED-MANIFEST"
        PERFORM LOAD-VERIFIED-ARTIFACTS
    END-IF
    *> Check again after loading: files that changed underneath us are not evidence
    IF FUNCTION TRIM(WS-EVID-STATE) = "VERIFIED-MANIFEST"
        CALL "SNAP-CHECK" USING WS-SNAP-DIR WS-EVID-STATE WS-EVID-REASON WS-MF-SEAL-2
            CTRL-REC
        IF WS-MF-SEAL-2 NOT = WS-MF-SEAL
            MOVE "INVALID"          TO WS-EVID-STATE
            MOVE "SNAPSHOT_CHANGED" TO WS-EVID-REASON
        END-IF
    END-IF
    IF FUNCTION TRIM(WS-EVID-STATE) NOT = "VERIFIED-MANIFEST"
        DISPLAY "MCP NOTICE: receipts withheld, evidenceState=" FUNCTION TRIM(WS-EVID-STATE)
                " reason=" FUNCTION TRIM(WS-EVID-REASON) UPON SYSERR
    END-IF
    .

LOAD-VERIFIED-ARTIFACTS.
    MOVE CTRL-CHAIN-HASH  TO WS-CHAIN-SEAL
    MOVE SPACES TO WS-MAST-PATH WS-SUM-PATH WS-MERK-PATH WS-REJ-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/master.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/summary.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/merkle.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-MERK-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/rejects.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-REJ-PATH

    OPEN INPUT SUM-FILE
    IF WS-FSTAT = "00"
        READ SUM-FILE
            AT END PERFORM MARK-LOAD-FAILED
        END-READ
        CLOSE SUM-FILE
    ELSE
        PERFORM MARK-LOAD-FAILED
    END-IF

    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "00"
        READ MERK-FILE
            AT END PERFORM MARK-LOAD-FAILED
            NOT AT END MOVE FD-MERK-REC(40:64) TO WS-MST-ROOT
        END-READ
        CLOSE MERK-FILE
    ELSE
        PERFORM MARK-LOAD-FAILED
    END-IF

    MOVE 0 TO WS-EOF WS-ACCT-CNT WS-MNY-TB
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        PERFORM MARK-LOAD-FAILED
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-ACCT-CNT >= 256
                    *> SNAP-CHECK already refuses this; never truncate silently
                    PERFORM MARK-LOAD-FAILED
                    MOVE 1 TO WS-EOF
                ELSE
                    ADD 1 TO WS-ACCT-CNT
                    MOVE MAST-ACCT-ID      TO MA-ACCT-ID(WS-ACCT-CNT)
                    MOVE MAST-AGENT-ID     TO MA-AGENT-ID(WS-ACCT-CNT)
                    MOVE MAST-STATUS       TO MA-STATUS(WS-ACCT-CNT)
                    MOVE MAST-BALANCE      TO MA-MNY-BAL(WS-ACCT-CNT)
                    MOVE MAST-CREDIT-LIMIT TO MA-MNY-CR-LIM(WS-ACCT-CNT)
                    MOVE MAST-LAST-SEQ     TO MA-LAST-SEQ(WS-ACCT-CNT)
                    ADD MAST-BALANCE TO WS-MNY-TB
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    IF WS-SIZE-ERR NOT = 0
        PERFORM MARK-LOAD-FAILED
    END-IF

    *> The reject register may legitimately exceed the table. Count every row so
    *> a partial list is always labeled and never answers "no exceptions".
    MOVE 0 TO WS-EOF WS-REJ-CNT WS-REJ-TOTAL
    MOVE "COMPLETE" TO WS-REJ-SCOPE
    OPEN INPUT REJ-FILE
    IF WS-FSTAT NOT = "00"
        PERFORM MARK-LOAD-FAILED
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ REJ-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF REJ-CODE NOT = SPACES
                    ADD 1 TO WS-REJ-TOTAL
                    IF WS-REJ-CNT < WS-REJ-CAP
                        ADD 1 TO WS-REJ-CNT
                        MOVE REJ-AGENT-ID     TO MR-AGENT-ID(WS-REJ-CNT)
                        MOVE REJ-TXN-REF      TO MR-REF(WS-REJ-CNT)
                        MOVE REJ-CODE         TO MR-CODE(WS-REJ-CNT)
                        MOVE REJ-DETAIL(1:64) TO MR-DETAIL(WS-REJ-CNT)
                    ELSE
                        MOVE "PARTIAL" TO WS-REJ-SCOPE
                    END-IF
                END-IF
        END-READ
        IF WS-FSTAT(1:1) NOT = "0" AND WS-FSTAT(1:1) NOT = "1"
            PERFORM MARK-LOAD-FAILED
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE REJ-FILE
    .

ESCAPE-JSON.
    *> Ledger text is data. Quotes, backslashes, controls and every byte above
    *> ASCII leave as JSON escapes, so stored text cannot break a response.
    MOVE SPACES TO WS-ESC-OUT
    MOVE 1 TO WS-ESC-P
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ESC-IN TRAILING)) TO WS-ESC-N
    PERFORM VARYING WS-ESC-I FROM 1 BY 1 UNTIL WS-ESC-I > WS-ESC-N
        EVALUATE TRUE
            WHEN WS-ESC-IN(WS-ESC-I:1) = '"' OR WS-ESC-IN(WS-ESC-I:1) = "\"
                MOVE "\" TO WS-ESC-OUT(WS-ESC-P:1)
                MOVE WS-ESC-IN(WS-ESC-I:1) TO WS-ESC-OUT(WS-ESC-P + 1:1)
                ADD 2 TO WS-ESC-P
            WHEN WS-ESC-IN(WS-ESC-I:1) < SPACE OR WS-ESC-IN(WS-ESC-I:1) > "~"
                MOVE FUNCTION HEX-OF(WS-ESC-IN(WS-ESC-I:1)) TO WS-ESC-HEX
                MOVE "\u00" TO WS-ESC-OUT(WS-ESC-P:4)
                MOVE WS-ESC-HEX TO WS-ESC-OUT(WS-ESC-P + 4:2)
                ADD 6 TO WS-ESC-P
            WHEN OTHER
                MOVE WS-ESC-IN(WS-ESC-I:1) TO WS-ESC-OUT(WS-ESC-P:1)
                ADD 1 TO WS-ESC-P
        END-EVALUATE
    END-PERFORM
    .

MARK-LOAD-FAILED.
    MOVE "INVALID"              TO WS-EVID-STATE
    MOVE "ARTIFACT_LOAD_FAILED" TO WS-EVID-REASON
    .

HANDLE-JSONRPC-FRAME.
    *> Slots: 1 id, 2 method, 3 params.name, 4 account, 5 principal,
    *> 6 generation, 7 _meta protocolVersion, 8 _meta clientCapabilities,
    *> 9 unknown tool argument seen, 10 jsonrpc, and the containers
    *> 11 params, 12 params.arguments, 13 params._meta
    MOVE "null" TO WS-REQ-ID
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-LINE TRAILING)) TO WS-LINE-LEN
    IF WS-LINE-LEN > 1800
        PERFORM EMIT-ERR-OVERSIZED
        EXIT PARAGRAPH
    END-IF

    PERFORM SCAN-JSON-FRAME
    IF JS-ERR = 0 PERFORM CHECK-UTF8 END-IF
    IF JS-ERR = 1
        PERFORM EMIT-ERR-PARSE
        EXIT PARAGRAPH
    END-IF

    *> A request without an id is a notification: never answer it. Anything else
    *> must say exactly "jsonrpc":"2.0"
    IF SL-KIND(1) = SPACE AND SL-KIND(2) = "S" AND JS-DUP = 0
        EXIT PARAGRAPH
    END-IF
    IF (SL-KIND(1) = "S" OR SL-KIND(1) = "N") AND SL-LEN(1) <= 64 AND SL-LEN(1) > 0
        IF SL-KIND(1) = "S"
            MOVE SPACES TO WS-REQ-ID
            STRING '"' SL-VAL(1)(1:SL-LEN(1)) '"' DELIMITED BY SIZE INTO WS-REQ-ID
        ELSE
            MOVE SL-VAL(1) TO WS-REQ-ID
        END-IF
    ELSE
        PERFORM EMIT-ERR-REQUEST
        EXIT PARAGRAPH
    END-IF
    IF JS-DUP = 1 OR SL-KIND(2) NOT = "S" OR SL-LEN(2) = 0
        OR SL-KIND(10) NOT = "S" OR SL-VAL(10) NOT = "2.0"
        PERFORM EMIT-ERR-REQUEST
        EXIT PARAGRAPH
    END-IF
    IF (SL-KIND(11) NOT = SPACE AND SL-KIND(11) NOT = "O")
        OR (SL-KIND(12) NOT = SPACE AND SL-KIND(12) NOT = "O")
        OR (SL-KIND(13) NOT = SPACE AND SL-KIND(13) NOT = "O")
        PERFORM EMIT-ERR-ARGS
        EXIT PARAGRAPH
    END-IF

    *> Path traversal tokens are refused in any tool argument value, known or not
    IF WS-HAS-TRAVERSAL > 0
        PERFORM EMIT-ERR-TRAVERSAL
        EXIT PARAGRAPH
    END-IF

    IF FUNCTION TRIM(SL-VAL(2)) = "initialize" AND SL-KIND(7) = SPACE
        MOVE 1 TO WS-LEGACY-ERA
        PERFORM RESPOND-INITIALIZE
        EXIT PARAGRAPH
    END-IF

    *> Era selection: any modern _meta key means stateless 2026-07-28 rules
    IF SL-KIND(7) NOT = SPACE OR SL-KIND(8) NOT = SPACE OR WS-LEGACY-ERA = 0
        IF SL-KIND(7) NOT = "S" OR SL-KIND(8) NOT = "O"
            PERFORM EMIT-ERR-META
            EXIT PARAGRAPH
        END-IF
        IF FUNCTION TRIM(SL-VAL(7)) NOT = "2026-07-28"
            PERFORM EMIT-ERR-VERSION
            EXIT PARAGRAPH
        END-IF
    ELSE
        IF FUNCTION TRIM(SL-VAL(2)) = "ping"
            PERFORM RESPOND-PING
            EXIT PARAGRAPH
        END-IF
    END-IF

    EVALUATE FUNCTION TRIM(SL-VAL(2))
        WHEN "server/discover"
            PERFORM RESPOND-DISCOVER
        WHEN "tools/list"
            PERFORM RESPOND-TOOLS-LIST
        WHEN "tools/call"
            PERFORM RESPOND-TOOLS-CALL
        WHEN OTHER
            PERFORM EMIT-ERR-METHOD
    END-EVALUATE
    .

CHECK-UTF8.
    *> RFC 3629: no stray or missing continuation bytes, overlong forms,
    *> surrogates or values past U+10FFFF. The id is echoed, so this matters.
    MOVE 0 TO WS-U8-NEED
    PERFORM VARYING WS-U8-I FROM 1 BY 1 UNTIL WS-U8-I > WS-LINE-LEN OR JS-ERR = 1
        MOVE WS-LINE(WS-U8-I:1) TO WS-U8-CH
        IF WS-U8-NEED > 0
            IF WS-U8-CH < WS-U8-LO OR WS-U8-CH > WS-U8-HI MOVE 1 TO JS-ERR END-IF
            SUBTRACT 1 FROM WS-U8-NEED
            MOVE X"80" TO WS-U8-LO
            MOVE X"BF" TO WS-U8-HI
        ELSE
            EVALUATE TRUE
                WHEN WS-U8-CH < X"80"
                    CONTINUE
                WHEN WS-U8-CH >= X"C2" AND WS-U8-CH <= X"DF"
                    MOVE 1 TO WS-U8-NEED
                WHEN WS-U8-CH >= X"E0" AND WS-U8-CH <= X"EF"
                    MOVE 2 TO WS-U8-NEED
                    IF WS-U8-CH = X"E0" MOVE X"A0" TO WS-U8-LO END-IF
                    IF WS-U8-CH = X"ED" MOVE X"9F" TO WS-U8-HI END-IF
                WHEN WS-U8-CH >= X"F0" AND WS-U8-CH <= X"F4"
                    MOVE 3 TO WS-U8-NEED
                    IF WS-U8-CH = X"F0" MOVE X"90" TO WS-U8-LO END-IF
                    IF WS-U8-CH = X"F4" MOVE X"8F" TO WS-U8-HI END-IF
                WHEN OTHER
                    MOVE 1 TO JS-ERR
            END-EVALUATE
        END-IF
    END-PERFORM
    IF WS-U8-NEED > 0 MOVE 1 TO JS-ERR END-IF
    MOVE X"80" TO WS-U8-LO
    MOVE X"BF" TO WS-U8-HI
    .

SCAN-JSON-FRAME.
    *> Strict single-pass JSON recognizer (RFC 8259) with bounded depth 16.
    *> JS-WANT: V value, A value or ], K key or }, k key, C colon, E , or close
    INITIALIZE WS-SLOT-TBL
    MOVE SPACES TO JS-STACK
    MOVE 0 TO JS-ERR JS-DUP JS-DONE JS-DEPTH WS-HAS-TRAVERSAL
    MOVE 1 TO JS-POS
    MOVE "V" TO JS-WANT
    IF WS-LINE(1:1) NOT = "{"
        MOVE 1 TO JS-ERR
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL JS-POS > WS-LINE-LEN OR JS-ERR = 1
        MOVE WS-LINE(JS-POS:1) TO JS-CH
        EVALUATE TRUE
            WHEN JS-CH = SPACE OR JS-CH = X"09" OR JS-CH = X"0D"
                ADD 1 TO JS-POS
            WHEN JS-DONE = 1
                MOVE 1 TO JS-ERR
            WHEN JS-WANT = "C"
                IF JS-CH = ":"
                    MOVE "V" TO JS-WANT
                    ADD 1 TO JS-POS
                ELSE
                    MOVE 1 TO JS-ERR
                END-IF
            WHEN JS-WANT = "E"
                PERFORM SCAN-AFTER-VALUE
            WHEN JS-WANT = "K" AND JS-CH = "}"
                PERFORM SCAN-CLOSE
            WHEN JS-WANT = "K" OR JS-WANT = "k"
                PERFORM SCAN-KEY
            WHEN JS-WANT = "A" AND JS-CH = "]"
                PERFORM SCAN-CLOSE
            WHEN OTHER
                PERFORM SCAN-VALUE
        END-EVALUATE
    END-PERFORM
    IF JS-DONE = 0
        MOVE 1 TO JS-ERR
    END-IF
    .

SCAN-AFTER-VALUE.
    EVALUATE TRUE
        WHEN JS-CH = "," AND JS-TYPE(JS-DEPTH) = "O"
            MOVE "k" TO JS-WANT
            ADD 1 TO JS-POS
        WHEN JS-CH = "," AND JS-TYPE(JS-DEPTH) = "A"
            MOVE "V" TO JS-WANT
            ADD 1 TO JS-POS
        WHEN JS-CH = "}" AND JS-TYPE(JS-DEPTH) = "O"
            PERFORM SCAN-CLOSE
        WHEN JS-CH = "]" AND JS-TYPE(JS-DEPTH) = "A"
            PERFORM SCAN-CLOSE
        WHEN OTHER
            MOVE 1 TO JS-ERR
    END-EVALUATE
    .

SCAN-CLOSE.
    SUBTRACT 1 FROM JS-DEPTH
    ADD 1 TO JS-POS
    MOVE "E" TO JS-WANT
    IF JS-DEPTH = 0
        MOVE 1 TO JS-DONE
    END-IF
    .

SCAN-KEY.
    IF JS-CH NOT = '"'
        MOVE 1 TO JS-ERR
        EXIT PARAGRAPH
    END-IF
    PERFORM SCAN-STRING
    IF JS-ERR = 1 EXIT PARAGRAPH END-IF
    *> Escaped or oversized keys can never alias a recognized key
    IF JS-ESC = 1 OR JS-LEN = 0 OR JS-LEN > 48
        OR WS-LINE(JS-POS - 2:1) = SPACE
        MOVE "?" TO JS-KEY(JS-DEPTH)
    ELSE
        MOVE WS-LINE(JS-BEG:JS-LEN) TO JS-KEY(JS-DEPTH)
    END-IF
    MOVE "C" TO JS-WANT
    .

SCAN-VALUE.
    MOVE 0 TO JS-ESC
    EVALUATE TRUE
        WHEN JS-CH = "{" OR JS-CH = "["
            MOVE JS-POS TO JS-BEG
            MOVE 0 TO JS-LEN
            IF JS-CH = "{" MOVE "O" TO JS-KIND ELSE MOVE "A" TO JS-KIND END-IF
            PERFORM CAPTURE-VALUE
            IF JS-DEPTH >= 16
                MOVE 1 TO JS-ERR
                EXIT PARAGRAPH
            END-IF
            ADD 1 TO JS-DEPTH
            ADD 1 TO JS-POS
            MOVE JS-KIND TO JS-TYPE(JS-DEPTH)
            MOVE SPACES TO JS-KEY(JS-DEPTH)
            IF JS-KIND = "O" MOVE "K" TO JS-WANT ELSE MOVE "A" TO JS-WANT END-IF
        WHEN JS-CH = '"'
            PERFORM SCAN-STRING
            IF JS-ERR = 0
                MOVE "S" TO JS-KIND
                PERFORM CAPTURE-VALUE
                MOVE "E" TO JS-WANT
            END-IF
        WHEN OTHER
            PERFORM SCAN-LITERAL
            IF JS-ERR = 0
                PERFORM CAPTURE-VALUE
                MOVE "E" TO JS-WANT
            END-IF
    END-EVALUATE
    .

SCAN-STRING.
    *> On entry JS-POS is the opening quote; on exit it is past the closing one
    MOVE 0 TO JS-ESC
    ADD 1 TO JS-POS
    MOVE JS-POS TO JS-BEG
    PERFORM UNTIL JS-ERR = 1
        IF JS-POS > WS-LINE-LEN
            MOVE 1 TO JS-ERR
            EXIT PERFORM
        END-IF
        MOVE WS-LINE(JS-POS:1) TO JS-CH
        EVALUATE TRUE
            WHEN JS-CH = '"'
                EXIT PERFORM
            WHEN JS-CH < X"20"
                MOVE 1 TO JS-ERR
            WHEN JS-CH = "\"
                MOVE 1 TO JS-ESC
                ADD 1 TO JS-POS
                EVALUATE WS-LINE(JS-POS:1)
                    WHEN '"' WHEN "\" WHEN "/" WHEN "b" WHEN "f"
                    WHEN "n" WHEN "r" WHEN "t"
                        ADD 1 TO JS-POS
                    WHEN "u"
                        PERFORM VARYING JS-IDX FROM 1 BY 1 UNTIL JS-IDX > 4
                            ADD 1 TO JS-POS
                            MOVE FUNCTION LOWER-CASE(WS-LINE(JS-POS:1)) TO JS-CH
                            IF NOT ((JS-CH >= "0" AND JS-CH <= "9")
                                 OR (JS-CH >= "a" AND JS-CH <= "f"))
                                MOVE 1 TO JS-ERR
                            END-IF
                        END-PERFORM
                        ADD 1 TO JS-POS
                    WHEN OTHER
                        MOVE 1 TO JS-ERR
                END-EVALUATE
            WHEN OTHER
                ADD 1 TO JS-POS
        END-EVALUATE
    END-PERFORM
    IF JS-ERR = 0
        COMPUTE JS-LEN = JS-POS - JS-BEG
        ADD 1 TO JS-POS
    END-IF
    .

SCAN-LITERAL.
    MOVE JS-POS TO JS-BEG
    EVALUATE TRUE
        WHEN WS-LINE(JS-POS:4) = "true"
            MOVE "L" TO JS-KIND
            ADD 4 TO JS-POS
        WHEN WS-LINE(JS-POS:5) = "false"
            MOVE "L" TO JS-KIND
            ADD 5 TO JS-POS
        WHEN WS-LINE(JS-POS:4) = "null"
            MOVE "L" TO JS-KIND
            ADD 4 TO JS-POS
        WHEN OTHER
            *> N marks an integer; F marks a number with a fraction or exponent
            MOVE "N" TO JS-KIND
            IF WS-LINE(JS-POS:1) = "-" ADD 1 TO JS-POS END-IF
            IF WS-LINE(JS-POS:1) = "0"
                ADD 1 TO JS-POS
            ELSE
                PERFORM SCAN-DIGITS
            END-IF
            IF WS-LINE(JS-POS:1) = "."
                MOVE "F" TO JS-KIND
                ADD 1 TO JS-POS
                PERFORM SCAN-DIGITS
            END-IF
            IF WS-LINE(JS-POS:1) = "e" OR WS-LINE(JS-POS:1) = "E"
                MOVE "F" TO JS-KIND
                ADD 1 TO JS-POS
                IF WS-LINE(JS-POS:1) = "+" OR WS-LINE(JS-POS:1) = "-"
                    ADD 1 TO JS-POS
                END-IF
                PERFORM SCAN-DIGITS
            END-IF
    END-EVALUATE
    COMPUTE JS-LEN = JS-POS - JS-BEG
    .

SCAN-DIGITS.
    MOVE 0 TO JS-DIGITS
    PERFORM UNTIL WS-LINE(JS-POS:1) < "0" OR WS-LINE(JS-POS:1) > "9"
        ADD 1 TO JS-POS JS-DIGITS
    END-PERFORM
    IF JS-DIGITS = 0
        MOVE 1 TO JS-ERR
    END-IF
    .

CAPTURE-VALUE.
    MOVE 0 TO JS-IDX
    IF JS-DEPTH = 0 OR JS-DEPTH > 3 EXIT PARAGRAPH END-IF
    IF JS-TYPE(JS-DEPTH) NOT = "O" EXIT PARAGRAPH END-IF
    IF JS-DEPTH = 1
        EVALUATE JS-KEY(1)
            WHEN "id"      MOVE 1 TO JS-IDX
            WHEN "method"  MOVE 2 TO JS-IDX
            WHEN "jsonrpc" MOVE 10 TO JS-IDX
            WHEN "params"  MOVE 11 TO JS-IDX
        END-EVALUATE
    ELSE
        IF JS-KEY(1) NOT = "params" EXIT PARAGRAPH END-IF
        IF JS-DEPTH = 2
            EVALUATE JS-KEY(2)
                WHEN "name"      MOVE 3 TO JS-IDX
                WHEN "arguments" MOVE 12 TO JS-IDX
                WHEN "_meta"     MOVE 13 TO JS-IDX
            END-EVALUATE
        ELSE
            IF JS-KEY(2) = "arguments" AND JS-KIND = "S" AND JS-LEN > 1
                INSPECT WS-LINE(JS-BEG:JS-LEN) TALLYING WS-HAS-TRAVERSAL FOR ALL ".."
            END-IF
            EVALUATE TRUE
                WHEN JS-KEY(2) = "arguments" AND JS-KEY(3) = "account"
                    MOVE 4 TO JS-IDX
                WHEN JS-KEY(2) = "arguments" AND JS-KEY(3) = "principal"
                    MOVE 5 TO JS-IDX
                WHEN JS-KEY(2) = "arguments" AND JS-KEY(3) = "generation"
                    MOVE 6 TO JS-IDX
                WHEN JS-KEY(2) = "arguments"
                    MOVE "X" TO SL-KIND(9)
                WHEN JS-KEY(2) = "_meta"
                    AND JS-KEY(3) = "io.modelcontextprotocol/protocolVersion"
                    MOVE 7 TO JS-IDX
                WHEN JS-KEY(2) = "_meta"
                    AND JS-KEY(3) = "io.modelcontextprotocol/clientCapabilities"
                    MOVE 8 TO JS-IDX
            END-EVALUATE
        END-IF
    END-IF
    IF JS-IDX = 0 EXIT PARAGRAPH END-IF
    IF SL-KIND(JS-IDX) NOT = SPACE
        MOVE 1 TO JS-DUP
        EXIT PARAGRAPH
    END-IF
    MOVE JS-KIND TO SL-KIND(JS-IDX)
    MOVE JS-LEN  TO SL-LEN(JS-IDX)
    IF JS-KIND = "O" OR JS-KIND = "A" EXIT PARAGRAPH END-IF
    IF JS-ESC = 1 OR JS-LEN > 64
        MOVE "?" TO SL-KIND(JS-IDX)
    ELSE
        *> COBOL compares pad with spaces, so "tools/call " must not match.
        *> An id is only echoed, never compared.
        IF JS-IDX NOT = 1 AND JS-LEN > 0 AND JS-KIND = "S"
            IF WS-LINE(JS-BEG:1) = SPACE OR WS-LINE(JS-POS - 2:1) = SPACE
                MOVE "?" TO SL-KIND(JS-IDX)
            END-IF
        END-IF
        IF JS-LEN > 0
            MOVE WS-LINE(JS-BEG:JS-LEN) TO SL-VAL(JS-IDX)
        END-IF
    END-IF
    .

RESPOND-INITIALIZE.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{"protocolVersion":"2025-11-25","capabilities":{"tools":{}},'
           '"serverInfo":{"name":"ledgerbol-mcp","version":"5.4.0"},'
           '"instructions":"Read-only synthetic research ledger. Check evidenceState on every result."}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

RESPOND-PING.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID) ',"result":{}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

RESPOND-DISCOVER.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{' FUNCTION TRIM(WS-RESULT-HEAD)
           ',"supportedVersions":["2026-07-28"],"capabilities":{"tools":{}},'
           '"instructions":"Read-only synthetic research ledger. Check evidenceState on every result.",'
           '"ttlMs":0,"cacheScope":"private"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

RESPOND-TOOLS-LIST.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{' FUNCTION TRIM(WS-RESULT-HEAD) ',"tools":['
           '{"name":"get_close_summary",'
           '"description":"Read-only synthetic close summary. Withheld with an explicit evidenceState unless the snapshot verifies.",'
           '"inputSchema":{"type":"object","properties":{"generation":{"type":"string","pattern":"^[0-9]{4}$"}},"additionalProperties":false},'
           '"annotations":{"readOnlyHint":true,"openWorldHint":false}},'
           '{"name":"get_reconciliation_receipt",'
           '"description":"Read-only principal-scoped reconciliation receipt with exact decimal strings. Withheld with an explicit evidenceState unless the snapshot verifies.",'
           '"inputSchema":{"type":"object","properties":{"account":{"type":"string","pattern":"^[0-9]{8}$"},'
           '"principal":{"type":"string"},"generation":{"type":"string","pattern":"^[0-9]{4}$"}},"additionalProperties":false},'
           '"annotations":{"readOnlyHint":true,"openWorldHint":false}}'
           '],"ttlMs":0,"cacheScope":"private"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

RESPOND-TOOLS-CALL.
    IF SL-KIND(3) NOT = "S"
        OR (FUNCTION TRIM(SL-VAL(3)) NOT = "get_close_summary"
            AND FUNCTION TRIM(SL-VAL(3)) NOT = "get_reconciliation_receipt")
        PERFORM EMIT-ERR-TOOL
        EXIT PARAGRAPH
    END-IF
    *> Arguments must be plain strings named in the tool's input schema
    IF SL-KIND(9) NOT = SPACE
        OR (SL-KIND(4) NOT = SPACE AND SL-KIND(4) NOT = "S")
        OR (SL-KIND(5) NOT = SPACE AND SL-KIND(5) NOT = "S")
        OR (SL-KIND(6) NOT = SPACE AND SL-KIND(6) NOT = "S")
        OR (FUNCTION TRIM(SL-VAL(3)) = "get_close_summary"
            AND (SL-KIND(4) NOT = SPACE OR SL-KIND(5) NOT = SPACE))
        PERFORM EMIT-ERR-ARGS
        EXIT PARAGRAPH
    END-IF

    *> Evidence gate: nothing below runs on an unverified snapshot
    IF FUNCTION TRIM(WS-EVID-STATE) NOT = "VERIFIED-MANIFEST"
        PERFORM EMIT-EVIDENCE-WITHHELD
        EXIT PARAGRAPH
    END-IF

    IF SL-KIND(6) = "S" AND FUNCTION TRIM(SL-VAL(6)) NOT = WS-GEN-STR
        PERFORM EMIT-ERR-GEN-MISMATCH
        EXIT PARAGRAPH
    END-IF

    IF FUNCTION TRIM(SL-VAL(3)) = "get_close_summary"
        PERFORM TOOL-CLOSE-SUMMARY
    ELSE
        PERFORM TOOL-RECON-RECEIPT
    END-IF
    .

EMIT-EVIDENCE-WITHHELD.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{' FUNCTION TRIM(WS-RESULT-HEAD)
           ',"content":[{"type":"text","text":"'
           'LEDGERBOL-EVIDENCE-WITHHELD-V1 evidenceState=' FUNCTION TRIM(WS-EVID-STATE)
           ' reason=' FUNCTION TRIM(WS-EVID-REASON)
           ' complete=false. No balance, count or seal is reported.'
           ' Restore a complete committed snapshot and run ledgerbol-verify."}],'
           '"structuredContent":{"evidenceState":"' FUNCTION TRIM(WS-EVID-STATE)
           '","reason":"' FUNCTION TRIM(WS-EVID-REASON) '","complete":false},'
           '"isError":true}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

TOOL-CLOSE-SUMMARY.
    MOVE WS-PRINCIPAL TO WS-ESC-IN
    PERFORM ESCAPE-JSON
    MOVE WS-ESC-OUT TO WS-ESC-PRINC
    MOVE WS-MNY-TB         TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-TB-STR
    MOVE SUM-RECS-POSTED   TO WS-POST-DISP
    MOVE SUM-RECS-HELD     TO WS-HELD-DISP
    MOVE SUM-RECS-REJECTED TO WS-REJ-DISP
    MOVE SUM-RECS-SKIPPED  TO WS-SKIP-DISP
    MOVE WS-REJ-TOTAL      TO WS-REJ-TOT-DISP
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{' FUNCTION TRIM(WS-RESULT-HEAD) ',"content":[{"type":"text","text":"'
           'LEDGERBOL-RECEIPT-V1 gen=g' WS-GEN-STR
           ' date=' WS-BUS-DATE
           ' scope=' FUNCTION TRIM(WS-ESC-PRINC)
           ' syntheticOnly=true readOnly=true'
           ' evidenceState=VERIFIED-MANIFEST'
           ' trialBalance=' FUNCTION TRIM(WS-TB-STR)
           ' posted=' FUNCTION TRIM(WS-POST-DISP)
           ' held=' FUNCTION TRIM(WS-HELD-DISP)
           ' rejected=' FUNCTION TRIM(WS-REJ-DISP)
           ' skipped=' FUNCTION TRIM(WS-SKIP-DISP)
           ' chainSeal=' WS-CHAIN-SEAL
           ' merkleSumRoot=' FUNCTION TRIM(WS-MST-ROOT)
           ' manifestSeal=' FUNCTION TRIM(WS-MF-SEAL)
           ' rejectRegister=' FUNCTION TRIM(WS-REJ-SCOPE)
           ' rejectRows=' FUNCTION TRIM(WS-REJ-TOT-DISP)
           '"}],"structuredContent":{"evidenceState":"VERIFIED-MANIFEST","reason":"NONE",'
           '"complete":true,"rejectRegister":"' FUNCTION TRIM(WS-REJ-SCOPE) '"},"isError":false}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

TOOL-RECON-RECEIPT.
    MOVE SL-VAL(4) TO WS-REQ-ACCT
    MOVE FUNCTION UPPER-CASE(SL-VAL(5)) TO WS-REQ-PRINC

    *> Enforce strict principal scope (cross-principal lookup forbidden!)
    IF WS-PRINCIPAL NOT = "AUDITOR"
        AND WS-REQ-PRINC NOT = SPACES
        AND FUNCTION TRIM(WS-REQ-PRINC) NOT = FUNCTION TRIM(WS-PRINCIPAL)
        PERFORM EMIT-ERR-SCOPE
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-SEL-IDX
    IF WS-REQ-ACCT NOT = SPACES
        IF FUNCTION TRIM(WS-REQ-ACCT) IS NOT NUMERIC
            OR FUNCTION LENGTH(FUNCTION TRIM(WS-REQ-ACCT)) NOT = 8
            PERFORM EMIT-ERR-SCOPE
            EXIT PARAGRAPH
        END-IF
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
            IF MA-ACCT-ID(WS-I) = FUNCTION NUMVAL(FUNCTION TRIM(WS-REQ-ACCT))
                MOVE WS-I TO WS-SEL-IDX
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF WS-SEL-IDX = 0
            PERFORM EMIT-ERR-SCOPE
            EXIT PARAGRAPH
        END-IF
        IF WS-PRINCIPAL NOT = "AUDITOR"
            AND FUNCTION TRIM(MA-AGENT-ID(WS-SEL-IDX)) NOT = FUNCTION TRIM(WS-PRINCIPAL)
            PERFORM EMIT-ERR-SCOPE
            EXIT PARAGRAPH
        END-IF
    ELSE
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
            IF FUNCTION TRIM(MA-AGENT-ID(WS-I)) = FUNCTION TRIM(WS-PRINCIPAL)
                MOVE WS-I TO WS-SEL-IDX
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF WS-SEL-IDX = 0
            IF WS-PRINCIPAL = "AUDITOR" AND WS-ACCT-CNT > 0
                MOVE 1 TO WS-SEL-IDX
            ELSE
                PERFORM EMIT-ERR-SCOPE
                EXIT PARAGRAPH
            END-IF
        END-IF
    END-IF

    MOVE WS-REJ-SCOPE TO WS-NOTICE-SCOPE
    MOVE "NONE" TO WS-REJ-CODE-OUT
    MOVE "No exceptions for principal in generation" TO WS-REJ-DTL-OUT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-REJ-CNT
        IF FUNCTION TRIM(MR-AGENT-ID(WS-I)) = FUNCTION TRIM(MA-AGENT-ID(WS-SEL-IDX))
            MOVE MR-CODE(WS-I)   TO WS-REJ-CODE-OUT
            MOVE MR-DETAIL(WS-I) TO WS-REJ-DTL-OUT
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-REJ-CODE-OUT = "NONE" AND WS-NOTICE-SCOPE = "PARTIAL"
        *> Absence from a truncated list is not evidence of absence
        MOVE "UNKNOWN" TO WS-REJ-CODE-OUT
        MOVE "Reject register exceeds 128-row view; read rejects file directly" TO WS-REJ-DTL-OUT
    END-IF

    MOVE MA-AGENT-ID(WS-SEL-IDX) TO WS-ESC-IN
    PERFORM ESCAPE-JSON
    MOVE WS-ESC-OUT TO WS-ESC-PRINC
    MOVE WS-REJ-DTL-OUT TO WS-ESC-IN
    PERFORM ESCAPE-JSON
    MOVE WS-ESC-OUT TO WS-ESC-DTL
    MOVE MA-STATUS(WS-SEL-IDX) TO WS-ESC-IN
    PERFORM ESCAPE-JSON
    MOVE WS-ESC-OUT TO WS-ESC-STATUS
    MOVE WS-REJ-CODE-OUT TO WS-ESC-IN
    PERFORM ESCAPE-JSON
    MOVE WS-ESC-OUT TO WS-ESC-CODE

    MOVE MA-MNY-BAL(WS-SEL-IDX)    TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-BAL-STR
    MOVE MA-MNY-CR-LIM(WS-SEL-IDX) TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-LIM-STR
    MOVE MA-LAST-SEQ(WS-SEL-IDX)   TO WS-SEQ-DISP

    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{' FUNCTION TRIM(WS-RESULT-HEAD) ',"content":[{"type":"text","text":"'
           'RECON-RECEIPT-V1 gen=g' WS-GEN-STR
           ' date=' WS-BUS-DATE
           ' acct=' MA-ACCT-ID(WS-SEL-IDX)
           ' principal=' FUNCTION TRIM(WS-ESC-PRINC)
           ' status=' FUNCTION TRIM(WS-ESC-STATUS)
           ' closingBalance=' FUNCTION TRIM(WS-BAL-STR)
           ' creditLimit=' FUNCTION TRIM(WS-LIM-STR)
           ' lastSeq=' FUNCTION TRIM(WS-SEQ-DISP)
           ' noticeCode=' FUNCTION TRIM(WS-ESC-CODE)
           ' noticeDetail=' FUNCTION TRIM(WS-ESC-DTL)
           ' chainSeal=' WS-CHAIN-SEAL
           ' merkleSumRoot=' FUNCTION TRIM(WS-MST-ROOT)
           ' evidenceState=VERIFIED-MANIFEST'
           ' noticeScope=' FUNCTION TRIM(WS-NOTICE-SCOPE)
           '"}],"structuredContent":{"evidenceState":"VERIFIED-MANIFEST","reason":"NONE",'
           '"complete":true,"noticeScope":"' FUNCTION TRIM(WS-NOTICE-SCOPE) '"},"isError":false}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-REQUEST.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32600,"message":"Invalid Request: need a unique string or integer id and a method"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-META.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32602,"message":"Invalid params: _meta must carry protocolVersion and clientCapabilities; supported protocol version 2026-07-28, or initialize with 2025-11-25"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-TOOL.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32602,"message":"Unknown tool (read-only server)"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-ARGS.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32602,"message":"Invalid params: arguments do not match the tool input schema"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-VERSION.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32022,"message":"Unsupported protocol version",'
           '"data":{"supported":["2026-07-28"],"requested":"' FUNCTION TRIM(SL-VAL(7)) '"}}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-PARSE.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32700,"message":"Parse error: invalid JSON-RPC object"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-OVERSIZED.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":null,"error":{"code":-32600,"message":"Invalid Request: frame exceeds bounded limit"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-METHOD.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32601,"message":"Method not found (read-only server)"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-TRAVERSAL.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32602,"message":"Invalid params: path traversal tokens prohibited"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-SCOPE.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32003,"message":"SCOPE_DENIED: cross-principal lookup forbidden"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EMIT-ERR-GEN-MISMATCH.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"error":{"code":-32004,"message":"GENERATION_MISMATCH: requested generation does not match immutable snapshot"}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .
