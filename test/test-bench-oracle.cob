>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-BENCH-ORACLE.
*> 100% Pure-COBOL Benchmark Oracle & Multi-Shard Receipt Aggregator (Issue #10).
*> Modes:
*>   bin/test-bench-oracle ORACLE <workspace-dir> <per-agent-count>
*>     Independently asserts hand-derived RING closing balances, posting counts,
*>     exact summary/journal leg counts, and 0.00 trial balance.
*>   bin/test-bench-oracle AGGREGATE <shard-1> [<shard-2> ... <shard-16>]
*>     Reads every shard's authoritative master/summary.g0001 and
*>     master/metrics.g0001, asserts 0.00 TB and all 7 invariants, and outputs
*>     exact receipt-derived totals (never 2 * txns or fixed labels).
*>   bin/test-bench-oracle HOT <uniform-dir> <skewed-dir> <per-agent>
*>     Asserts two one-night closes posted the same number of details for the
*>     same number of cents with no rejects, and hand-derived legs per account:
*>     2n on every account when uniform; 5n on 20000002 when skewed.
*>   bin/test-bench-oracle GROWTH <dir> <depth> <per-agent>
*>     Checks a CHAIN ledger with empty schedules: every night's date, posts and
*>     legs, zero net journal, tip balances equal to genesis and exact
*>     cumulative posting counts.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT SUM-FILE ASSIGN TO WS-SUM-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT JRN-FILE ASSIGN TO WS-JRN-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MET-FILE ASSIGN TO WS-MET-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  SUM-FILE.
COPY "summary-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  JRN-FILE.
01  FD-JRN-REC                PIC X(160).

FD  MET-FILE.
01  FD-MET-REC                PIC X(160).

WORKING-STORAGE SECTION.
COPY "jrn-rec.cpy".

01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-MODE                   PIC X(16) VALUE SPACES.
01  WS-DIR                    PIC X(192) VALUE SPACES.
01  WS-ARG-CNT                PIC X(32) VALUE SPACES.
01  WS-PER-AGENT              PIC 9(4) COMP-5 VALUE 0.
01  WS-EXP-POST               PIC 9(6) VALUE 0.
01  WS-EXP-LEGS               PIC 9(6) VALUE 0.
01  WS-EXP-P3                 PIC 9(6) VALUE 0.
01  WS-EXP-P2                 PIC 9(6) VALUE 0.

01  WS-SUM-PATH               PIC X(256) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-JRN-PATH               PIC X(256) VALUE SPACES.
01  WS-MET-PATH               PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.

01  WS-MNY-TB                 PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-JRN-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-LEG                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-ACT-LEGS               PIC 9(6) VALUE 0.
01  WS-CHECKED-ACCTS          PIC 9(2) VALUE 0.

01  WS-SHARDS                 PIC 9(4) VALUE 0.
01  WS-TOT-READ               PIC 9(8) VALUE 0.
01  WS-TOT-POST               PIC 9(8) VALUE 0.
01  WS-TOT-HELD               PIC 9(8) VALUE 0.
01  WS-TOT-REJ                PIC 9(8) VALUE 0.
01  WS-TOT-SKIP               PIC 9(8) VALUE 0.
01  WS-TOT-LEGS               PIC 9(8) VALUE 0.
01  WS-MIN-MS                 PIC 9(8) VALUE 99999999.
01  WS-MAX-MS                 PIC 9(8) VALUE 0.
01  WS-CUR-MS                 PIC 9(8) VALUE 0.
01  WS-POS                    PIC 9(4) COMP-5 VALUE 0.
01  WS-FOUND-TOT              PIC 9 VALUE 0.
01  WS-MNY-AGG-TB             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-EDIT               PIC -(13)9.99.

01  WS-DEPTH                  PIC 9(4) VALUE 0.
01  WS-GEN                    PIC 9(4) VALUE 0.
01  WS-BASE-DATE              PIC 9(8) VALUE 0.
01  WS-EXP-DATE               PIC 9(8) VALUE 0.
01  WS-DAY-INT                PIC 9(8) COMP-5 VALUE 0.
01  WS-EXP-CNT                PIC 9(9) VALUE 0.
01  WS-ALL-LEGS               PIC 9(9) VALUE 0.
01  WS-GEN-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-GENESIS-TBL.
    05 WS-GENESIS-ENT OCCURS 256 TIMES.
       10 WG-ACCT             PIC 9(8).
       10 WG-BAL              PIC S9(13)V99 COMP-3.
       10 WG-POSTS            PIC 9(9) COMP-3.
01  WS-ARM                    PIC 9 COMP-5 VALUE 0.
01  WS-ARM-TBL.
    05 WS-ARM-ENT OCCURS 2 TIMES.
       10 WA-POSTS            PIC 9(6) VALUE 0.
       10 WA-LEGS             PIC 9(6) VALUE 0.
       10 WA-FILE-LEGS        PIC 9(6) VALUE 0.
       10 WA-MNY              PIC S9(13)V99 COMP-3 VALUE 0.
       10 WA-ACCT-LEGS        PIC 9(6) OCCURS 5 TIMES VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC < 2
        DISPLAY "USAGE: test-bench-oracle ORACLE <dir> <per-agent> | AGGREGATE <dir1> ..."
            UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    ACCEPT WS-MODE FROM ARGUMENT-VALUE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-MODE)) TO WS-MODE

    EVALUATE WS-MODE
        WHEN "ORACLE"
            IF WS-ARGC NOT = 3
                DISPLAY "USAGE: test-bench-oracle ORACLE <dir> <per-agent>" UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            END-IF
            ACCEPT WS-DIR FROM ARGUMENT-VALUE
            ACCEPT WS-ARG-CNT FROM ARGUMENT-VALUE
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG-CNT)) TO WS-PER-AGENT
            PERFORM RUN-ORACLE
        WHEN "AGGREGATE"
            PERFORM RUN-AGGREGATE
        WHEN "HOT"
            IF WS-ARGC NOT = 4
                DISPLAY "USAGE: test-bench-oracle HOT <uniform-dir> <skewed-dir> <per-agent>"
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            END-IF
            PERFORM RUN-HOT
        WHEN "GROWTH"
            IF WS-ARGC NOT = 4
                DISPLAY "USAGE: test-bench-oracle GROWTH <dir> <depth> <per-agent>"
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
            END-IF
            ACCEPT WS-DIR FROM ARGUMENT-VALUE
            ACCEPT WS-ARG-CNT FROM ARGUMENT-VALUE
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG-CNT)) TO WS-DEPTH
            ACCEPT WS-ARG-CNT FROM ARGUMENT-VALUE
            MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG-CNT)) TO WS-PER-AGENT
            PERFORM RUN-GROWTH
        WHEN OTHER
            DISPLAY "ORACLE ERROR: Unknown mode " FUNCTION TRIM(WS-MODE) UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
    END-EVALUATE

    IF WS-FAIL > 0 OR WS-SIZE-ERR NOT = 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

RUN-ORACLE.
    COMPUTE WS-EXP-POST = WS-PER-AGENT * 5
    COMPUTE WS-EXP-LEGS = (WS-PER-AGENT * 10) + 24
    COMPUTE WS-EXP-P3   = (WS-PER-AGENT * 2) + 2
    COMPUTE WS-EXP-P2   = (WS-PER-AGENT * 2) + 1

    MOVE SPACES TO WS-SUM-PATH WS-MAST-PATH WS-JRN-PATH
    STRING FUNCTION TRIM(WS-DIR) "/master/summary.g0001" DELIMITED BY SIZE INTO WS-SUM-PATH
    STRING FUNCTION TRIM(WS-DIR) "/master/master.g0001"  DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING FUNCTION TRIM(WS-DIR) "/master/journal.g0001" DELIMITED BY SIZE INTO WS-JRN-PATH

    *> 1. Check authoritative summary.g0001
    OPEN INPUT SUM-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open " FUNCTION TRIM(WS-SUM-PATH)
        ADD 1 TO WS-FAIL
        EXIT PARAGRAPH
    END-IF
    READ SUM-FILE
        AT END
            DISPLAY "FAIL: Empty summary.g0001"
            CLOSE SUM-FILE
            ADD 1 TO WS-FAIL
            EXIT PARAGRAPH
    END-READ
    CLOSE SUM-FILE

    IF SUM-RECS-READ = WS-EXP-POST AND SUM-RECS-POSTED = WS-EXP-POST
        AND SUM-RECS-HELD = 0 AND SUM-RECS-REJECTED = 0 AND SUM-RECS-SKIPPED = 0
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Summary counts mismatch read=" SUM-RECS-READ
                " post=" SUM-RECS-POSTED " exp=" WS-EXP-POST
        ADD 1 TO WS-FAIL
    END-IF

    IF SUM-JRN-LEGS = WS-EXP-LEGS AND SUM-MNY-TRIAL-BAL = 0
        AND SUM-INV-TXN-OK = "Y" AND SUM-INV-TB-OK = "Y" AND SUM-INV-ROLL-OK = "Y"
        AND SUM-INV-CTRL-OK = "Y" AND SUM-INV-ESCR-OK = "Y" AND SUM-INV-HASH-OK = "Y"
        AND SUM-INV-ZERO-OK = "Y"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Summary legs/invariants mismatch legs=" SUM-JRN-LEGS
                " exp=" WS-EXP-LEGS
        ADD 1 TO WS-FAIL
    END-IF

    *> 2. Check hand-derived closing balances & posting counts in master.g0001
    MOVE 0 TO WS-EOF WS-MNY-TB WS-CHECKED-ACCTS
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open " FUNCTION TRIM(WS-MAST-PATH)
        ADD 1 TO WS-FAIL
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD MAST-BALANCE TO WS-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                EVALUATE MAST-ACCT-ID
                    WHEN 20000001
                        ADD 1 TO WS-CHECKED-ACCTS
                        IF MAST-BALANCE = -1010.10 AND MAST-POST-COUNT = WS-EXP-P3
                            ADD 1 TO WS-PASS
                        ELSE
                            DISPLAY "FAIL: 20000001 bal=" MAST-BALANCE " posts=" MAST-POST-COUNT
                            ADD 1 TO WS-FAIL
                        END-IF
                    WHEN 20000002
                        ADD 1 TO WS-CHECKED-ACCTS
                        IF MAST-BALANCE = -1010.10 AND MAST-POST-COUNT = WS-EXP-P3
                            ADD 1 TO WS-PASS
                        ELSE
                            DISPLAY "FAIL: 20000002 bal=" MAST-BALANCE " posts=" MAST-POST-COUNT
                            ADD 1 TO WS-FAIL
                        END-IF
                    WHEN 20000003
                        ADD 1 TO WS-CHECKED-ACCTS
                        IF MAST-BALANCE = -1010.10 AND MAST-POST-COUNT = WS-EXP-P3
                            ADD 1 TO WS-PASS
                        ELSE
                            DISPLAY "FAIL: 20000003 bal=" MAST-BALANCE " posts=" MAST-POST-COUNT
                            ADD 1 TO WS-FAIL
                        END-IF
                    WHEN 20000004
                        ADD 1 TO WS-CHECKED-ACCTS
                        IF MAST-BALANCE = -1000.10 AND MAST-POST-COUNT = WS-EXP-P2
                            ADD 1 TO WS-PASS
                        ELSE
                            DISPLAY "FAIL: 20000004 bal=" MAST-BALANCE " posts=" MAST-POST-COUNT
                            ADD 1 TO WS-FAIL
                        END-IF
                    WHEN 20000005
                        ADD 1 TO WS-CHECKED-ACCTS
                        IF MAST-BALANCE = -1000.10 AND MAST-POST-COUNT = WS-EXP-P2
                            ADD 1 TO WS-PASS
                        ELSE
                            DISPLAY "FAIL: 20000005 bal=" MAST-BALANCE " posts=" MAST-POST-COUNT
                            ADD 1 TO WS-FAIL
                        END-IF
                    WHEN 50000000
                        ADD 1 TO WS-CHECKED-ACCTS
                        IF MAST-BALANCE = 0.79
                            ADD 1 TO WS-PASS
                        ELSE
                            DISPLAY "FAIL: 50000000 bal=" MAST-BALANCE " exp=0.79"
                            ADD 1 TO WS-FAIL
                        END-IF
                    WHEN 51000000
                        ADD 1 TO WS-CHECKED-ACCTS
                        IF MAST-BALANCE = 30.00
                            ADD 1 TO WS-PASS
                        ELSE
                            DISPLAY "FAIL: 51000000 bal=" MAST-BALANCE " exp=30.00"
                            ADD 1 TO WS-FAIL
                        END-IF
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    IF WS-MNY-TB = 0 AND WS-CHECKED-ACCTS = 7
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Master TB nonzero or missing target accounts (checked="
                WS-CHECKED-ACCTS ")"
        ADD 1 TO WS-FAIL
    END-IF

    *> 3. Independently scan journal.g0001 and verify exact leg count and 0.00 net sum
    MOVE 0 TO WS-EOF WS-ACT-LEGS WS-MNY-JRN-SUM
    OPEN INPUT JRN-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open " FUNCTION TRIM(WS-JRN-PATH)
        ADD 1 TO WS-FAIL
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-EOF = 1
        READ JRN-FILE INTO JRN-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-ACT-LEGS
                MOVE JRN-AMOUNT TO WS-MNY-LEG
                IF JRN-SIGN = "-"
                    SUBTRACT WS-MNY-LEG FROM 0 GIVING WS-MNY-LEG
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-SUBTRACT
                END-IF
                ADD WS-MNY-LEG TO WS-MNY-JRN-SUM
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
        END-READ
    END-PERFORM
    CLOSE JRN-FILE

    IF WS-ACT-LEGS = WS-EXP-LEGS AND WS-MNY-JRN-SUM = 0
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Journal legs=" WS-ACT-LEGS " exp=" WS-EXP-LEGS
                " sum=" WS-MNY-JRN-SUM
        ADD 1 TO WS-FAIL
    END-IF

    DISPLAY "TEST-BENCH-ORACLE [per-agent=" WS-PER-AGENT "] SUMMARY: pass="
            WS-PASS " fail=" WS-FAIL
    .

RUN-AGGREGATE.
    MOVE 0 TO WS-SHARDS WS-TOT-READ WS-TOT-POST WS-TOT-HELD WS-TOT-REJ
              WS-TOT-SKIP WS-TOT-LEGS WS-MAX-MS WS-MNY-AGG-TB
    MOVE 99999999 TO WS-MIN-MS

    PERFORM VARYING WS-ARG-I FROM 2 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-DIR
        ACCEPT WS-DIR FROM ARGUMENT-VALUE
        ADD 1 TO WS-SHARDS

        MOVE SPACES TO WS-SUM-PATH WS-MET-PATH
        STRING FUNCTION TRIM(WS-DIR) "/master/summary.g0001" DELIMITED BY SIZE INTO WS-SUM-PATH
        STRING FUNCTION TRIM(WS-DIR) "/master/metrics.g0001" DELIMITED BY SIZE INTO WS-MET-PATH

        OPEN INPUT SUM-FILE
        IF WS-FSTAT NOT = "00"
            DISPLAY "FAIL: Cannot open shard summary " FUNCTION TRIM(WS-SUM-PATH) UPON SYSERR
            ADD 1 TO WS-FAIL
            EXIT PERFORM
        END-IF
        READ SUM-FILE
            AT END
                DISPLAY "FAIL: Empty shard summary " FUNCTION TRIM(WS-SUM-PATH) UPON SYSERR
                CLOSE SUM-FILE
                ADD 1 TO WS-FAIL
                EXIT PERFORM
        END-READ
        CLOSE SUM-FILE

        IF SUM-MNY-TRIAL-BAL NOT = 0
            OR SUM-INV-TXN-OK NOT = "Y" OR SUM-INV-TB-OK NOT = "Y"
            OR SUM-INV-ROLL-OK NOT = "Y" OR SUM-INV-CTRL-OK NOT = "Y"
            OR SUM-INV-ESCR-OK NOT = "Y" OR SUM-INV-HASH-OK NOT = "Y"
            OR SUM-INV-ZERO-OK NOT = "Y"
            DISPLAY "FAIL: Shard invariant failure in " FUNCTION TRIM(WS-DIR) UPON SYSERR
            ADD 1 TO WS-FAIL
            EXIT PERFORM
        END-IF

        ADD SUM-RECS-READ     TO WS-TOT-READ
        ADD SUM-RECS-POSTED   TO WS-TOT-POST
        ADD SUM-RECS-HELD     TO WS-TOT-HELD
        ADD SUM-RECS-REJECTED TO WS-TOT-REJ
        ADD SUM-RECS-SKIPPED  TO WS-TOT-SKIP
        ADD SUM-JRN-LEGS      TO WS-TOT-LEGS
        ADD SUM-MNY-TRIAL-BAL TO WS-MNY-AGG-TB
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD

        *> Read shard COBOL phase TOTAL=NNNNNNN from master/metrics.g0001
        MOVE 0 TO WS-EOF WS-FOUND-TOT WS-CUR-MS
        OPEN INPUT MET-FILE
        IF WS-FSTAT = "00"
            PERFORM UNTIL WS-EOF = 1
                READ MET-FILE
                    AT END MOVE 1 TO WS-EOF
                    NOT AT END
                        IF FD-MET-REC(1:7) = "MET-MS|"
                            PERFORM VARYING WS-POS FROM 1 BY 1 UNTIL WS-POS > 140
                                IF FD-MET-REC(WS-POS:6) = "TOTAL="
                                    MOVE FUNCTION NUMVAL(FD-MET-REC(WS-POS + 6:7))
                                        TO WS-CUR-MS
                                    MOVE 1 TO WS-FOUND-TOT
                                    EXIT PERFORM
                                END-IF
                            END-PERFORM
                        END-IF
                END-READ
            END-PERFORM
            CLOSE MET-FILE
        END-IF
        IF WS-FOUND-TOT = 1
            IF WS-CUR-MS < WS-MIN-MS MOVE WS-CUR-MS TO WS-MIN-MS END-IF
            IF WS-CUR-MS > WS-MAX-MS MOVE WS-CUR-MS TO WS-MAX-MS END-IF
        ELSE
            DISPLAY "FAIL: No phase metrics in " FUNCTION TRIM(WS-MET-PATH) UPON SYSERR
            ADD 1 TO WS-FAIL
        END-IF
    END-PERFORM

    IF WS-MIN-MS = 99999999 MOVE 0 TO WS-MIN-MS END-IF
    MOVE WS-MNY-AGG-TB TO WS-MNY-EDIT
    DISPLAY "BENCH-RECEIPT|SHARDS=" WS-SHARDS
            "|READ=" WS-TOT-READ
            "|POST=" WS-TOT-POST
            "|HELD=" WS-TOT-HELD
            "|REJ=" WS-TOT-REJ
            "|SKIP=" WS-TOT-SKIP
            "|LEGS=" WS-TOT-LEGS
            "|SHARD-MIN-MS=" WS-MIN-MS
            "|SHARD-MAX-MS=" WS-MAX-MS
            "|TB=" FUNCTION TRIM(WS-MNY-EDIT)
    .

*> Reads summary.gNNNN of WS-DIR for WS-GEN. WS-EOF = 0 only when loaded.
LOAD-SUMMARY.
    MOVE 1 TO WS-EOF
    MOVE SPACES TO WS-SUM-PATH
    STRING FUNCTION TRIM(WS-DIR) "/master/summary.g" WS-GEN
        DELIMITED BY SIZE INTO WS-SUM-PATH
    END-STRING
    OPEN INPUT SUM-FILE
    IF WS-FSTAT = "00"
        READ SUM-FILE
            AT END CONTINUE
            NOT AT END MOVE 0 TO WS-EOF
        END-READ
        CLOSE SUM-FILE
    END-IF
    IF WS-EOF = 1
        DISPLAY "FAIL: Cannot read " FUNCTION TRIM(WS-SUM-PATH)
        ADD 1 TO WS-FAIL
    END-IF
    .

CHECK-SUMMARY-CLEAN.
    IF SUM-MNY-TRIAL-BAL = 0 AND SUM-RECS-HELD = 0
        AND SUM-RECS-REJECTED = 0 AND SUM-RECS-SKIPPED = 0
        AND SUM-RECS-READ = WS-EXP-POST AND SUM-RECS-POSTED = WS-EXP-POST
        AND SUM-INV-TXN-OK = "Y" AND SUM-INV-TB-OK = "Y" AND SUM-INV-ROLL-OK = "Y"
        AND SUM-INV-CTRL-OK = "Y" AND SUM-INV-ESCR-OK = "Y" AND SUM-INV-HASH-OK = "Y"
        AND SUM-INV-ZERO-OK = "Y"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: g" WS-GEN " summary read=" SUM-RECS-READ
                " post=" SUM-RECS-POSTED " rej=" SUM-RECS-REJECTED
                " exp=" WS-EXP-POST
        ADD 1 TO WS-FAIL
    END-IF
    .

SIGNED-LEG.
    MOVE JRN-AMOUNT TO WS-MNY-LEG
    IF JRN-SIGN = "-"
        SUBTRACT WS-MNY-LEG FROM 0 GIVING WS-MNY-LEG
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-SUBTRACT
    END-IF
    ADD WS-MNY-LEG TO WS-MNY-JRN-SUM
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    .

OPEN-JOURNAL.
    MOVE 0 TO WS-EOF
    MOVE SPACES TO WS-JRN-PATH
    STRING FUNCTION TRIM(WS-DIR) "/master/journal.g" WS-GEN
        DELIMITED BY SIZE INTO WS-JRN-PATH
    END-STRING
    OPEN INPUT JRN-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open " FUNCTION TRIM(WS-JRN-PATH)
        ADD 1 TO WS-FAIL
        MOVE 1 TO WS-EOF
    END-IF
    .

RUN-HOT.
    MOVE 1 TO WS-GEN
    PERFORM VARYING WS-ARM FROM 1 BY 1 UNTIL WS-ARM > 2
        MOVE SPACES TO WS-DIR
        ACCEPT WS-DIR FROM ARGUMENT-VALUE
        PERFORM LOAD-SUMMARY
        IF WS-FAIL > 0 EXIT PARAGRAPH END-IF
        MOVE SUM-RECS-POSTED TO WA-POSTS(WS-ARM)
        MOVE SUM-JRN-LEGS    TO WA-LEGS(WS-ARM)
        *> The expected count is the last argument, read once both arms are in
        IF SUM-RECS-REJECTED NOT = 0 OR SUM-RECS-HELD NOT = 0
            OR SUM-RECS-SKIPPED NOT = 0 OR SUM-MNY-TRIAL-BAL NOT = 0
            DISPLAY "FAIL: " FUNCTION TRIM(WS-DIR) " has rejects, holds, skips or nonzero TB"
            ADD 1 TO WS-FAIL
        ELSE
            ADD 1 TO WS-PASS
        END-IF
        MOVE 0 TO WS-MNY-JRN-SUM
        PERFORM OPEN-JOURNAL
        IF WS-EOF = 1 EXIT PARAGRAPH END-IF
        PERFORM UNTIL WS-EOF = 1
            READ JRN-FILE INTO JRN-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    PERFORM SIGNED-LEG
                    IF JRN-TXN-REF(1:3) = "BN-"
                        PERFORM COUNT-FILE-LEG
                    END-IF
            END-READ
        END-PERFORM
        CLOSE JRN-FILE
        IF WS-MNY-JRN-SUM = 0
            ADD 1 TO WS-PASS
        ELSE
            DISPLAY "FAIL: journal net is not zero in " FUNCTION TRIM(WS-DIR)
            ADD 1 TO WS-FAIL
        END-IF
    END-PERFORM

    ACCEPT WS-ARG-CNT FROM ARGUMENT-VALUE
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG-CNT)) TO WS-PER-AGENT
    IF FUNCTION MOD(WS-PER-AGENT, 4) NOT = 0 OR WS-PER-AGENT = 0
        DISPLAY "FAIL: per-agent count must be a multiple of 4"
        ADD 1 TO WS-FAIL
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-EXP-POST = WS-PER-AGENT * 5
    COMPUTE WS-EXP-LEGS = WS-PER-AGENT * 10
    IF WA-POSTS(1) = WS-EXP-POST AND WA-POSTS(2) = WS-EXP-POST
        AND WA-FILE-LEGS(1) = WS-EXP-LEGS AND WA-FILE-LEGS(2) = WS-EXP-LEGS
        AND WA-LEGS(1) = WA-LEGS(2) AND WA-MNY(1) = WA-MNY(2)
        AND WA-MNY(1) NOT = 0
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: arms differ in posts, legs or cents"
        ADD 1 TO WS-FAIL
    END-IF
    COMPUTE WS-EXP-P2 = WS-PER-AGENT * 2
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 5
        IF WA-ACCT-LEGS(1, WS-I) = WS-EXP-P2
            ADD 1 TO WS-PASS
        ELSE
            DISPLAY "FAIL: uniform arm account " WS-I " legs=" WA-ACCT-LEGS(1, WS-I)
            ADD 1 TO WS-FAIL
        END-IF
    END-PERFORM
    COMPUTE WS-EXP-P3 = WS-PER-AGENT * 5
    IF WA-ACCT-LEGS(2, 2) = WS-EXP-P3
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: skewed arm hot legs=" WA-ACCT-LEGS(2, 2)
        ADD 1 TO WS-FAIL
    END-IF
    MOVE WA-MNY(1) TO WS-MNY-EDIT
    DISPLAY "HOT-ORACLE|POST=" WA-POSTS(1) "|LEGS=" WA-LEGS(1)
            "|SUM=" FUNCTION TRIM(WS-MNY-EDIT)
            "|LEGS-20000002-UNIFORM=" WA-ACCT-LEGS(1, 2)
            "|LEGS-20000002-SKEWED=" WA-ACCT-LEGS(2, 2)
            "|PASS=" WS-PASS "|FAIL=" WS-FAIL
    .

COUNT-FILE-LEG.
    IF WS-MNY-LEG > 0
        ADD WS-MNY-LEG TO WA-MNY(WS-ARM)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
    END-IF
    ADD 1 TO WA-FILE-LEGS(WS-ARM)
    IF JRN-ACCT-ID < 20000001 OR JRN-ACCT-ID > 20000005
        DISPLAY "FAIL: unexpected account " JRN-ACCT-ID
        ADD 1 TO WS-FAIL
    ELSE
        COMPUTE WS-I = JRN-ACCT-ID - 20000000
        ADD 1 TO WA-ACCT-LEGS(WS-ARM, WS-I)
    END-IF
    .

RUN-GROWTH.
    COMPUTE WS-EXP-POST = WS-PER-AGENT * 5
    COMPUTE WS-EXP-LEGS = WS-PER-AGENT * 10
    MOVE 0 TO WS-MNY-JRN-SUM WS-ALL-LEGS WS-BASE-DATE

    *> Every night, not only the tip: date sequence, posts, legs and journal
    PERFORM VARYING WS-GEN FROM 1 BY 1 UNTIL WS-GEN > WS-DEPTH OR WS-FAIL > 0
        PERFORM LOAD-SUMMARY
        IF WS-FAIL > 0 EXIT PARAGRAPH END-IF
        PERFORM CHECK-SUMMARY-CLEAN
        IF WS-GEN = 1
            MOVE SUM-BUS-DATE TO WS-BASE-DATE
        END-IF
        COMPUTE WS-DAY-INT = FUNCTION INTEGER-OF-DATE(WS-BASE-DATE) + WS-GEN - 1
        COMPUTE WS-EXP-DATE = FUNCTION DATE-OF-INTEGER(WS-DAY-INT)
        IF SUM-GEN-NUM NOT = WS-GEN OR SUM-BUS-DATE NOT = WS-EXP-DATE
            OR SUM-JRN-LEGS NOT = WS-EXP-LEGS
            DISPLAY "FAIL: g" WS-GEN " date=" SUM-BUS-DATE " legs=" SUM-JRN-LEGS
            ADD 1 TO WS-FAIL
        END-IF
        MOVE 0 TO WS-ACT-LEGS
        PERFORM OPEN-JOURNAL
        PERFORM UNTIL WS-EOF = 1
            READ JRN-FILE INTO JRN-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    ADD 1 TO WS-ACT-LEGS WS-ALL-LEGS
                    PERFORM SIGNED-LEG
                    IF JRN-AMOUNT NOT = 0.01
                        DISPLAY "FAIL: g" WS-GEN " unexpected amount " JRN-AMOUNT
                        ADD 1 TO WS-FAIL
                    END-IF
            END-READ
        END-PERFORM
        CLOSE JRN-FILE
        IF WS-ACT-LEGS NOT = WS-EXP-LEGS OR WS-MNY-JRN-SUM NOT = 0
            DISPLAY "FAIL: g" WS-GEN " journal legs=" WS-ACT-LEGS " net=" WS-MNY-JRN-SUM
            ADD 1 TO WS-FAIL
        END-IF
    END-PERFORM

    *> The ring pays out exactly what it takes in, so the tip equals genesis
    MOVE 0 TO WS-GEN WS-GEN-CNT
    PERFORM OPEN-MASTER
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-GEN-CNT >= 256
                    DISPLAY "FAIL: genesis exceeds 256 accounts"
                    ADD 1 TO WS-FAIL
                    MOVE 1 TO WS-EOF
                ELSE
                    ADD 1 TO WS-GEN-CNT
                    MOVE MAST-ACCT-ID    TO WG-ACCT(WS-GEN-CNT)
                    MOVE MAST-BALANCE    TO WG-BAL(WS-GEN-CNT)
                    MOVE MAST-POST-COUNT TO WG-POSTS(WS-GEN-CNT)
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    MOVE WS-DEPTH TO WS-GEN
    MOVE 0 TO WS-I WS-MNY-TB
    PERFORM OPEN-MASTER
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-I
                ADD MAST-BALANCE TO WS-MNY-TB
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                IF WS-I > WS-GEN-CNT
                    DISPLAY "FAIL: extra tip account " MAST-ACCT-ID
                    ADD 1 TO WS-FAIL
                    MOVE 1 TO WS-EOF
                ELSE
                    MOVE WG-POSTS(WS-I) TO WS-EXP-CNT
                    IF MAST-ACCT-ID >= 20000001 AND MAST-ACCT-ID <= 20000005
                        COMPUTE WS-EXP-CNT = WS-EXP-CNT + (2 * WS-PER-AGENT * WS-DEPTH)
                    END-IF
                    IF MAST-ACCT-ID = WG-ACCT(WS-I) AND MAST-BALANCE = WG-BAL(WS-I)
                        AND MAST-POST-COUNT = WS-EXP-CNT
                        ADD 1 TO WS-PASS
                    ELSE
                        DISPLAY "FAIL: tip account " MAST-ACCT-ID " bal=" MAST-BALANCE
                                " posts=" MAST-POST-COUNT " exp=" WS-EXP-CNT
                        ADD 1 TO WS-FAIL
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE
    IF WS-I = WS-GEN-CNT AND WS-I > 0 AND WS-MNY-TB = 0
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: tip accounts=" WS-I " genesis=" WS-GEN-CNT " tb=" WS-MNY-TB
        ADD 1 TO WS-FAIL
    END-IF
    DISPLAY "GROWTH-ORACLE|DEPTH=" WS-DEPTH "|POST-PER-NIGHT=" WS-EXP-POST
            "|LEGS-TOTAL=" WS-ALL-LEGS "|ACCOUNTS=" WS-GEN-CNT
            "|LAST-DATE=" WS-EXP-DATE "|PASS=" WS-PASS "|FAIL=" WS-FAIL
    .

OPEN-MASTER.
    MOVE 0 TO WS-EOF
    MOVE SPACES TO WS-MAST-PATH
    STRING FUNCTION TRIM(WS-DIR) "/master/master.g" WS-GEN
        DELIMITED BY SIZE INTO WS-MAST-PATH
    END-STRING
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open " FUNCTION TRIM(WS-MAST-PATH)
        ADD 1 TO WS-FAIL
        MOVE 1 TO WS-EOF
    END-IF
    .
