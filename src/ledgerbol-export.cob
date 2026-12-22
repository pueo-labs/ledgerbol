>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-EXPORT.
*> Pure-COBOL RFC-4180 CSV exporter for current master accounts and full
*> multi-generation journal history (reports/accounts.csv, reports/journal.csv).
*> Exit: 0 done, 1 exported but the evidence check of the newest generation failed,
*> 2 wrong arguments, 4 a file cannot be read or written.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT JRN-FILE ASSIGN TO WS-JRN-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT ACCT-CSV-FILE ASSIGN TO "reports/accounts.csv"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT JRN-CSV-FILE ASSIGN TO "reports/journal.csv"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  JRN-FILE.
01  FD-JRN-REC                PIC X(160).

FD  ACCT-CSV-FILE.
01  FD-ACCT-CSV-REC           PIC X(400).

FD  JRN-CSV-FILE.
01  FD-JRN-CSV-REC            PIC X(400).

WORKING-STORAGE SECTION.
COPY "jrn-rec.cpy".

01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-TIP-GEN                PIC 9(4) VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-G                      PIC 9(4) VALUE 0.
01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-JRN-PATH               PIC X(64) VALUE SPACES.

01  WS-ACCT-ROWS              PIC 9(6) VALUE 0.
01  WS-JRN-ROWS               PIC 9(6) VALUE 0.
01  WS-MNY-AVAIL              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-FMT-IN             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-FMT-EDIT               PIC -(13)9.99.
01  WS-F1                     PIC X(18) VALUE SPACES.
01  WS-F2                     PIC X(18) VALUE SPACES.
01  WS-F3                     PIC X(18) VALUE SPACES.
01  WS-F4                     PIC X(18) VALUE SPACES.
01  WS-F5                     PIC X(18) VALUE SPACES.
01  WS-F6                     PIC X(18) VALUE SPACES.
01  WS-SEQ-DISP               PIC 9(6) VALUE 0.
01  WS-POST-DISP              PIC 9(9) VALUE 0.

*> Text fields as CSV: X"22" is the quote character
01  WS-TEXT                   PIC X(80) VALUE SPACES.
01  WS-TEXT-I                 PIC 9(4) COMP-5 VALUE 0.
01  WS-CSV                    PIC X(162) VALUE SPACES.
01  WS-CSV-AGENT              PIC X(162) VALUE SPACES.
01  WS-CSV-REF                PIC X(162) VALUE SPACES.

01  WS-SNAP-DIR               PIC X(192) VALUE ".".
01  WS-EVID-STATE             PIC X(24) VALUE SPACES.
01  WS-EVID-REASON            PIC X(32) VALUE SPACES.
01  WS-MF-SEAL                PIC X(64) VALUE SPACES.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-OUT-PATH               PIC X(256) VALUE SPACES.
01  WS-OUT-OP                 PIC X(1) VALUE "P".
01  WS-OUT-RECS               PIC 9(9) COMP-5 VALUE 0.
01  WS-OUT-BYTES              PIC 9(9) COMP-5 VALUE 0.
01  WS-OUT-ERR                PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC > 0
        DISPLAY "USAGE: ledgerbol-export (no arguments; writes reports/accounts.csv and reports/journal.csv)"
            UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE SPACES TO CTRL-REC
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT = "00"
        READ CTRL-FILE
            AT END CONTINUE
        END-READ
        CLOSE CTRL-FILE
    END-IF
    IF CTRL-GEN-NUM IS NOT NUMERIC
        DISPLAY "EXPORT ERROR: Cannot read master/control.dat" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE CTRL-GEN-NUM TO WS-TIP-GEN WS-GEN-STR
    STRING "master/master.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH

    PERFORM CHECK-JOURNALS
    PERFORM EXPORT-ACCOUNTS
    PERFORM EXPORT-JOURNALS

    DISPLAY "LEDGERBOL-EXPORT: Wrote reports/accounts.csv (" WS-ACCT-ROWS
            " rows) and reports/journal.csv (" WS-JRN-ROWS " rows)"
    MOVE 0 TO RETURN-CODE
    CALL "SNAP-CHECK" USING WS-SNAP-DIR WS-EVID-STATE WS-EVID-REASON WS-MF-SEAL CTRL-REC
    IF WS-EVID-STATE = "INVALID" OR WS-EVID-STATE = "INCOMPLETE"
        DISPLAY "EXPORT WARNING: these figures are not verified (" FUNCTION TRIM(WS-EVID-STATE)
                ": " FUNCTION TRIM(WS-EVID-REASON) ")" UPON SYSERR
        MOVE 1 TO RETURN-CODE
    END-IF
    STOP RUN.

*> A journal that is missing would look like nights without entries
CHECK-JOURNALS.
    PERFORM VARYING WS-G FROM 1 BY 1 UNTIL WS-G > WS-TIP-GEN
        PERFORM OPEN-JOURNAL
        CLOSE JRN-FILE
        IF WS-G = 9999 EXIT PERFORM END-IF
    END-PERFORM
    .

OPEN-JOURNAL.
    MOVE SPACES TO WS-JRN-PATH
    STRING "master/journal.g" WS-G DELIMITED BY SIZE INTO WS-JRN-PATH
    OPEN INPUT JRN-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "EXPORT ERROR: Cannot open " FUNCTION TRIM(WS-JRN-PATH) UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    .

STOP-NOT-WRITTEN.
    DISPLAY "EXPORT ERROR: Cannot write " FUNCTION TRIM(WS-OUT-PATH)
            " completely. Is there a directory reports, and space on the disk?" UPON SYSERR
    MOVE 4 TO RETURN-CODE
    STOP RUN
    .

*> CLOSE does not report a full disk, so the file is read back
PROVE-OUTPUT.
    CALL "FILE-PROOF" USING WS-OUT-OP WS-OUT-PATH WS-OUT-RECS WS-OUT-BYTES WS-OUT-ERR
    IF WS-OUT-ERR NOT = 0 PERFORM STOP-NOT-WRITTEN END-IF
    .

EXPORT-ACCOUNTS.
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "EXPORT ERROR: Cannot open " FUNCTION TRIM(WS-MAST-PATH) UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE "reports/accounts.csv" TO WS-OUT-PATH
    MOVE 0 TO WS-OUT-RECS WS-OUT-BYTES
    OPEN OUTPUT ACCT-CSV-FILE
    IF WS-FSTAT NOT = "00" PERFORM STOP-NOT-WRITTEN END-IF
    MOVE "acct_id,agent_id,acct_name,class,tier,status,gl_balance,credit_limit,daily_limit,txn_limit,hitl_limit,available_funds,last_seq,post_count"
        TO FD-ACCT-CSV-REC
    PERFORM WRITE-ACCOUNT-ROW

    MOVE 0 TO WS-EOF WS-ACCT-ROWS
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-ACCT-ROWS
                MOVE MAST-BALANCE TO WS-MNY-FMT-IN
                PERFORM FMT-CSV-MNY
                MOVE WS-FMT-EDIT TO WS-F1

                MOVE MAST-CREDIT-LIMIT TO WS-MNY-FMT-IN
                PERFORM FMT-CSV-MNY
                MOVE WS-FMT-EDIT TO WS-F2

                MOVE MAST-DAILY-LIMIT TO WS-MNY-FMT-IN
                PERFORM FMT-CSV-MNY
                MOVE WS-FMT-EDIT TO WS-F3

                MOVE MAST-TXN-LIMIT TO WS-MNY-FMT-IN
                PERFORM FMT-CSV-MNY
                MOVE WS-FMT-EDIT TO WS-F4

                MOVE MAST-HITL-LIMIT TO WS-MNY-FMT-IN
                PERFORM FMT-CSV-MNY
                MOVE WS-FMT-EDIT TO WS-F5

                IF MAST-CLASS = 2 AND MAST-STATUS = "A"
                    SUBTRACT MAST-BALANCE FROM MAST-CREDIT-LIMIT GIVING WS-MNY-AVAIL
                        ON SIZE ERROR MOVE 0 TO WS-MNY-AVAIL
                    END-SUBTRACT
                ELSE
                    MOVE 0 TO WS-MNY-AVAIL
                END-IF
                MOVE WS-MNY-AVAIL TO WS-MNY-FMT-IN
                PERFORM FMT-CSV-MNY
                MOVE WS-FMT-EDIT TO WS-F6

                MOVE MAST-LAST-SEQ   TO WS-SEQ-DISP
                MOVE MAST-POST-COUNT TO WS-POST-DISP

                MOVE MAST-AGENT-ID TO WS-TEXT
                PERFORM QUOTE-IF-NEEDED
                MOVE WS-CSV TO WS-CSV-AGENT
                MOVE MAST-ACCT-NAME TO WS-TEXT
                PERFORM QUOTE-TEXT

                MOVE SPACES TO FD-ACCT-CSV-REC
                STRING MAST-ACCT-ID ","
                       FUNCTION TRIM(WS-CSV-AGENT) ","
                       FUNCTION TRIM(WS-CSV) ","
                       MAST-CLASS ","
                       FUNCTION TRIM(MAST-TIER) ","
                       MAST-STATUS ","
                       FUNCTION TRIM(WS-F1) ","
                       FUNCTION TRIM(WS-F2) ","
                       FUNCTION TRIM(WS-F3) ","
                       FUNCTION TRIM(WS-F4) ","
                       FUNCTION TRIM(WS-F5) ","
                       FUNCTION TRIM(WS-F6) ","
                       WS-SEQ-DISP ","
                       WS-POST-DISP
                    DELIMITED BY SIZE INTO FD-ACCT-CSV-REC
                END-STRING
                PERFORM WRITE-ACCOUNT-ROW
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    CLOSE ACCT-CSV-FILE
    PERFORM PROVE-OUTPUT
    .

WRITE-ACCOUNT-ROW.
    ADD 1 TO WS-OUT-RECS
    ADD FUNCTION LENGTH(FUNCTION TRIM(FD-ACCT-CSV-REC TRAILING)) TO WS-OUT-BYTES
    WRITE FD-ACCT-CSV-REC
    IF WS-FSTAT NOT = "00" PERFORM STOP-NOT-WRITTEN END-IF
    .

EXPORT-JOURNALS.
    MOVE "reports/journal.csv" TO WS-OUT-PATH
    MOVE 0 TO WS-OUT-RECS WS-OUT-BYTES
    OPEN OUTPUT JRN-CSV-FILE
    IF WS-FSTAT NOT = "00" PERFORM STOP-NOT-WRITTEN END-IF
    MOVE "gen,bus_date,entry_seq,txn_ref,txn_code,agent_id,acct_id,counter_acct,sign,amount,source,memo"
        TO FD-JRN-CSV-REC
    PERFORM WRITE-JOURNAL-ROW

    MOVE 0 TO WS-JRN-ROWS
    PERFORM VARYING WS-G FROM 1 BY 1 UNTIL WS-G > WS-TIP-GEN
        PERFORM OPEN-JOURNAL
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ JRN-FILE INTO JRN-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END PERFORM EXPORT-ONE-ENTRY
            END-READ
        END-PERFORM
        CLOSE JRN-FILE
        IF WS-G = 9999 EXIT PERFORM END-IF
    END-PERFORM
    CLOSE JRN-CSV-FILE
    PERFORM PROVE-OUTPUT
    .

EXPORT-ONE-ENTRY.
    ADD 1 TO WS-JRN-ROWS
    MOVE JRN-AMOUNT TO WS-MNY-FMT-IN
    PERFORM FMT-CSV-MNY
    MOVE WS-FMT-EDIT TO WS-F1
    MOVE JRN-TXN-REF TO WS-TEXT
    PERFORM QUOTE-IF-NEEDED
    MOVE WS-CSV TO WS-CSV-REF
    MOVE JRN-AGENT-ID TO WS-TEXT
    PERFORM QUOTE-IF-NEEDED
    MOVE WS-CSV TO WS-CSV-AGENT
    MOVE JRN-MEMO TO WS-TEXT
    PERFORM QUOTE-TEXT
    MOVE SPACES TO FD-JRN-CSV-REC
    STRING JRN-GEN ","
           JRN-BUS-DATE ","
           JRN-ENTRY-SEQ ","
           FUNCTION TRIM(WS-CSV-REF) ","
           FUNCTION TRIM(JRN-TXN-CODE) ","
           FUNCTION TRIM(WS-CSV-AGENT) ","
           JRN-ACCT-ID ","
           JRN-COUNTER-ACCT ","
           JRN-SIGN ","
           FUNCTION TRIM(WS-F1) ","
           FUNCTION TRIM(JRN-SOURCE) ","
           FUNCTION TRIM(WS-CSV)
        DELIMITED BY SIZE INTO FD-JRN-CSV-REC
    END-STRING
    PERFORM WRITE-JOURNAL-ROW
    .

WRITE-JOURNAL-ROW.
    ADD 1 TO WS-OUT-RECS
    ADD FUNCTION LENGTH(FUNCTION TRIM(FD-JRN-CSV-REC TRAILING)) TO WS-OUT-BYTES
    WRITE FD-JRN-CSV-REC
    IF WS-FSTAT NOT = "00" PERFORM STOP-NOT-WRITTEN END-IF
    .

*> RFC 4180: a field with a comma or a quote stands in quotes, a quote is doubled
QUOTE-IF-NEEDED.
    PERFORM QUOTE-TEXT
    MOVE 0 TO WS-TEXT-I
    INSPECT WS-TEXT TALLYING WS-TEXT-I FOR ALL "," ALL X"22"
    IF WS-TEXT-I = 0 MOVE FUNCTION TRIM(WS-TEXT) TO WS-CSV END-IF
    .

QUOTE-TEXT.
    *> Printable ASCII only, as in ledgerbol pending: other bytes can control a terminal
    PERFORM VARYING WS-TEXT-I FROM 1 BY 1 UNTIL WS-TEXT-I > 80
        IF WS-TEXT(WS-TEXT-I:1) < " " OR WS-TEXT(WS-TEXT-I:1) > "~"
            MOVE "?" TO WS-TEXT(WS-TEXT-I:1)
        END-IF
    END-PERFORM
    MOVE SPACES TO WS-CSV
    STRING X"22" FUNCTION SUBSTITUTE(FUNCTION TRIM(WS-TEXT), X"22", X"2222") X"22"
        DELIMITED BY SIZE INTO WS-CSV
    END-STRING
    .

FMT-CSV-MNY.
    IF WS-MNY-FMT-IN = 0
        MOVE 0 TO WS-MNY-FMT-IN
    END-IF
    MOVE WS-MNY-FMT-IN TO WS-FMT-EDIT
    .
