>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-MCP.
*> 100% Pure-COBOL Local Read-Only MCP 2026-07-28 Stdio Server (Wave 18 / Issue #3).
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
    SELECT MANIF-FILE ASSIGN TO WS-MANIF-PATH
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

FD  MANIF-FILE.
01  FD-MANIF-REC              PIC X(160).

FD  REJ-FILE.
01  FD-REJ-REC                PIC X(160).

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-VAL                PIC X(256) VALUE SPACES.
01  WS-ARG-UP                 PIC X(256) VALUE SPACES.
01  WS-EXPECT                 PIC X(1) VALUE "N".
01  WS-SNAP-DIR               PIC X(192) VALUE SPACES.
01  WS-PRINCIPAL              PIC X(12) VALUE SPACES.

01  WS-IN-STAT                PIC XX VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-IN-EOF                 PIC 9 VALUE 0.

01  WS-CTRL-PATH              PIC X(256) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-SUM-PATH               PIC X(256) VALUE SPACES.
01  WS-MERK-PATH              PIC X(256) VALUE SPACES.
01  WS-MANIF-PATH             PIC X(256) VALUE SPACES.
01  WS-REJ-PATH               PIC X(256) VALUE SPACES.

01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-CHAIN-SEAL             PIC X(64) VALUE SPACES.
01  WS-MST-ROOT               PIC X(64) VALUE "NONE".
01  WS-MF-SEAL                PIC X(64) VALUE "NONE".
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
01  WS-REQ-ID                 PIC X(32) VALUE "null".
01  WS-HAS-ID                 PIC 9 VALUE 0.
01  WS-ID-IS-STR              PIC 9 VALUE 0.
01  WS-METHOD                 PIC X(64) VALUE SPACES.
01  WS-TOOL-NAME              PIC X(64) VALUE SPACES.
01  WS-REQ-ACCT               PIC X(16) VALUE SPACES.
01  WS-REQ-GEN                PIC X(16) VALUE SPACES.
01  WS-REQ-PRINC              PIC X(16) VALUE SPACES.

01  WS-POS                    PIC 9(4) COMP-5 VALUE 0.
01  WS-END                    PIC 9(4) COMP-5 VALUE 0.
01  WS-K-PAT                  PIC X(32) VALUE SPACES.
01  WS-K-LEN                  PIC 9(4) COMP-5 VALUE 0.
01  WS-EXT-VAL                PIC X(64) VALUE SPACES.
01  WS-FOUND-POS              PIC 9(4) COMP-5 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-J                      PIC 9(4) COMP-5 VALUE 0.
01  WS-SEL-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-REJ-MATCH              PIC 9(4) COMP-5 VALUE 0.
01  WS-REJ-CODE-OUT           PIC X(4) VALUE "NONE".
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
01  WS-RESP                   PIC X(2048) VALUE SPACES.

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
                MOVE MCP-IN-REC TO WS-LINE
                IF FUNCTION TRIM(WS-LINE) NOT = SPACES
                    PERFORM HANDLE-JSONRPC-FRAME
                END-IF
        END-READ
    END-PERFORM
    CLOSE MCP-IN
    MOVE 0 TO RETURN-CODE
    STOP RUN.

PARSE-ARGS.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    MOVE "N" TO WS-EXPECT
    PERFORM VARYING WS-ARG-I FROM 1 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-ARG-VAL WS-ARG-UP
        ACCEPT WS-ARG-VAL FROM ARGUMENT-VALUE
        MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG-VAL)) TO WS-ARG-UP
        EVALUATE TRUE
            WHEN WS-EXPECT = "S"
                MOVE FUNCTION TRIM(WS-ARG-VAL) TO WS-SNAP-DIR
                MOVE "N" TO WS-EXPECT
            WHEN WS-EXPECT = "P"
                MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG-VAL)) TO WS-PRINCIPAL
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

    MOVE CTRL-GEN-NUM     TO WS-GEN-STR
    MOVE CTRL-BUS-DATE    TO WS-BUS-DATE
    MOVE CTRL-CHAIN-HASH  TO WS-CHAIN-SEAL

    MOVE SPACES TO WS-MAST-PATH WS-SUM-PATH WS-MERK-PATH WS-MANIF-PATH WS-REJ-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/master.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/summary.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/merkle.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-MERK-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/manifest.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MANIF-PATH
    STRING FUNCTION TRIM(WS-SNAP-DIR) "/master/rejects.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-REJ-PATH

    INITIALIZE SUMMARY-REC
    OPEN INPUT SUM-FILE
    IF WS-FSTAT = "00"
        READ SUM-FILE
        CLOSE SUM-FILE
    END-IF

    MOVE "NONE" TO WS-MST-ROOT
    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "00"
        READ MERK-FILE
            NOT AT END
                IF FD-MERK-REC(1:9) = "MST-ROOT|"
                    MOVE FD-MERK-REC(40:64) TO WS-MST-ROOT
                END-IF
        END-READ
        CLOSE MERK-FILE
    END-IF

    MOVE "NONE" TO WS-MF-SEAL
    MOVE 0 TO WS-EOF
    OPEN INPUT MANIF-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ MANIF-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-MANIF-REC(1:8) = "MF-SEAL|"
                        MOVE FD-MANIF-REC(9:64) TO WS-MF-SEAL
                    END-IF
            END-READ
        END-PERFORM
        CLOSE MANIF-FILE
    END-IF

    MOVE 0 TO WS-EOF WS-ACCT-CNT WS-MNY-TB
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "MCP FATAL: Cannot open snapshot master (status=" WS-FSTAT ")" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-ACCT-CNT < 256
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
        DISPLAY "MCP FATAL: Arithmetic overflow while summing snapshot trial balance"
            UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE 0 TO WS-EOF WS-REJ-CNT
    OPEN INPUT REJ-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ REJ-FILE INTO REJ-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF WS-REJ-CNT < 128 AND REJ-CODE NOT = SPACES
                        ADD 1 TO WS-REJ-CNT
                        MOVE REJ-AGENT-ID    TO MR-AGENT-ID(WS-REJ-CNT)
                        MOVE REJ-TXN-REF     TO MR-REF(WS-REJ-CNT)
                        MOVE REJ-CODE        TO MR-CODE(WS-REJ-CNT)
                        MOVE REJ-DETAIL(1:64) TO MR-DETAIL(WS-REJ-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE REJ-FILE
    END-IF
    .

HANDLE-JSONRPC-FRAME.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-LINE)) TO WS-LINE-LEN
    IF WS-LINE-LEN > 1800
        MOVE "null" TO WS-REQ-ID
        PERFORM EMIT-ERR-OVERSIZED
        EXIT PARAGRAPH
    END-IF

    IF WS-LINE(1:1) NOT = "{" OR WS-LINE(WS-LINE-LEN:1) NOT = "}"
        MOVE "null" TO WS-REQ-ID
        PERFORM EMIT-ERR-PARSE
        EXIT PARAGRAPH
    END-IF

    PERFORM EXTRACT-REQ-ID
    MOVE '"method"' TO WS-K-PAT
    MOVE 8 TO WS-K-LEN
    PERFORM EXTRACT-JSON-STRING
    MOVE WS-EXT-VAL TO WS-METHOD

    IF WS-METHOD = SPACES
        PERFORM EMIT-ERR-PARSE
        EXIT PARAGRAPH
    END-IF

    *> Notifications have no response per JSON-RPC 2.0
    IF FUNCTION TRIM(WS-METHOD) = "notifications/initialized"
        EXIT PARAGRAPH
    END-IF

    *> Reject path traversal tokens anywhere in params
    MOVE 0 TO WS-HAS-TRAVERSAL
    INSPECT WS-LINE TALLYING WS-HAS-TRAVERSAL FOR ALL ".."
    IF WS-HAS-TRAVERSAL > 0
        PERFORM EMIT-ERR-TRAVERSAL
        EXIT PARAGRAPH
    END-IF

    EVALUATE FUNCTION TRIM(WS-METHOD)
        WHEN "initialize"
            PERFORM RESPOND-INITIALIZE
        WHEN "tools/list"
            PERFORM RESPOND-TOOLS-LIST
        WHEN "tools/call"
            PERFORM RESPOND-TOOLS-CALL
        WHEN OTHER
            PERFORM EMIT-ERR-METHOD
    END-EVALUATE
    .

RESPOND-INITIALIZE.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{"protocolVersion":"2026-07-28","capabilities":{"tools":{}},'
           '"serverInfo":{"name":"ledgerbol-mcp","version":"3.1.0","readOnly":true,"syntheticOnly":true}}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

RESPOND-TOOLS-LIST.
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{"tools":['
           '{"name":"get_close_summary","description":"Read-only verified synthetic close summary for scoped immutable snapshot"},'
           '{"name":"get_reconciliation_receipt","description":"Read-only principal-scoped reconciliation receipt with exact decimal strings"}'
           ']}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

RESPOND-TOOLS-CALL.
    MOVE '"name"' TO WS-K-PAT
    MOVE 6 TO WS-K-LEN
    PERFORM EXTRACT-JSON-STRING
    MOVE WS-EXT-VAL TO WS-TOOL-NAME

    MOVE '"generation"' TO WS-K-PAT
    MOVE 12 TO WS-K-LEN
    PERFORM EXTRACT-JSON-STRING
    MOVE WS-EXT-VAL TO WS-REQ-GEN
    IF WS-REQ-GEN NOT = SPACES AND FUNCTION TRIM(WS-REQ-GEN) NOT = WS-GEN-STR
        PERFORM EMIT-ERR-GEN-MISMATCH
        EXIT PARAGRAPH
    END-IF

    EVALUATE FUNCTION TRIM(WS-TOOL-NAME)
        WHEN "get_close_summary"
            PERFORM TOOL-CLOSE-SUMMARY
        WHEN "get_reconciliation_receipt"
            PERFORM TOOL-RECON-RECEIPT
        WHEN OTHER
            PERFORM EMIT-ERR-METHOD
    END-EVALUATE
    .

TOOL-CLOSE-SUMMARY.
    MOVE WS-MNY-TB         TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-TB-STR
    MOVE SUM-RECS-POSTED   TO WS-POST-DISP
    MOVE SUM-RECS-HELD     TO WS-HELD-DISP
    MOVE SUM-RECS-REJECTED TO WS-REJ-DISP
    MOVE SUM-RECS-SKIPPED  TO WS-SKIP-DISP
    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{"content":[{"type":"text","text":"'
           'LEDGERBOL-RECEIPT-V1 gen=g' WS-GEN-STR
           ' date=' WS-BUS-DATE
           ' scope=' FUNCTION TRIM(WS-PRINCIPAL)
           ' syntheticOnly=true readOnly=true'
           ' trialBalance=' FUNCTION TRIM(WS-TB-STR)
           ' posted=' FUNCTION TRIM(WS-POST-DISP)
           ' held=' FUNCTION TRIM(WS-HELD-DISP)
           ' rejected=' FUNCTION TRIM(WS-REJ-DISP)
           ' skipped=' FUNCTION TRIM(WS-SKIP-DISP)
           ' chainSeal=' WS-CHAIN-SEAL
           ' merkleSumRoot=' FUNCTION TRIM(WS-MST-ROOT)
           ' manifestSeal=' FUNCTION TRIM(WS-MF-SEAL)
           '"}]}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

TOOL-RECON-RECEIPT.
    MOVE '"account"' TO WS-K-PAT
    MOVE 9 TO WS-K-LEN
    PERFORM EXTRACT-JSON-STRING
    MOVE WS-EXT-VAL TO WS-REQ-ACCT

    MOVE '"principal"' TO WS-K-PAT
    MOVE 11 TO WS-K-LEN
    PERFORM EXTRACT-JSON-STRING
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-EXT-VAL)) TO WS-REQ-PRINC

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

    MOVE "NONE" TO WS-REJ-CODE-OUT
    MOVE "No exceptions for principal in generation" TO WS-REJ-DTL-OUT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-REJ-CNT
        IF FUNCTION TRIM(MR-AGENT-ID(WS-I)) = FUNCTION TRIM(MA-AGENT-ID(WS-SEL-IDX))
            MOVE MR-CODE(WS-I)   TO WS-REJ-CODE-OUT
            MOVE MR-DETAIL(WS-I) TO WS-REJ-DTL-OUT
            EXIT PERFORM
        END-IF
    END-PERFORM

    MOVE MA-MNY-BAL(WS-SEL-IDX)    TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-BAL-STR
    MOVE MA-MNY-CR-LIM(WS-SEL-IDX) TO WS-MNY-EDIT
    MOVE FUNCTION TRIM(WS-MNY-EDIT) TO WS-LIM-STR
    MOVE MA-LAST-SEQ(WS-SEL-IDX)   TO WS-SEQ-DISP

    MOVE SPACES TO WS-RESP
    STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WS-REQ-ID)
           ',"result":{"content":[{"type":"text","text":"'
           'RECON-RECEIPT-V1 gen=g' WS-GEN-STR
           ' date=' WS-BUS-DATE
           ' acct=' MA-ACCT-ID(WS-SEL-IDX)
           ' principal=' FUNCTION TRIM(MA-AGENT-ID(WS-SEL-IDX))
           ' status=' MA-STATUS(WS-SEL-IDX)
           ' closingBalance=' FUNCTION TRIM(WS-BAL-STR)
           ' creditLimit=' FUNCTION TRIM(WS-LIM-STR)
           ' lastSeq=' FUNCTION TRIM(WS-SEQ-DISP)
           ' noticeCode=' FUNCTION TRIM(WS-REJ-CODE-OUT)
           ' noticeDetail=' FUNCTION TRIM(WS-REJ-DTL-OUT)
           ' chainSeal=' WS-CHAIN-SEAL
           ' merkleSumRoot=' FUNCTION TRIM(WS-MST-ROOT)
           '"}]}}'
        DELIMITED BY SIZE INTO WS-RESP
    END-STRING
    DISPLAY FUNCTION TRIM(WS-RESP)
    .

EXTRACT-REQ-ID.
    MOVE "null" TO WS-REQ-ID
    MOVE '"id"' TO WS-K-PAT
    MOVE 4 TO WS-K-LEN
    PERFORM FIND-KEY-COLON
    IF WS-FOUND-POS = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-FOUND-POS TO WS-POS
    PERFORM UNTIL WS-POS > WS-LINE-LEN OR WS-LINE(WS-POS:1) NOT = " "
        ADD 1 TO WS-POS
    END-PERFORM
    IF WS-POS > WS-LINE-LEN
        EXIT PARAGRAPH
    END-IF
    IF WS-LINE(WS-POS:1) = '"'
        COMPUTE WS-END = WS-POS + 1
        PERFORM UNTIL WS-END > WS-LINE-LEN OR WS-LINE(WS-END:1) = '"'
            ADD 1 TO WS-END
        END-PERFORM
        IF WS-END <= WS-LINE-LEN AND (WS-END - WS-POS + 1) <= 32
            MOVE WS-LINE(WS-POS:(WS-END - WS-POS + 1)) TO WS-REQ-ID
        END-IF
    ELSE
        MOVE WS-POS TO WS-END
        PERFORM UNTIL WS-END > WS-LINE-LEN
                OR WS-LINE(WS-END:1) = ","
                OR WS-LINE(WS-END:1) = "}"
                OR WS-LINE(WS-END:1) = " "
            ADD 1 TO WS-END
        END-PERFORM
        IF WS-END > WS-POS AND (WS-END - WS-POS) <= 32
            MOVE WS-LINE(WS-POS:(WS-END - WS-POS)) TO WS-REQ-ID
        END-IF
    END-IF
    .

EXTRACT-JSON-STRING.
    MOVE SPACES TO WS-EXT-VAL
    PERFORM FIND-KEY-COLON
    IF WS-FOUND-POS = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WS-FOUND-POS TO WS-POS
    PERFORM UNTIL WS-POS > WS-LINE-LEN OR WS-LINE(WS-POS:1) NOT = " "
        ADD 1 TO WS-POS
    END-PERFORM
    IF WS-POS > WS-LINE-LEN OR WS-LINE(WS-POS:1) NOT = '"'
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO WS-POS
    MOVE WS-POS TO WS-END
    PERFORM UNTIL WS-END > WS-LINE-LEN OR WS-LINE(WS-END:1) = '"'
        ADD 1 TO WS-END
    END-PERFORM
    IF WS-END > WS-POS AND WS-END <= WS-LINE-LEN AND (WS-END - WS-POS) <= 64
        MOVE WS-LINE(WS-POS:(WS-END - WS-POS)) TO WS-EXT-VAL
    END-IF
    .

FIND-KEY-COLON.
    MOVE 0 TO WS-FOUND-POS
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > (WS-LINE-LEN - WS-K-LEN)
        IF WS-LINE(WS-I:WS-K-LEN) = WS-K-PAT(1:WS-K-LEN)
            COMPUTE WS-J = WS-I + WS-K-LEN
            PERFORM UNTIL WS-J > WS-LINE-LEN OR WS-LINE(WS-J:1) NOT = " "
                ADD 1 TO WS-J
            END-PERFORM
            IF WS-J <= WS-LINE-LEN AND WS-LINE(WS-J:1) = ":"
                COMPUTE WS-FOUND-POS = WS-J + 1
                EXIT PERFORM
            END-IF
        END-IF
    END-PERFORM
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
           ',"error":{"code":-32601,"message":"Method or tool not found (read-only server)"}}'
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
