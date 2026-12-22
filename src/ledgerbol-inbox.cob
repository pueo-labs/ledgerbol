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
*>
*> BUILD never cuts or guesses a value: what does not fit its field is an error.
*> It writes the output only after every line was read without one, and it
*> replaces nothing but an earlier .txn file.
*> Exit: 0 done, 1 the content is refused, 2 wrong arguments, 4 a file cannot be
*> read or written.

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
01  IN-REC                    PIC X(1024).

FD  OUT-FILE.
01  OUT-REC                   PIC X(128).

WORKING-STORAGE SECTION.
COPY "inbox-rec.cpy".

01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG                    PIC X(1024) VALUE SPACES.
01  WS-MODE                   PIC X(16) VALUE SPACES.
01  WS-IN-PATH                PIC X(256) VALUE SPACES.
01  WS-OUT-PATH               PIC X(256) VALUE SPACES.
01  WS-IN-STAT                PIC XX VALUE SPACES.
01  WS-OUT-STAT               PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-ERRS                   PIC 9(6) VALUE 0.
01  WS-IO-ERR                 PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

*> Pipe-delimited parse fields, as wide as a line so that nothing is cut
01  WS-FIELDS.
    05 WS-F                   PIC X(1024) OCCURS 11 TIMES.
01  WS-FI                     PIC 99 VALUE 0.
01  WS-MAX                    PIC 9(4) COMP-5 VALUE 0.
01  WS-DIGITS                 PIC 9(13) VALUE 0.
01  WS-WHOLE                  PIC X(1024) VALUE SPACES.
01  WS-CENTS                  PIC X(1024) VALUE SPACES.
01  WS-REST                   PIC X(1024) VALUE SPACES.
01  WS-LEN                    PIC 9(4) COMP-5 VALUE 0.
01  WS-LINE-ERR               PIC 9 VALUE 0.
01  WS-DUE-NAME               PIC X(32) VALUE SPACES.

*> Header, at most 256 details and the trailer, held until all lines are read
01  WS-ROW-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-ROW-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ROWS.
    05 WS-ROW                 PIC X(128) OCCURS 258 TIMES.
01  WS-PROOF-RECS             PIC 9(9) COMP-5 VALUE 0.
01  WS-PROOF-BYTES            PIC 9(9) COMP-5 VALUE 0.
01  WS-PROOF-ERR              PIC 9 VALUE 0.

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
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC > 0
        ACCEPT WS-ARG FROM ARGUMENT-VALUE
        IF WS-ARG(17:) = SPACES
            MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG)) TO WS-MODE
        END-IF
    END-IF
    IF NOT ((WS-MODE = "BUILD" AND WS-ARGC = 3) OR (WS-MODE = "CHECK" AND WS-ARGC = 2))
        PERFORM STOP-WITH-USAGE
    END-IF
    PERFORM VARYING WS-ARG-I FROM 2 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-ARG
        ACCEPT WS-ARG FROM ARGUMENT-VALUE
        IF WS-ARG = SPACES OR WS-ARG(257:) NOT = SPACES
            DISPLAY "INBOX USAGE ERROR: a path is empty or longer than 256 characters" UPON SYSERR
            PERFORM STOP-WITH-USAGE
        END-IF
        IF WS-ARG-I = 2
            MOVE WS-ARG TO WS-IN-PATH
        ELSE
            MOVE WS-ARG TO WS-OUT-PATH
        END-IF
    END-PERFORM

    IF WS-MODE = "BUILD"
        PERFORM DO-BUILD
    ELSE
        PERFORM DO-CHECK
    END-IF

    EVALUATE TRUE
        WHEN WS-IO-ERR = 1                    MOVE 4 TO RETURN-CODE
        WHEN WS-ERRS > 0 OR WS-SIZE-ERR > 0   MOVE 1 TO RETURN-CODE
        WHEN OTHER                            MOVE 0 TO RETURN-CODE
    END-EVALUATE
    STOP RUN.

STOP-WITH-USAGE.
    DISPLAY "USAGE: ledgerbol-inbox BUILD <in.pipe> <out.txn> | CHECK <file.txn>" UPON SYSERR
    MOVE 2 TO RETURN-CODE
    STOP RUN
    .

DO-BUILD.
    OPEN INPUT IN-FILE
    IF WS-IN-STAT NOT = "00"
        DISPLAY "INBOX BUILD ERROR: Cannot open " FUNCTION TRIM(WS-IN-PATH) UPON SYSERR
        MOVE 1 TO WS-IO-ERR
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-EOF WS-LINE-NO WS-CNT WS-MNY-SUM WS-HASH WS-HDR-OK WS-ROW-CNT
    PERFORM UNTIL WS-EOF = 1
        READ IN-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-LINE-NO
                IF WS-LINE-NO >= 100000 OR IN-REC IS NOT TEXT-ONLY
                    DISPLAY "INBOX BUILD ERROR: Control character or no proper end at line " WS-LINE-NO UPON SYSERR
                    ADD 1 TO WS-ERRS
                    EXIT PERFORM
                END-IF
                IF FUNCTION TRIM(IN-REC) NOT = SPACES
                    AND IN-REC(1:1) NOT = "#"
                    PERFORM PARSE-PIPE-LINE
                END-IF
        END-READ
    END-PERFORM
    CLOSE IN-FILE

    IF WS-HDR-OK = 0 OR WS-ERRS > 0
        DISPLAY "INBOX BUILD FAIL: Missing H header or parse error. Nothing was written" UPON SYSERR
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF

    INITIALIZE INBOX-REC
    MOVE "T"        TO TRL-REC-TYPE
    MOVE WS-CNT     TO TRL-DETAIL-COUNT
    MOVE WS-MNY-SUM TO TRL-AMOUNT-SUM
    MOVE WS-HASH    TO TRL-ACCT-HASH
    PERFORM KEEP-ROW

    PERFORM CHECK-TARGET
    IF WS-IO-ERR = 0 PERFORM WRITE-ROWS END-IF
    IF WS-IO-ERR = 0
        DISPLAY "INBOX BUILD OK: " FUNCTION TRIM(WS-OUT-PATH)
                " details=" WS-CNT " hash=" WS-HASH
    END-IF
    .

KEEP-ROW.
    ADD 1 TO WS-ROW-CNT
    MOVE INBOX-REC TO WS-ROW(WS-ROW-CNT)
    .

*> The output path could name the input, a key or a sealed ledger file. Only an
*> inbox file, or an empty one with the name of an inbox file, is replaced.
CHECK-TARGET.
    *> A device such as /dev/stdout: never read from it
    IF WS-OUT-PATH(1:5) = "/dev/" EXIT PARAGRAPH END-IF
    MOVE SPACES TO OUT-REC INBOX-REC
    OPEN INPUT OUT-FILE
    IF WS-OUT-STAT = "35" EXIT PARAGRAPH END-IF
    IF WS-OUT-STAT = "00"
        READ OUT-FILE
            AT END
                MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-OUT-PATH TRAILING)) TO WS-LEN
                IF WS-LEN > 4
                    IF WS-OUT-PATH(WS-LEN - 3:4) = ".txn" MOVE "H" TO INBOX-REC END-IF
                END-IF
                IF INB-REC-TYPE = "H" MOVE 0 TO HDR-BATCH-SEQ HDR-BUS-DATE END-IF
            NOT AT END
                MOVE OUT-REC TO INBOX-REC
        END-READ
        CLOSE OUT-FILE
    END-IF
    IF INB-REC-TYPE NOT = "H" OR HDR-BATCH-SEQ IS NOT NUMERIC OR HDR-BUS-DATE IS NOT NUMERIC
        DISPLAY "INBOX BUILD ERROR: " FUNCTION TRIM(WS-OUT-PATH)
                " exists and is not an inbox file" UPON SYSERR
        MOVE 1 TO WS-IO-ERR
    END-IF
    .

WRITE-ROWS.
    OPEN OUTPUT OUT-FILE
    IF WS-OUT-STAT NOT = "00"
        DISPLAY "INBOX BUILD ERROR: Cannot open " FUNCTION TRIM(WS-OUT-PATH) UPON SYSERR
        MOVE 1 TO WS-IO-ERR
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-PROOF-RECS WS-PROOF-BYTES
    PERFORM VARYING WS-ROW-I FROM 1 BY 1 UNTIL WS-ROW-I > WS-ROW-CNT
        WRITE OUT-REC FROM WS-ROW(WS-ROW-I)
        IF WS-OUT-STAT NOT = "00" MOVE 1 TO WS-IO-ERR END-IF
        ADD 1 TO WS-PROOF-RECS
        ADD FUNCTION LENGTH(FUNCTION TRIM(WS-ROW(WS-ROW-I) TRAILING)) TO WS-PROOF-BYTES
    END-PERFORM
    CLOSE OUT-FILE
    *> CLOSE does not report a full disk, so the file is read back
    IF WS-IO-ERR = 0 AND WS-OUT-PATH(1:5) NOT = "/dev/"
        CALL "FILE-PROOF" USING "P" WS-OUT-PATH WS-PROOF-RECS WS-PROOF-BYTES WS-PROOF-ERR
        IF WS-PROOF-ERR NOT = 0 MOVE 1 TO WS-IO-ERR END-IF
    END-IF
    IF WS-IO-ERR = 1
        DISPLAY "INBOX BUILD ERROR: " FUNCTION TRIM(WS-OUT-PATH)
                " was not written completely. Do not use it" UPON SYSERR
    END-IF
    .

PARSE-PIPE-LINE.
    MOVE 0 TO WS-LINE-ERR
    MOVE SPACES TO WS-FIELDS
    UNSTRING IN-REC DELIMITED BY "|"
        INTO WS-F(1) WS-F(2) WS-F(3) WS-F(4) WS-F(5) WS-F(6) WS-F(7) WS-F(8) WS-F(9) WS-F(10) WS-F(11)
        ON OVERFLOW PERFORM REFUSE-EXTRA
    END-UNSTRING
    IF WS-F(11) NOT = SPACES AND WS-LINE-ERR = 0 PERFORM REFUSE-EXTRA END-IF
    IF WS-LINE-ERR = 1 EXIT PARAGRAPH END-IF

    EVALUATE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-F(1)))
        WHEN "H" PERFORM PARSE-HEADER
        WHEN "D" PERFORM PARSE-DETAIL
        WHEN OTHER
            DISPLAY "INBOX BUILD ERROR: Unknown row type at line " WS-LINE-NO UPON SYSERR
            ADD 1 TO WS-ERRS
    END-EVALUATE
    .

REFUSE-EXTRA.
    DISPLAY "INBOX BUILD ERROR: Too many fields at line " WS-LINE-NO
            " (a memo cannot contain a | character)" UPON SYSERR
    ADD 1 TO WS-ERRS
    MOVE 1 TO WS-LINE-ERR
    .

PARSE-HEADER.
    IF WS-HDR-OK = 1
        DISPLAY "INBOX BUILD ERROR: Duplicate H header record" UPON SYSERR
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-HDR-OK
    PERFORM VARYING WS-FI FROM 6 BY 1 UNTIL WS-FI > 10 OR WS-LINE-ERR = 1
        IF WS-F(WS-FI) NOT = SPACES PERFORM REFUSE-EXTRA END-IF
    END-PERFORM
    IF WS-LINE-ERR = 1 EXIT PARAGRAPH END-IF

    INITIALIZE INBOX-REC
    MOVE "H" TO HDR-REC-TYPE
    MOVE 2 TO WS-FI MOVE 12 TO WS-MAX PERFORM TAKE-TEXT
    MOVE WS-F(2) TO HDR-AGENT-ID
    MOVE 3 TO WS-FI MOVE 6 TO WS-MAX PERFORM TAKE-NUMBER
    MOVE WS-DIGITS TO HDR-BATCH-SEQ
    MOVE 4 TO WS-FI MOVE 8 TO WS-MAX PERFORM TAKE-NUMBER
    MOVE WS-DIGITS TO HDR-BUS-DATE
    MOVE 5 TO WS-FI MOVE 8 TO WS-MAX PERFORM TAKE-NUMBER
    MOVE WS-DIGITS TO HDR-PRIMARY-ACCT
    IF WS-LINE-ERR = 0 PERFORM KEEP-ROW END-IF
    .

PARSE-DETAIL.
    IF WS-HDR-OK = 0
        DISPLAY "INBOX BUILD ERROR: Detail row before H header" UPON SYSERR
        ADD 1 TO WS-ERRS
        EXIT PARAGRAPH
    END-IF
    IF WS-CNT >= 256
        DISPLAY "INBOX BUILD ERROR: More than 256 details. The close would refuse the file (E008)" UPON SYSERR
        ADD 1 TO WS-ERRS
        MOVE 1 TO WS-EOF
        EXIT PARAGRAPH
    END-IF

    INITIALIZE INBOX-REC
    MOVE "D" TO DTL-REC-TYPE
    MOVE 2 TO WS-FI MOVE 12 TO WS-MAX PERFORM TAKE-TEXT
    MOVE WS-F(2) TO DTL-TXN-REF
    MOVE 3 TO WS-FI MOVE 3 TO WS-MAX PERFORM TAKE-TEXT
    MOVE FUNCTION UPPER-CASE(WS-F(3)) TO DTL-TXN-CODE
    MOVE 4 TO WS-FI MOVE 8 TO WS-MAX PERFORM TAKE-NUMBER
    MOVE WS-DIGITS TO DTL-DR-ACCT
    MOVE 5 TO WS-FI PERFORM TAKE-NUMBER
    MOVE WS-DIGITS TO DTL-CR-ACCT
    MOVE 6 TO WS-FI MOVE 1 TO WS-MAX PERFORM TAKE-TEXT
    MOVE FUNCTION UPPER-CASE(WS-F(6)) TO DTL-DC-FLAG
    PERFORM TAKE-AMOUNT
    MOVE WS-MNY-AMT-TMP TO DTL-AMOUNT
    MOVE 8 TO WS-FI MOVE 8 TO WS-MAX PERFORM TAKE-NUMBER
    MOVE WS-DIGITS TO DTL-EXPIRY-DATE
    MOVE 9 TO WS-FI MOVE 4 TO WS-MAX PERFORM TAKE-TEXT
    MOVE FUNCTION UPPER-CASE(WS-F(9)) TO DTL-FEE-CODE
    IF WS-F(10)(69:) NOT = SPACES
        MOVE 10 TO WS-FI
        PERFORM REFUSE-FIELD
    END-IF
    MOVE WS-F(10) TO DTL-MEMO
    IF WS-LINE-ERR = 1 EXIT PARAGRAPH END-IF

    PERFORM KEEP-ROW
    ADD 1 TO WS-CNT
    ADD WS-MNY-AMT-TMP TO WS-MNY-SUM
        ON SIZE ERROR
            DISPLAY "INBOX BUILD ERROR: The amounts add up to more than a trailer can hold" UPON SYSERR
            MOVE 1 TO WS-LINE-ERR
    END-ADD
    ADD WS-LINE-ERR TO WS-ERRS
    ADD DTL-DR-ACCT TO WS-HASH
    ADD DTL-CR-ACCT TO WS-HASH
    .

*> Field WS-FI, without the spaces around it, must fit in WS-MAX characters
TAKE-TEXT.
    MOVE FUNCTION TRIM(WS-F(WS-FI)) TO WS-REST
    MOVE WS-REST TO WS-F(WS-FI)
    IF WS-REST(WS-MAX + 1:) NOT = SPACES PERFORM REFUSE-FIELD END-IF
    .

*> The same for a whole number. An empty field is 0.
TAKE-NUMBER.
    MOVE 0 TO WS-DIGITS
    PERFORM TAKE-TEXT
    IF WS-REST = SPACES OR WS-REST(WS-MAX + 1:) NOT = SPACES EXIT PARAGRAPH END-IF
    IF FUNCTION TRIM(WS-REST) IS NUMERIC
        MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-REST)) TO WS-DIGITS
    ELSE
        PERFORM REFUSE-FIELD
    END-IF
    .

*> Digits, and at most two decimals after a point. Anything else, such as 1,250.00
*> or 12.345, would become another amount, so it is refused.
TAKE-AMOUNT.
    MOVE 0 TO WS-MNY-AMT-TMP
    MOVE 7 TO WS-FI
    MOVE 16 TO WS-MAX
    PERFORM TAKE-TEXT
    IF WS-REST = SPACES OR WS-REST(17:) NOT = SPACES EXIT PARAGRAPH END-IF
    MOVE SPACES TO WS-WHOLE WS-CENTS WS-REST
    UNSTRING WS-F(7) DELIMITED BY "." INTO WS-WHOLE WS-CENTS WS-REST
    END-UNSTRING
    IF WS-WHOLE = SPACES AND WS-CENTS NOT = SPACES MOVE "0" TO WS-WHOLE END-IF
    IF WS-WHOLE = SPACES OR WS-WHOLE(14:) NOT = SPACES OR WS-CENTS(3:) NOT = SPACES OR WS-REST NOT = SPACES
        OR FUNCTION TRIM(WS-WHOLE TRAILING) IS NOT NUMERIC
        OR (WS-CENTS NOT = SPACES AND FUNCTION TRIM(WS-CENTS TRAILING) IS NOT NUMERIC)
        PERFORM REFUSE-FIELD
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-MNY-AMT-TMP ROUNDED MODE IS NEAREST-EVEN =
        FUNCTION NUMVAL(FUNCTION TRIM(WS-F(7)))
        ON SIZE ERROR PERFORM REFUSE-FIELD
    END-COMPUTE
    .

REFUSE-FIELD.
    ADD 1 TO WS-ERRS
    MOVE 1 TO WS-LINE-ERR
    EVALUATE TRUE
        WHEN WS-FI = 7
            DISPLAY "INBOX BUILD ERROR: Invalid amount at line " WS-LINE-NO
                    " (use digits and at most two decimals, for example 1250.00)" UPON SYSERR
        WHEN WS-FI = 10
            DISPLAY "INBOX BUILD ERROR: Memo longer than 68 characters at line " WS-LINE-NO UPON SYSERR
        WHEN OTHER
            DISPLAY "INBOX BUILD ERROR: Field " WS-FI " is too long or not a number at line " WS-LINE-NO UPON SYSERR
    END-EVALUATE
    .

DO-CHECK.
    OPEN INPUT IN-FILE
    IF WS-IN-STAT NOT = "00"
        DISPLAY "INBOX CHECK FAIL: Cannot open " FUNCTION TRIM(WS-IN-PATH) UPON SYSERR
        MOVE 1 TO WS-IO-ERR
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-EOF WS-LINE-NO WS-CNT WS-MNY-SUM WS-HASH WS-HDR-OK WS-TRL-OK
    PERFORM UNTIL WS-EOF = 1
        READ IN-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-LINE-NO
                IF WS-LINE-NO >= 1000 OR IN-REC IS NOT TEXT-ONLY
                    DISPLAY "INBOX CHECK FAIL: Control character or too many lines at line " WS-LINE-NO UPON SYSERR
                    ADD 1 TO WS-ERRS
                    EXIT PERFORM
                END-IF
                IF IN-REC(129:) NOT = SPACES
                    DISPLAY "INBOX CHECK FAIL [E008]: More than 128 characters at line " WS-LINE-NO UPON SYSERR
                    ADD 1 TO WS-ERRS
                END-IF
                MOVE IN-REC(1:128) TO INBOX-REC
                EVALUATE INB-REC-TYPE
                    WHEN "H"
                        IF WS-LINE-NO NOT = 1 OR HDR-BATCH-SEQ IS NOT NUMERIC
                            DISPLAY "INBOX CHECK FAIL: Invalid H header at line " WS-LINE-NO UPON SYSERR
                            ADD 1 TO WS-ERRS
                        ELSE
                            MOVE 1 TO WS-HDR-OK
                            PERFORM CHECK-FILE-NAME
                        END-IF
                    WHEN "D"
                        IF WS-TRL-OK = 1
                            DISPLAY "INBOX CHECK FAIL [E004]: Detail after the trailer at line " WS-LINE-NO UPON SYSERR
                            ADD 1 TO WS-ERRS
                        END-IF
                        IF WS-CNT = 256
                            DISPLAY "INBOX CHECK FAIL [E008]: More than 256 details" UPON SYSERR
                            ADD 1 TO WS-ERRS
                        END-IF
                        *> The close finds a hold or approval again only by its reference
                        IF DTL-TXN-REF = SPACES
                            OR DTL-DR-ACCT IS NOT NUMERIC
                            OR DTL-CR-ACCT IS NOT NUMERIC
                            OR DTL-AMOUNT IS NOT NUMERIC
                            OR DTL-EXPIRY-DATE IS NOT NUMERIC
                            DISPLAY "INBOX CHECK FAIL: Non-numeric field or blank reference at line " WS-LINE-NO UPON SYSERR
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
                            DISPLAY "INBOX CHECK FAIL: Non-numeric trailer at line " WS-LINE-NO UPON SYSERR
                            ADD 1 TO WS-ERRS
                        ELSE
                            MOVE TRL-AMOUNT-SUM TO WS-MNY-TRL-TMP
                            IF TRL-DETAIL-COUNT NOT = WS-CNT
                                DISPLAY "INBOX CHECK FAIL [E005]: Detail count mismatch" UPON SYSERR
                                ADD 1 TO WS-ERRS
                            END-IF
                            IF WS-MNY-TRL-TMP NOT = WS-MNY-SUM
                                DISPLAY "INBOX CHECK FAIL [E006]: Amount sum mismatch" UPON SYSERR
                                ADD 1 TO WS-ERRS
                            END-IF
                            IF TRL-ACCT-HASH NOT = WS-HASH
                                DISPLAY "INBOX CHECK FAIL [E007]: Account hash mismatch" UPON SYSERR
                                ADD 1 TO WS-ERRS
                            END-IF
                        END-IF
                    WHEN OTHER
                        DISPLAY "INBOX CHECK FAIL [E008]: Bad rec type at line " WS-LINE-NO UPON SYSERR
                        ADD 1 TO WS-ERRS
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE IN-FILE

    IF WS-HDR-OK = 0 OR WS-TRL-OK = 0
        DISPLAY "INBOX CHECK FAIL: Missing H header or T trailer" UPON SYSERR
        ADD 1 TO WS-ERRS
    END-IF
    IF WS-ERRS = 0 AND WS-SIZE-ERR = 0
        DISPLAY "INBOX CHECK PASS: " FUNCTION TRIM(WS-IN-PATH)
                " details=" WS-CNT " hash=" WS-HASH
    END-IF
    .

*> The close reads inbox/<agent>.txn only, and refuses a header with another name.
*> A file that is checked before it is moved there may be called anything.
CHECK-FILE-NAME.
    MOVE SPACES TO WS-DUE-NAME
    STRING "inbox/" FUNCTION TRIM(HDR-AGENT-ID) ".txn" DELIMITED BY SIZE INTO WS-DUE-NAME
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-DUE-NAME)) TO WS-LEN
    *> Only a file directly in a directory called inbox
    PERFORM VARYING WS-ROW-I FROM 256 BY -1 UNTIL WS-ROW-I < 7
        IF WS-IN-PATH(WS-ROW-I:1) = "/" EXIT PERFORM END-IF
    END-PERFORM
    IF WS-ROW-I < 7
        IF WS-IN-PATH(1:6) NOT = "inbox/" EXIT PARAGRAPH END-IF
    ELSE
        IF WS-IN-PATH(WS-ROW-I - 6:7) NOT = "/inbox/" EXIT PARAGRAPH END-IF
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-IN-PATH TRAILING)) TO WS-ROW-I
    IF WS-ROW-I >= WS-LEN
        IF WS-IN-PATH(WS-ROW-I - WS-LEN + 1:WS-LEN) = WS-DUE-NAME EXIT PARAGRAPH END-IF
    END-IF
    DISPLAY "INBOX CHECK FAIL [E002]: The header names " FUNCTION TRIM(HDR-AGENT-ID)
            ", so the file must be " FUNCTION TRIM(WS-DUE-NAME) UPON SYSERR
    ADD 1 TO WS-ERRS
    .
