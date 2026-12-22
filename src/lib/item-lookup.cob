>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. ITEM-LOOKUP.
*> What became of one payment an agent sent (Issue #20). Opens files INPUT only.
*>
*> The caller must have checked the newest generation with SNAP-CHECK. Every
*> older file used here is compared with its own manifest first.
*>
*>   LK-ANSWER : POSTED, HELD, REFUSED, SKIPPED or NOT-SEEN, or
*>               UNKNOWN when the ledger does not hold enough evidence
*>   LK-GEN    : the generation the answer comes from
*>   LK-CODE   : reason code, if there is one
*>
*> The replay register names the generation that accepted a file number. The
*> reject register carries the file number in columns 105 to 114 of its detail.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT ROW-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MANIF-FILE ASSIGN TO WS-MF-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  ROW-FILE.
01  FD-ROW-REC                PIC X(160).
FD  MANIF-FILE.
01  FD-MANIF-REC              PIC X(160).
FD  MAST-FILE.
COPY "mast-rec.cpy".

WORKING-STORAGE SECTION.
COPY "jrn-rec.cpy".
COPY "rej-rec.cpy".
COPY "pend-rec.cpy".
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-PATH                   PIC X(256) VALUE SPACES.
01  WS-MF-PATH                PIC X(256) VALUE SPACES.
01  WS-KIND                   PIC X(8) VALUE SPACES.
01  WS-NAME                   PIC X(8) VALUE SPACES.
01  WS-KEY                    PIC X(20) VALUE SPACES.
01  WS-WANT                   PIC X(64) VALUE SPACES.
01  WS-G                      PIC 9(4) VALUE 0.
01  WS-FROM                   PIC 9(4) VALUE 0.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-OK                     PIC 9 VALUE 0.
01  WS-FOUND                  PIC 9 VALUE 0.
01  WS-LAST-SEQ               PIC 9(6) VALUE 0.
01  WS-LAST-KNOWN             PIC 9 VALUE 0.
01  WS-SEQ-TAG                PIC X(10) VALUE SPACES.
01  WS-ITEM-KEY               PIC X(71) VALUE SPACES.
01  WS-ST                     PIC X(1) VALUE SPACES.
01  WS-SHA-MODE               PIC X(1) VALUE "F".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-OUT                PIC X(64) VALUE SPACES.
01  WS-SHA-ERR                PIC 9 VALUE 0.

LINKAGE SECTION.
01  LK-DIR                    PIC X(192).
01  LK-TIP                    PIC 9(4).
01  LK-AGENT                  PIC X(12).
01  LK-SEQ                    PIC 9(6).
01  LK-REF                    PIC X(12).
01  LK-ANSWER                 PIC X(8).
01  LK-GEN                    PIC 9(4).
01  LK-CODE                   PIC X(4).
01  LK-NOTE                   PIC X(100).

PROCEDURE DIVISION USING LK-DIR LK-TIP LK-AGENT LK-SEQ LK-REF
                         LK-ANSWER LK-GEN LK-CODE LK-NOTE.
MAIN-PARA.
    MOVE "UNKNOWN" TO LK-ANSWER
    MOVE LK-TIP TO LK-GEN
    MOVE SPACES TO LK-CODE LK-NOTE
    STRING "SEQ=" LK-SEQ DELIMITED BY SIZE INTO WS-SEQ-TAG
    MOVE 0 TO WS-FOUND WS-FROM WS-LAST-SEQ WS-LAST-KNOWN
    PERFORM READ-LAST-SEQUENCE
    IF WS-OK = 0 GOBACK END-IF
    IF LK-SEQ <= WS-LAST-SEQ
        PERFORM FIND-ACCEPTING-GENERATION
        IF WS-OK = 0 GOBACK END-IF
    END-IF
    EVALUATE TRUE
        WHEN WS-FOUND = 0
            PERFORM LOOK-FOR-REFUSED-FILE
        WHEN WS-FROM = 0
            MOVE "This file was processed before v5.2.0, which kept no item history" TO LK-NOTE
        WHEN OTHER
            PERFORM LOOK-IN-ACCEPTED-FILE
    END-EVALUATE
    GOBACK.

*> The register keeps the newest 256 files, so an older one is found by going
*> back. Without this a payment that posted long ago could be called skipped.
FIND-ACCEPTING-GENERATION.
    PERFORM VARYING WS-G FROM LK-TIP BY -1 UNTIL WS-G = 0 OR WS-FOUND = 1
        MOVE "REPLAY" TO WS-KIND
        MOVE "replay" TO WS-NAME
        PERFORM CHECK-FILE
        IF WS-OK = 0 EXIT PARAGRAPH END-IF
        PERFORM OPEN-ROWS
        PERFORM UNTIL WS-EOF = 1
            READ ROW-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-ROW-REC(1:12) = LK-AGENT AND FD-ROW-REC(14:6) = LK-SEQ
                        MOVE 1 TO WS-FOUND
                        IF FD-ROW-REC(86:4) IS NUMERIC
                            MOVE FD-ROW-REC(86:4) TO WS-FROM
                        END-IF
                    END-IF
            END-READ
        END-PERFORM
        CLOSE ROW-FILE
    END-PERFORM
    .

LOOK-IN-ACCEPTED-FILE.
    MOVE WS-FROM TO WS-G LK-GEN
    MOVE "JOURNAL" TO WS-KIND
    MOVE "journal" TO WS-NAME
    PERFORM CHECK-FILE
    IF WS-OK = 0 EXIT PARAGRAPH END-IF
    PERFORM OPEN-ROWS
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO JRN-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                *> An approval of an older item with the same reference has HITL
                IF JRN-AGENT-ID = LK-AGENT AND JRN-TXN-REF = LK-REF
                    AND JRN-SOURCE NOT = "HITL"
                    MOVE "POSTED" TO LK-ANSWER
                    MOVE 1 TO WS-EOF
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE

    PERFORM FIND-REJECT-ROW
    IF WS-OK = 0
        MOVE "UNKNOWN" TO LK-ANSWER
        EXIT PARAGRAPH
    END-IF
    IF LK-ANSWER = "POSTED"
        IF WS-FOUND = 1
            MOVE "Another item in this file with the same reference was held or refused" TO LK-NOTE
        END-IF
        EXIT PARAGRAPH
    END-IF
    IF WS-FOUND = 1
        MOVE REJ-CODE TO LK-CODE
        IF REJ-CODE = "H001"
            PERFORM FOLLOW-HELD-ITEM
        ELSE
            MOVE "REFUSED" TO LK-ANSWER
        END-IF
        EXIT PARAGRAPH
    END-IF

    *> Freezing an account or denying an item, for example, leaves no such row
    IF LK-AGENT = "OPERATOR"
        MOVE "This file was processed. It may hold an operator action, which has no row of its own" TO LK-NOTE
        EXIT PARAGRAPH
    END-IF

    *> Not in the file that was processed. A different file with the same number
    *> may have been refused since.
    PERFORM VARYING WS-G FROM WS-FROM BY 1 UNTIL WS-G > LK-TIP
        PERFORM FIND-CONFLICT-ROW
        IF WS-OK = 0 EXIT PARAGRAPH END-IF
        IF WS-FOUND = 1
            MOVE "REFUSED" TO LK-ANSWER
            MOVE "E044" TO LK-CODE
            MOVE WS-G TO LK-GEN
            MOVE "Another file with this number was processed before, without this reference" TO LK-NOTE
            EXIT PARAGRAPH
        END-IF
        IF WS-G = 9999 EXIT PERFORM END-IF
    END-PERFORM
    MOVE "NOT-SEEN" TO LK-ANSWER
    MOVE "This file was processed, and no payment in it has this reference" TO LK-NOTE
    .

*> The first row for this agent, file number and reference in generation WS-G
FIND-REJECT-ROW.
    MOVE 0 TO WS-FOUND
    PERFORM CHECK-REJECTS
    IF WS-OK = 0 EXIT PARAGRAPH END-IF
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF REJ-AGENT-ID = LK-AGENT AND REJ-TXN-REF = LK-REF
                    AND REJ-DETAIL(105:10) = WS-SEQ-TAG
                    MOVE 1 TO WS-FOUND WS-EOF
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE
    .

FIND-CONFLICT-ROW.
    MOVE 0 TO WS-FOUND
    PERFORM CHECK-REJECTS
    IF WS-OK = 0 EXIT PARAGRAPH END-IF
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF REJ-AGENT-ID = LK-AGENT AND REJ-CODE = "E044"
                    AND REJ-DETAIL(105:10) = WS-SEQ-TAG
                    MOVE 1 TO WS-FOUND WS-EOF
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE
    .

CHECK-REJECTS.
    MOVE "REJECTS" TO WS-KIND
    MOVE "rejects" TO WS-NAME
    PERFORM CHECK-FILE
    IF WS-OK = 1 PERFORM OPEN-ROWS END-IF
    .

*> A held item is decided in a later close: approved, denied or expired
FOLLOW-HELD-ITEM.
    MOVE SPACES TO WS-ITEM-KEY
    PERFORM VARYING WS-G FROM WS-FROM BY 1 UNTIL WS-G > LK-TIP
        MOVE "PENDING" TO WS-KIND
        MOVE "pending" TO WS-NAME
        PERFORM CHECK-FILE
        IF WS-OK = 0
            MOVE "UNKNOWN" TO LK-ANSWER
            EXIT PARAGRAPH
        END-IF
        PERFORM READ-ITEM-STATUS
        MOVE WS-G TO LK-GEN
        EVALUATE WS-ST
            WHEN "P"
                MOVE "HELD" TO LK-ANSWER
                MOVE "Waiting for a person to approve or deny it" TO LK-NOTE
            WHEN "A"
                MOVE "POSTED" TO LK-ANSWER
                MOVE "Held first, then approved" TO LK-NOTE
                MOVE SPACES TO LK-CODE
                EXIT PARAGRAPH
            WHEN "D"
                MOVE "REFUSED" TO LK-ANSWER
                MOVE "Held first, then denied by the operator" TO LK-NOTE
                EXIT PARAGRAPH
            WHEN "E"
                MOVE "REFUSED" TO LK-ANSWER
                MOVE "Held first, then expired without a decision" TO LK-NOTE
                EXIT PARAGRAPH
            WHEN OTHER
                MOVE "UNKNOWN" TO LK-ANSWER
                MOVE "The held item is no longer on the register" TO LK-NOTE
                EXIT PARAGRAPH
        END-EVALUATE
        IF WS-G = 9999 EXIT PERFORM END-IF
    END-PERFORM
    .

*> A reference is on the register once. After it is dropped it can be used again,
*> so everything but the status has to stay the same.
READ-ITEM-STATUS.
    MOVE SPACES TO WS-ST
    PERFORM OPEN-ROWS
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO PEND-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF PEND-ID = LK-REF AND PEND-AGENT-ID = LK-AGENT
                    IF WS-ITEM-KEY = SPACES
                        MOVE PEND-REC(1:71) TO WS-ITEM-KEY
                    END-IF
                    IF PEND-REC(1:71) = WS-ITEM-KEY
                        MOVE PEND-STATUS TO WS-ST
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE
    .

*> The number was never accepted. The newest trace of it decides.
LOOK-FOR-REFUSED-FILE.
    PERFORM VARYING WS-G FROM LK-TIP BY -1 UNTIL WS-G = 0
        PERFORM CHECK-REJECTS
        IF WS-OK = 0 EXIT PARAGRAPH END-IF
        PERFORM UNTIL WS-EOF = 1
            READ ROW-FILE INTO REJ-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF REJ-AGENT-ID = LK-AGENT AND REJ-DETAIL(105:10) = WS-SEQ-TAG
                        MOVE 1 TO WS-FOUND WS-EOF
                    END-IF
            END-READ
        END-PERFORM
        CLOSE ROW-FILE
        IF WS-FOUND = 1
            MOVE WS-G TO LK-GEN
            MOVE REJ-CODE TO LK-CODE
            IF REJ-CODE = "E003"
                MOVE "SKIPPED" TO LK-ANSWER
                MOVE "A file with this or a higher number was processed before" TO LK-NOTE
            ELSE
                MOVE "REFUSED" TO LK-ANSWER
                MOVE "The whole file was refused. The number can be used again" TO LK-NOTE
            END-IF
            EXIT PARAGRAPH
        END-IF
    END-PERFORM

    MOVE LK-TIP TO LK-GEN
    MOVE "NOT-SEEN" TO LK-ANSWER
    EVALUATE TRUE
        WHEN WS-LAST-KNOWN = 0
            MOVE "No account belongs to this agent" TO LK-NOTE
        WHEN LK-SEQ <= WS-LAST-SEQ
            MOVE "A higher file number was processed, so this one can no longer be used" TO LK-NOTE
        WHEN OTHER
            MOVE "No file with this number was processed or refused with a readable header" TO LK-NOTE
    END-EVALUATE
    .

*> The operator's file number is kept on account 12000000
READ-LAST-SEQUENCE.
    MOVE LK-TIP TO WS-G
    MOVE "master" TO WS-NAME
    PERFORM BUILD-PATH
    MOVE 0 TO WS-EOF
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 0 TO WS-OK
        MOVE "The account master cannot be read" TO LK-NOTE
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-OK
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF MAST-AGENT-ID = LK-AGENT
                    OR (LK-AGENT = "OPERATOR" AND MAST-ACCT-ID = 12000000)
                    MOVE 1 TO WS-LAST-KNOWN
                    IF MAST-LAST-SEQ > WS-LAST-SEQ
                        MOVE MAST-LAST-SEQ TO WS-LAST-SEQ
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    .

BUILD-PATH.
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(LK-DIR) "/master/" FUNCTION TRIM(WS-NAME) ".g" WS-G
        DELIMITED BY SIZE INTO WS-PATH
    .

OPEN-ROWS.
    PERFORM BUILD-PATH
    MOVE 0 TO WS-EOF
    OPEN INPUT ROW-FILE
    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-EOF END-IF
    .

*> Compares one file of generation WS-G with its manifest
CHECK-FILE.
    MOVE 0 TO WS-OK
    MOVE SPACES TO WS-WANT WS-MF-PATH WS-KEY WS-SHA-DATA
    STRING FUNCTION TRIM(LK-DIR) "/master/manifest.g" WS-G DELIMITED BY SIZE INTO WS-MF-PATH
    STRING "MF-SHA|" FUNCTION TRIM(WS-KIND) "|" DELIMITED BY SIZE INTO WS-KEY
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-KEY)) TO WS-SHA-LEN
    OPEN INPUT MANIF-FILE
    IF WS-FSTAT = "00"
        PERFORM 17 TIMES
            READ MANIF-FILE
                AT END EXIT PERFORM
                NOT AT END
                    IF FD-MANIF-REC(1:WS-SHA-LEN) = WS-KEY
                        MOVE FD-MANIF-REC(WS-SHA-LEN + 1:64) TO WS-WANT
                    END-IF
            END-READ
        END-PERFORM
        CLOSE MANIF-FILE
    END-IF
    PERFORM BUILD-PATH
    MOVE WS-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-PATH)) TO WS-SHA-LEN
    IF WS-WANT NOT = SPACES
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-SHA-ERR
        IF WS-SHA-ERR = 0 AND WS-SHA-OUT = WS-WANT MOVE 1 TO WS-OK END-IF
    END-IF
    IF WS-OK = 0
        MOVE SPACES TO LK-NOTE
        STRING "master/" FUNCTION TRIM(WS-NAME) ".g" WS-G
               " does not match its manifest, or there is none" DELIMITED BY SIZE INTO LK-NOTE
    END-IF
    .

END PROGRAM ITEM-LOOKUP.
