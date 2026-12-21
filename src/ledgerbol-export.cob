>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-EXPORT.
*> Pure-COBOL RFC-4180 CSV exporter for current master accounts and full
*> multi-generation journal history (reports/accounts.csv, reports/journal.csv).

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
01  FD-ACCT-CSV-REC           PIC X(256).

FD  JRN-CSV-FILE.
01  FD-JRN-CSV-REC            PIC X(256).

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

PROCEDURE DIVISION.
MAIN-PARA.
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "EXPORT ERROR: Cannot open master/control.dat"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    READ CTRL-FILE
        AT END
            DISPLAY "EXPORT ERROR: Empty master/control.dat"
            CLOSE CTRL-FILE
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-READ
    CLOSE CTRL-FILE

    MOVE CTRL-GEN-NUM TO WS-TIP-GEN WS-GEN-STR
    STRING "master/master.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH

    PERFORM EXPORT-ACCOUNTS
    PERFORM EXPORT-JOURNALS

    DISPLAY "LEDGERBOL-EXPORT: Wrote reports/accounts.csv (" WS-ACCT-ROWS
            " rows) and reports/journal.csv (" WS-JRN-ROWS " rows)"
    MOVE 0 TO RETURN-CODE
    STOP RUN.

EXPORT-ACCOUNTS.
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "EXPORT ERROR: Cannot open " FUNCTION TRIM(WS-MAST-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    OPEN OUTPUT ACCT-CSV-FILE
    MOVE "acct_id,agent_id,acct_name,class,tier,status,gl_balance,credit_limit,daily_limit,txn_limit,hitl_limit,available_funds,last_seq,post_count"
        TO FD-ACCT-CSV-REC
    WRITE FD-ACCT-CSV-REC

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

                MOVE SPACES TO FD-ACCT-CSV-REC
                STRING MAST-ACCT-ID ","
                       FUNCTION TRIM(MAST-AGENT-ID) ","
                       '"' FUNCTION TRIM(MAST-ACCT-NAME) '",'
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
                WRITE FD-ACCT-CSV-REC
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    CLOSE ACCT-CSV-FILE
    .

EXPORT-JOURNALS.
    OPEN OUTPUT JRN-CSV-FILE
    MOVE "gen,bus_date,entry_seq,txn_ref,txn_code,agent_id,acct_id,counter_acct,sign,amount,source,memo"
        TO FD-JRN-CSV-REC
    WRITE FD-JRN-CSV-REC

    MOVE 0 TO WS-JRN-ROWS
    PERFORM VARYING WS-G FROM 1 BY 1 UNTIL WS-G > WS-TIP-GEN
        MOVE WS-G TO WS-GEN-STR
        MOVE SPACES TO WS-JRN-PATH
        STRING "master/journal.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-JRN-PATH
        OPEN INPUT JRN-FILE
        IF WS-FSTAT = "00"
            MOVE 0 TO WS-EOF
            PERFORM UNTIL WS-EOF = 1
                READ JRN-FILE INTO JRN-REC
                    AT END MOVE 1 TO WS-EOF
                    NOT AT END
                        ADD 1 TO WS-JRN-ROWS
                        MOVE JRN-AMOUNT TO WS-MNY-FMT-IN
                        PERFORM FMT-CSV-MNY
                        MOVE WS-FMT-EDIT TO WS-F1
                        MOVE SPACES TO FD-JRN-CSV-REC
                        STRING JRN-GEN ","
                               JRN-BUS-DATE ","
                               JRN-ENTRY-SEQ ","
                               FUNCTION TRIM(JRN-TXN-REF) ","
                               FUNCTION TRIM(JRN-TXN-CODE) ","
                               FUNCTION TRIM(JRN-AGENT-ID) ","
                               JRN-ACCT-ID ","
                               JRN-COUNTER-ACCT ","
                               JRN-SIGN ","
                               FUNCTION TRIM(WS-F1) ","
                               FUNCTION TRIM(JRN-SOURCE) ","
                               '"' FUNCTION TRIM(JRN-MEMO) '"'
                            DELIMITED BY SIZE INTO FD-JRN-CSV-REC
                        END-STRING
                        WRITE FD-JRN-CSV-REC
                END-READ
            END-PERFORM
            CLOSE JRN-FILE
        END-IF
    END-PERFORM
    CLOSE JRN-CSV-FILE
    .

FMT-CSV-MNY.
    IF WS-MNY-FMT-IN = 0
        MOVE 0 TO WS-MNY-FMT-IN
    END-IF
    MOVE WS-MNY-FMT-IN TO WS-FMT-EDIT
    .
