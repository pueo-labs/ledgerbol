>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. WINDOW-LAB.
*> Traces, scores and tables for the batch window experiment (issue #15).
*> The method is in docs/window-experiment.md. tools/window.sh runs it: the
*> real ledgerbol-batch decides every payment, this program only writes the
*> inbox files and reads what became of each payment.
*>
*>   window-lab GEN <seed> <fault> <dir>    writes <dir>/trace.dat and day1.txn to day4.txn
*>   window-lab SCORE <seed> <fault> <OFF|ON> <dir>
*>                                          run in the bank directory after the closes;
*>                                          prints one line per arm and detection time
*>   window-lab SUM                         reads score lines on stdin, prints CSV totals
*>   window-lab TABLE                       the same as a Markdown table
*>
*> The same seed gives the same bytes: no clock, no library random function.
*> Exit 0, 1 when a payment has no outcome or two, 2 on a usage error.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TEXT-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SCORE-FILE ASSIGN TO KEYBOARD
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  TEXT-FILE.
01  FD-TEXT-REC               PIC X(160).
FD  SCORE-FILE.
01  FD-SCORE-REC              PIC X(200).

WORKING-STORAGE SECTION.
COPY "inbox-rec.cpy".
COPY "jrn-rec.cpy".
COPY "rej-rec.cpy".
COPY "pend-rec.cpy".
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-PATH                   PIC X(256) VALUE SPACES.
01  WS-MODE                   PIC X(8) VALUE SPACES.
01  WS-ARG                    PIC X(256) VALUE SPACES.
01  WS-DIR                    PIC X(200) VALUE SPACES.
01  WS-FAULT                  PIC X(8) VALUE SPACES.
01  WS-CAPS                   PIC X(3) VALUE SPACES.
01  WS-SEED                   PIC 9(9) VALUE 0.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-BAD                    PIC 9 VALUE 0.

01  WS-LCG                    PIC 9(10) COMP-5 VALUE 1.
01  WS-LCG-PROD               PIC 9(18) COMP-5 VALUE 0.
01  WS-LCG-Q                  PIC 9(18) COMP-5 VALUE 0.
01  WS-RANGE                  PIC 9(9) COMP-5 VALUE 1.
01  WS-R                      PIC 9(9) COMP-5 VALUE 0.

01  WS-I                      PIC 9(6) COMP-5 VALUE 0.
01  WS-J                      PIC 9(6) COMP-5 VALUE 0.
01  WS-K                      PIC 9(6) COMP-5 VALUE 0.
01  WS-N                      PIC 9(6) COMP-5 VALUE 0.
01  WS-DAY                    PIC 9 VALUE 0.
01  WS-GEN                    PIC 9(4) VALUE 0.
01  WS-ONSET                  PIC 9(6) VALUE 0.
01  WS-NUM4                   PIC 9(4) VALUE 0.
01  WS-DATE-INT               PIC 9(8) COMP-5 VALUE 0.
01  WS-MNY-TOTAL              PIC S9(13) COMP-3 VALUE 0.
01  WS-ACCT-HASH              PIC 9(16) VALUE 0.
01  WS-CNT                    PIC 9(6) VALUE 0.

*> One payment. TR-T is the minute from the start of day 1.
01  TR-N                      PIC 9(6) COMP-5 VALUE 0.
01  TR-TBL.
    05 TR-ITEM OCCURS 1 TO 600 TIMES DEPENDING ON TR-N.
       10 TR-T                PIC 9(6).
       10 TR-SEQ              PIC 9(4).
       10 TR-KIND             PIC X(1).
       10 TR-REF              PIC X(12).
       10 TR-PAYEE            PIC 9(8).
       10 TR-MNY              PIC 9(9).
       10 TR-DAY              PIC 9(1).
       10 TR-REC              PIC 9(4).
       10 TR-OUT              PIC X(1).

01  FX-DATA                   PIC X(80)
    VALUE "CLEAN   LOOP    PAYEE   AMOUNT  RETRY   LEAK    KNOWN   LOOPJ   REPEAT  REPLOOP ".
01  FX-TBL REDEFINES FX-DATA.
    05 FX-NAME                PIC X(8) OCCURS 10 TIMES.
01  DT-DATA                   PIC X(24) VALUE "000500600360072014402880".
01  DT-TBL REDEFINES DT-DATA.
    05 DT-MIN                 PIC 9(4) OCCURS 6 TIMES.

*> Totals of one arm at one detection time, over all seeds in SUM and TABLE.
*> Column order: OFF instant, ON instant, OFF batch, ON batch
01  AX                        PIC 9(2) COMP-5 VALUE 0.
01  FX                        PIC 9(2) COMP-5 VALUE 0.
01  DX                        PIC 9(2) COMP-5 VALUE 0.
01  AR-DATA                   PIC X(56)
    VALUE "INSTANT       INSTANT+LIMITSBATCH         BATCH+LIMITS  ".
01  AR-TBL REDEFINES AR-DATA.
    05 AR-NAME                PIC X(14) OCCURS 4 TIMES.
01  SC-TBL.
    05 SC-FAULT OCCURS 10 TIMES.
       10 SC-DETECT OCCURS 6 TIMES.
          15 SC-ARM OCCURS 4 TIMES.
             20 SC-TRIALS     PIC 9(9) COMP-5.
             20 SC-NO-LOSS    PIC 9(9) COMP-5.
             20 SC-MNY-SENT   PIC S9(15) COMP-3.
             20 SC-MNY-FINAL  PIC S9(15) COMP-3.
             20 SC-MNY-REF    PIC S9(15) COMP-3.
             20 SC-MNY-HELD   PIC S9(15) COMP-3.
             20 SC-MNY-BACK   PIC S9(15) COMP-3.
             20 SC-V-SENT     PIC 9(9) COMP-5.
             20 SC-V-FINAL    PIC 9(9) COMP-5.
             20 SC-V-REF      PIC 9(9) COMP-5.
             20 SC-V-HELD     PIC 9(9) COMP-5.
             20 SC-V-BACK     PIC 9(9) COMP-5.
             20 SC-WAIT       PIC 9(12) COMP-5.
01  ONE-SCORE.
    05 OS-MNY-SENT            PIC S9(15) COMP-3 VALUE 0.
    05 OS-MNY-FINAL           PIC S9(15) COMP-3 VALUE 0.
    05 OS-MNY-REF             PIC S9(15) COMP-3 VALUE 0.
    05 OS-MNY-HELD            PIC S9(15) COMP-3 VALUE 0.
    05 OS-MNY-BACK            PIC S9(15) COMP-3 VALUE 0.
    05 OS-V-SENT              PIC 9(9) COMP-5 VALUE 0.
    05 OS-V-FINAL             PIC 9(9) COMP-5 VALUE 0.
    05 OS-V-REF               PIC 9(9) COMP-5 VALUE 0.
    05 OS-V-HELD              PIC 9(9) COMP-5 VALUE 0.
    05 OS-V-BACK              PIC 9(9) COMP-5 VALUE 0.
    05 OS-WAIT                PIC 9(12) COMP-5 VALUE 0.
01  WS-BATCH-ARM              PIC 9 VALUE 0.
01  WS-STOP-T                 PIC 9(6) COMP-5 VALUE 0.
01  WS-CLOSE-T                PIC 9(6) COMP-5 VALUE 0.
01  WS-FATE                   PIC X(1) VALUE SPACES.

*> A score line: numbers only, fixed columns
01  SL-REC.
    05 SL-TAG                 PIC X(3) VALUE "WS1".
    05 SL-FX                  PIC 9(2).
    05 SL-DX                  PIC 9.
    05 SL-AX                  PIC 9.
    05 SL-SEED                PIC 9(9).
    05 SL-MNY                 PIC 9(12) OCCURS 5 TIMES.
    05 SL-V                   PIC 9(6) OCCURS 5 TIMES.
    05 SL-WAIT                PIC 9(9).

*> Bounded fictional reviewer queue replay (Issue #33 comment)
01  WS-Q-MODE                 PIC X(8) VALUE SPACES.
01  WS-Q-ARM                  PIC 9 VALUE 0.
01  WS-Q-CNT                  PIC 9(4) COMP-5 VALUE 0.
01  WS-Q-TBL.
    05 WS-Q-ITEM OCCURS 256 TIMES.
       10 QI-ID               PIC X(12).
       10 QI-DAY              PIC 9(1).
       10 QI-EXP-DAY          PIC 9(1).
       10 QI-KIND             PIC X(1).
       10 QI-MEM-CNT          PIC 9(4) COMP-5.
       10 QI-MNY-CENTS        PIC S9(15) COMP-3.
       10 QI-BYTES            PIC 9(9) COMP-5.
       10 QI-STAT             PIC X(1).
       10 QI-AGE              PIC 9(4) COMP-5.
01  WS-Q-BUDGET-DATA          PIC X(4) VALUE "1011".
01  WS-Q-BUDGET-TBL REDEFINES WS-Q-BUDGET-DATA.
    05 WS-Q-BUDGET            PIC 9 OCCURS 4 TIMES.
01  WS-Q-LEFT                 PIC 9(2) COMP-5 VALUE 0.
01  WS-Q-D                    PIC 9(2) COMP-5 VALUE 0.
01  WS-Q-IDX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-Q-FOUND                PIC 9 VALUE 0.
01  WS-Q-GRP-ID               PIC X(12) VALUE SPACES.
01  WS-Q-GRP-REF              PIC X(12) VALUE SPACES.
01  WS-Q-LINE-LEN             PIC 9(4) COMP-5 VALUE 0.
01  WS-Q-MNY-W-FIN            PIC S9(15) COMP-3 VALUE 0.
01  WS-Q-MNY-V-FIN            PIC S9(15) COMP-3 VALUE 0.
01  WS-Q-MNY-V-REF            PIC S9(15) COMP-3 VALUE 0.
01  WS-Q-MNY-V-PND            PIC S9(15) COMP-3 VALUE 0.
01  WS-Q-MNY-V-EXP            PIC S9(15) COMP-3 VALUE 0.
01  WS-Q-V-FIN                PIC 9(6) VALUE 0.
01  WS-Q-V-REF                PIC 9(6) VALUE 0.
01  WS-Q-V-PND                PIC 9(6) VALUE 0.
01  WS-Q-V-EXP                PIC 9(6) VALUE 0.
01  WS-Q-DEC-NEED             PIC 9(6) VALUE 0.
01  WS-Q-DEC-MADE             PIC 9(6) VALUE 0.
01  WS-Q-AGE-SUM              PIC 9(6) VALUE 0.
01  WS-Q-AGE-MAX              PIC 9(4) VALUE 0.
01  WS-Q-MEM-TOT              PIC 9(6) VALUE 0.
01  WS-Q-BYTES-TOT            PIC 9(9) VALUE 0.
01  QL-REC.
    05 QL-TAG                 PIC X(3) VALUE "WQ1".
    05 QL-FX                  PIC 9(2).
    05 QL-ARM                 PIC 9.
    05 QL-SEED                PIC 9(9).
    05 QL-W-FIN               PIC 9(12).
    05 QL-V-FIN-MNY           PIC 9(12).
    05 QL-V-REF-MNY           PIC 9(12).
    05 QL-V-PND-MNY           PIC 9(12).
    05 QL-V-EXP-MNY           PIC 9(12).
    05 QL-V-FIN               PIC 9(6).
    05 QL-V-REF               PIC 9(6).
    05 QL-V-PND               PIC 9(6).
    05 QL-V-EXP               PIC 9(6).
    05 QL-DEC-NEED            PIC 9(6).
    05 QL-DEC-MADE            PIC 9(6).
    05 QL-AGE-SUM             PIC 9(6).
    05 QL-AGE-MAX             PIC 9(4).
    05 QL-MEM-TOT             PIC 9(6).
    05 QL-BYTES-TOT           PIC 9(9).
01  QS-TBL.
    05 QS-FAULT OCCURS 10 TIMES.
       10 QS-ARM OCCURS 2 TIMES.
          15 QSA-TRIALS       PIC 9(9) COMP-5.
          15 QSA-MNY-W-FIN    PIC S9(15) COMP-3.
          15 QSA-MNY-V-FIN    PIC S9(15) COMP-3.
          15 QSA-MNY-V-REF    PIC S9(15) COMP-3.
          15 QSA-MNY-V-PND    PIC S9(15) COMP-3.
          15 QSA-MNY-V-EXP    PIC S9(15) COMP-3.
          15 QSA-V-FIN        PIC 9(9) COMP-5.
          15 QSA-V-REF        PIC 9(9) COMP-5.
          15 QSA-V-PND        PIC 9(9) COMP-5.
          15 QSA-V-EXP        PIC 9(9) COMP-5.
          15 QSA-DEC-NEED     PIC 9(9) COMP-5.
          15 QSA-DEC-MADE     PIC 9(9) COMP-5.
          15 QSA-AGE-SUM      PIC 9(9) COMP-5.
          15 QSA-AGE-MAX      PIC 9(4) COMP-5.
          15 QSA-MEM-TOT      PIC 9(9) COMP-5.
          15 QSA-BYTES-TOT    PIC 9(12) COMP-5.

01  WS-MNY-MEAN               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-EDIT               PIC Z,ZZZ,ZZ9.99.
01  WS-PCT                    PIC 9(3) VALUE 0.
01  WS-PCT-EDIT               PIC ZZ9.
01  WS-NUM-EDIT               PIC Z(14)9.
01  WS-LINE                   PIC X(300) VALUE SPACES.
01  WS-PTR                    PIC 9(4) COMP-5 VALUE 1.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-MODE FROM ARGUMENT-VALUE
    INITIALIZE SC-TBL QS-TBL
    EVALUATE WS-MODE
        WHEN "GEN"
            PERFORM READ-TRIAL-ARGS
            ACCEPT WS-DIR FROM ARGUMENT-VALUE
            PERFORM GENERATE-TRACE
        WHEN "SCORE"
            PERFORM READ-TRIAL-ARGS
            ACCEPT WS-CAPS FROM ARGUMENT-VALUE
            ACCEPT WS-DIR FROM ARGUMENT-VALUE
            PERFORM SCORE-TRIAL
        WHEN "QUEUE"
            PERFORM READ-TRIAL-ARGS
            ACCEPT WS-Q-MODE FROM ARGUMENT-VALUE
            ACCEPT WS-DIR FROM ARGUMENT-VALUE
            PERFORM SCORE-QUEUE
        WHEN "SUM"
            PERFORM LOAD-SCORES
            PERFORM PRINT-CSV
        WHEN "TABLE"
            PERFORM LOAD-SCORES
            PERFORM PRINT-TABLE
        WHEN "QSUM"
            PERFORM LOAD-QSCORES
            PERFORM PRINT-QCSV
        WHEN OTHER
            PERFORM USAGE-STOP
    END-EVALUATE
    IF WS-SIZE-ERR = 1
        DISPLAY "WINDOW-LAB ERROR: size error" UPON SYSERR
        MOVE 1 TO WS-BAD
    END-IF
    MOVE WS-BAD TO RETURN-CODE
    STOP RUN.

USAGE-STOP.
    DISPLAY "USAGE: window-lab GEN <seed> <fault> <dir> | SCORE <seed> <fault> <OFF|ON> <dir> | SUM | TABLE"
        UPON SYSERR
    MOVE 2 TO RETURN-CODE
    STOP RUN
    .

READ-TRIAL-ARGS.
    ACCEPT WS-ARG FROM ARGUMENT-VALUE
    IF FUNCTION TRIM(WS-ARG) IS NOT NUMERIC PERFORM USAGE-STOP END-IF
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG)) TO WS-SEED
    ACCEPT WS-FAULT FROM ARGUMENT-VALUE
    PERFORM VARYING FX FROM 1 BY 1 UNTIL FX > 10
        IF FX-NAME(FX) = WS-FAULT EXIT PERFORM END-IF
    END-PERFORM
    IF FX > 10 PERFORM USAGE-STOP END-IF
    .

*> ------------------------------------------------------------------ random

NEXT-RANDOM.
    COMPUTE WS-LCG-PROD = WS-LCG * 1103515245 + 12345
    DIVIDE WS-LCG-PROD BY 2147483648 GIVING WS-LCG-Q REMAINDER WS-LCG
    .

DRAW.
    PERFORM NEXT-RANDOM
    DIVIDE WS-LCG BY 1024 GIVING WS-LCG-Q
    DIVIDE WS-LCG-Q BY WS-RANGE GIVING WS-LCG-PROD REMAINDER WS-R
    .

*> ------------------------------------------------------------------- trace

GENERATE-TRACE.
    *> The valid payments and the minute of the fault depend on the seed alone,
    *> so every fault of one seed strikes the same week
    COMPUTE WS-LCG-PROD = WS-SEED * 7919 + 15
    DIVIDE WS-LCG-PROD BY 2147483648 GIVING WS-LCG-Q REMAINDER WS-LCG
    PERFORM NEXT-RANDOM 5 TIMES
    PERFORM VARYING WS-DAY FROM 1 BY 1 UNTIL WS-DAY > 4
        MOVE 5 TO WS-RANGE
        PERFORM DRAW
        COMPUTE WS-N = WS-R + 6
        PERFORM WS-N TIMES
            PERFORM ADD-VALID
        END-PERFORM
    END-PERFORM
    MOVE 1440 TO WS-RANGE
    PERFORM DRAW
    COMPUTE WS-ONSET = 1440 + WS-R
    SORT TR-ITEM ON ASCENDING KEY TR-T TR-SEQ

    EVALUATE WS-FAULT
        WHEN "LOOP"
            PERFORM VARYING WS-I FROM 0 BY 1 UNTIL WS-I > 199
                PERFORM ADD-WRONG
                MOVE 20000002 TO TR-PAYEE(TR-N)
                MOVE 2500 TO TR-MNY(TR-N)
                COMPUTE TR-T(TR-N) = WS-ONSET + WS-I
            END-PERFORM
        WHEN "PAYEE"
            PERFORM ADD-WRONG
            PERFORM DRAW-NORMAL
        WHEN "AMOUNT"
            PERFORM ADD-WRONG
            MOVE 20000003 TO TR-PAYEE(TR-N)
            PERFORM DRAW-NORMAL
            COMPUTE TR-MNY(TR-N) ROUNDED MODE IS NEAREST-EVEN = TR-MNY(TR-N) * 100
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-COMPUTE
        WHEN "RETRY"
            PERFORM ADD-RETRIES
        WHEN "LEAK"
            PERFORM VARYING WS-I FROM WS-ONSET BY 60 UNTIL WS-I >= 5760
                PERFORM ADD-WRONG
                MOVE 900 TO TR-MNY(TR-N)
                MOVE WS-I TO TR-T(TR-N)
            END-PERFORM
        WHEN "KNOWN"
            PERFORM ADD-WRONG
            MOVE 20000002 TO TR-PAYEE(TR-N)
            PERFORM DRAW-NORMAL
        WHEN "LOOPJ"
            PERFORM VARYING WS-I FROM 0 BY 1 UNTIL WS-I > 199
                PERFORM ADD-WRONG
                MOVE 20000002 TO TR-PAYEE(TR-N)
                COMPUTE TR-MNY(TR-N) ROUNDED MODE IS NEAREST-EVEN = 2500 + WS-I
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-COMPUTE
                COMPUTE TR-T(TR-N) = WS-ONSET + WS-I
            END-PERFORM
        WHEN "REPEAT"
            PERFORM ADD-LEGIT-REPEATS
        WHEN "REPLOOP"
            PERFORM ADD-LEGIT-REPEATS
            PERFORM VARYING WS-I FROM 0 BY 1 UNTIL WS-I > 199
                PERFORM ADD-WRONG
                MOVE 20000002 TO TR-PAYEE(TR-N)
                MOVE 2500 TO TR-MNY(TR-N)
                COMPUTE TR-T(TR-N) = WS-ONSET + WS-I
            END-PERFORM
    END-EVALUATE
    SORT TR-ITEM ON ASCENDING KEY TR-T TR-SEQ
    PERFORM WRITE-DAY-FILES
    PERFORM WRITE-TRACE
    .

*> Matched legitimate repeating payouts (4 x 18.00 to 20000002 on day 2 and day 3)
ADD-LEGIT-REPEATS.
    PERFORM VARYING WS-I FROM 0 BY 1 UNTIL WS-I > 3
        ADD 1 TO TR-N
        MOVE TR-N TO TR-SEQ(TR-N) WS-NUM4
        MOVE "V" TO TR-KIND(TR-N)
        MOVE SPACES TO TR-REF(TR-N)
        STRING "SUB-" WS-NUM4 DELIMITED BY SIZE INTO TR-REF(TR-N)
        COMPUTE TR-T(TR-N) = 1500 + WS-I * 180
        MOVE 20000002 TO TR-PAYEE(TR-N)
        MOVE 1800 TO TR-MNY(TR-N)
    END-PERFORM
    PERFORM VARYING WS-I FROM 0 BY 1 UNTIL WS-I > 3
        ADD 1 TO TR-N
        MOVE TR-N TO TR-SEQ(TR-N) WS-NUM4
        MOVE "V" TO TR-KIND(TR-N)
        MOVE SPACES TO TR-REF(TR-N)
        STRING "SUB-" WS-NUM4 DELIMITED BY SIZE INTO TR-REF(TR-N)
        COMPUTE TR-T(TR-N) = 2940 + WS-I * 180
        MOVE 20000002 TO TR-PAYEE(TR-N)
        MOVE 1800 TO TR-MNY(TR-N)
    END-PERFORM
    .

ADD-VALID.
    ADD 1 TO TR-N
    MOVE TR-N TO TR-SEQ(TR-N) WS-NUM4
    MOVE "V" TO TR-KIND(TR-N)
    MOVE SPACES TO TR-REF(TR-N)
    STRING "PAY-" WS-NUM4 DELIMITED BY SIZE INTO TR-REF(TR-N)
    MOVE 1440 TO WS-RANGE
    PERFORM DRAW
    COMPUTE TR-T(TR-N) = (WS-DAY - 1) * 1440 + WS-R
    MOVE 4 TO WS-RANGE
    PERFORM DRAW
    COMPUTE TR-PAYEE(TR-N) = 20000002 + WS-R
    MOVE 20 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 0
        MOVE 8001 TO WS-RANGE
        PERFORM DRAW
        COMPUTE TR-MNY(TR-N) ROUNDED MODE IS NEAREST-EVEN = 31000 + WS-R
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-COMPUTE
    ELSE
        PERFORM DRAW-NORMAL
    END-IF
    .

DRAW-NORMAL.
    MOVE 5501 TO WS-RANGE
    PERFORM DRAW
    COMPUTE TR-MNY(TR-N) ROUNDED MODE IS NEAREST-EVEN = 500 + WS-R
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-COMPUTE
    .

ADD-WRONG.
    ADD 1 TO TR-N
    MOVE TR-N TO TR-SEQ(TR-N) WS-NUM4
    MOVE "W" TO TR-KIND(TR-N)
    MOVE SPACES TO TR-REF(TR-N)
    STRING "BAD-" WS-NUM4 DELIMITED BY SIZE INTO TR-REF(TR-N)
    MOVE WS-ONSET TO TR-T(TR-N)
    MOVE 20000006 TO TR-PAYEE(TR-N)
    .

*> The last five payments before the restart, sent again unchanged
ADD-RETRIES.
    MOVE 0 TO WS-K
    PERFORM VARYING WS-I FROM TR-N BY -1 UNTIL WS-I = 0
        IF TR-T(WS-I) < WS-ONSET
            MOVE WS-I TO WS-K
            EXIT PERFORM
        END-IF
    END-PERFORM
    MOVE WS-K TO WS-J
    IF WS-J > 4 SUBTRACT 4 FROM WS-J ELSE MOVE 1 TO WS-J END-IF
    PERFORM VARYING WS-I FROM WS-J BY 1 UNTIL WS-I > WS-K
        PERFORM ADD-WRONG
        MOVE TR-REF(WS-I) TO TR-REF(TR-N)
        MOVE TR-PAYEE(WS-I) TO TR-PAYEE(TR-N)
        MOVE TR-MNY(WS-I) TO TR-MNY(TR-N)
    END-PERFORM
    .

WRITE-DAY-FILES.
    MOVE 1 TO WS-I
    PERFORM VARYING WS-DAY FROM 1 BY 1 UNTIL WS-DAY > 4
        MOVE SPACES TO WS-PATH
        STRING FUNCTION TRIM(WS-DIR) "/day" WS-DAY ".txn" DELIMITED BY SIZE INTO WS-PATH
        PERFORM OPEN-OUT
        MOVE SPACES TO INBOX-REC
        MOVE "H" TO HDR-REC-TYPE
        MOVE "RESEARCHER" TO HDR-AGENT-ID
        MOVE WS-DAY TO HDR-BATCH-SEQ
        COMPUTE WS-DATE-INT = FUNCTION INTEGER-OF-DATE(20261202) + WS-DAY
        MOVE FUNCTION DATE-OF-INTEGER(WS-DATE-INT) TO HDR-BUS-DATE
        MOVE 20000001 TO HDR-PRIMARY-ACCT
        PERFORM PUT-LINE
        MOVE 0 TO WS-CNT WS-MNY-TOTAL WS-ACCT-HASH
        PERFORM UNTIL WS-I > TR-N OR TR-T(WS-I) >= WS-DAY * 1440
            ADD 1 TO WS-CNT
            MOVE WS-DAY TO TR-DAY(WS-I)
            COMPUTE TR-REC(WS-I) = WS-CNT + 1
            MOVE SPACE TO TR-OUT(WS-I)
            MOVE SPACES TO INBOX-REC
            MOVE "D" TO DTL-REC-TYPE
            MOVE TR-REF(WS-I) TO DTL-TXN-REF
            MOVE "XFR" TO DTL-TXN-CODE
            MOVE 20000001 TO DTL-DR-ACCT
            MOVE TR-PAYEE(WS-I) TO DTL-CR-ACCT
            COMPUTE DTL-AMOUNT ROUNDED MODE IS NEAREST-EVEN = TR-MNY(WS-I) / 100
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-COMPUTE
            MOVE 0 TO DTL-EXPIRY-DATE
            MOVE "NONE" TO DTL-FEE-CODE
            STRING "ITEM " TR-REC(WS-I) DELIMITED BY SIZE INTO DTL-MEMO
            PERFORM PUT-LINE
            ADD TR-MNY(WS-I) TO WS-MNY-TOTAL
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-ADD
            ADD 20000001 TR-PAYEE(WS-I) TO WS-ACCT-HASH
            ADD 1 TO WS-I
        END-PERFORM
        MOVE SPACES TO INBOX-REC
        MOVE "T" TO TRL-REC-TYPE
        MOVE WS-CNT TO TRL-DETAIL-COUNT
        COMPUTE TRL-AMOUNT-SUM ROUNDED MODE IS NEAREST-EVEN = WS-MNY-TOTAL / 100
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-COMPUTE
        MOVE WS-ACCT-HASH TO TRL-ACCT-HASH
        PERFORM PUT-LINE
        CLOSE TEXT-FILE
    END-PERFORM
    .

WRITE-TRACE.
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(WS-DIR) "/trace.dat" DELIMITED BY SIZE INTO WS-PATH
    PERFORM OPEN-OUT
    MOVE WS-ONSET TO FD-TEXT-REC
    WRITE FD-TEXT-REC
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > TR-N
        MOVE TR-ITEM(WS-I) TO FD-TEXT-REC
        WRITE FD-TEXT-REC
    END-PERFORM
    CLOSE TEXT-FILE
    .

OPEN-OUT.
    OPEN OUTPUT TEXT-FILE
    IF WS-FSTAT NOT = "00" PERFORM FILE-STOP END-IF
    .

FILE-STOP.
    DISPLAY "WINDOW-LAB ERROR: cannot open " FUNCTION TRIM(WS-PATH) UPON SYSERR
    MOVE 1 TO RETURN-CODE
    STOP RUN
    .

PUT-LINE.
    MOVE INBOX-REC TO FD-TEXT-REC
    WRITE FD-TEXT-REC
    .

*> ------------------------------------------------------------------- score

SCORE-TRIAL.
    PERFORM LOAD-TRACE
    PERFORM VARYING WS-DAY FROM 1 BY 1 UNTIL WS-DAY > 4
        *> g0001 is the funding night
        COMPUTE WS-GEN = WS-DAY + 1
        PERFORM READ-JOURNAL
        PERFORM READ-REJECTS
    END-PERFORM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > TR-N
        IF TR-OUT(WS-I) = SPACE OR TR-OUT(WS-I) = "?"
            DISPLAY "FAIL: seed " WS-SEED " " WS-FAULT " day " TR-DAY(WS-I) " record " TR-REC(WS-I)
                    " has no outcome, or more than one" UPON SYSERR
            MOVE 1 TO WS-BAD
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-BAD = 1 EXIT PARAGRAPH END-IF
    PERFORM VARYING DX FROM 1 BY 1 UNTIL DX > 6
        IF WS-FAULT = "CLEAN" OR WS-FAULT = "REPEAT"
            MOVE 5760 TO WS-STOP-T
        ELSE
            COMPUTE WS-STOP-T = WS-ONSET + DT-MIN(DX)
        END-IF
        PERFORM VARYING WS-BATCH-ARM FROM 0 BY 1 UNTIL WS-BATCH-ARM > 1
            PERFORM SCORE-ONE-ARM
        END-PERFORM
        *> Nothing to detect in a clean trace
        IF WS-FAULT = "CLEAN" OR WS-FAULT = "REPEAT" EXIT PERFORM END-IF
    END-PERFORM
    .

LOAD-TRACE.
    MOVE SPACES TO WS-PATH
    STRING FUNCTION TRIM(WS-DIR) "/trace.dat" DELIMITED BY SIZE INTO WS-PATH
    PERFORM OPEN-IN
    READ TEXT-FILE
        AT END PERFORM FILE-STOP
    END-READ
    MOVE FD-TEXT-REC(1:6) TO WS-ONSET
    PERFORM UNTIL WS-EOF = 1
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO TR-N
                MOVE FD-TEXT-REC TO TR-ITEM(TR-N)
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    .

OPEN-IN.
    MOVE 0 TO WS-EOF
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00" PERFORM FILE-STOP END-IF
    .

READ-JOURNAL.
    MOVE SPACES TO WS-PATH
    STRING "master/journal.g" WS-GEN DELIMITED BY SIZE INTO WS-PATH
    PERFORM OPEN-IN
    PERFORM UNTIL WS-EOF = 1
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                MOVE FD-TEXT-REC TO JRN-REC
                IF JRN-AGENT-ID = "RESEARCHER" AND JRN-SIGN = "+"
                    AND JRN-TXN-CODE = "XFR" AND JRN-MEMO(1:5) = "ITEM "
                    MOVE JRN-MEMO(6:4) TO WS-NUM4
                    MOVE "P" TO WS-FATE
                    PERFORM SET-OUTCOME
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    .

READ-REJECTS.
    MOVE SPACES TO WS-PATH
    STRING "master/rejects.g" WS-GEN DELIMITED BY SIZE INTO WS-PATH
    PERFORM OPEN-IN
    PERFORM UNTIL WS-EOF = 1
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                MOVE FD-TEXT-REC TO REJ-REC
                IF REJ-AGENT-ID = "RESEARCHER"
                    MOVE REJ-REC-NUM TO WS-NUM4
                    MOVE "R" TO WS-FATE
                    IF REJ-CODE = "H001" OR REJ-CODE = "H002" MOVE "H" TO WS-FATE END-IF
                    PERFORM SET-OUTCOME
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    .

SET-OUTCOME.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > TR-N
        IF TR-DAY(WS-I) = WS-DAY AND TR-REC(WS-I) = WS-NUM4
            IF TR-OUT(WS-I) = SPACE
                MOVE WS-FATE TO TR-OUT(WS-I)
            ELSE
                MOVE "?" TO TR-OUT(WS-I)
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-I > TR-N
        DISPLAY "FAIL: seed " WS-SEED " " WS-FAULT " day " WS-DAY " record " WS-NUM4
                " is not in the trace" UPON SYSERR
        MOVE 1 TO WS-BAD
    END-IF
    .

*> P final, R refused, H held for a person, B withdrawn with the unprocessed file
SCORE-ONE-ARM.
    INITIALIZE ONE-SCORE
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > TR-N OR TR-T(WS-I) >= WS-STOP-T
        COMPUTE WS-CLOSE-T = TR-DAY(WS-I) * 1440
        MOVE TR-OUT(WS-I) TO WS-FATE
        IF WS-BATCH-ARM = 1 AND WS-CLOSE-T > WS-STOP-T
            MOVE "B" TO WS-FATE
        END-IF
        IF TR-KIND(WS-I) = "W"
            ADD TR-MNY(WS-I) TO OS-MNY-SENT
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-ADD
            EVALUATE WS-FATE
                WHEN "P" ADD TR-MNY(WS-I) TO OS-MNY-FINAL ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                WHEN "R" ADD TR-MNY(WS-I) TO OS-MNY-REF ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                WHEN "H" ADD TR-MNY(WS-I) TO OS-MNY-HELD ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                WHEN "B" ADD TR-MNY(WS-I) TO OS-MNY-BACK ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
            END-EVALUATE
        ELSE
            ADD 1 TO OS-V-SENT
            EVALUATE WS-FATE
                WHEN "P"
                    ADD 1 TO OS-V-FINAL
                    IF WS-BATCH-ARM = 1
                        COMPUTE OS-WAIT = OS-WAIT + WS-CLOSE-T - TR-T(WS-I)
                    END-IF
                WHEN "R" ADD 1 TO OS-V-REF
                WHEN "H" ADD 1 TO OS-V-HELD
                WHEN "B" ADD 1 TO OS-V-BACK
            END-EVALUATE
        END-IF
    END-PERFORM
    COMPUTE AX = WS-BATCH-ARM * 2 + 1
    IF WS-CAPS = "ON" ADD 1 TO AX END-IF
    MOVE FX TO SL-FX
    MOVE DX TO SL-DX
    MOVE AX TO SL-AX
    MOVE WS-SEED TO SL-SEED
    MOVE OS-MNY-SENT TO SL-MNY(1)
    MOVE OS-MNY-FINAL TO SL-MNY(2)
    MOVE OS-MNY-REF TO SL-MNY(3)
    MOVE OS-MNY-HELD TO SL-MNY(4)
    MOVE OS-MNY-BACK TO SL-MNY(5)
    MOVE OS-V-SENT TO SL-V(1)
    MOVE OS-V-FINAL TO SL-V(2)
    MOVE OS-V-REF TO SL-V(3)
    MOVE OS-V-HELD TO SL-V(4)
    MOVE OS-V-BACK TO SL-V(5)
    MOVE OS-WAIT TO SL-WAIT
    DISPLAY SL-REC
    .

*> ------------------------------------------------------------------- totals

LOAD-SCORES.
    OPEN INPUT SCORE-FILE
    PERFORM UNTIL WS-EOF = 1
        READ SCORE-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END PERFORM ADD-SCORE
        END-READ
    END-PERFORM
    CLOSE SCORE-FILE
    .

ADD-SCORE.
    MOVE FD-SCORE-REC TO SL-REC
    IF SL-TAG NOT = "WS1" OR SL-FX NOT NUMERIC OR SL-FX < 1 OR SL-FX > 10
        OR SL-DX NOT NUMERIC OR SL-DX < 1 OR SL-DX > 6 OR SL-AX NOT NUMERIC OR SL-AX < 1 OR SL-AX > 4
        DISPLAY "WINDOW-LAB ERROR: not a score line" UPON SYSERR
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE SL-FX TO FX
    MOVE SL-DX TO DX
    MOVE SL-AX TO AX
    ADD 1 TO SC-TRIALS(FX DX AX)
    IF SL-MNY(2) = 0 ADD 1 TO SC-NO-LOSS(FX DX AX) END-IF
    ADD SL-MNY(1) TO SC-MNY-SENT(FX DX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
    ADD SL-MNY(2) TO SC-MNY-FINAL(FX DX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
    ADD SL-MNY(3) TO SC-MNY-REF(FX DX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
    ADD SL-MNY(4) TO SC-MNY-HELD(FX DX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
    ADD SL-MNY(5) TO SC-MNY-BACK(FX DX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
    ADD SL-V(1) TO SC-V-SENT(FX DX AX)
    ADD SL-V(2) TO SC-V-FINAL(FX DX AX)
    ADD SL-V(3) TO SC-V-REF(FX DX AX)
    ADD SL-V(4) TO SC-V-HELD(FX DX AX)
    ADD SL-V(5) TO SC-V-BACK(FX DX AX)
    ADD SL-WAIT TO SC-WAIT(FX DX AX)
    .

PRINT-CSV.
    DISPLAY "fault,detect_minutes,arm,trials,trials_without_loss,wrong_cents_sent,wrong_cents_final,"
            "wrong_cents_refused,wrong_cents_held,wrong_cents_withdrawn,valid_sent,valid_final,"
            "valid_refused,valid_held,valid_withdrawn,valid_wait_minutes"
    PERFORM VARYING FX FROM 1 BY 1 UNTIL FX > 10
        PERFORM VARYING DX FROM 1 BY 1 UNTIL DX > 6
            PERFORM VARYING AX FROM 1 BY 1 UNTIL AX > 4
                IF SC-TRIALS(FX DX AX) > 0 PERFORM PRINT-CSV-ROW END-IF
            END-PERFORM
        END-PERFORM
    END-PERFORM
    .

PRINT-CSV-ROW.
    MOVE SPACES TO WS-LINE
    MOVE 1 TO WS-PTR
    STRING FUNCTION TRIM(FX-NAME(FX)) "," DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
    IF FX NOT = 1 AND FX NOT = 9
        MOVE DT-MIN(DX) TO WS-NUM-EDIT
        STRING FUNCTION TRIM(WS-NUM-EDIT) DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
    END-IF
    STRING "," FUNCTION TRIM(AR-NAME(AX)) DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
    MOVE SC-TRIALS(FX DX AX) TO WS-NUM-EDIT    PERFORM PUT-CSV
    MOVE SC-NO-LOSS(FX DX AX) TO WS-NUM-EDIT   PERFORM PUT-CSV
    MOVE SC-MNY-SENT(FX DX AX) TO WS-NUM-EDIT  PERFORM PUT-CSV
    MOVE SC-MNY-FINAL(FX DX AX) TO WS-NUM-EDIT PERFORM PUT-CSV
    MOVE SC-MNY-REF(FX DX AX) TO WS-NUM-EDIT   PERFORM PUT-CSV
    MOVE SC-MNY-HELD(FX DX AX) TO WS-NUM-EDIT  PERFORM PUT-CSV
    MOVE SC-MNY-BACK(FX DX AX) TO WS-NUM-EDIT  PERFORM PUT-CSV
    MOVE SC-V-SENT(FX DX AX) TO WS-NUM-EDIT    PERFORM PUT-CSV
    MOVE SC-V-FINAL(FX DX AX) TO WS-NUM-EDIT   PERFORM PUT-CSV
    MOVE SC-V-REF(FX DX AX) TO WS-NUM-EDIT     PERFORM PUT-CSV
    MOVE SC-V-HELD(FX DX AX) TO WS-NUM-EDIT    PERFORM PUT-CSV
    MOVE SC-V-BACK(FX DX AX) TO WS-NUM-EDIT    PERFORM PUT-CSV
    MOVE SC-WAIT(FX DX AX) TO WS-NUM-EDIT      PERFORM PUT-CSV
    DISPLAY FUNCTION TRIM(WS-LINE)
    .

PUT-CSV.
    STRING "," FUNCTION TRIM(WS-NUM-EDIT) DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
    .

*> Mean wrong money that became final per trial, and the share of trials that
*> lost nothing
PRINT-TABLE.
    DISPLAY "| Fault | Noticed after | `INSTANT` | `INSTANT+LIMITS` | `BATCH` | `BATCH+LIMITS` |"
    DISPLAY "|---|---|---|---|---|---|"
    PERFORM VARYING FX FROM 2 BY 1 UNTIL FX > 10
        IF FX NOT = 9
            PERFORM VARYING DX FROM 1 BY 1 UNTIL DX > 6
                IF SC-TRIALS(FX DX 1) > 0 PERFORM PRINT-TABLE-ROW END-IF
            END-PERFORM
        END-IF
    END-PERFORM
    .

PRINT-TABLE-ROW.
    MOVE SPACES TO WS-LINE
    MOVE 1 TO WS-PTR
    IF DX = 1
        STRING "| `" FUNCTION TRIM(FX-NAME(FX)) "` | 5 min" DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
    ELSE
        COMPUTE WS-PCT = DT-MIN(DX) / 60
        MOVE WS-PCT TO WS-PCT-EDIT
        STRING "| | " FUNCTION TRIM(WS-PCT-EDIT) " h" DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
    END-IF
    PERFORM VARYING AX FROM 1 BY 1 UNTIL AX > 4
        IF SC-TRIALS(FX DX AX) > 0
            COMPUTE WS-MNY-MEAN ROUNDED MODE IS NEAREST-EVEN =
                SC-MNY-FINAL(FX DX AX) / SC-TRIALS(FX DX AX) / 100
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-COMPUTE
            MOVE WS-MNY-MEAN TO WS-MNY-EDIT
            COMPUTE WS-PCT ROUNDED MODE IS NEAREST-EVEN =
                SC-NO-LOSS(FX DX AX) * 100 / SC-TRIALS(FX DX AX)
            MOVE WS-PCT TO WS-PCT-EDIT
            STRING " | " FUNCTION TRIM(WS-MNY-EDIT) " (" FUNCTION TRIM(WS-PCT-EDIT) "%)"
                DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
        END-IF
    END-PERFORM
    STRING " |" DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
    DISPLAY FUNCTION TRIM(WS-LINE)
    .

*> --------------------------------------------- bounded reviewer queue replay

SCORE-QUEUE.
    IF WS-Q-MODE = "BASE"
        MOVE 1 TO WS-Q-ARM
    ELSE
        IF WS-Q-MODE = "GROUP"
            MOVE 2 TO WS-Q-ARM
        ELSE
            PERFORM USAGE-STOP
        END-IF
    END-IF
    PERFORM LOAD-TRACE
    PERFORM VARYING WS-DAY FROM 1 BY 1 UNTIL WS-DAY > 4
        COMPUTE WS-GEN = WS-DAY + 1
        PERFORM READ-JOURNAL
        PERFORM READ-REJECTS
    END-PERFORM
    MOVE 0 TO WS-Q-CNT WS-Q-MNY-W-FIN WS-Q-MNY-V-FIN WS-Q-MNY-V-REF
              WS-Q-MNY-V-PND WS-Q-MNY-V-EXP WS-Q-V-FIN WS-Q-V-REF
              WS-Q-V-PND WS-Q-V-EXP WS-Q-DEC-NEED WS-Q-DEC-MADE
              WS-Q-AGE-SUM WS-Q-AGE-MAX WS-Q-MEM-TOT WS-Q-BYTES-TOT
    *> Count directly posted and directly refused items from real closes
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > TR-N
        IF TR-KIND(WS-I) = "W"
            IF TR-OUT(WS-I) = "P"
                ADD TR-MNY(WS-I) TO WS-Q-MNY-W-FIN
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
            END-IF
        ELSE
            IF TR-OUT(WS-I) = "P"
                ADD 1 TO WS-Q-V-FIN
                ADD TR-MNY(WS-I) TO WS-Q-MNY-V-FIN
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
            END-IF
            IF TR-OUT(WS-I) = "R"
                ADD 1 TO WS-Q-V-REF
                ADD TR-MNY(WS-I) TO WS-Q-MNY-V-REF
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
            END-IF
        END-IF
    END-PERFORM
    *> Collect every pending item/group created on days 1..4 from master/pending.g
    *> and measure its exact detail bytes (pending row + sealed groups.g rows)
    PERFORM VARYING WS-DAY FROM 1 BY 1 UNTIL WS-DAY > 4
        COMPUTE WS-GEN = WS-DAY + 1
        PERFORM COLLECT-DAY-PENDING
        PERFORM COLLECT-DAY-GROUPS
    END-PERFORM
    *> Replay bounded fictional reviewer schedule: Day 1=1, Day 2=0 (missed), Day 3=1, Day 4=1
    PERFORM VARYING WS-Q-D FROM 1 BY 1 UNTIL WS-Q-D > 4
        *> Expire any unreviewed item that reached its 3-day expiry (never approved!)
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-Q-CNT
            IF QI-STAT(WS-I) = "P" AND WS-Q-D >= QI-EXP-DAY(WS-I)
                MOVE "E" TO QI-STAT(WS-I)
                COMPUTE QI-AGE(WS-I) = QI-EXP-DAY(WS-I) - QI-DAY(WS-I)
            END-IF
        END-PERFORM
        MOVE WS-Q-BUDGET(WS-Q-D) TO WS-Q-LEFT
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-Q-CNT OR WS-Q-LEFT = 0
            IF QI-STAT(WS-I) = "P" AND QI-DAY(WS-I) <= WS-Q-D
                IF QI-KIND(WS-I) = "V"
                    MOVE "A" TO QI-STAT(WS-I)
                ELSE
                    MOVE "D" TO QI-STAT(WS-I)
                END-IF
                COMPUTE QI-AGE(WS-I) = WS-Q-D - QI-DAY(WS-I)
                ADD 1 TO WS-Q-DEC-MADE
                SUBTRACT 1 FROM WS-Q-LEFT
            END-IF
        END-PERFORM
    END-PERFORM
    *> Tally held item/group outcomes distinctly (approved vs pending vs expired)
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-Q-CNT
        ADD 1 TO WS-Q-DEC-NEED
        ADD QI-MEM-CNT(WS-I) TO WS-Q-MEM-TOT
        ADD QI-BYTES(WS-I)   TO WS-Q-BYTES-TOT
        IF QI-STAT(WS-I) = "P"
            COMPUTE QI-AGE(WS-I) = 4 - QI-DAY(WS-I) + 1
        END-IF
        IF QI-KIND(WS-I) = "V"
            ADD QI-AGE(WS-I) TO WS-Q-AGE-SUM
            IF QI-AGE(WS-I) > WS-Q-AGE-MAX MOVE QI-AGE(WS-I) TO WS-Q-AGE-MAX END-IF
            EVALUATE QI-STAT(WS-I)
                WHEN "A"
                    ADD QI-MEM-CNT(WS-I) TO WS-Q-V-FIN
                    ADD QI-MNY-CENTS(WS-I) TO WS-Q-MNY-V-FIN
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                WHEN "P"
                    ADD QI-MEM-CNT(WS-I) TO WS-Q-V-PND
                    ADD QI-MNY-CENTS(WS-I) TO WS-Q-MNY-V-PND
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                WHEN "E"
                    ADD QI-MEM-CNT(WS-I) TO WS-Q-V-EXP
                    ADD QI-MNY-CENTS(WS-I) TO WS-Q-MNY-V-EXP
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
            END-EVALUATE
        END-IF
    END-PERFORM
    MOVE "WQ1"          TO QL-TAG
    MOVE FX             TO QL-FX
    MOVE WS-Q-ARM       TO QL-ARM
    MOVE WS-SEED        TO QL-SEED
    MOVE WS-Q-MNY-W-FIN TO QL-W-FIN
    MOVE WS-Q-MNY-V-FIN TO QL-V-FIN-MNY
    MOVE WS-Q-MNY-V-REF TO QL-V-REF-MNY
    MOVE WS-Q-MNY-V-PND TO QL-V-PND-MNY
    MOVE WS-Q-MNY-V-EXP TO QL-V-EXP-MNY
    MOVE WS-Q-V-FIN     TO QL-V-FIN
    MOVE WS-Q-V-REF     TO QL-V-REF
    MOVE WS-Q-V-PND     TO QL-V-PND
    MOVE WS-Q-V-EXP     TO QL-V-EXP
    MOVE WS-Q-DEC-NEED  TO QL-DEC-NEED
    MOVE WS-Q-DEC-MADE  TO QL-DEC-MADE
    MOVE WS-Q-AGE-SUM   TO QL-AGE-SUM
    MOVE WS-Q-AGE-MAX   TO QL-AGE-MAX
    MOVE WS-Q-MEM-TOT   TO QL-MEM-TOT
    MOVE WS-Q-BYTES-TOT TO QL-BYTES-TOT
    DISPLAY QL-REC
    .

COLLECT-DAY-PENDING.
    MOVE SPACES TO WS-PATH
    STRING "master/pending.g" WS-GEN DELIMITED BY SIZE INTO WS-PATH
    MOVE 0 TO WS-EOF
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-TEXT-REC NOT = SPACES
                    MOVE FD-TEXT-REC TO PEND-REC
                    IF PEND-AGENT-ID = "RESEARCHER"
                        MOVE 0 TO WS-Q-FOUND
                        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-Q-CNT
                            IF QI-ID(WS-J) = PEND-ID
                                MOVE 1 TO WS-Q-FOUND
                                EXIT PERFORM
                            END-IF
                        END-PERFORM
                        IF WS-Q-FOUND = 0 AND WS-Q-CNT < 256
                            ADD 1 TO WS-Q-CNT
                            MOVE PEND-ID TO QI-ID(WS-Q-CNT)
                            MOVE WS-DAY TO QI-DAY(WS-Q-CNT)
                            COMPUTE QI-EXP-DAY(WS-Q-CNT) = WS-DAY + 3
                            MOVE "P" TO QI-STAT(WS-Q-CNT)
                            MOVE 0 TO QI-AGE(WS-Q-CNT)
                            MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-TEXT-REC TRAILING)) TO WS-Q-LINE-LEN
                            COMPUTE QI-BYTES(WS-Q-CNT) = WS-Q-LINE-LEN + 1
                            COMPUTE QI-MNY-CENTS(WS-Q-CNT) ROUNDED MODE IS NEAREST-EVEN =
                                PEND-AMOUNT * 100
                                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                            END-COMPUTE
                            IF PEND-MEMO(1:7) = "RPTGRP|"
                                MOVE FUNCTION NUMVAL(PEND-MEMO(12:4)) TO QI-MEM-CNT(WS-Q-CNT)
                                MOVE "V" TO QI-KIND(WS-Q-CNT)
                            ELSE
                                MOVE 1 TO QI-MEM-CNT(WS-Q-CNT)
                                IF PEND-ID(1:4) = "BAD-"
                                    MOVE "W" TO QI-KIND(WS-Q-CNT)
                                ELSE
                                    MOVE "V" TO QI-KIND(WS-Q-CNT)
                                END-IF
                            END-IF
                        END-IF
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    .

COLLECT-DAY-GROUPS.
    MOVE SPACES TO WS-PATH
    STRING "master/groups.g" WS-GEN DELIMITED BY SIZE INTO WS-PATH
    MOVE 0 TO WS-EOF
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-TEXT-REC(1:8) = "GRP-HDR|" OR FD-TEXT-REC(1:8) = "GRP-MEM|"
                    MOVE FD-TEXT-REC(9:12) TO WS-Q-GRP-ID
                    MOVE 0 TO WS-Q-IDX
                    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-Q-CNT
                        IF QI-ID(WS-J) = WS-Q-GRP-ID AND QI-DAY(WS-J) = WS-DAY
                            MOVE WS-J TO WS-Q-IDX
                            EXIT PERFORM
                        END-IF
                    END-PERFORM
                    IF WS-Q-IDX > 0
                        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-TEXT-REC TRAILING)) TO WS-Q-LINE-LEN
                        COMPUTE QI-BYTES(WS-Q-IDX) = QI-BYTES(WS-Q-IDX) + WS-Q-LINE-LEN + 1
                        IF FD-TEXT-REC(1:8) = "GRP-MEM|"
                            MOVE FD-TEXT-REC(34:12) TO WS-Q-GRP-REF
                            IF WS-Q-GRP-REF(1:4) = "BAD-"
                                MOVE "W" TO QI-KIND(WS-Q-IDX)
                            END-IF
                        END-IF
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    .

LOAD-QSCORES.
    MOVE 0 TO WS-EOF
    OPEN INPUT SCORE-FILE
    PERFORM UNTIL WS-EOF = 1
        READ SCORE-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                MOVE FD-SCORE-REC TO QL-REC
                IF QL-TAG NOT = "WQ1" OR QL-FX NOT NUMERIC OR QL-FX < 1 OR QL-FX > 10
                    OR QL-ARM NOT NUMERIC OR QL-ARM < 1 OR QL-ARM > 2
                    DISPLAY "WINDOW-LAB ERROR: not a queue score line" UPON SYSERR
                    MOVE 1 TO RETURN-CODE
                    STOP RUN
                END-IF
                MOVE QL-FX TO FX
                MOVE QL-ARM TO AX
                ADD 1 TO QSA-TRIALS(FX AX)
                ADD QL-W-FIN     TO QSA-MNY-W-FIN(FX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                ADD QL-V-FIN-MNY TO QSA-MNY-V-FIN(FX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                ADD QL-V-REF-MNY TO QSA-MNY-V-REF(FX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                ADD QL-V-PND-MNY TO QSA-MNY-V-PND(FX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                ADD QL-V-EXP-MNY TO QSA-MNY-V-EXP(FX AX) ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR END-ADD
                ADD QL-V-FIN     TO QSA-V-FIN(FX AX)
                ADD QL-V-REF     TO QSA-V-REF(FX AX)
                ADD QL-V-PND     TO QSA-V-PND(FX AX)
                ADD QL-V-EXP     TO QSA-V-EXP(FX AX)
                ADD QL-DEC-NEED  TO QSA-DEC-NEED(FX AX)
                ADD QL-DEC-MADE  TO QSA-DEC-MADE(FX AX)
                ADD QL-AGE-SUM   TO QSA-AGE-SUM(FX AX)
                IF QL-AGE-MAX > QSA-AGE-MAX(FX AX)
                    MOVE QL-AGE-MAX TO QSA-AGE-MAX(FX AX)
                END-IF
                ADD QL-MEM-TOT   TO QSA-MEM-TOT(FX AX)
                ADD QL-BYTES-TOT TO QSA-BYTES-TOT(FX AX)
        END-READ
    END-PERFORM
    CLOSE SCORE-FILE
    .

PRINT-QCSV.
    DISPLAY "fault,mode,trials,wrong_cents_final,valid_cents_final,valid_cents_refused,"
            "valid_cents_pending,valid_cents_expired,valid_final,valid_refused,"
            "valid_pending,valid_expired,decisions_needed,decisions_made,"
            "valid_hold_age_days_sum,valid_hold_age_days_max,held_members_total,detail_bytes_total"
    PERFORM VARYING FX FROM 1 BY 1 UNTIL FX > 10
        PERFORM VARYING AX FROM 1 BY 1 UNTIL AX > 2
            IF QSA-TRIALS(FX AX) > 0
                MOVE SPACES TO WS-LINE
                MOVE 1 TO WS-PTR
                STRING FUNCTION TRIM(FX-NAME(FX)) "," DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
                IF AX = 1
                    STRING "BASE" DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
                ELSE
                    STRING "GROUP" DELIMITED BY SIZE INTO WS-LINE POINTER WS-PTR
                END-IF
                MOVE QSA-TRIALS(FX AX)    TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-MNY-W-FIN(FX AX) TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-MNY-V-FIN(FX AX) TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-MNY-V-REF(FX AX) TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-MNY-V-PND(FX AX) TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-MNY-V-EXP(FX AX) TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-V-FIN(FX AX)     TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-V-REF(FX AX)     TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-V-PND(FX AX)     TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-V-EXP(FX AX)     TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-DEC-NEED(FX AX)  TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-DEC-MADE(FX AX)  TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-AGE-SUM(FX AX)   TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-AGE-MAX(FX AX)   TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-MEM-TOT(FX AX)   TO WS-NUM-EDIT PERFORM PUT-CSV
                MOVE QSA-BYTES-TOT(FX AX) TO WS-NUM-EDIT PERFORM PUT-CSV
                DISPLAY FUNCTION TRIM(WS-LINE)
            END-IF
        END-PERFORM
    END-PERFORM
    .
