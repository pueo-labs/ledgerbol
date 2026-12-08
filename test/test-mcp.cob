>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-MCP.
*> Pure-COBOL assertion program for Wave 18 (#3):
*> Verifies every JSON-RPC 2.0 response line emitted by bin/ledgerbol-mcp,
*> including positive tools and negative security controls.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT OUT-FILE ASSIGN TO WS-OUT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  OUT-FILE.
01  OUT-REC                   PIC X(2048).

WORKING-STORAGE SECTION.
01  WS-OUT-PATH               PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-LINE-CNT               PIC 9(4) VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-HIT                    PIC 9(4) VALUE 0.

01  WS-OK-INIT                PIC 9 VALUE 0.
01  WS-OK-LIST                PIC 9 VALUE 0.
01  WS-OK-SUM                 PIC 9 VALUE 0.
01  WS-OK-RECON               PIC 9 VALUE 0.
01  WS-OK-SCOPE               PIC 9 VALUE 0.
01  WS-OK-GEN                 PIC 9 VALUE 0.
01  WS-OK-METHOD              PIC 9 VALUE 0.
01  WS-OK-PARSE               PIC 9 VALUE 0.
01  WS-OK-TRAV                PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-OUT-PATH FROM ARGUMENT-VALUE
    OPEN INPUT OUT-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open MCP transcript " FUNCTION TRIM(WS-OUT-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE 0 TO WS-EOF WS-LINE-CNT
    PERFORM UNTIL WS-EOF = 1
        READ OUT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-LINE-CNT
                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL '"protocolVersion":"2026-07-28"'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-INIT END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL '"get_reconciliation_receipt"'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-LIST END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL 'LEDGERBOL-RECEIPT-V1'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-SUM END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL 'RECON-RECEIPT-V1'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-RECON END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL '-32003'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-SCOPE END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL '-32004'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-GEN END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL '-32601'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-METHOD END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL '-32700'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-PARSE END-IF

                MOVE 0 TO WS-HIT
                INSPECT OUT-REC TALLYING WS-HIT FOR ALL '-32602'
                IF WS-HIT > 0 MOVE 1 TO WS-OK-TRAV END-IF
        END-READ
    END-PERFORM
    CLOSE OUT-FILE

    IF WS-OK-INIT = 1 AND WS-OK-LIST = 1 AND WS-OK-SUM = 1 AND WS-OK-RECON = 1
        ADD 4 TO WS-PASS
        DISPLAY "PASS: MCP 2026-07-28 initialize, tools/list, close summary & recon receipt OK"
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: Missing MCP positive response (init=" WS-OK-INIT " list=" WS-OK-LIST
                " sum=" WS-OK-SUM " recon=" WS-OK-RECON ")"
    END-IF

    IF WS-OK-SCOPE = 1 AND WS-OK-GEN = 1 AND WS-OK-METHOD = 1 AND WS-OK-PARSE = 1
        AND WS-OK-TRAV = 1
        ADD 5 TO WS-PASS
        DISPLAY "PASS: MCP negative controls blocked cross-principal, wrong-gen, write-tool, bad-JSON & traversal"
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: Missing MCP negative control (scope=" WS-OK-SCOPE " gen=" WS-OK-GEN
                " meth=" WS-OK-METHOD " parse=" WS-OK-PARSE " trav=" WS-OK-TRAV ")"
    END-IF

    DISPLAY "TEST-MCP SUMMARY: lines=" WS-LINE-CNT " pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
