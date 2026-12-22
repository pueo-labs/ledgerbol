>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. ITEM-LOOKUP.
*> What became of one payment an agent sent (Issue #20). Opens files INPUT only.
*>
*> The caller must have checked the newest generation with SNAP-CHECK. Every
*> file used here is compared with the manifest of its own generation first.
*>
*>   LK-ANSWER : POSTED, HELD, REFUSED, SKIPPED or NOT-SEEN, or
*>               UNKNOWN when the ledger does not hold enough evidence
*>   LK-GEN    : the generation the answer comes from
*>   LK-CODE   : reason code, if there is one
*>
*> It reads every generation from the newest back. master/replay.gNNNN ends with
*> the files that generation accepted, and master/rejects.gNNNN carries the file
*> number in columns 105 to 114 of its detail. A number can be accepted twice,
*> because a key rotation starts again at 1. Then the newest POSTED or HELD wins,
*> so that nobody sends a payment again that is there, and the note names a newer
*> file with this number that was refused.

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
01  WS-AT                     PIC 9(4) COMP-5 VALUE 0.
01  WS-LAST-G                 PIC 9(4) VALUE 0.
01  WS-DONE                   PIC 9 VALUE 0.
01  WS-LISTED                 PIC 9 VALUE 0.
01  WS-HERE                   PIC 9 VALUE 0.
01  WS-HELD                   PIC 9 VALUE 0.
01  WS-ACCEPTED               PIC 9 VALUE 0.
01  WS-ACC-GEN                PIC 9(4) VALUE 0.
01  WS-OLD-SEEN               PIC 9 VALUE 0.
01  WS-TEXT                   PIC X(200) VALUE SPACES.
01  WS-ROW-CODE               PIC X(4) VALUE SPACES.
01  WS-ITEM-CODE              PIC X(4) VALUE SPACES.
01  WS-ITEM-GEN               PIC 9(4) VALUE 0.
01  WS-ITEM-NOTE              PIC X(200) VALUE SPACES.
01  WS-FILE-CODE              PIC X(4) VALUE SPACES.
01  WS-FILE-GEN               PIC 9(4) VALUE 0.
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
01  LK-NOTE                   PIC X(200).

PROCEDURE DIVISION USING LK-DIR LK-TIP LK-AGENT LK-SEQ LK-REF
                         LK-ANSWER LK-GEN LK-CODE LK-NOTE.
MAIN-PARA.
    MOVE "UNKNOWN" TO LK-ANSWER
    MOVE LK-TIP TO LK-GEN
    MOVE SPACES TO LK-CODE LK-NOTE WS-SEQ-TAG
    STRING "SEQ=" LK-SEQ DELIMITED BY SIZE INTO WS-SEQ-TAG
    MOVE 0 TO WS-LAST-SEQ WS-LAST-KNOWN WS-DONE WS-ACCEPTED WS-OLD-SEEN
    MOVE SPACES TO WS-ITEM-CODE WS-FILE-CODE WS-ITEM-NOTE
    PERFORM READ-LAST-SEQUENCE
    IF WS-OK = 0 GOBACK END-IF
    IF WS-LAST-KNOWN = 0
        MOVE "No account belongs to this agent. The name must be spelled as in the ledger" TO LK-NOTE
        GOBACK
    END-IF
    PERFORM VARYING WS-AT FROM LK-TIP BY -1 UNTIL WS-AT = 0 OR WS-DONE = 1
        PERFORM LOOK-IN-GENERATION
    END-PERFORM
    IF WS-DONE = 0 PERFORM DECIDE END-IF
    IF LK-ANSWER = "POSTED" OR LK-ANSWER = "HELD" PERFORM NOTE-NEWER-FILE END-IF
    GOBACK.

*> Sets WS-DONE when no older generation can change the answer
LOOK-IN-GENERATION.
    MOVE WS-AT TO WS-G
    PERFORM READ-ACCEPTED-FILES
    IF WS-OK = 0
        PERFORM STOP-UNKNOWN
        EXIT PARAGRAPH
    END-IF
    EVALUATE TRUE
        WHEN WS-LISTED = 0
            PERFORM LOOK-IN-OLD-FORMAT
        WHEN WS-HERE = 1
            IF WS-ACCEPTED = 0 MOVE WS-G TO WS-ACC-GEN END-IF
            MOVE 1 TO WS-ACCEPTED
            PERFORM LOOK-IN-ACCEPTED-FILE
        WHEN OTHER
            PERFORM NOTE-REFUSED-FILE
    END-EVALUATE
    .

STOP-UNKNOWN.
    MOVE "UNKNOWN" TO LK-ANSWER
    MOVE SPACES TO LK-CODE
    MOVE WS-G TO LK-GEN
    MOVE 1 TO WS-DONE
    .

READ-ACCEPTED-FILES.
    MOVE 0 TO WS-LISTED WS-HERE
    MOVE "REPLAY" TO WS-KIND
    MOVE "replay" TO WS-NAME
    PERFORM CHECK-FILE
    IF WS-OK = 0 EXIT PARAGRAPH END-IF
    PERFORM OPEN-ROWS
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-ROW-REC(1:15) = "FILES-ACCEPTED|"
                    MOVE 1 TO WS-LISTED
                ELSE
                    IF WS-LISTED = 1 AND FD-ROW-REC(1:12) = LK-AGENT
                        AND FD-ROW-REC(14:6) = LK-SEQ
                        MOVE 1 TO WS-HERE
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE
    .

*> Before v5.2.0 a generation did not say which file an item came from. If the
*> reference is there at all, it may be this payment.
LOOK-IN-OLD-FORMAT.
    MOVE 0 TO WS-FOUND
    MOVE 1 TO WS-OLD-SEEN
    PERFORM CHECK-JOURNAL
    IF WS-OK = 1
        PERFORM UNTIL WS-EOF = 1
            READ ROW-FILE INTO JRN-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF JRN-AGENT-ID = LK-AGENT AND JRN-TXN-REF = LK-REF MOVE 1 TO WS-FOUND END-IF
            END-READ
        END-PERFORM
        CLOSE ROW-FILE
        PERFORM CHECK-REJECTS
    END-IF
    IF WS-OK = 1
        PERFORM UNTIL WS-EOF = 1
            READ ROW-FILE INTO REJ-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF REJ-AGENT-ID = LK-AGENT AND REJ-TXN-REF = LK-REF MOVE 1 TO WS-FOUND END-IF
            END-READ
        END-PERFORM
        CLOSE ROW-FILE
    END-IF
    IF WS-OK = 0 OR WS-FOUND = 1
        IF WS-OK = 1
            MOVE "This reference is in a generation from before v5.2.0, which did not record file numbers"
                TO LK-NOTE
        END-IF
        PERFORM STOP-UNKNOWN
    END-IF
    .

LOOK-IN-ACCEPTED-FILE.
    MOVE 0 TO WS-FOUND WS-HELD
    PERFORM CHECK-JOURNAL
    IF WS-OK = 0
        PERFORM STOP-UNKNOWN
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO JRN-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                *> Approvals, standing orders and interest come from no file of the agent
                IF JRN-AGENT-ID = LK-AGENT AND JRN-TXN-REF = LK-REF
                    AND (JRN-SOURCE = "INBX" OR JRN-SOURCE = "ESCR" OR JRN-SOURCE = "REVS")
                    MOVE 1 TO WS-FOUND WS-EOF
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE

    *> One file can use a reference twice. A held item is never refused as well,
    *> so it counts more than a refused one.
    MOVE SPACES TO WS-ROW-CODE
    PERFORM CHECK-REJECTS
    IF WS-OK = 0
        PERFORM STOP-UNKNOWN
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF REJ-AGENT-ID = LK-AGENT AND REJ-TXN-REF = LK-REF
                    AND REJ-DETAIL(105:10) = WS-SEQ-TAG
                    IF REJ-CODE = "H001" MOVE 1 TO WS-HELD END-IF
                    IF WS-ROW-CODE = SPACES MOVE REJ-CODE TO WS-ROW-CODE END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE

    EVALUATE TRUE
        WHEN WS-FOUND = 1
            MOVE "POSTED" TO LK-ANSWER
            MOVE WS-AT TO LK-GEN
            MOVE 1 TO WS-DONE
            IF WS-ROW-CODE NOT = SPACES
                MOVE "Another item in this file with the same reference was held or refused" TO LK-NOTE
            END-IF
        WHEN WS-HELD = 1
            PERFORM FOLLOW-HELD-ITEM
        WHEN WS-ROW-CODE NOT = SPACES AND WS-ITEM-CODE = SPACES
            MOVE WS-ROW-CODE TO WS-ITEM-CODE
            MOVE WS-AT TO WS-ITEM-GEN
    END-EVALUATE
    .

*> The newest generation that refused or skipped a whole file with this number
NOTE-REFUSED-FILE.
    PERFORM CHECK-REJECTS
    IF WS-OK = 0
        PERFORM STOP-UNKNOWN
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ ROW-FILE INTO REJ-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF REJ-AGENT-ID = LK-AGENT AND REJ-DETAIL(105:10) = WS-SEQ-TAG
                    AND (WS-FILE-CODE = SPACES OR (WS-FILE-CODE = "E003" AND REJ-CODE NOT = "E003"))
                    MOVE REJ-CODE TO WS-FILE-CODE
                    MOVE WS-AT TO WS-FILE-GEN
                END-IF
        END-READ
    END-PERFORM
    CLOSE ROW-FILE
    .

*> The answer comes from an older file than one that was refused later
NOTE-NEWER-FILE.
    MOVE SPACES TO WS-TEXT
    EVALUATE TRUE
        WHEN WS-ITEM-CODE NOT = SPACES
            STRING "A newer file with this number used this reference too, and that payment did not post (g"
                   WS-ITEM-GEN " " WS-ITEM-CODE ")" DELIMITED BY SIZE INTO WS-TEXT
        WHEN WS-FILE-CODE NOT = SPACES AND WS-FILE-CODE NOT = "E003"
            STRING "A file with this number was refused as a whole later (g"
                   WS-FILE-GEN " " WS-FILE-CODE ")" DELIMITED BY SIZE INTO WS-TEXT
        WHEN OTHER
            EXIT PARAGRAPH
    END-EVALUATE
    IF LK-NOTE = SPACES
        MOVE WS-TEXT TO LK-NOTE
    ELSE
        MOVE LK-NOTE TO WS-ITEM-NOTE
        MOVE SPACES TO LK-NOTE
        STRING FUNCTION TRIM(WS-ITEM-NOTE) ". " FUNCTION TRIM(WS-TEXT)
            DELIMITED BY SIZE INTO LK-NOTE
    END-IF
    .

*> The item is in no journal and not waiting
DECIDE.
    MOVE LK-TIP TO LK-GEN
    MOVE SPACES TO LK-CODE LK-NOTE
    EVALUATE TRUE
        WHEN WS-ITEM-CODE NOT = SPACES
            MOVE "REFUSED" TO LK-ANSWER
            MOVE WS-ITEM-CODE TO LK-CODE
            MOVE WS-ITEM-GEN TO LK-GEN
            MOVE WS-ITEM-NOTE TO LK-NOTE
        *> Freezing an account or denying an item, for example, leaves no row
        WHEN WS-ACCEPTED = 1 AND LK-AGENT = "OPERATOR"
            MOVE "UNKNOWN" TO LK-ANSWER
            MOVE "This file was processed. It may hold an operator action, which has no row of its own"
                TO LK-NOTE
        WHEN WS-OLD-SEEN = 1 AND LK-AGENT = "OPERATOR" AND LK-SEQ NOT > WS-LAST-SEQ
            MOVE "UNKNOWN" TO LK-ANSWER
            MOVE "Generations from before v5.2.0 did not record file numbers, and an operator action has no row of its own"
                TO LK-NOTE
        WHEN WS-ACCEPTED = 1 AND (WS-FILE-CODE = SPACES OR WS-FILE-CODE = "E003")
            MOVE "NOT-SEEN" TO LK-ANSWER
            STRING "g" WS-ACC-GEN " processed a file with this number. No payment in it has this reference."
                   " A key rotation is not a payment and leaves no row" DELIMITED BY SIZE INTO LK-NOTE
            *> The numbers started again, so the file in the inbox may be a newer one
            IF LK-SEQ > WS-LAST-SEQ
                MOVE SPACES TO LK-NOTE
                STRING "g" WS-ACC-GEN " processed a file with this number, without this payment (a key rotation leaves no row)."
                       " The numbers started again, so a newer file with it is still to be processed"
                    DELIMITED BY SIZE INTO LK-NOTE
            END-IF
        WHEN WS-FILE-CODE = "E003"
            MOVE "SKIPPED" TO LK-ANSWER
            MOVE WS-FILE-CODE TO LK-CODE
            MOVE WS-FILE-GEN TO LK-GEN
            MOVE "A higher file number was processed before this one" TO LK-NOTE
        WHEN WS-FILE-CODE NOT = SPACES
            MOVE "REFUSED" TO LK-ANSWER
            MOVE WS-FILE-CODE TO LK-CODE
            MOVE WS-FILE-GEN TO LK-GEN
            IF LK-SEQ > WS-LAST-SEQ
                MOVE "The whole file was refused. The number can be used again" TO LK-NOTE
            ELSE
                MOVE "The whole file was refused. To send it again, use a new number" TO LK-NOTE
            END-IF
            IF WS-ACCEPTED = 1
                MOVE LK-NOTE TO WS-TEXT
                MOVE SPACES TO LK-NOTE
                STRING FUNCTION TRIM(WS-TEXT) ". Before that, g" WS-ACC-GEN
                       " processed a file with this number, without this payment" DELIMITED BY SIZE INTO LK-NOTE
            END-IF
        WHEN OTHER
            MOVE "NOT-SEEN" TO LK-ANSWER
            IF LK-SEQ > WS-LAST-SEQ
                MOVE "No trace of this payment" TO LK-NOTE
            ELSE
                MOVE "No trace of this payment. A higher file number was processed, so use a new one"
                    TO LK-NOTE
            END-IF
    END-EVALUATE
    .

CHECK-JOURNAL.
    MOVE "JOURNAL" TO WS-KIND
    MOVE "journal" TO WS-NAME
    PERFORM CHECK-FILE
    IF WS-OK = 1 PERFORM OPEN-ROWS END-IF
    .

CHECK-REJECTS.
    MOVE "REJECTS" TO WS-KIND
    MOVE "rejects" TO WS-NAME
    PERFORM CHECK-FILE
    IF WS-OK = 1 PERFORM OPEN-ROWS END-IF
    .

*> A held item is decided in a later close: approved, denied or expired
FOLLOW-HELD-ITEM.
    MOVE SPACES TO WS-ITEM-KEY WS-ST
    PERFORM VARYING WS-G FROM WS-AT BY 1 UNTIL WS-G > LK-TIP
        MOVE "PENDING" TO WS-KIND
        MOVE "pending" TO WS-NAME
        PERFORM CHECK-FILE
        IF WS-OK = 0
            PERFORM STOP-UNKNOWN
            EXIT PARAGRAPH
        END-IF
        PERFORM READ-ITEM-STATUS
        MOVE WS-G TO WS-LAST-G
        IF WS-ST NOT = "P" OR WS-G = 9999 EXIT PERFORM END-IF
    END-PERFORM
    MOVE WS-LAST-G TO LK-GEN
    EVALUATE WS-ST
        WHEN "P"
            MOVE "HELD" TO LK-ANSWER
            MOVE "H001" TO LK-CODE
            MOVE "Waiting for a person to approve or deny it" TO LK-NOTE
            MOVE 1 TO WS-DONE
        WHEN "A"
            MOVE "POSTED" TO LK-ANSWER
            MOVE "Held first, then approved" TO LK-NOTE
            MOVE 1 TO WS-DONE
        WHEN "D"
            MOVE "Held first, then denied by the operator" TO LK-NOTE
        WHEN "E"
            MOVE "Held first, then expired without a decision" TO LK-NOTE
        WHEN OTHER
            MOVE WS-LAST-G TO WS-G
            MOVE "The held item is no longer on the register" TO LK-NOTE
            PERFORM STOP-UNKNOWN
    END-EVALUATE
    IF (WS-ST = "D" OR WS-ST = "E") AND WS-ITEM-CODE = SPACES
        MOVE "H001" TO WS-ITEM-CODE
        MOVE WS-LAST-G TO WS-ITEM-GEN
        MOVE LK-NOTE TO WS-ITEM-NOTE
    END-IF
    *> An older generation can still give the answer, and this note is not about it
    IF WS-DONE = 0 MOVE SPACES TO LK-NOTE END-IF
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
