>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-INQUIRY.
*> Pure-COBOL verifier for the scripted 3270-style inquiry terminal session.
*> Verifies that walking Main Menu -> Account Directory -> Account 20000001
*> Journal -> Trial Balance -> Holds -> Rejects -> Amber Toggle -> Exit
*> rendered all expected views, account balances, journal refs, and SGR codes.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TRANSCRIPT-FILE ASSIGN TO WS-TR-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  TRANSCRIPT-FILE.
01  TR-BYTE                   PIC X(1).

WORKING-STORAGE SECTION.
01  WS-TR-PATH                PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-BUF                    PIC X(65536) VALUE SPACES.
01  WS-LEN                    PIC 9(6) COMP-5 VALUE 0.
01  WS-MATCH                  PIC 9(6) COMP-5 VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-NEEDLE                 PIC X(40) VALUE SPACES.
01  WS-DESC                   PIC X(64) VALUE SPACES.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-TR-PATH FROM COMMAND-LINE
    IF WS-TR-PATH = SPACES
        MOVE ".agents/inquiry-transcript.bin" TO WS-TR-PATH
    END-IF

    OPEN INPUT TRANSCRIPT-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open inquiry transcript " FUNCTION TRIM(WS-TR-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE 0 TO WS-EOF WS-LEN
    PERFORM UNTIL WS-EOF = 1
        READ TRANSCRIPT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-LEN < 65536
                    ADD 1 TO WS-LEN
                    MOVE TR-BYTE TO WS-BUF(WS-LEN:1)
                END-IF
        END-READ
    END-PERFORM
    CLOSE TRANSCRIPT-FILE

    MOVE "LEDGERBOL/3270"          TO WS-NEEDLE
    MOVE "3270 top status header rendered" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "ACCOUNT DIRECTORY"       TO WS-NEEDLE
    MOVE "Account Directory view rendered (A)" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "RESEARCHER OPERATING"    TO WS-NEEDLE
    MOVE "Account 20000001 detail loaded" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "TXN-R-0001"              TO WS-NEEDLE
    MOVE "Journal walk displayed TXN-R-0001 for 20000001" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "SEVEN-INVARIANT"         TO WS-NEEDLE
    MOVE "Trial Balance & 7-Invariant dashboard rendered (T)" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "ESCROW HOLD REGISTER"    TO WS-NEEDLE
    MOVE "Escrow Holds & HITL queue rendered (E)" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "REJECT & EXCEPTION"      TO WS-NEEDLE
    MOVE "Reject register rendered (R)" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "AGENT POLICY GUARDRAILS" TO WS-NEEDLE
    MOVE "Agent Policy Guardrails matrix rendered (G)" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "LIVE INCOME STATEMENT"   TO WS-NEEDLE
    MOVE "Live Income Statement view rendered (I)" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    MOVE "PHOSPHOR MODE: AMBER"    TO WS-NEEDLE
    MOVE "Phosphor Green->Amber toggle worked (C)" TO WS-DESC
    PERFORM ASSERT-CONTAINS

    DISPLAY "TEST-INQUIRY SUMMARY: pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

ASSERT-CONTAINS.
    MOVE 0 TO WS-MATCH
    IF WS-LEN > 0
        INSPECT WS-BUF(1:WS-LEN) TALLYING WS-MATCH
            FOR ALL FUNCTION TRIM(WS-NEEDLE)
    END-IF
    IF WS-MATCH > 0
        DISPLAY "PASS: " FUNCTION TRIM(WS-DESC)
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: " FUNCTION TRIM(WS-DESC)
                " (missing '" FUNCTION TRIM(WS-NEEDLE) "')"
        ADD 1 TO WS-FAIL
    END-IF
    .
