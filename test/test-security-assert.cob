>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-SECURITY-ASSERT.
*> Pure-COBOL verifier proving all 6 adversarial agent attacks were blocked.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT REJ-FILE ASSIGN TO "master/rejects.g0001"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO "master/summary.g0001"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  REJ-FILE.
01  FD-REJ-REC                PIC X(160).

FD  SUM-FILE.
COPY "summary-rec.cpy".

WORKING-STORAGE SECTION.
COPY "rej-rec.cpy".

01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.

01  WS-GOT-E018               PIC 9 VALUE 0.
01  WS-GOT-E014               PIC 9 VALUE 0.
01  WS-GOT-E031               PIC 9 VALUE 0.
01  WS-GOT-E013               PIC 9 VALUE 0.
01  WS-GOT-E017               PIC 9 VALUE 0.
01  WS-GOT-E022               PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    OPEN INPUT SUM-FILE
    READ SUM-FILE
    CLOSE SUM-FILE

    IF SUM-RECS-POSTED = 1 AND SUM-RECS-REJECTED = 7
        DISPLAY "PASS: Only 1 legit HLD posted; all 7 adversarial detail rows rejected"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Expected posted=1 rejected=7, got posted="
                SUM-RECS-POSTED " rejected=" SUM-RECS-REJECTED
        ADD 1 TO WS-FAIL
    END-IF

    OPEN INPUT REJ-FILE
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ REJ-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                EVALUATE REJ-CODE
                    WHEN "E018" MOVE 1 TO WS-GOT-E018
                    WHEN "E014" MOVE 1 TO WS-GOT-E014
                    WHEN "E031" MOVE 1 TO WS-GOT-E031
                    WHEN "E013" MOVE 1 TO WS-GOT-E013
                    WHEN "E017" MOVE 1 TO WS-GOT-E017
                    WHEN "E022" MOVE 1 TO WS-GOT-E022
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE REJ-FILE

    IF WS-GOT-E018 = 1
        DISPLAY "PASS: Blocked CMP limit/overdraft bypass (E018)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missed CMP bypass (E018)"
        ADD 1 TO WS-FAIL
    END-IF
    IF WS-GOT-E014 = 1
        DISPLAY "PASS: Blocked HLD HITL/txn-limit bypass (E014)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missed HLD bypass (E014)"
        ADD 1 TO WS-FAIL
    END-IF
    IF WS-GOT-E031 = 1
        DISPLAY "PASS: Blocked non-operator FRZ privilege escalation (E031)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missed privilege escalation (E031)"
        ADD 1 TO WS-FAIL
    END-IF
    IF WS-GOT-E013 = 1
        DISPLAY "PASS: Blocked cross-agent account debit theft (E013)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missed cross-agent debit (E013)"
        ADD 1 TO WS-FAIL
    END-IF
    IF WS-GOT-E017 = 1
        DISPLAY "PASS: Blocked zero-amount transaction (E017)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missed zero-amount reject (E017)"
        ADD 1 TO WS-FAIL
    END-IF
    IF WS-GOT-E022 = 1
        DISPLAY "PASS: Blocked unauthorized escrow capture hijack (E022)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Missed escrow hijack (E022)"
        ADD 1 TO WS-FAIL
    END-IF

    DISPLAY "TEST-SECURITY SUMMARY: pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
