>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-INBOX.
*> Pure-COBOL agent inbox packager & pre-flight validator.
*> Usage:
*>   bin/ledgerbol-inbox BUILD <pipe-input-file> <output-txn-file>
*>   bin/ledgerbol-inbox CHECK <txn-file>
*> BUILD converts simple pipe-delimited staging lines into exact 128-byte
*> fixed-width H/D/T inbox files with automatically computed trailer count,
*> amount control total, and DR+CR account hash total.
*> CHECK pre-flight validates any .txn file before the nightly batch window.

ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS TEXT-ONLY IS X"20" THRU X"FF".
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT IN-FILE ASSIGN TO WS-IN-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-IN-STAT.
    SELECT OUT-FILE ASSIGN TO WS-OUT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-OUT-STAT.

DATA DIVISION.
FILE SECTION.
FD  IN-FILE.
01  IN-REC                    PIC X(256).

FD  OUT-FILE.
01  OUT-REC                   PIC X(128).

WORKING-STORAGE SECTION.
COPY "inbox-rec.cpy".

01  WS-CMD                    PIC X(512) VALUE SPACES.
01  WS-MODE                   PIC X(16) VALUE SPACES.
01  WS-IN-PATH                PIC X(256) VALUE SPACES.
01  WS-OUT-PATH               PIC X(256) VALUE SPACES.
01  WS-IN-STAT                PIC XX VALUE SPACES.
01  WS-OUT-STAT               PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-ERRS                   PIC 9(4) VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

*> Pipe-delimited parse fields
01  WS-F1                     PIC X(16) VALUE SPACES.
01  WS-F2                     PIC X(24) VALUE SPACES.
01  WS-F3                     PIC X(16) VALUE SPACES.
01  WS-F4                     PIC X(16) VALUE SPACES.
01  WS-F5                     PIC X(16) VALUE SPACES.
01  WS-F6                     PIC X(16) VALUE SPACES.
01  WS-F7                     PIC X(24) VALUE SPACES.
01  WS-F8                     PIC X(16) VALUE SPACES.
01  WS-F9                     PIC X(16) VALUE SPACES.
01  WS-F10                    PIC X(80) VALUE SPACES.

01  WS-CNT                    PIC 9(6) VALUE 0.
01  WS-MNY-SUM                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-AMT-TMP            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TRL-TMP            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-HASH                   PIC 9(16) VALUE 0.
01  WS-LINE-NO                PIC 9(6) VALUE 0.
01  WS-HDR-OK                 PIC 9 VALUE 0.
01  WS-TRL-OK                 PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-CMD FROM COMMAND-LINE
    UNSTRING FUNCTION TRIM(WS-CMD) DELIMITED BY ALL SPACE
        INTO WS-MODE WS-IN-PATH WS-OUT-PATH
    END-UNSTRING

    EVALUATE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-MODE))
        WHEN "BUILD"
            PERFORM DO-BUILD
        WHEN "CHECK"
            PERFORM DO-CHECK
        WHEN OTHER
            DISPLAY "USAGE: ledgerbol-inbox BUILD <in.pipe> <out.txn> | CHECK <file.txn>"
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-EVALUATE

    IF WS-ERRS > 0 OR WS-SIZE-ERR > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

DO-BUILD.
    IF WS-IN-PATH = SPACES OR WS-OUT-PATH = SPACES
        DISPLAY "INBOX BUILD ERROR: Missing input or output path"
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF
    OPEN INPUT IN-FILE
    IF WS-IN-STAT NOT = "00"
        DISPLAY "INBOX BUILD ERROR: Cannot open " FUNCTION TRIM(WS-IN-PATH)
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF
    OPEN OUTPUT OUT-FILE
    IF WS-OUT-STAT NOT = "00"
        DISPLAY "INBOX BUILD ERROR: Cannot open " FUNCTION TRIM(WS-OUT-PATH)
        CLOSE IN-FILE
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-EOF WS-LINE-NO WS-CNT WS-MNY-SUM WS-HASH WS-HDR-OK
    PERFORM UNTIL WS-EOF = 1
        READ IN-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-LINE-NO
                IF WS-LINE-NO >= 100000 OR IN-REC IS NOT TEXT-ONLY
                    DISPLAY "INBOX BUILD ERROR: Control character or no proper end at line " WS-LINE-NO
                    ADD 1 TO WS-ERRS
                    EXIT PERFORM
                END-IF
                IF FUNCTION TRIM(IN-REC) NOT = SPACES
                    AND IN-REC(1:1) NOT = "#"
                    PERFORM PARSE-AND-EMIT-PIPE
                END-IF
        END-READ
    END-PERFORM

    IF WS-HDR-OK = 1 AND WS-ERRS = 0
        INITIALIZE INBOX-REC
        MOVE "T"        TO TRL-REC-TYPE
        MOVE WS-CNT     TO TRL-DETAIL-COUNT
        MOVE WS-MNY-SUM TO TRL-AMOUNT-SUM
        MOVE WS-HASH    TO TRL-ACCT-HASH
        MOVE INBOX-REC  TO OUT-REC
        WRITE OUT-REC
        DISPLAY "INBOX BUILD OK: " FUNCTION TRIM(WS-OUT-PATH)
                " details=" WS-CNT " hash=" WS-HASH
    ELSE
        DISPLAY "INBOX BUILD FAIL: Missing H header or parse error"
        ADD 1 TO WS-ERRS
    END-IF

    CLOSE IN-FILE
    CLOSE OUT-FILE
    .

PARSE-AND-EMIT-PIPE.
    MOVE SPACES TO WS-F1 WS-F2 WS-F3 WS-F4 WS-F5 WS-F6 WS-F7 WS-F8 WS-F9 WS-F10
    UNSTRING IN-REC DELIMITED BY "|"
        INTO WS-F1 WS-F2 WS-F3 WS-F4 WS-F5 WS-F6 WS-F7 WS-F8 WS-F9 WS-F10
    END-UNSTRING

    EVALUATE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-F1))
        WHEN "H"
            IF WS-HDR-OK = 1
                DISPLAY "INBOX BUILD ERROR: Duplicate H header record"
                ADD 1 TO WS-ERRS
                EXIT PARAGRAPH
            END-IF
            INITIALIZE INBOX-REC
            MOVE "H"                                TO HDR-REC-TYPE
            MOVE FUNCTION TRIM(WS-F2)               TO HDR-AGENT-ID
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-F3)) TO HDR-BATCH-SEQ
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-F4)) TO HDR-BUS-DATE
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-F5)) TO HDR-PRIMARY-ACCT
            MOVE INBOX-REC TO OUT-REC
            WRITE OUT-REC
            MOVE 1 TO WS-HDR-OK

        WHEN "D"
            IF WS-HDR-OK = 0
                DISPLAY "INBOX BUILD ERROR: Detail row before H header"
                ADD 1 TO WS-ERRS
                EXIT PARAGRAPH
            END-IF
            INITIALIZE INBOX-REC
            MOVE "D"                                TO DTL-REC-TYPE
            MOVE FUNCTION TRIM(WS-F2)               TO DTL-TXN-REF
            MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-F3)) TO DTL-TXN-CODE
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-F4)) TO DTL-DR-ACCT
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-F5)) TO DTL-CR-ACCT
            MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-F6)) TO DTL-DC-FLAG
            COMPUTE WS-MNY-AMT-TMP ROUNDED MODE IS NEAREST-EVEN =
                FUNCTION NUMVAL(FUNCTION TRIM(WS-F7))
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-COMPUTE
            IF WS-MNY-AMT-TMP < 0
                DISPLAY "INBOX BUILD ERROR: Negative detail amount rejected"
                ADD 1 TO WS-ERRS
                EXIT PARAGRAPH
            END-IF
            MOVE WS-MNY-AMT-TMP                     TO DTL-AMOUNT
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-F8)) TO DTL-EXPIRY-DATE
            MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-F9)) TO DTL-FEE-CODE
            MOVE WS-F10(1:68)                       TO DTL-MEMO
            MOVE INBOX-REC TO OUT-REC
            WRITE OUT-REC
            ADD 1 TO WS-CNT
            ADD WS-MNY-AMT-TMP TO WS-MNY-SUM
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-ADD
            ADD DTL-DR-ACCT TO WS-HASH
            ADD DTL-CR-ACCT TO WS-HASH

        WHEN OTHER
            DISPLAY "INBOX BUILD ERROR: Unknown pipe row type " FUNCTION TRIM(WS-F1)
            ADD 1 TO WS-ERRS
    END-EVALUATE
    .

DO-CHECK.
    IF WS-IN-PATH = SPACES
        DISPLAY "INBOX CHECK ERROR: Missing .txn file path"
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF
    OPEN INPUT IN-FILE
    IF WS-IN-STAT NOT = "00"
        DISPLAY "INBOX CHECK FAIL: Cannot open " FUNCTION TRIM(WS-IN-PATH)
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-EOF WS-LINE-NO WS-CNT WS-MNY-SUM WS-HASH WS-HDR-OK WS-TRL-OK
    PERFORM UNTIL WS-EOF = 1
        READ IN-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-LINE-NO
                IF WS-LINE-NO >= 1000 OR IN-REC IS NOT TEXT-ONLY
                    DISPLAY "INBOX CHECK FAIL: Control character or too many lines at line " WS-LINE-NO
                    ADD 1 TO WS-ERRS
                    EXIT PERFORM
                END-IF
                MOVE IN-REC(1:128) TO INBOX-REC
                EVALUATE INB-REC-TYPE
                    WHEN "H"
                        IF WS-LINE-NO NOT = 1 OR HDR-BATCH-SEQ IS NOT NUMERIC
                            DISPLAY "INBOX CHECK FAIL: Invalid H header at line " WS-LINE-NO
                            ADD 1 TO WS-ERRS
                        ELSE
                            MOVE 1 TO WS-HDR-OK
                        END-IF
                    WHEN "D"
                        IF DTL-DR-ACCT IS NOT NUMERIC
                            OR DTL-CR-ACCT IS NOT NUMERIC
                            OR DTL-AMOUNT IS NOT NUMERIC
                            OR DTL-EXPIRY-DATE IS NOT NUMERIC
                            DISPLAY "INBOX CHECK FAIL: Non-numeric detail at line " WS-LINE-NO
                            ADD 1 TO WS-ERRS
                        ELSE
                            ADD 1 TO WS-CNT
                            MOVE DTL-AMOUNT TO WS-MNY-AMT-TMP
                            ADD WS-MNY-AMT-TMP TO WS-MNY-SUM
                                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                            END-ADD
                            ADD DTL-DR-ACCT TO WS-HASH
                            ADD DTL-CR-ACCT TO WS-HASH
                        END-IF
                    WHEN "T"
                        MOVE 1 TO WS-TRL-OK
                        IF TRL-DETAIL-COUNT IS NOT NUMERIC
                            OR TRL-AMOUNT-SUM IS NOT NUMERIC
                            OR TRL-ACCT-HASH IS NOT NUMERIC
                            DISPLAY "INBOX CHECK FAIL: Non-numeric trailer at line " WS-LINE-NO
                            ADD 1 TO WS-ERRS
                        ELSE
                            MOVE TRL-AMOUNT-SUM TO WS-MNY-TRL-TMP
                            IF TRL-DETAIL-COUNT NOT = WS-CNT
                                DISPLAY "INBOX CHECK FAIL [E005]: Detail count mismatch"
                                ADD 1 TO WS-ERRS
                            END-IF
                            IF WS-MNY-TRL-TMP NOT = WS-MNY-SUM
                                DISPLAY "INBOX CHECK FAIL [E006]: Amount sum mismatch"
                                ADD 1 TO WS-ERRS
                            END-IF
                            IF TRL-ACCT-HASH NOT = WS-HASH
                                DISPLAY "INBOX CHECK FAIL [E007]: Account hash mismatch"
                                ADD 1 TO WS-ERRS
                            END-IF
                        END-IF
                    WHEN OTHER
                        DISPLAY "INBOX CHECK FAIL [E008]: Bad rec type at line " WS-LINE-NO
                        ADD 1 TO WS-ERRS
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE IN-FILE

    IF WS-HDR-OK = 0 OR WS-TRL-OK = 0
        DISPLAY "INBOX CHECK FAIL: Missing H header or T trailer"
        ADD 1 TO WS-ERRS
    END-IF
    IF WS-ERRS = 0 AND WS-SIZE-ERR = 0
        DISPLAY "INBOX CHECK PASS: " FUNCTION TRIM(WS-IN-PATH)
                " details=" WS-CNT " hash=" WS-HASH
    END-IF
    .
