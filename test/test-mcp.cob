>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-MCP.
*> Pure-COBOL oracle for ledgerbol-mcp stdio transcripts (Issues #3 and #11).
*>
*> Modes:
*>   test-mcp PROTOCOL <transcript>
*>     Matches each JSON-RPC response to its request id and requires the exact
*>     expected token, so one lucky line cannot satisfy another request.
*>   test-mcp VERIFIED <transcript> <token> [<token> ...]
*>     Every tool response is a verified receipt; every token appears.
*>   test-mcp WITHHELD <transcript> <state> <reason>
*>     Every tool response is an explicit evidence error with no ledger values.
*>   test-mcp CLI <status-json> <state> <reason> <token>
*>     The CLI front door reports the same evidence state as the MCP server.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OUT-FILE ASSIGN TO WS-OUT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  OUT-FILE.
01  OUT-REC                   PIC X(4096).

WORKING-STORAGE SECTION.
01  WS-OUT-PATH               PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-MODE                   PIC X(16) VALUE SPACES.
01  WS-STATE                  PIC X(64) VALUE SPACES.
01  WS-REASON                 PIC X(64) VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-LINE-CNT               PIC 9(4) VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-HIT                    PIC 9(4) VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-J                      PIC 9(4) COMP-5 VALUE 0.
01  WS-NEEDLE                 PIC X(96) VALUE SPACES.
01  WS-NLEN                   PIC 9(4) COMP-5 VALUE 0.

01  WS-LINES.
    05 WS-L                   PIC X(4096) OCCURS 40 TIMES.

*> request id, then the token its response must contain
01  WS-EXP-RAW.
    05 FILLER PIC X(100) VALUE '1    "supportedVersions":["2026-07-28"]'.
    05 FILLER PIC X(100) VALUE '1    "ttlMs":0,"cacheScope":"private"'.
    05 FILLER PIC X(100) VALUE '2    "inputSchema":{"type":"object"'.
    05 FILLER PIC X(100) VALUE '2    "name":"get_reconciliation_receipt"'.
    05 FILLER PIC X(100) VALUE '2    "resultType":"complete"'.
    05 FILLER PIC X(100) VALUE '3    LEDGERBOL-RECEIPT-V1 gen=g0001'.
    05 FILLER PIC X(100) VALUE '3     evidenceState=VERIFIED-MANIFEST'.
    05 FILLER PIC X(100) VALUE '3     trialBalance=0.00 posted=1 held=0 rejected=0'.
    05 FILLER PIC X(100) VALUE '4    RECON-RECEIPT-V1 gen=g0001'.
    05 FILLER PIC X(100) VALUE '4     noticeCode=NONE'.
    05 FILLER PIC X(100) VALUE '5    "code":-32003'.
    05 FILLER PIC X(100) VALUE '6    "code":-32004'.
    05 FILLER PIC X(100) VALUE '7    "code":-32602,"message":"Unknown tool'.
    05 FILLER PIC X(100) VALUE '8    "code":-32602,"message":"Invalid params: path traversal'.
    05 FILLER PIC X(100) VALUE '9    "code":-32601'.
    05 FILLER PIC X(100) VALUE '10   "code":-32022,"message":"Unsupported protocol version"'.
    05 FILLER PIC X(100) VALUE '10   "supported":["2026-07-28"],"requested":"1900-01-01"'.
    05 FILLER PIC X(100) VALUE '11   "code":-32602,"message":"Invalid params: _meta'.
    05 FILLER PIC X(100) VALUE '12   "code":-32602,"message":"Invalid params: _meta'.
    05 FILLER PIC X(100) VALUE '13   "code":-32602,"message":"Invalid params: arguments'.
    05 FILLER PIC X(100) VALUE '14   "code":-32602,"message":"Invalid params: arguments'.
    05 FILLER PIC X(100) VALUE '"s-1"LEDGERBOL-RECEIPT-V1 gen=g0001'.
    05 FILLER PIC X(100) VALUE '20   "protocolVersion":"2025-11-25"'.
    05 FILLER PIC X(100) VALUE '21   "result":{}'.
    05 FILLER PIC X(100) VALUE '22   LEDGERBOL-RECEIPT-V1 gen=g0001'.
01  WS-EXP-TBL REDEFINES WS-EXP-RAW.
    05 WS-EXP OCCURS 25 TIMES.
       10 WX-ID               PIC X(5).
       10 WX-TOKEN            PIC X(95).
01  WS-PARSE-ERRS             PIC 9(4) VALUE 0.
01  WS-REQ-ERRS               PIC 9(4) VALUE 0.
01  WS-MATCHED                PIC 9 VALUE 0.
01  WS-ID-PFX                 PIC X(40) VALUE SPACES.
01  WS-ID-LEN                 PIC 9(4) COMP-5 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    ACCEPT WS-MODE FROM ARGUMENT-VALUE
    ACCEPT WS-OUT-PATH FROM ARGUMENT-VALUE
    PERFORM LOAD-TRANSCRIPT

    EVALUATE WS-MODE
        WHEN "PROTOCOL" PERFORM CHECK-PROTOCOL
        WHEN "VERIFIED" PERFORM CHECK-VERIFIED
        WHEN "WITHHELD" PERFORM CHECK-WITHHELD
        WHEN "CLI"      PERFORM CHECK-CLI
        WHEN OTHER
            DISPLAY "FAIL: Unknown test-mcp mode " WS-MODE
            ADD 1 TO WS-FAIL
    END-EVALUATE

    DISPLAY "TEST-MCP " FUNCTION TRIM(WS-MODE) " SUMMARY: lines=" WS-LINE-CNT
            " pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0 OR WS-PASS = 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

LOAD-TRANSCRIPT.
    OPEN INPUT OUT-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open transcript " FUNCTION TRIM(WS-OUT-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ OUT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-LINE-CNT >= 40
                    DISPLAY "FAIL: Transcript longer than 40 lines"
                    ADD 1 TO WS-FAIL
                    MOVE 1 TO WS-EOF
                ELSE
                    ADD 1 TO WS-LINE-CNT
                    MOVE OUT-REC TO WS-L(WS-LINE-CNT)
                END-IF
        END-READ
    END-PERFORM
    CLOSE OUT-FILE
    .

COUNT-NEEDLE.
    *> WS-HIT = occurrences of WS-NEEDLE in line WS-I
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEEDLE TRAILING)) TO WS-NLEN
    MOVE 0 TO WS-HIT
    INSPECT WS-L(WS-I) TALLYING WS-HIT FOR ALL WS-NEEDLE(1:WS-NLEN)
    .

REQUIRE-NEEDLE.
    PERFORM COUNT-NEEDLE
    IF WS-HIT > 0
        ADD 1 TO WS-PASS
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: line " WS-I " lacks " FUNCTION TRIM(WS-NEEDLE)
    END-IF
    .

FORBID-NEEDLE.
    PERFORM COUNT-NEEDLE
    IF WS-HIT = 0
        ADD 1 TO WS-PASS
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: line " WS-I " must not contain " FUNCTION TRIM(WS-NEEDLE)
    END-IF
    .

CHECK-PROTOCOL.
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > 25
        MOVE SPACES TO WS-ID-PFX
        STRING '{"jsonrpc":"2.0","id":' FUNCTION TRIM(WX-ID(WS-J)) ","
            DELIMITED BY SIZE INTO WS-ID-PFX
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-ID-PFX)) TO WS-ID-LEN
        MOVE 0 TO WS-MATCHED
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-LINE-CNT
            IF WS-L(WS-I)(1:WS-ID-LEN) = WS-ID-PFX(1:WS-ID-LEN)
                MOVE 1 TO WS-MATCHED
                MOVE WX-TOKEN(WS-J) TO WS-NEEDLE
                PERFORM REQUIRE-NEEDLE
            END-IF
        END-PERFORM
        IF WS-MATCHED = 0
            ADD 1 TO WS-FAIL
            DISPLAY "FAIL: no response for id " WX-ID(WS-J)
        END-IF
    END-PERFORM

    *> 3 malformed frames, 2 invalid requests (null id, duplicate method)
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-LINE-CNT
        MOVE '"id":null,"error":{"code":-32700' TO WS-NEEDLE
        PERFORM COUNT-NEEDLE
        ADD WS-HIT TO WS-PARSE-ERRS
        MOVE '"error":{"code":-32600' TO WS-NEEDLE
        PERFORM COUNT-NEEDLE
        ADD WS-HIT TO WS-REQ-ERRS
    END-PERFORM
    IF WS-PARSE-ERRS = 3 AND WS-REQ-ERRS = 2 AND WS-LINE-CNT = 23
        ADD 1 TO WS-PASS
        DISPLAY "PASS: 18 id-matched MCP responses, 3 parse errors, 2 invalid requests, 0 replies to notifications"
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: expected 23 lines, 3 parse, 2 request errors; got " WS-LINE-CNT
                " " WS-PARSE-ERRS " " WS-REQ-ERRS
    END-IF
    .

CHECK-VERIFIED.
    IF WS-LINE-CNT NOT = 2
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: expected 2 tool responses, got " WS-LINE-CNT
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-LINE-CNT
        MOVE ' evidenceState=VERIFIED-MANIFEST' TO WS-NEEDLE
        PERFORM REQUIRE-NEEDLE
        MOVE '"isError":false' TO WS-NEEDLE
        PERFORM REQUIRE-NEEDLE
    END-PERFORM
    PERFORM VARYING WS-J FROM 3 BY 1 UNTIL WS-J > WS-ARGC
        MOVE SPACES TO WS-NEEDLE
        ACCEPT WS-NEEDLE FROM ARGUMENT-VALUE
        MOVE 0 TO WS-MATCHED
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-LINE-CNT
            PERFORM COUNT-NEEDLE
            IF WS-HIT > 0 MOVE 1 TO WS-MATCHED END-IF
        END-PERFORM
        IF WS-MATCHED = 1
            ADD 1 TO WS-PASS
        ELSE
            ADD 1 TO WS-FAIL
            DISPLAY "FAIL: no response contains " FUNCTION TRIM(WS-NEEDLE)
        END-IF
    END-PERFORM
    .

CHECK-WITHHELD.
    ACCEPT WS-STATE FROM ARGUMENT-VALUE
    ACCEPT WS-REASON FROM ARGUMENT-VALUE
    IF WS-LINE-CNT NOT = 2
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: expected 2 tool responses, got " WS-LINE-CNT
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-LINE-CNT
        MOVE SPACES TO WS-NEEDLE
        STRING '"evidenceState":"' FUNCTION TRIM(WS-STATE) '","reason":"'
               FUNCTION TRIM(WS-REASON) '","complete":false'
            DELIMITED BY SIZE INTO WS-NEEDLE
        PERFORM REQUIRE-NEEDLE
        MOVE '"isError":true' TO WS-NEEDLE
        PERFORM REQUIRE-NEEDLE
        MOVE "VERIFIED-MANIFEST" TO WS-NEEDLE
        PERFORM FORBID-NEEDLE
        MOVE "RECEIPT-V1" TO WS-NEEDLE
        PERFORM FORBID-NEEDLE
        MOVE "trialBalance=" TO WS-NEEDLE
        PERFORM FORBID-NEEDLE
        MOVE "closingBalance=" TO WS-NEEDLE
        PERFORM FORBID-NEEDLE
        MOVE "Seal=" TO WS-NEEDLE
        PERFORM FORBID-NEEDLE
    END-PERFORM
    .

CHECK-CLI.
    ACCEPT WS-STATE FROM ARGUMENT-VALUE
    ACCEPT WS-REASON FROM ARGUMENT-VALUE
    MOVE 1 TO WS-I
    MOVE SPACES TO WS-NEEDLE
    STRING '"evidenceState":"' FUNCTION TRIM(WS-STATE) '","evidenceReason":"'
           FUNCTION TRIM(WS-REASON) '"'
        DELIMITED BY SIZE INTO WS-NEEDLE
    PERFORM REQUIRE-NEEDLE
    MOVE SPACES TO WS-NEEDLE
    ACCEPT WS-NEEDLE FROM ARGUMENT-VALUE
    PERFORM REQUIRE-NEEDLE
    .
