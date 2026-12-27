>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. SIM-MODEL.
*> Independent model of the nightly close (issue #19). It predicts one night
*> from the same inbox files the close reads, then compares its prediction
*> with the committed master, holds, pending, rejects, journal and summary files.
*>
*> Usage, from the bank directory, after the close of each night:
*>   sim-model <seed> <night> <YYYYMMDD> <inbox-dir>
*> Night 1 starts from the g0000 files. Later nights start from this
*> program's own sim-model.dat, never from the committed files, so an error
*> on one night cannot hide on the next. sim-model.dat moves on only after a
*> night that matched. Generation <night> is the one compared.
*>
*> Independence: nothing here calls or copies the product's math, hash or
*> posting code; only record copybooks are shared. Rules come from SPEC.md and
*> docs/. Where the documents are silent the rule was observed by running the
*> close, and the line is tagged OBSERVED. HTLC preimages are checked against
*> a table of known SHA-256 values, so no hash code is needed; the table must
*> match the one in sim-gen.cob.
*>
*> One close per date is assumed, so the daily limit starts at zero each night.
*> Not modeled: signatures and quorums (E040, E041, E045 to E047), valid ROT,
*> hashes and seals, period close, memo text, manifest and advice files.
*> Exit 0 and one PASS line when every value matches, 1 on a difference,
*> 2 on a usage error.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT STATE-FILE ASSIGN TO "sim-model.dat"
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MASTER-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT TEXT-FILE ASSIGN TO WS-TEXT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  STATE-FILE.
01  FD-STATE-REC              PIC X(150).

FD  MASTER-FILE.
COPY "mast-rec.cpy".
01  FD-MAST-RAW.
    05 FILLER                 PIC X(50).
    05 FD-RAW-BALANCE         PIC X(8).
    05 FILLER                 PIC X(57).

FD  TEXT-FILE.
01  FD-TEXT-REC               PIC X(160).

WORKING-STORAGE SECTION.
COPY "inbox-rec.cpy".
COPY "hold-rec.cpy".
COPY "pend-rec.cpy".
COPY "rej-rec.cpy".
COPY "jrn-rec.cpy".
COPY "summary-rec.cpy".
COPY "sched-rec.cpy".

*> Arguments, paths and switches
01  ST-PROBE                  PIC X(12) VALUE SPACES.
01  ST-HOLD-RAW               PIC X(72) VALUE SPACES.
01  ST-ACCT                   PIC 9(8) VALUE 0.
01  ST-REF                    PIC X(12) VALUE SPACES.
01  ST-CAP                    PIC 9 VALUE 0.
01  ST-DUP                    PIC 9 VALUE 0.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG                    PIC X(200) VALUE SPACES.
01  WS-SEED                   PIC 9(9) VALUE 0.
01  WS-NIGHT                  PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-INBOX-DIR              PIC X(200) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-TEXT-PATH              PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-OK                     PIC 9 VALUE 0.
01  WS-DIFFS                  PIC 9(6) VALUE 0.
01  WS-I                      PIC 9(6) COMP-5 VALUE 0.
01  WS-J                      PIC 9(6) COMP-5 VALUE 0.
01  WS-K                      PIC 9(6) COMP-5 VALUE 0.
01  WS-L                      PIC 9(6) COMP-5 VALUE 0.
01  WS-NUM-DISP               PIC Z(5)9.
01  WS-LINE                   PIC X(700) VALUE SPACES.
01  WS-PTR                    PIC 9(4) COMP-5 VALUE 1.

*> Cents and V99 views of one packed amount (same digits, scale moved)
01  WS-BOX.
    05 BX-MNY-V99             PIC S9(13)V99 COMP-3.
01  WS-BOX-CENTS REDEFINES WS-BOX.
    05 BX-MNY                 PIC S9(15) COMP-3.
01  WS-BOX-RAW REDEFINES WS-BOX PIC X(8).
01  WS-EDIT-MNY               PIC -(14)9.99.

*> State record: one type byte and a typed body
01  WS-STATE-REC.
    05 ST-TYPE                PIC X(1).
    05 ST-BODY                PIC X(149).
01  WS-STATE-HDR REDEFINES WS-STATE-REC.
    05 FILLER                 PIC X(1).
    05 ST-SEED                PIC 9(9).
    05 ST-NIGHT               PIC 9(4).
    05 FILLER                 PIC X(136).

*> Model accounts
01  AC-N                      PIC 9(4) COMP-5 VALUE 0.
01  AC-TBL.
    05 AC OCCURS 1 TO 300 TIMES DEPENDING ON AC-N.
       10 AC-ID               PIC 9(8).
       10 AC-AGENT            PIC X(12).
       10 AC-NAME             PIC X(24).
       10 AC-CLASS            PIC 9(1).
       10 AC-TIER             PIC X(4).
       10 AC-ST               PIC X(1).
       10 AC-MNY              PIC S9(15) COMP-3.
       10 AC-MNY-CRDT         PIC S9(15) COMP-3.
       10 AC-MNY-DAYCAP       PIC S9(15) COMP-3.
       10 AC-MNY-TXNCAP       PIC S9(15) COMP-3.
       10 AC-MNY-HITL         PIC S9(15) COMP-3.
       10 AC-SEQ              PIC 9(6).
       10 AC-OPEN             PIC 9(8).
       10 AC-LAST             PIC 9(8).
       10 AC-POSTS            PIC 9(9).
       10 AC-MNY-USED         PIC S9(15) COMP-3.
       10 AC-MNY-GRP          PIC S9(15) COMP-3.

*> Model holds and pending items
01  HL-N                      PIC 9(4) COMP-5 VALUE 0.
01  HL-TBL.
    05 HL OCCURS 1 TO 2000 TIMES DEPENDING ON HL-N.
       10 HL-ID               PIC X(12).
       10 HL-PAYER            PIC 9(8).
       10 HL-PAYEE            PIC 9(8).
       10 HL-MNY              PIC 9(15).
       10 HL-CREATE           PIC 9(8).
       10 HL-EXPIRY           PIC 9(8).
       10 HL-ST               PIC X(1).
       10 HL-AGENT            PIC X(12).
       10 HL-LOCK             PIC X(64).
01  PD-N                      PIC 9(4) COMP-5 VALUE 0.
01  PD-TBL.
    05 PD OCCURS 1 TO 2000 TIMES DEPENDING ON PD-N.
       10 PD-ID               PIC X(12).
       10 PD-AGENT            PIC X(12).
       10 PD-DR               PIC 9(8).
       10 PD-CR               PIC 9(8).
       10 PD-MNY              PIC 9(15).
       10 PD-CREATE           PIC 9(8).
       10 PD-EXPIRY           PIC 9(8).
       10 PD-ST               PIC X(1).

*> Journal legs: predicted (JN), committed (JA), previous night (JP)
01  JN-N                      PIC 9(6) COMP-5 VALUE 0.
01  JN-TBL.
    05 JN OCCURS 1 TO 9000 TIMES DEPENDING ON JN-N.
       10 JN-KEY.
          15 JN-ACCT          PIC 9(8).
          15 JN-REF           PIC X(12).
          15 JN-CODE          PIC X(3).
          15 JN-AGENT         PIC X(12).
          15 JN-CTR           PIC 9(8).
          15 JN-SIGN          PIC X(1).
          15 JN-MNY           PIC 9(15).
          15 JN-SRC           PIC X(4).
01  JA-N                      PIC 9(6) COMP-5 VALUE 0.
01  JA-TBL.
    05 JA OCCURS 1 TO 9000 TIMES DEPENDING ON JA-N.
       10 JA-KEY.
          15 JA-ACCT          PIC 9(8).
          15 JA-REF           PIC X(12).
          15 JA-CODE          PIC X(3).
          15 JA-AGENT         PIC X(12).
          15 JA-CTR           PIC 9(8).
          15 JA-SIGN          PIC X(1).
          15 JA-MNY           PIC 9(15).
          15 JA-SRC           PIC X(4).
01  WS-REV-WHO                PIC X(12) VALUE SPACES.
01  JP-N                      PIC 9(6) COMP-5 VALUE 0.
01  JP-TBL.
    05 JP OCCURS 1 TO 9000 TIMES DEPENDING ON JP-N.
       10 JP-ACCT             PIC 9(8).
       10 JP-REF              PIC X(12).
       10 JP-CODE             PIC X(3).
       10 JP-AGENT            PIC X(12).
       10 JP-CTR              PIC 9(8).
       10 JP-SIGN             PIC X(1).
       10 JP-MNY              PIC 9(15).
       10 JP-SRC              PIC X(4).
*> References of posted payments, with the night of the newest use (E035)
01  UR-N                      PIC 9(6) COMP-5 VALUE 0.
01  UR-TBL.
    05 UR OCCURS 1 TO 60000 TIMES DEPENDING ON UR-N.
       10 UR-AGENT            PIC X(12).
       10 UR-REF              PIC X(12).
       10 UR-NIGHT            PIC 9(4).
01  WS-U                      PIC 9(6) COMP-5 VALUE 0.
01  WS-OWN-OPEN               PIC 9(4) COMP-5 VALUE 0.
01  WS-SEQ-SEEN               PIC X(9999) VALUE SPACES.

*> Rejects: predicted (RN) and committed (RA)
01  RN-N                      PIC 9(6) COMP-5 VALUE 0.
01  RN-TBL.
    05 RN OCCURS 1 TO 3000 TIMES DEPENDING ON RN-N.
       10 RN-KEY.
          15 RN-AGENT         PIC X(12).
          15 RN-REC           PIC 9(6).
          15 RN-REF           PIC X(12).
          15 RN-CODE          PIC X(4).
01  RA-N                      PIC 9(6) COMP-5 VALUE 0.
01  RA-TBL.
    05 RA OCCURS 1 TO 3000 TIMES DEPENDING ON RA-N.
       10 RA-KEY.
          15 RA-AGENT         PIC X(12).
          15 RA-REC           PIC 9(6).
          15 RA-REF           PIC X(12).
          15 RA-CODE          PIC X(4).

*> Fingerprints of accepted files, for identical against conflicting replay
01  FP-N                      PIC 9(4) COMP-5 VALUE 0.
01  FP-TBL.
    05 FP OCCURS 1 TO 2000 TIMES DEPENDING ON FP-N.
       10 FP-AGENT            PIC X(12).
       10 FP-SEQ              PIC 9(6).
       10 FP-ONE              PIC 9(10).
       10 FP-TWO              PIC 9(10).
01  WS-FP-ONE                 PIC 9(18) COMP-5 VALUE 0.
01  WS-FP-TWO                 PIC 9(18) COMP-5 VALUE 0.
01  WS-FP-Q                   PIC 9(18) COMP-5 VALUE 0.
01  WS-ORD                    PIC 9(4) COMP-5 VALUE 0.

*> Schedules
01  RT-N                      PIC 9(4) COMP-5 VALUE 0.
01  RT-TBL.
    05 RT-REC                 PIC X(64) OCCURS 20 TIMES.
01  FT-N                      PIC 9(4) COMP-5 VALUE 0.
01  FT-TBL.
    05 FT-REC                 PIC X(96) OCCURS 20 TIMES.
01  SD-N                      PIC 9(4) COMP-5 VALUE 0.
01  SD-TBL.
    05 SD-REC                 PIC X(128) OCCURS 50 TIMES.

*> Agents whose inbox is read tonight, in order
01  AG-N                      PIC 9(4) COMP-5 VALUE 0.
01  AG-TBL.
    05 AG-NAME                PIC X(12) OCCURS 100 TIMES.
01  WS-AG-IX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-AGENT                  PIC X(12) VALUE SPACES.
01  WS-IS-OPER                PIC 9 VALUE 0.
01  WS-SEQ-IX                 PIC 9(4) COMP-5 VALUE 0.

*> One inbox file
01  LN-N                      PIC 9(4) COMP-5 VALUE 0.
01  LN-TBL.
    05 LN OCCURS 400 TIMES.
       10 LN-REC              PIC X(128).
       10 LN-DONE             PIC 9.
01  WS-SEEN-T                 PIC 9 VALUE 0.
01  WS-TOO-BIG                PIC 9 VALUE 0.
01  WS-DTL-N                  PIC 9(6) COMP-5 VALUE 0.
01  WS-FILE-MNY               PIC S9(15) COMP-3 VALUE 0.
01  WS-FILE-HASH              PIC 9(18) COMP-5 VALUE 0.
01  WS-HDR-SEQ                PIC 9(6) VALUE 0.
01  WS-FILE-CODE              PIC X(4) VALUE SPACES.
01  WS-FILE-REF               PIC X(12) VALUE SPACES.
01  WS-FILE-REC               PIC 9(6) COMP-5 VALUE 0.

*> Current detail
01  WS-T                      PIC 9(6) COMP-5 VALUE 0.
01  WS-CODE                   PIC X(4) VALUE SPACES.
01  WS-REF                    PIC X(12) VALUE SPACES.
01  WS-TXN                    PIC X(3) VALUE SPACES.
01  WS-MNY                    PIC S9(15) COMP-3 VALUE 0.
01  WS-DR-IX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-CR-IX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-HX                     PIC 9(4) COMP-5 VALUE 0.
01  WS-FA-ID                  PIC 9(8) VALUE 0.
01  WS-FA-IX                  PIC 9(4) COMP-5 VALUE 0.
*> Wider than an amount, so that a huge request still compares with a limit
01  WS-MNY-AVAIL              PIC S9(18) COMP-3 VALUE 0.
01  WS-MNY-NEED               PIC S9(18) COMP-3 VALUE 0.
01  WS-MNY-TRY                PIC S9(18) COMP-3 VALUE 0.
01  WS-FEE-MNY                PIC S9(15) COMP-3 VALUE 0.
01  WS-FEE-IX                 PIC 9(4) COMP-5 VALUE 0.
01  WS-LOCK                   PIC X(64) VALUE SPACES.
01  WS-IS-HTLC                PIC 9 VALUE 0.
01  WS-GRP-DR                 PIC S9(15) COMP-3 VALUE 0.
01  WS-GRP-MNY                PIC S9(15) COMP-3 VALUE 0.
01  WS-D-LINE                 PIC 9(6) COMP-5 VALUE 0.
01  WS-LEGS                   PIC 9(6) COMP-5 VALUE 0.
01  WS-LIM-UNITS              PIC 9(8) VALUE 0.

*> Exact quotient and remainder work
01  WS-MNY-N                  PIC S9(31) COMP-3 VALUE 0.
01  WS-MNY-Q                  PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-R                  PIC S9(31) COMP-3 VALUE 0.
01  WS-MNY-R2                 PIC S9(31) COMP-3 VALUE 0.
01  WS-DIVISOR                PIC S9(15) COMP-3 VALUE 0.
01  WS-HALF                   PIC S9(9) COMP-5 VALUE 0.
01  WS-ODD                    PIC S9(4) COMP-5 VALUE 0.
01  WS-RATE-U                 PIC 9(7) VALUE 0.
01  WS-SIDE                   PIC X VALUE SPACE.

*> Exact weighted shares
01  SH-N                      PIC 9(4) COMP-5 VALUE 0.
01  SH-MNY-TOTAL              PIC S9(15) COMP-3 VALUE 0.
01  SH-MNY-LEFT               PIC S9(15) COMP-3 VALUE 0.
01  SH-WT-SUM                 PIC S9(15) COMP-3 VALUE 0.
01  SH-BEST                   PIC 9(4) COMP-5 VALUE 0.
01  SH-TBL.
    05 SH OCCURS 300 TIMES.
       10 SH-ACCT             PIC 9(8).
       10 SH-WT               PIC 9(8).
       10 SH-MNY              PIC S9(15) COMP-3.
       10 SH-REM-MNY          PIC S9(31) COMP-3.

*> One journal leg to post
01  PL-DR                     PIC 9(8) VALUE 0.
01  PL-CR                     PIC 9(8) VALUE 0.
01  PL-ACCT                   PIC 9(8) VALUE 0.
01  PL-CTR                    PIC 9(8) VALUE 0.
01  PL-SIGN                   PIC X VALUE SPACE.
01  PL-MNY                    PIC S9(15) COMP-3 VALUE 0.
01  PL-REF                    PIC X(12) VALUE SPACES.
01  PL-CODE                   PIC X(3) VALUE SPACES.
01  PL-AGENT                  PIC X(12) VALUE SPACES.
01  PL-SRC                    PIC X(4) VALUE SPACES.

*> References reversed tonight
01  RV-N                      PIC 9(4) COMP-5 VALUE 0.
01  RV-TBL.
    05 RV-REF                 PIC X(12) OCCURS 300 TIMES.

*> Known preimages and their SHA-256 (computed outside this repository's code)
01  PI-RAW.
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-1".
    05 FILLER PIC X(32) VALUE "f890ac87e63b0077392a73382d2c8877".
    05 FILLER PIC X(32) VALUE "6521a365c0fd0f30687d4ea55cd0d018".
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-2".
    05 FILLER PIC X(32) VALUE "0bf9030f82e71ba76838db7f7923347b".
    05 FILLER PIC X(32) VALUE "57ef24b6a20912d8e734fbbd60d1a2ef".
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-3".
    05 FILLER PIC X(32) VALUE "f8a80a672a1618a3aae920d7c7e90e82".
    05 FILLER PIC X(32) VALUE "2cb376b40414cbd22c7c58776b003241".
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-4".
    05 FILLER PIC X(32) VALUE "01dc55dc0f22a717c8d67cb2273ad637".
    05 FILLER PIC X(32) VALUE "af90bade126c711a147888bcba1a203b".
01  PI-TBL REDEFINES PI-RAW.
    05 PI OCCURS 4 TIMES.
       10 PI-TEXT             PIC X(16).
       10 PI-HASH             PIC X(64).

*> Counters for the PASS line, by outcome and code
01  CT-N                      PIC 9(4) COMP-5 VALUE 0.
01  CT-TBL.
    05 CT OCCURS 1 TO 100 TIMES DEPENDING ON CT-N.
       10 CT-KEY              PIC X(12).
       10 CT-CNT              PIC 9(6).
01  WS-CT-KEY                 PIC X(12) VALUE SPACES.

*> Batch-wide detail and file counts, as in the summary record
01  WS-TALLY.
    05 TY-FOUND               PIC 9(6) VALUE 0.
    05 TY-MISSING             PIC 9(6) VALUE 0.
    05 TY-FSKIP               PIC 9(6) VALUE 0.
    05 TY-FREJ                PIC 9(6) VALUE 0.
    05 TY-READ                PIC 9(6) VALUE 0.
    05 TY-POST                PIC 9(6) VALUE 0.
    05 TY-HELD                PIC 9(6) VALUE 0.
    05 TY-REJ                 PIC 9(6) VALUE 0.
    05 TY-SKIP                PIC 9(6) VALUE 0.
    05 TY-LEGS                PIC 9(6) VALUE 0.
01  WS-ALL-D                  PIC 9(6) COMP-5 VALUE 0.

*> Agents whose file was refused for a non-numeric field

*> One reported difference
01  DF-WHAT                   PIC X(70) VALUE SPACES.
01  DF-EXP                    PIC X(100) VALUE SPACES.
01  DF-ACT                    PIC X(100) VALUE SPACES.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC NOT = 4 AND 5
        DISPLAY "USAGE: sim-model <seed> <night> <YYYYMMDD> <inbox-dir>" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    ACCEPT WS-ARG FROM ARGUMENT-VALUE
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG)) TO WS-SEED
    ACCEPT WS-ARG FROM ARGUMENT-VALUE
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG)) TO WS-NIGHT
    ACCEPT WS-ARG FROM ARGUMENT-VALUE
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG)) TO WS-BUS-DATE
    ACCEPT WS-INBOX-DIR FROM ARGUMENT-VALUE
    IF WS-ARGC = 5
        ACCEPT WS-ARG FROM ARGUMENT-VALUE
        IF WS-ARG NOT = "TRACE" AND "CAP" AND "DUP" AND "BOTH"
            AND "H-REF" AND "H-PAYER" AND "H-PAYEE" AND "H-CENTS"
            AND "H-CREATED" AND "H-EXPIRY" AND "H-STATUS" AND "H-OWNER"
            AND "R-AGENT" AND "R-ROW" AND "R-REF" AND "R-CODE"
            AND "J-ACCT" AND "J-REF" AND "J-CODE" AND "J-CENTS"
            AND "J-AGENT" AND "J-COUNTER" AND "J-SIGN" AND "J-SOURCE"
            DISPLAY "SIM-MODEL ERROR: unknown story probe" UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
        MOVE WS-ARG TO ST-PROBE
    END-IF
    IF WS-NIGHT = 0 OR FUNCTION TEST-DATE-YYYYMMDD(WS-BUS-DATE) NOT = 0
        DISPLAY "SIM-MODEL ERROR: need night >= 1 and a valid date" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF

    IF WS-NIGHT = 1
        PERFORM LOAD-GENESIS
    ELSE
        PERFORM LOAD-STATE
    END-IF
    PERFORM LOAD-SCHEDULES
    PERFORM LIST-AGENTS

    PERFORM VARYING WS-AG-IX FROM 1 BY 1 UNTIL WS-AG-IX > AG-N
        PERFORM RUN-ONE-INBOX
    END-PERFORM
    PERFORM RUN-STANDING
    PERFORM RUN-EXPIRIES
    PERFORM RUN-INTEREST
    IF WS-SIZE-ERR = 1
        MOVE "model arithmetic" TO DF-WHAT
        MOVE "no size error" TO DF-EXP
        MOVE "size error" TO DF-ACT
        PERFORM REPORT-DIFF
    END-IF

    PERFORM COMPARE-MASTER
    PERFORM COMPARE-HOLDS
    PERFORM COMPARE-PENDING
    PERFORM COMPARE-REJECTS
    PERFORM COMPARE-JOURNAL
    PERFORM COMPARE-SUMMARY

    *> Only after the unmodified model agrees on every comparison.
    *> The test-only discrepancy never reaches saved state or the batch.
    IF WS-DIFFS = 0 AND
        ((ST-PROBE = "CAP" AND ST-CAP = 1)
        OR (ST-PROBE = "DUP" AND ST-DUP = 1)
        OR (ST-PROBE = "BOTH" AND ST-CAP = 1 AND ST-DUP = 1))
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
            IF AC-ID(WS-I) = 20000001
                ADD 1 TO AC-MNY(WS-I)
                    ON SIZE ERROR
                        MOVE 2 TO RETURN-CODE
                        STOP RUN
                END-ADD
            END-IF
        END-PERFORM
        DISPLAY "TEST-ONLY balance probe " FUNCTION TRIM(ST-PROBE)
        PERFORM COMPARE-MASTER
        IF WS-DIFFS = 0
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
    END-IF

    IF WS-DIFFS = 0 AND ST-PROBE(2:1) = "-"
        PERFORM PROBE-ONE-FIELD
    END-IF

    IF WS-DIFFS > 0
        DISPLAY "SIM-MODEL FAIL seed=" WS-SEED " night=" WS-NIGHT
                " differences=" WS-DIFFS
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    PERFORM SAVE-STATE
    PERFORM PRINT-PASS
    MOVE 0 TO RETURN-CODE
    STOP RUN.

*> ---------------------------------------------------------------- opening

LOAD-GENESIS.
    MOVE "master/master.g0000" TO WS-MAST-PATH
    OPEN INPUT MASTER-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SIM-MODEL ERROR: cannot open master/master.g0000" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ MASTER-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END PERFORM LOAD-GENESIS-ACCT
        END-READ
    END-PERFORM
    CLOSE MASTER-FILE
    .

LOAD-GENESIS-ACCT.
    ADD 1 TO AC-N
    MOVE MAST-ACCT-ID   TO AC-ID(AC-N)
    MOVE MAST-AGENT-ID  TO AC-AGENT(AC-N)
    MOVE MAST-ACCT-NAME TO AC-NAME(AC-N)
    MOVE MAST-CLASS     TO AC-CLASS(AC-N)
    MOVE MAST-TIER      TO AC-TIER(AC-N)
    MOVE MAST-STATUS    TO AC-ST(AC-N)
    MOVE MAST-BALANCE TO BX-MNY-V99
    MOVE BX-MNY TO AC-MNY(AC-N)
    MOVE MAST-CREDIT-LIMIT TO BX-MNY-V99
    MOVE BX-MNY TO AC-MNY-CRDT(AC-N)
    MOVE MAST-DAILY-LIMIT TO BX-MNY-V99
    MOVE BX-MNY TO AC-MNY-DAYCAP(AC-N)
    MOVE MAST-TXN-LIMIT TO BX-MNY-V99
    MOVE BX-MNY TO AC-MNY-TXNCAP(AC-N)
    MOVE MAST-HITL-LIMIT TO BX-MNY-V99
    MOVE BX-MNY TO AC-MNY-HITL(AC-N)
    MOVE MAST-LAST-SEQ       TO AC-SEQ(AC-N)
    MOVE MAST-OPEN-DATE      TO AC-OPEN(AC-N)
    MOVE MAST-LAST-POST-DATE TO AC-LAST(AC-N)
    MOVE MAST-POST-COUNT     TO AC-POSTS(AC-N)
    MOVE 0 TO AC-MNY-USED(AC-N) AC-MNY-GRP(AC-N)
    .

LOAD-STATE.
    OPEN INPUT STATE-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SIM-MODEL ERROR: cannot open sim-model.dat" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    READ STATE-FILE INTO WS-STATE-REC
        AT END MOVE SPACES TO WS-STATE-REC
    END-READ
    IF ST-TYPE NOT = "S" OR ST-SEED NOT = WS-SEED OR ST-NIGHT + 1 NOT = WS-NIGHT
        DISPLAY "SIM-MODEL ERROR: sim-model.dat is not the state of the night before"
            UPON SYSERR
        CLOSE STATE-FILE
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ STATE-FILE INTO WS-STATE-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END PERFORM LOAD-STATE-ROW
        END-READ
    END-PERFORM
    CLOSE STATE-FILE
    .

LOAD-STATE-ROW.
    EVALUATE ST-TYPE
        WHEN "A"
            ADD 1 TO AC-N
            MOVE ST-BODY TO AC(AC-N)
            MOVE 0 TO AC-MNY-USED(AC-N) AC-MNY-GRP(AC-N)
        WHEN "H"
            ADD 1 TO HL-N
            MOVE ST-BODY TO HL(HL-N)
        WHEN "P"
            ADD 1 TO PD-N
            MOVE ST-BODY TO PD(PD-N)
        WHEN "J"
            ADD 1 TO JP-N
            MOVE ST-BODY TO JP(JP-N)
        WHEN "F"
            ADD 1 TO FP-N
            MOVE ST-BODY TO FP(FP-N)
        WHEN "U"
            ADD 1 TO UR-N
            MOVE ST-BODY TO UR(UR-N)
            *> docs/architecture.md 4.4: a reference is free again after 30
            *> generations
            IF WS-NIGHT - UR-NIGHT(UR-N) > 30
                SUBTRACT 1 FROM UR-N
            END-IF
    END-EVALUATE
    .

SAVE-STATE.
    OPEN OUTPUT STATE-FILE
    MOVE SPACES TO WS-STATE-REC
    MOVE "S" TO ST-TYPE
    MOVE WS-SEED TO ST-SEED
    MOVE WS-NIGHT TO ST-NIGHT
    WRITE FD-STATE-REC FROM WS-STATE-REC
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
        MOVE "A" TO ST-TYPE
        MOVE AC(WS-I) TO ST-BODY
        WRITE FD-STATE-REC FROM WS-STATE-REC
    END-PERFORM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > HL-N
        MOVE "H" TO ST-TYPE
        MOVE HL(WS-I) TO ST-BODY
        WRITE FD-STATE-REC FROM WS-STATE-REC
    END-PERFORM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > PD-N
        MOVE "P" TO ST-TYPE
        MOVE PD(WS-I) TO ST-BODY
        WRITE FD-STATE-REC FROM WS-STATE-REC
    END-PERFORM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > JN-N
        MOVE "J" TO ST-TYPE
        MOVE JN(WS-I) TO ST-BODY
        WRITE FD-STATE-REC FROM WS-STATE-REC
    END-PERFORM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > FP-N
        MOVE "F" TO ST-TYPE
        MOVE FP(WS-I) TO ST-BODY
        WRITE FD-STATE-REC FROM WS-STATE-REC
    END-PERFORM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > UR-N
        MOVE "U" TO ST-TYPE
        MOVE UR(WS-I) TO ST-BODY
        WRITE FD-STATE-REC FROM WS-STATE-REC
    END-PERFORM
    CLOSE STATE-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SIM-MODEL ERROR: cannot write sim-model.dat" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    .

LOAD-SCHEDULES.
    MOVE "schedules/rates.dat" TO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            ADD 1 TO RT-N
            MOVE FD-TEXT-REC TO RT-REC(RT-N)
        END-IF
    END-PERFORM
    MOVE "schedules/fees.dat" TO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            ADD 1 TO FT-N
            MOVE FD-TEXT-REC TO FT-REC(FT-N)
        END-IF
    END-PERFORM
    MOVE "schedules/standing.dat" TO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            ADD 1 TO SD-N
            MOVE FD-TEXT-REC TO SD-REC(SD-N)
        END-IF
    END-PERFORM
    .

*> Opens WS-TEXT-PATH; a missing file reads as empty with WS-OK = 0
OPEN-TEXT.
    MOVE 0 TO WS-EOF
    MOVE 1 TO WS-OK
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-EOF
        MOVE 0 TO WS-OK
    END-IF
    .

READ-TEXT.
    MOVE SPACES TO FD-TEXT-REC
    READ TEXT-FILE
        AT END
            MOVE 1 TO WS-EOF
            CLOSE TEXT-FILE
    END-READ
    .

*> OPERATOR files run first, then agents in the order of their first account.
*> OBSERVED: the run order, and that an agent opened tonight is first read
*> tomorrow. A file whose name matches no agent is never read.
LIST-AGENTS.
    MOVE 1 TO AG-N
    MOVE "OPERATOR" TO AG-NAME(1)
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
        MOVE 0 TO WS-OK
        IF AC-AGENT(WS-I) NOT = "SYSTEM"
            MOVE 1 TO WS-OK
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > AG-N
                IF AG-NAME(WS-J) = AC-AGENT(WS-I)
                    MOVE 0 TO WS-OK
                END-IF
            END-PERFORM
        END-IF
        IF WS-OK = 1
            ADD 1 TO AG-N
            MOVE AC-AGENT(WS-I) TO AG-NAME(AG-N)
        END-IF
    END-PERFORM
    .

*> ------------------------------------------------------------- inbox files

RUN-ONE-INBOX.
    MOVE AG-NAME(WS-AG-IX) TO WS-AGENT
    MOVE 0 TO WS-IS-OPER
    IF WS-AGENT = "OPERATOR"
        MOVE 1 TO WS-IS-OPER
    END-IF
    MOVE SPACES TO WS-TEXT-PATH
    STRING FUNCTION TRIM(WS-INBOX-DIR) "/" FUNCTION TRIM(WS-AGENT) ".txn"
        DELIMITED BY SIZE INTO WS-TEXT-PATH
    END-STRING
    PERFORM OPEN-TEXT
    IF WS-OK = 0
        ADD 1 TO TY-MISSING
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO TY-FOUND
    MOVE 0 TO LN-N WS-ALL-D
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0 AND LN-N < 400
            ADD 1 TO LN-N
            MOVE FD-TEXT-REC TO LN-REC(LN-N)
            MOVE 0 TO LN-DONE(LN-N)
            IF FD-TEXT-REC(1:1) = "D"
                ADD 1 TO WS-ALL-D
            END-IF
        END-IF
    END-PERFORM

    ADD WS-ALL-D TO TY-READ
    PERFORM CHECK-FILE
    *> Each detail of a refused file counts as rejected, of a replayed one as
    *> skipped
    IF WS-FILE-CODE = "E003"
        ADD 1 TO TY-FSKIP
        ADD WS-ALL-D TO TY-SKIP
    ELSE
        IF WS-FILE-CODE NOT = SPACES
            ADD 1 TO TY-FREJ
            ADD WS-ALL-D TO TY-REJ
        END-IF
    END-IF
    IF WS-FILE-CODE NOT = SPACES
        MOVE WS-FILE-CODE TO WS-CODE
        MOVE WS-FILE-REF TO WS-REF
        MOVE WS-FILE-REC TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    PERFORM VARYING WS-T FROM 2 BY 1 UNTIL WS-T >= LN-N
        IF LN-DONE(WS-T) = 0
            PERFORM RUN-ONE-DETAIL
        END-IF
    END-PERFORM

    *> OBSERVED: the sequence is kept on the agent's first account, and the
    *> operator's on 12000000
    MOVE WS-HDR-SEQ TO AC-SEQ(WS-SEQ-IX)
    ADD 1 TO FP-N
    MOVE WS-AGENT TO FP-AGENT(FP-N)
    MOVE WS-HDR-SEQ TO FP-SEQ(FP-N)
    MOVE WS-FP-ONE TO FP-ONE(FP-N)
    MOVE WS-FP-TWO TO FP-TWO(FP-N)
    .

*> File-level rules E001 to E008 and E044: any fault refuses the whole file.
*> OBSERVED: the reference words HEADER, TRAILER, RECORD, IDEMPOTENT and
*> CONFLICT, the record number, that a detail after the trailer is E004 with its
*> own reference, and that any other record there is E008.
*> OBSERVED: the header's date and primary account are not checked.
CHECK-FILE.
    MOVE SPACES TO WS-FILE-CODE WS-FILE-REF
    MOVE 1 TO WS-FILE-REC
    IF LN-N = 0
        MOVE "E001" TO WS-FILE-CODE
        MOVE "HEADER" TO WS-FILE-REF
        EXIT PARAGRAPH
    END-IF
    MOVE LN-REC(1) TO INBOX-REC
    IF INB-REC-TYPE NOT = "H" OR HDR-BATCH-SEQ NOT NUMERIC
        MOVE "E001" TO WS-FILE-CODE
        MOVE "HEADER" TO WS-FILE-REF
        EXIT PARAGRAPH
    END-IF
    IF HDR-AGENT-ID NOT = WS-AGENT
        MOVE "E002" TO WS-FILE-CODE
        MOVE "HEADER" TO WS-FILE-REF
        EXIT PARAGRAPH
    END-IF
    MOVE HDR-BATCH-SEQ TO WS-HDR-SEQ

    MOVE 0 TO WS-SEQ-IX
    PERFORM VARYING WS-I FROM AC-N BY -1 UNTIL WS-I < 1
        IF AC-AGENT(WS-I) = WS-AGENT
            OR (WS-IS-OPER = 1 AND AC-ID(WS-I) = 12000000)
            MOVE WS-I TO WS-SEQ-IX
        END-IF
    END-PERFORM

    PERFORM FINGERPRINT-FILE
    IF WS-HDR-SEQ <= AC-SEQ(WS-SEQ-IX)
        MOVE "E003" TO WS-FILE-CODE
        MOVE "IDEMPOTENT" TO WS-FILE-REF
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > FP-N
            IF FP-AGENT(WS-I) = WS-AGENT AND FP-SEQ(WS-I) = WS-HDR-SEQ
                AND (FP-ONE(WS-I) NOT = WS-FP-ONE OR FP-TWO(WS-I) NOT = WS-FP-TWO)
                MOVE "E044" TO WS-FILE-CODE
                MOVE "CONFLICT" TO WS-FILE-REF
            END-IF
        END-PERFORM
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-DTL-N WS-FILE-MNY WS-FILE-HASH WS-SEEN-T WS-TOO-BIG
    PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I > LN-N OR WS-FILE-CODE NOT = SPACES
        MOVE LN-REC(WS-I) TO INBOX-REC
        MOVE WS-I TO WS-FILE-REC
        EVALUATE INB-REC-TYPE
            WHEN "D"
                IF WS-SEEN-T = 1
                    MOVE "E004" TO WS-FILE-CODE
                    MOVE DTL-TXN-REF TO WS-FILE-REF
                    EXIT PARAGRAPH
                END-IF
                ADD 1 TO WS-DTL-N
                IF WS-DTL-N > 256
                    MOVE "E008" TO WS-FILE-CODE
                    MOVE DTL-TXN-REF TO WS-FILE-REF
                END-IF
                IF DTL-TXN-REF = SPACES OR DTL-DR-ACCT NOT NUMERIC OR DTL-CR-ACCT NOT NUMERIC
                    OR DTL-AMOUNT NOT NUMERIC OR DTL-EXPIRY-DATE NOT NUMERIC
                    MOVE "E008" TO WS-FILE-CODE
                    MOVE DTL-TXN-REF TO WS-FILE-REF
                    EXIT PARAGRAPH
                END-IF
                MOVE DTL-AMOUNT TO BX-MNY-V99
                ADD BX-MNY TO WS-FILE-MNY
                    ON SIZE ERROR MOVE 1 TO WS-TOO-BIG
                END-ADD
                ADD DTL-DR-ACCT DTL-CR-ACCT TO WS-FILE-HASH
            WHEN "T"
                PERFORM CHECK-TRAILER
                MOVE 1 TO WS-SEEN-T
            WHEN "H"
                MOVE "E001" TO WS-FILE-CODE
                MOVE "HEADER" TO WS-FILE-REF
            WHEN OTHER
                MOVE "E008" TO WS-FILE-CODE
                MOVE "RECORD" TO WS-FILE-REF
        END-EVALUATE
    END-PERFORM
    IF WS-FILE-CODE = SPACES AND WS-SEEN-T = 0
        MOVE "E004" TO WS-FILE-CODE
        MOVE "TRAILER" TO WS-FILE-REF
        MOVE LN-N TO WS-FILE-REC
    END-IF
    .

CHECK-TRAILER.
    MOVE "TRAILER" TO WS-FILE-REF
    IF TRL-DETAIL-COUNT NOT NUMERIC OR TRL-AMOUNT-SUM NOT NUMERIC
        OR TRL-ACCT-HASH NOT NUMERIC
        MOVE "E004" TO WS-FILE-CODE
        EXIT PARAGRAPH
    END-IF
    IF TRL-DETAIL-COUNT NOT = WS-DTL-N
        MOVE "E005" TO WS-FILE-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE TRL-AMOUNT-SUM TO BX-MNY-V99
    IF BX-MNY NOT = WS-FILE-MNY OR WS-TOO-BIG = 1
        MOVE "E006" TO WS-FILE-CODE
        EXIT PARAGRAPH
    END-IF
    IF TRL-ACCT-HASH NOT = WS-FILE-HASH
        MOVE "E007" TO WS-FILE-CODE
    END-IF
    .

*> Two small modular sums over every byte. Only equality matters here.
FINGERPRINT-FILE.
    MOVE 1 TO WS-FP-ONE WS-FP-TWO
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > LN-N
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > 128
            MOVE FUNCTION ORD(LN-REC(WS-I)(WS-J:1)) TO WS-ORD
            COMPUTE WS-FP-ONE = WS-FP-ONE * 263 + WS-ORD
            DIVIDE WS-FP-ONE BY 1000000007 GIVING WS-FP-Q REMAINDER WS-FP-ONE
            COMPUTE WS-FP-TWO = WS-FP-TWO * 641 + WS-ORD
            DIVIDE WS-FP-TWO BY 998244353 GIVING WS-FP-Q REMAINDER WS-FP-TWO
        END-PERFORM
    END-PERFORM
    .

*> ------------------------------------------------------------- transactions

RUN-ONE-DETAIL.
    MOVE LN-REC(WS-T) TO INBOX-REC
    MOVE DTL-TXN-REF TO WS-REF
    MOVE DTL-TXN-CODE TO WS-TXN
    MOVE SPACES TO WS-CODE
    MOVE DTL-AMOUNT TO BX-MNY-V99
    MOVE BX-MNY TO WS-MNY
    MOVE DTL-DR-ACCT TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX TO WS-DR-IX
    MOVE DTL-CR-ACCT TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX TO WS-CR-IX

    PERFORM CHECK-USED-REF
    EVALUATE WS-TXN
        WHEN "XFR"  IF WS-CODE = SPACES PERFORM DO-XFR END-IF
        WHEN "HLD"  IF WS-CODE = SPACES PERFORM DO-HLD END-IF
        WHEN "CAP"  PERFORM DO-CAP
        WHEN "REL"  PERFORM DO-REL
        WHEN "CMP"  PERFORM DO-GROUP
        WHEN "SPL"  PERFORM DO-GROUP
        WHEN "ROT"  MOVE "E043" TO WS-CODE
        WHEN "APR"  PERFORM DO-OPERATOR
        WHEN "REJ"  PERFORM DO-OPERATOR
        WHEN "FRZ"  PERFORM DO-OPERATOR
        WHEN "UFR"  PERFORM DO-OPERATOR
        WHEN "OPN"  PERFORM DO-OPERATOR
        WHEN "LIM"  PERFORM DO-OPERATOR
        WHEN "CLS"  PERFORM DO-OPERATOR
        WHEN "REV"  PERFORM DO-OPERATOR
        WHEN OTHER  MOVE "E008" TO WS-CODE
    END-EVALUATE

    IF ST-PROBE NOT = SPACES
        DISPLAY "CHOICE " WS-TXN " " FUNCTION TRIM(WS-REF) " " WS-CODE
        IF WS-TXN = "CAP" AND WS-CODE = SPACES MOVE 1 TO ST-CAP END-IF
        IF WS-TXN = "XFR" AND WS-CODE = "E035" MOVE 1 TO ST-DUP END-IF
    END-IF
    IF WS-TXN NOT = "CMP" AND WS-TXN NOT = "SPL"
        IF WS-CODE NOT = SPACES
            PERFORM ADD-REJECT
            IF WS-CODE = "H001"
                ADD 1 TO TY-HELD
            ELSE
                ADD 1 TO TY-REJ
            END-IF
        ELSE
            PERFORM COUNT-POSTED
        END-IF
    END-IF
    .

*> One reference, one payment: before every other check, for the four codes that
*> make a payment. Refused, denied and expired payments leave no trace here.
CHECK-USED-REF.
    IF WS-TXN NOT = "XFR" AND WS-TXN NOT = "HLD" AND WS-TXN NOT = "CMP"
        AND WS-TXN NOT = "SPL"
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-U FROM 1 BY 1 UNTIL WS-U > UR-N
        IF UR-REF(WS-U) = WS-REF AND UR-AGENT(WS-U) = WS-AGENT
            MOVE "E035" TO WS-CODE
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    PERFORM VARYING WS-U FROM 1 BY 1 UNTIL WS-U > PD-N
        IF PD-ID(WS-U) = WS-REF AND PD-AGENT(WS-U) = WS-AGENT AND PD-ST(WS-U) = "P"
            AND PD-EXPIRY(WS-U) >= WS-BUS-DATE
            MOVE "E035" TO WS-CODE
        END-IF
    END-PERFORM
    .

NOTE-USED-REF.
    PERFORM VARYING WS-U FROM 1 BY 1 UNTIL WS-U > UR-N
        IF UR-REF(WS-U) = PL-REF AND UR-AGENT(WS-U) = PL-AGENT
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    ADD 1 TO UR-N
    MOVE PL-AGENT TO UR-AGENT(UR-N)
    MOVE PL-REF TO UR-REF(UR-N)
    MOVE WS-NIGHT TO UR-NIGHT(UR-N)
    .

DO-OPERATOR.
    IF WS-IS-OPER = 0
        MOVE "E031" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    EVALUATE WS-TXN
        WHEN "APR"  PERFORM DO-APR
        WHEN "REJ"  PERFORM DO-REJ
        WHEN "FRZ"  PERFORM DO-FRZ-UFR
        WHEN "UFR"  PERFORM DO-FRZ-UFR
        WHEN "OPN"  PERFORM DO-OPN
        WHEN "LIM"  PERFORM DO-LIM
        WHEN "CLS"  PERFORM DO-CLS
        WHEN "REV"  PERFORM DO-REV
    END-EVALUATE
    .

*> OBSERVED: the order in which one transaction's faults are tested, that a cap
*> of zero means no cap, and that the operator is bound by funds but not caps.
DO-XFR.
    IF WS-MNY = 0
        MOVE "E017" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-DR-IX = 0 OR WS-CR-IX = 0
        MOVE "E010" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF DTL-DR-ACCT = 29000000 OR DTL-CR-ACCT = 29000000
        MOVE "E013" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-DEBIT-STATUS
    IF WS-CODE = SPACES AND (AC-ST(WS-CR-IX) = "C" OR AC-ST(WS-CR-IX) = "S")
        MOVE "E012" TO WS-CODE
    END-IF
    IF WS-CODE = SPACES AND WS-IS-OPER = 0
        PERFORM CHECK-OWNER-AND-CAPS
        IF WS-CODE = SPACES AND AC-MNY-HITL(WS-DR-IX) > 0
            AND WS-MNY > AC-MNY-HITL(WS-DR-IX)
            PERFORM ADD-PENDING
        END-IF
    END-IF
    IF WS-CODE = SPACES
        PERFORM CALC-FEE
        PERFORM CHECK-FUNDS
    END-IF
    IF WS-CODE NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE "INBX" TO PL-SRC
    MOVE DTL-CR-ACCT TO PL-CR
    PERFORM POST-DETAIL-PAIR
    PERFORM POST-FEE
    .

*> The catalog gives E011 to a frozen debit account and E012 to a closed one
CHECK-DEBIT-STATUS.
    IF AC-ST(WS-DR-IX) = "F"
        MOVE "E011" TO WS-CODE
    END-IF
    IF AC-ST(WS-DR-IX) = "S" OR AC-ST(WS-DR-IX) = "C"
        MOVE "E012" TO WS-CODE
    END-IF
    .

CHECK-OWNER-AND-CAPS.
    IF AC-AGENT(WS-DR-IX) NOT = WS-AGENT
        MOVE "E013" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-MNY-TXNCAP(WS-DR-IX) > 0 AND WS-MNY > AC-MNY-TXNCAP(WS-DR-IX)
        MOVE "E014" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    *> docs/security.md gives holds over the approval limit E014, not H001
    IF WS-TXN = "HLD" AND AC-MNY-HITL(WS-DR-IX) > 0
        AND WS-MNY > AC-MNY-HITL(WS-DR-IX)
        MOVE "E014" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-USED(WS-DR-IX) TO WS-MNY-TRY
    ADD WS-MNY TO WS-MNY-TRY
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    IF AC-MNY-DAYCAP(WS-DR-IX) > 0 AND WS-MNY-TRY > AC-MNY-DAYCAP(WS-DR-IX)
        MOVE "E015" TO WS-CODE
    END-IF
    .

*> Available funds = -balance + overdraft limit, against amount plus fee.
*> The documents define this for agent accounts. OBSERVED: accounts of other
*> classes can be debited without a funds check.
CHECK-FUNDS.
    IF AC-CLASS(WS-DR-IX) NOT = 2
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-CRDT(WS-DR-IX) TO WS-MNY-AVAIL
    SUBTRACT AC-MNY(WS-DR-IX) FROM WS-MNY-AVAIL
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    MOVE WS-MNY TO WS-MNY-NEED
    ADD WS-FEE-MNY TO WS-MNY-NEED
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    IF WS-MNY-NEED > WS-MNY-AVAIL
        MOVE "E016" TO WS-CODE
    END-IF
    .

*> OBSERVED: a pending item lives three days, and room is made only when an item
*> is really added
ADD-PENDING.
    MOVE "H001" TO WS-CODE
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > PD-N
        IF PD-ID(WS-I) = WS-REF
            MOVE "E021" TO WS-CODE
        END-IF
    END-PERFORM
    *> At most 64 waiting items of one agent
    MOVE 0 TO WS-OWN-OPEN
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > PD-N
        IF PD-ST(WS-I) = "P" AND PD-AGENT(WS-I) = WS-AGENT
            ADD 1 TO WS-OWN-OPEN
        END-IF
    END-PERFORM
    IF WS-OWN-OPEN >= 64
        MOVE "E021" TO WS-CODE
    END-IF
    IF WS-CODE = "E021"
        EXIT PARAGRAPH
    END-IF
    IF PD-N >= 256
        PERFORM DROP-OLDEST-PENDING
    END-IF
    IF PD-N >= 256
        MOVE "E021" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO PD-N
    MOVE WS-REF TO PD-ID(PD-N)
    MOVE WS-AGENT TO PD-AGENT(PD-N)
    MOVE DTL-DR-ACCT TO PD-DR(PD-N)
    MOVE DTL-CR-ACCT TO PD-CR(PD-N)
    MOVE WS-MNY TO PD-MNY(PD-N)
    MOVE WS-BUS-DATE TO PD-CREATE(PD-N)
    COMPUTE WS-L = FUNCTION INTEGER-OF-DATE(WS-BUS-DATE) + 3
    MOVE FUNCTION DATE-OF-INTEGER(WS-L) TO PD-EXPIRY(PD-N)
    MOVE "P" TO PD-ST(PD-N)
    .

*> Registers keep the newest 256; the oldest item no longer open makes room
DROP-OLDEST-PENDING.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > PD-N
        IF PD-ST(WS-I) NOT = "P"
            PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J >= PD-N
                MOVE PD(WS-J + 1) TO PD(WS-J)
            END-PERFORM
            SUBTRACT 1 FROM PD-N
            MOVE "auto:PDROP" TO WS-CT-KEY
            PERFORM BUMP-COUNT
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    .

DROP-OLDEST-HOLD.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > HL-N
        IF HL-ST(WS-I) NOT = "O"
            PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J >= HL-N
                MOVE HL(WS-J + 1) TO HL(WS-J)
            END-PERFORM
            SUBTRACT 1 FROM HL-N
            MOVE "auto:HDROP" TO WS-CT-KEY
            PERFORM BUMP-COUNT
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    .

DO-HLD.
    IF WS-MNY = 0
        MOVE "E017" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF DTL-EXPIRY-DATE NOT = 0 AND FUNCTION TEST-DATE-YYYYMMDD(DTL-EXPIRY-DATE) NOT = 0
        MOVE "E008" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM FIND-HOLD
    IF WS-HX > 0
        MOVE "E021" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-DR-IX = 0 OR WS-CR-IX = 0
        MOVE "E010" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF DTL-DR-ACCT = 29000000 OR DTL-CR-ACCT = 29000000
        MOVE "E013" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    *> At most 256 open holds, and 64 of one agent. The operator has no share.
    IF WS-L >= 256 OR (WS-IS-OPER = 0 AND WS-OWN-OPEN >= 64)
        MOVE "E021" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM CHECK-DEBIT-STATUS
    IF WS-CODE = SPACES AND (AC-ST(WS-CR-IX) = "C" OR AC-ST(WS-CR-IX) = "S")
        MOVE "E012" TO WS-CODE
    END-IF
    IF WS-CODE = SPACES AND WS-IS-OPER = 0
        PERFORM CHECK-OWNER-AND-CAPS
    END-IF
    IF WS-CODE = SPACES
        PERFORM CALC-FEE
        PERFORM CHECK-FUNDS
    END-IF
    MOVE SPACES TO WS-LOCK
    IF WS-CODE = SPACES AND DTL-FEE-CODE = "HTLC"
        MOVE DTL-MEMO(1:64) TO WS-LOCK
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 64
            IF NOT ((WS-LOCK(WS-I:1) >= "0" AND WS-LOCK(WS-I:1) <= "9")
                OR (WS-LOCK(WS-I:1) >= "a" AND WS-LOCK(WS-I:1) <= "f"))
                MOVE "E042" TO WS-CODE
            END-IF
        END-PERFORM
    END-IF
    IF WS-CODE NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    IF HL-N >= 256
        PERFORM DROP-OLDEST-HOLD
    END-IF
    ADD 1 TO HL-N
    MOVE WS-REF TO HL-ID(HL-N)
    MOVE DTL-DR-ACCT TO HL-PAYER(HL-N)
    MOVE DTL-CR-ACCT TO HL-PAYEE(HL-N)
    MOVE WS-MNY TO HL-MNY(HL-N)
    MOVE WS-BUS-DATE TO HL-CREATE(HL-N)
    MOVE DTL-EXPIRY-DATE TO HL-EXPIRY(HL-N)
    MOVE "O" TO HL-ST(HL-N)
    MOVE WS-AGENT TO HL-AGENT(HL-N)
    MOVE WS-LOCK TO HL-LOCK(HL-N)
    MOVE "ESCR" TO PL-SRC
    MOVE 29000000 TO PL-CR
    PERFORM POST-DETAIL-PAIR
    PERFORM POST-FEE
    .

*> WS-HX = the hold with this ID or 0, WS-L = open holds, WS-OWN-OPEN = those of
*> this agent
FIND-HOLD.
    MOVE 0 TO WS-HX WS-L WS-OWN-OPEN
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > HL-N
        IF HL-ST(WS-I) = "O"
            ADD 1 TO WS-L
            IF HL-AGENT(WS-I) = WS-AGENT
                ADD 1 TO WS-OWN-OPEN
            END-IF
        END-IF
        IF HL-ID(WS-I) = WS-REF
            MOVE WS-I TO WS-HX
        END-IF
    END-PERFORM
    .

*> Hash-locked: anyone with the preimage. Otherwise the payer's owner or the
*> operator. OBSERVED: the record's own accounts and amount are not used.
DO-CAP.
    PERFORM FIND-HOLD
    IF WS-HX = 0
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF HL-ST(WS-HX) NOT = "O"
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    *> Skipped nights: the hold ended before this one
    IF HL-EXPIRY(WS-HX) > 0 AND HL-EXPIRY(WS-HX) < WS-BUS-DATE
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE HL-PAYER(WS-HX) TO WS-FA-ID
    PERFORM FIND-ACCT
    IF HL-LOCK(WS-HX) NOT = SPACES
        MOVE "E042" TO WS-CODE
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 4
            IF PI-HASH(WS-I) = HL-LOCK(WS-HX) AND PI-TEXT(WS-I) = DTL-MEMO
                MOVE SPACES TO WS-CODE
            END-IF
        END-PERFORM
    ELSE
        IF WS-IS-OPER = 0 AND AC-AGENT(WS-FA-IX) NOT = WS-AGENT
            MOVE "E022" TO WS-CODE
        END-IF
    END-IF
    IF WS-CODE NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE "C" TO HL-ST(WS-HX)
    MOVE HL-PAYEE(WS-HX) TO PL-CR
    PERFORM POST-HOLD-EXIT
    .

*> A payer cannot cancel a hash-locked hold. OBSERVED: not on the expiry date
*> either, because expiry runs after the inbox files.
DO-REL.
    PERFORM FIND-HOLD
    IF WS-HX = 0
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF HL-ST(WS-HX) NOT = "O"
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-IS-OPER = 0
        MOVE "E022" TO WS-CODE
        MOVE HL-PAYEE(WS-HX) TO WS-FA-ID
        PERFORM FIND-ACCT
        IF AC-AGENT(WS-FA-IX) = WS-AGENT
            MOVE SPACES TO WS-CODE
        END-IF
        MOVE HL-PAYER(WS-HX) TO WS-FA-ID
        PERFORM FIND-ACCT
        IF AC-AGENT(WS-FA-IX) = WS-AGENT AND HL-LOCK(WS-HX) = SPACES
            MOVE SPACES TO WS-CODE
        END-IF
    END-IF
    IF WS-CODE NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE "R" TO HL-ST(WS-HX)
    MOVE HL-PAYER(WS-HX) TO PL-CR
    PERFORM POST-HOLD-EXIT
    .

POST-HOLD-EXIT.
    MOVE 29000000 TO PL-DR
    MOVE HL-MNY(WS-HX) TO PL-MNY
    MOVE WS-REF TO PL-REF
    MOVE WS-TXN TO PL-CODE
    MOVE WS-AGENT TO PL-AGENT
    MOVE "ESCR" TO PL-SRC
    PERFORM POST-PAIR
    MOVE HL-PAYER(WS-HX) TO WS-FA-ID
    PERFORM FIND-ACCT
    IF HL-AGENT(WS-HX) = "OPERATOR" AND AC-AGENT(WS-FA-IX) = WS-AGENT
        MOVE SPACES TO WS-CT-KEY
        STRING "own:" WS-TXN DELIMITED BY SIZE INTO WS-CT-KEY
        PERFORM BUMP-COUNT
    END-IF
    .

*> Rechecks status and funds only. OBSERVED: no fee is charged, the item does
*> not count toward the daily cap, and the journal names the asking agent.
DO-APR.
    PERFORM FIND-PENDING
    IF WS-HX = 0
        MOVE "E030" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF PD-EXPIRY(WS-HX) < WS-BUS-DATE
        MOVE "E030" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    *> The model has no hash. The generator sends a wrong digest only as zeros
    *> or blanks, and any other must be the right one.
    IF DTL-MEMO = SPACES OR DTL-MEMO(1:64) = ALL "0"
        MOVE "E034" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE PD-DR(WS-HX) TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX TO WS-DR-IX
    MOVE PD-CR(WS-HX) TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX TO WS-CR-IX
    PERFORM CHECK-DEBIT-STATUS
    IF WS-CODE = SPACES AND (AC-ST(WS-CR-IX) = "C" OR AC-ST(WS-CR-IX) = "S")
        MOVE "E012" TO WS-CODE
    END-IF
    IF WS-CODE = SPACES
        MOVE PD-MNY(WS-HX) TO WS-MNY
        MOVE 0 TO WS-FEE-MNY
        PERFORM CHECK-FUNDS
    END-IF
    IF WS-CODE NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    MOVE "A" TO PD-ST(WS-HX)
    MOVE PD-DR(WS-HX) TO PL-DR
    MOVE PD-CR(WS-HX) TO PL-CR
    MOVE PD-MNY(WS-HX) TO PL-MNY
    MOVE WS-REF TO PL-REF
    MOVE "APR" TO PL-CODE
    MOVE PD-AGENT(WS-HX) TO PL-AGENT
    MOVE "HITL" TO PL-SRC
    PERFORM POST-PAIR
    .

DO-REJ.
    PERFORM FIND-PENDING
    IF WS-HX = 0
        MOVE "E030" TO WS-CODE
    ELSE
        MOVE "D" TO PD-ST(WS-HX)
    END-IF
    .

FIND-PENDING.
    MOVE 0 TO WS-HX
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > PD-N
        IF PD-ID(WS-I) = WS-REF AND PD-ST(WS-I) = "P"
            MOVE WS-I TO WS-HX
        END-IF
    END-PERFORM
    .

DO-FRZ-UFR.
    IF WS-DR-IX = 0
        MOVE "E010" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-ST(WS-DR-IX) = "C"
        MOVE "E012" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-TXN = "FRZ"
        MOVE "F" TO AC-ST(WS-DR-IX)
    ELSE
        MOVE "A" TO AC-ST(WS-DR-IX)
    END-IF
    .

*> OBSERVED: the memo layout (agent 12, name 24, tier 4, then overdraft, daily
*> and approval limits as three 8-digit whole-unit numbers), the amount as the
*> single-transaction cap, and every tier but RSRV being stored as OPER.
DO-OPN.
    IF DTL-DR-ACCT < 20000001 OR DTL-DR-ACCT > 21999999
        MOVE "E008" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-DR-IX > 0
        MOVE "E021" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-L
    INSPECT FUNCTION TRIM(DTL-MEMO(1:12) TRAILING) TALLYING WS-L FOR ALL SPACE ALL "/"
    IF WS-L > 0 OR DTL-MEMO(1:12) = SPACES OR DTL-MEMO(1:12) = "SYSTEM" OR DTL-MEMO(1:12) = "OPERATOR"
        OR (DTL-MEMO(41:8) NOT = SPACES AND DTL-MEMO(41:8) IS NOT NUMERIC)
        OR (DTL-MEMO(49:8) NOT = SPACES AND DTL-MEMO(49:8) IS NOT NUMERIC)
        OR (DTL-MEMO(57:8) NOT = SPACES AND DTL-MEMO(57:8) IS NOT NUMERIC)
        MOVE "E008" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO AC-N
    MOVE DTL-DR-ACCT TO AC-ID(AC-N)
    MOVE DTL-MEMO(1:12) TO AC-AGENT(AC-N)
    MOVE DTL-MEMO(13:24) TO AC-NAME(AC-N)
    MOVE 2 TO AC-CLASS(AC-N)
    MOVE "OPER" TO AC-TIER(AC-N)
    IF DTL-MEMO(37:4) = "RSRV"
        MOVE "RSRV" TO AC-TIER(AC-N)
    END-IF
    MOVE "A" TO AC-ST(AC-N)
    MOVE 0 TO AC-MNY(AC-N) AC-SEQ(AC-N) AC-POSTS(AC-N)
              AC-MNY-USED(AC-N) AC-MNY-GRP(AC-N)
    MOVE WS-MNY TO AC-MNY-TXNCAP(AC-N)
    MOVE DTL-MEMO(41:8) TO WS-LIM-UNITS
    PERFORM UNITS-TO-CENTS
    MOVE BX-MNY TO AC-MNY-CRDT(AC-N)
    MOVE DTL-MEMO(49:8) TO WS-LIM-UNITS
    PERFORM UNITS-TO-CENTS
    MOVE BX-MNY TO AC-MNY-DAYCAP(AC-N)
    MOVE DTL-MEMO(57:8) TO WS-LIM-UNITS
    PERFORM UNITS-TO-CENTS
    MOVE BX-MNY TO AC-MNY-HITL(AC-N)
    MOVE WS-BUS-DATE TO AC-OPEN(AC-N) AC-LAST(AC-N)
    SORT AC ON ASCENDING KEY AC-ID
    .

UNITS-TO-CENTS.
    MOVE 0 TO BX-MNY
    IF WS-LIM-UNITS NUMERIC
        MOVE WS-LIM-UNITS TO BX-MNY-V99
    END-IF
    .

DO-LIM.
    IF WS-DR-IX = 0
        MOVE "E010" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    EVALUATE DTL-FEE-CODE
        WHEN "TXN"   MOVE WS-MNY TO AC-MNY-TXNCAP(WS-DR-IX)
        WHEN "DAY"   MOVE WS-MNY TO AC-MNY-DAYCAP(WS-DR-IX)
        WHEN "HITL"  MOVE WS-MNY TO AC-MNY-HITL(WS-DR-IX)
        WHEN "CRDT"  MOVE WS-MNY TO AC-MNY-CRDT(WS-DR-IX)
        WHEN OTHER   MOVE "E008" TO WS-CODE
    END-EVALUATE
    .

DO-CLS.
    IF WS-DR-IX = 0
        MOVE "E010" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-AGENT(WS-DR-IX) = "SYSTEM" OR AC-MNY(WS-DR-IX) NOT = 0
        MOVE "E032" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > HL-N
        IF HL-ST(WS-I) = "O"
            AND (HL-PAYER(WS-I) = DTL-DR-ACCT OR HL-PAYEE(WS-I) = DTL-DR-ACCT)
            MOVE "E032" TO WS-CODE
        END-IF
    END-PERFORM
    IF WS-CODE = SPACES
        MOVE "C" TO AC-ST(WS-DR-IX)
    END-IF
    .

*> Offsets every leg of the reference, fees too. OBSERVED: only the journal of
*> the night before is searched, funds are not checked, and the new reference
*> is REV- plus the first eight characters, with source REVS. OBSERVED: E033 for
*> an escrow or long entry comes before E012 for a closed account.
DO-REV.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > RV-N
        IF RV-REF(WS-I) = WS-REF
            MOVE "E021" TO WS-CODE
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    MOVE 0 TO WS-LEGS
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > JP-N
        IF JP-REF(WS-I) = WS-REF
            ADD 1 TO WS-LEGS
            *> Several agents used the reference, and the generator never names one
            IF WS-LEGS = 1 MOVE JP-AGENT(WS-I) TO WS-REV-WHO END-IF
            IF JP-AGENT(WS-I) NOT = WS-REV-WHO ADD 64 TO WS-LEGS END-IF
            IF JP-ACCT(WS-I) = 29000000
                ADD 64 TO WS-LEGS
            END-IF
            MOVE JP-ACCT(WS-I) TO WS-FA-ID
            PERFORM FIND-ACCT
            IF AC-ST(WS-FA-IX) = "C" OR AC-ST(WS-FA-IX) = "S"
                OR JP-SRC(WS-I) = "CLSE"
                MOVE "E012" TO WS-CODE
            END-IF
        END-IF
    END-PERFORM
    IF WS-LEGS = 0 OR WS-LEGS > 64
        MOVE "E033" TO WS-CODE
    END-IF
    IF WS-CODE NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO RV-N
    MOVE WS-REF TO RV-REF(RV-N)
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > JP-N
        IF JP-REF(WS-I) = WS-REF
            MOVE JP-ACCT(WS-I) TO PL-ACCT
            MOVE JP-CTR(WS-I) TO PL-CTR
            MOVE JP-MNY(WS-I) TO PL-MNY
            MOVE "+" TO PL-SIGN
            IF JP-SIGN(WS-I) = "+"
                MOVE "-" TO PL-SIGN
            END-IF
            MOVE SPACES TO PL-REF
            STRING "REV-" WS-REF(1:8) DELIMITED BY SIZE INTO PL-REF
            MOVE "REV" TO PL-CODE
            MOVE "OPERATOR" TO PL-AGENT
            MOVE "REVS" TO PL-SRC
            PERFORM POST-LEG
        END-IF
    END-PERFORM
    .

*> CMP and SPL: every record of this file with the same code and reference is
*> one group. OBSERVED: the group runs where its first record stands, the
*> approval limit refuses instead of holding, and no fee is charged.
DO-GROUP.
    MOVE 0 TO WS-GRP-DR WS-GRP-MNY WS-D-LINE WS-LEGS SH-N SH-WT-SUM
    MOVE 0 TO WS-FEE-MNY WS-L
    IF WS-CODE = "E035"
        PERFORM FINISH-GROUP
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
        MOVE 0 TO AC-MNY-GRP(WS-I)
    END-PERFORM
    PERFORM VARYING WS-K FROM WS-T BY 1 UNTIL WS-K >= LN-N
        MOVE LN-REC(WS-K) TO INBOX-REC
        IF DTL-TXN-CODE = WS-TXN AND DTL-TXN-REF = WS-REF
            ADD 1 TO WS-LEGS
            MOVE DTL-AMOUNT TO BX-MNY-V99
            MOVE BX-MNY TO WS-MNY
            IF DTL-DC-FLAG = "D"
                PERFORM CHECK-GROUP-DEBIT
            ELSE
                PERFORM CHECK-GROUP-CR-LEG
            END-IF
        END-IF
    END-PERFORM
    IF WS-TXN = "CMP" AND WS-GRP-DR NOT = WS-GRP-MNY
        MOVE "E018" TO WS-CODE
    END-IF
    IF WS-TXN = "SPL" AND (SH-N = 0 OR WS-D-LINE = 0)
        MOVE "E018" TO WS-CODE
    END-IF
    IF WS-CODE = SPACES
        PERFORM CHECK-GROUP-TOTALS
    END-IF

    IF WS-CODE = SPACES AND WS-TXN = "SPL"
        MOVE WS-GRP-DR TO SH-MNY-TOTAL
        PERFORM SPLIT-SHARES
        MOVE LN-REC(WS-D-LINE) TO INBOX-REC
        MOVE SH-ACCT(1) TO DTL-CR-ACCT
        PERFORM POST-GROUP-LEG
    END-IF
    PERFORM FINISH-GROUP
    .

FINISH-GROUP.
    MOVE 0 TO WS-L
    PERFORM VARYING WS-K FROM WS-T BY 1 UNTIL WS-K >= LN-N
        MOVE LN-REC(WS-K) TO INBOX-REC
        IF DTL-TXN-CODE = WS-TXN AND DTL-TXN-REF = WS-REF
            MOVE 1 TO LN-DONE(WS-K)
            PERFORM FINISH-GROUP-RECORD
        END-IF
    END-PERFORM
    .

FINISH-GROUP-RECORD.
    IF WS-CODE NOT = SPACES
        ADD 1 TO TY-REJ
        MOVE WS-T TO WS-FILE-REC
        MOVE WS-K TO WS-T
        PERFORM ADD-REJECT
        MOVE WS-FILE-REC TO WS-T
        EXIT PARAGRAPH
    END-IF
    PERFORM COUNT-POSTED
    IF WS-TXN = "CMP"
        PERFORM POST-GROUP-LEG
        EXIT PARAGRAPH
    END-IF
    IF DTL-DC-FLAG = "C"
        ADD 1 TO WS-L
        MOVE LN-REC(WS-D-LINE) TO INBOX-REC
        MOVE DTL-DR-ACCT TO PL-CTR
        MOVE SH-ACCT(WS-L) TO PL-ACCT
        MOVE SH-MNY(WS-L) TO PL-MNY
        MOVE "-" TO PL-SIGN
        PERFORM POST-LEG
    END-IF
    .

CHECK-GROUP-DEBIT.
    IF WS-MNY = 0 OR (WS-TXN = "SPL" AND WS-D-LINE > 0)
        MOVE "E018" TO WS-CODE
    END-IF
    MOVE WS-K TO WS-D-LINE
    MOVE DTL-DR-ACCT TO WS-FA-ID
    PERFORM FIND-ACCT
    *> OBSERVED: only the account the leg posts to is tested for escrow
    IF WS-FA-IX = 0 OR WS-FA-ID = 29000000
        MOVE "E018" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-ST(WS-FA-IX) NOT = "A"
        OR (WS-IS-OPER = 0 AND AC-AGENT(WS-FA-IX) NOT = WS-AGENT)
        MOVE "E018" TO WS-CODE
    END-IF
    ADD WS-MNY TO AC-MNY-GRP(WS-FA-IX)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    ADD WS-MNY TO WS-GRP-DR
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    .

CHECK-GROUP-CR-LEG.
    IF DTL-DC-FLAG NOT = "C"
        MOVE "E018" TO WS-CODE
    END-IF
    MOVE DTL-CR-ACCT TO WS-FA-ID
    PERFORM FIND-ACCT
    *> OBSERVED: only the account the leg posts to is tested for escrow
    IF WS-FA-IX = 0 OR WS-FA-ID = 29000000
        MOVE "E018" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-ST(WS-FA-IX) = "C" OR AC-ST(WS-FA-IX) = "S"
        MOVE "E018" TO WS-CODE
    END-IF
    IF WS-TXN = "CMP"
        IF WS-MNY = 0
            MOVE "E018" TO WS-CODE
        END-IF
        ADD WS-MNY TO WS-GRP-MNY
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
        EXIT PARAGRAPH
    END-IF
    *> OBSERVED: a split recipient's weight is carried in the expiry-date field
    IF DTL-EXPIRY-DATE = 0
        MOVE "E018" TO WS-CODE
    END-IF
    ADD 1 TO SH-N
    MOVE DTL-CR-ACCT TO SH-ACCT(SH-N)
    MOVE DTL-EXPIRY-DATE TO SH-WT(SH-N)
    .

*> Caps, approval limit and funds against the group's total for each account
CHECK-GROUP-TOTALS.
    PERFORM VARYING WS-DR-IX FROM 1 BY 1 UNTIL WS-DR-IX > AC-N
        IF AC-MNY-GRP(WS-DR-IX) > 0
            MOVE AC-MNY-GRP(WS-DR-IX) TO WS-MNY
            IF WS-IS-OPER = 0
                PERFORM CHECK-OWNER-AND-CAPS
                IF AC-MNY-HITL(WS-DR-IX) > 0 AND WS-MNY > AC-MNY-HITL(WS-DR-IX)
                    MOVE "E018" TO WS-CODE
                END-IF
            END-IF
            PERFORM CHECK-FUNDS
        END-IF
    END-PERFORM
    IF WS-CODE NOT = SPACES
        MOVE "E018" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-DR-IX FROM 1 BY 1 UNTIL WS-DR-IX > AC-N
        ADD AC-MNY-GRP(WS-DR-IX) TO AC-MNY-USED(WS-DR-IX)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
    END-PERFORM
    .

*> OBSERVED: the counterparty is the record's other account, unchecked. The
*> debit of a split instead names the first recipient.
POST-GROUP-LEG.
    IF DTL-DC-FLAG = "D"
        MOVE DTL-DR-ACCT TO PL-ACCT
        MOVE DTL-CR-ACCT TO PL-CTR
        MOVE "+" TO PL-SIGN
    ELSE
        MOVE DTL-CR-ACCT TO PL-ACCT
        MOVE DTL-DR-ACCT TO PL-CTR
        MOVE "-" TO PL-SIGN
    END-IF
    MOVE DTL-AMOUNT TO BX-MNY-V99
    MOVE BX-MNY TO PL-MNY
    MOVE WS-REF TO PL-REF
    MOVE WS-TXN TO PL-CODE
    MOVE WS-AGENT TO PL-AGENT
    MOVE "INBX" TO PL-SRC
    PERFORM POST-LEG
    .

*> ------------------------------------------------------------ after inbox

*> Stipends go only to active accounts
RUN-STANDING.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > SD-N
        MOVE SD-REC(WS-K) TO STND-SCHED-REC
        MOVE STND-CR-ACCT TO WS-FA-ID
        PERFORM FIND-ACCT
        IF WS-FA-IX > 0 AND STND-RULE = "DAILY"
            IF AC-ST(WS-FA-IX) = "A"
                MOVE STND-DR-ACCT TO PL-DR
                MOVE STND-CR-ACCT TO PL-CR
                MOVE STND-AMOUNT TO BX-MNY-V99
                MOVE BX-MNY TO PL-MNY
                MOVE STND-ID TO PL-REF
                MOVE "STD" TO PL-CODE
                MOVE "SYSTEM" TO PL-AGENT
                MOVE "STND" TO PL-SRC
                PERFORM POST-PAIR
            END-IF
        END-IF
    END-PERFORM
    .

*> OBSERVED: expiry falls on the date itself, after the inbox files, and a zero
*> hold date never expires
RUN-EXPIRIES.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > HL-N
        IF HL-ST(WS-K) = "O" AND HL-EXPIRY(WS-K) > 0
            AND HL-EXPIRY(WS-K) <= WS-BUS-DATE
            MOVE "E" TO HL-ST(WS-K)
            MOVE 29000000 TO PL-DR
            MOVE HL-PAYER(WS-K) TO PL-CR
            MOVE HL-MNY(WS-K) TO PL-MNY
            MOVE HL-ID(WS-K) TO PL-REF
            MOVE "EXP" TO PL-CODE
            MOVE "SYSTEM" TO PL-AGENT
            MOVE "ESCR" TO PL-SRC
            PERFORM POST-PAIR
            MOVE "auto:EXP" TO WS-CT-KEY
            PERFORM BUMP-COUNT
        END-IF
    END-PERFORM
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > PD-N
        IF PD-ST(WS-K) = "P" AND PD-EXPIRY(WS-K) <= WS-BUS-DATE
            MOVE "E" TO PD-ST(WS-K)
            MOVE "auto:PEXP" TO WS-CT-KEY
            PERFORM BUMP-COUNT
        END-IF
    END-PERFORM
    .

*> docs/math.md section 3 with one day, on the balance after all other posting.
*> OBSERVED: one day even when nights are skipped.
RUN-INTEREST.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > AC-N
        MOVE SPACE TO WS-SIDE
        IF AC-MNY(WS-K) < 0
            MOVE "C" TO WS-SIDE
        END-IF
        IF AC-MNY(WS-K) > 0
            MOVE "D" TO WS-SIDE
        END-IF
        PERFORM VARYING WS-L FROM 1 BY 1 UNTIL WS-L > RT-N
            MOVE RT-REC(WS-L) TO RATE-SCHED-REC
            IF RATE-TIER = AC-TIER(WS-K) AND RATE-BAL-SIDE = WS-SIDE
                PERFORM ACCRUE-ONE
            END-IF
        END-PERFORM
    END-PERFORM
    .

ACCRUE-ONE.
    MOVE RATE-SCHED-REC(6:7) TO WS-RATE-U
    MOVE AC-MNY(WS-K) TO WS-MNY-N
    IF WS-MNY-N < 0
        MULTIPLY -1 BY WS-MNY-N ROUNDED MODE IS NEAREST-EVEN
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-MULTIPLY
    END-IF
    MULTIPLY WS-RATE-U BY WS-MNY-N ROUNDED MODE IS NEAREST-EVEN
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-MULTIPLY
    MOVE 365000000 TO WS-DIVISOR
    PERFORM DIVIDE-HALF-EVEN
    IF WS-MNY-Q = 0
        EXIT PARAGRAPH
    END-IF
    IF WS-SIDE = "C"
        MOVE RATE-OFFSET-ACCT TO PL-DR
        MOVE AC-ID(WS-K) TO PL-CR
    ELSE
        MOVE AC-ID(WS-K) TO PL-DR
        MOVE RATE-OFFSET-ACCT TO PL-CR
    END-IF
    MOVE WS-MNY-Q TO PL-MNY
    MOVE "INT-ACCRUAL" TO PL-REF
    MOVE "INT" TO PL-CODE
    MOVE "SYSTEM" TO PL-AGENT
    MOVE "INTR" TO PL-SRC
    PERFORM POST-PAIR
    .

*> ----------------------------------------------------------------- arithmetic

*> WS-MNY-Q = WS-MNY-N / WS-DIVISOR, ties to even, integers only
DIVIDE-HALF-EVEN.
    DIVIDE WS-MNY-N BY WS-DIVISOR GIVING WS-MNY-Q REMAINDER WS-MNY-R
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-DIVIDE
    MOVE WS-MNY-R TO WS-MNY-R2
    ADD WS-MNY-R TO WS-MNY-R2
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    COMPUTE WS-ODD ROUNDED MODE IS NEAREST-EVEN = FUNCTION MOD(WS-MNY-Q, 2)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-COMPUTE
    IF WS-MNY-R2 > WS-DIVISOR OR (WS-MNY-R2 = WS-DIVISOR AND WS-ODD = 1)
        ADD 1 TO WS-MNY-Q
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
    END-IF
    .

*> docs/math.md 4.1; operator entries carry no fee. OBSERVED: fee codes NONE and
*> HTLC waive the fee, and any other text, blank included, charges it.
CALC-FEE.
    MOVE 0 TO WS-FEE-MNY WS-FEE-IX
    IF WS-IS-OPER = 1 OR DTL-FEE-CODE = "NONE" OR DTL-FEE-CODE = "HTLC"
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > FT-N
        MOVE FT-REC(WS-I) TO FEE-SCHED-REC
        IF FEE-TXN-CODE = WS-TXN
            MOVE WS-I TO WS-FEE-IX
        END-IF
    END-PERFORM
    IF WS-FEE-IX = 0
        EXIT PARAGRAPH
    END-IF
    MOVE FT-REC(WS-FEE-IX) TO FEE-SCHED-REC
    MULTIPLY WS-MNY BY FEE-BPS-RATE GIVING WS-MNY-N ROUNDED MODE IS NEAREST-EVEN
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-MULTIPLY
    MOVE 10000 TO WS-DIVISOR
    PERFORM DIVIDE-HALF-EVEN
    MOVE FEE-FLAT-AMT TO BX-MNY-V99
    ADD BX-MNY WS-MNY-Q GIVING WS-FEE-MNY
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    MOVE FEE-MIN-AMT TO BX-MNY-V99
    IF WS-FEE-MNY < BX-MNY
        MOVE BX-MNY TO WS-FEE-MNY
    END-IF
    MOVE FEE-MAX-AMT TO BX-MNY-V99
    IF WS-FEE-MNY > BX-MNY
        MOVE BX-MNY TO WS-FEE-MNY
    END-IF
    .

*> docs/math.md 4.2: floor shares, then one cent each by largest remainder,
*> lowest account first on a tie
SPLIT-SHARES.
    MOVE 0 TO SH-WT-SUM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > SH-N
        ADD SH-WT(WS-I) TO SH-WT-SUM
    END-PERFORM
    MOVE SH-MNY-TOTAL TO SH-MNY-LEFT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > SH-N
        MULTIPLY SH-MNY-TOTAL BY SH-WT(WS-I) GIVING WS-MNY-N
            ROUNDED MODE IS NEAREST-EVEN
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-MULTIPLY
        DIVIDE WS-MNY-N BY SH-WT-SUM GIVING SH-MNY(WS-I) REMAINDER SH-REM-MNY(WS-I)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-DIVIDE
        SUBTRACT SH-MNY(WS-I) FROM SH-MNY-LEFT
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-SUBTRACT
    END-PERFORM
    PERFORM UNTIL SH-MNY-LEFT <= 0
        MOVE 1 TO SH-BEST
        PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I > SH-N
            IF SH-REM-MNY(WS-I) > SH-REM-MNY(SH-BEST)
                OR (SH-REM-MNY(WS-I) = SH-REM-MNY(SH-BEST)
                    AND SH-ACCT(WS-I) < SH-ACCT(SH-BEST))
                MOVE WS-I TO SH-BEST
            END-IF
        END-PERFORM
        ADD 1 TO SH-MNY(SH-BEST)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
        MOVE -1 TO SH-REM-MNY(SH-BEST)
        SUBTRACT 1 FROM SH-MNY-LEFT
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-SUBTRACT
    END-PERFORM
    .

*> ------------------------------------------------------------------- posting

*> The current detail's amount from its debit account to PL-CR
POST-DETAIL-PAIR.
    MOVE DTL-DR-ACCT TO PL-DR
    MOVE WS-MNY TO PL-MNY
    MOVE WS-REF TO PL-REF
    MOVE WS-TXN TO PL-CODE
    MOVE WS-AGENT TO PL-AGENT
    PERFORM POST-PAIR
    ADD WS-MNY TO AC-MNY-USED(WS-DR-IX)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    .

*> OBSERVED: the payer's fee leg names the first revenue account, and the fee
*> does not count toward the daily cap
POST-FEE.
    IF WS-FEE-MNY = 0
        EXIT PARAGRAPH
    END-IF
    MOVE FT-REC(WS-FEE-IX) TO FEE-SCHED-REC
    MOVE "FEE" TO PL-CODE PL-SRC
    MOVE DTL-DR-ACCT TO PL-ACCT
    MOVE FEE-SPLIT-ACCT(1) TO PL-CTR
    MOVE "+" TO PL-SIGN
    MOVE WS-FEE-MNY TO PL-MNY
    PERFORM POST-LEG
    MOVE FEE-SPLIT-CNT TO SH-N
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > SH-N
        MOVE FEE-SPLIT-ACCT(WS-I) TO SH-ACCT(WS-I)
        MOVE FEE-SPLIT-WT(WS-I) TO SH-WT(WS-I)
    END-PERFORM
    MOVE WS-FEE-MNY TO SH-MNY-TOTAL
    PERFORM SPLIT-SHARES
    MOVE DTL-DR-ACCT TO PL-CTR
    MOVE "-" TO PL-SIGN
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > SH-N
        MOVE SH-ACCT(WS-K) TO PL-ACCT
        MOVE SH-MNY(WS-K) TO PL-MNY
        PERFORM POST-LEG
    END-PERFORM
    .

POST-PAIR.
    MOVE PL-DR TO PL-ACCT
    MOVE PL-CR TO PL-CTR
    MOVE "+" TO PL-SIGN
    PERFORM POST-LEG
    MOVE PL-CR TO PL-ACCT
    MOVE PL-DR TO PL-CTR
    MOVE "-" TO PL-SIGN
    PERFORM POST-LEG
    .

*> A zero share writes no journal line
POST-LEG.
    IF PL-MNY = 0
        EXIT PARAGRAPH
    END-IF
    MOVE PL-ACCT TO WS-FA-ID
    PERFORM FIND-ACCT
    IF PL-SIGN = "+"
        ADD PL-MNY TO AC-MNY(WS-FA-IX)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
    ELSE
        SUBTRACT PL-MNY FROM AC-MNY(WS-FA-IX)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-SUBTRACT
    END-IF
    ADD 1 TO AC-POSTS(WS-FA-IX)
    MOVE WS-BUS-DATE TO AC-LAST(WS-FA-IX)
    ADD 1 TO JN-N
    MOVE PL-ACCT TO JN-ACCT(JN-N)
    MOVE PL-REF TO JN-REF(JN-N)
    MOVE PL-CODE TO JN-CODE(JN-N)
    MOVE PL-AGENT TO JN-AGENT(JN-N)
    MOVE PL-CTR TO JN-CTR(JN-N)
    MOVE PL-SIGN TO JN-SIGN(JN-N)
    MOVE PL-MNY TO JN-MNY(JN-N)
    MOVE PL-SRC TO JN-SRC(JN-N)
    IF PL-CODE = "XFR" OR PL-CODE = "HLD" OR PL-CODE = "CMP" OR PL-CODE = "SPL"
        OR PL-CODE = "APR"
        PERFORM NOTE-USED-REF
    END-IF
    .

FIND-ACCT.
    MOVE 0 TO WS-FA-IX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > AC-N
        IF AC-ID(WS-J) = WS-FA-ID
            MOVE WS-J TO WS-FA-IX
            EXIT PERFORM
        END-IF
    END-PERFORM
    .

ADD-REJECT.
    ADD 1 TO RN-N
    MOVE WS-AGENT TO RN-AGENT(RN-N)
    MOVE WS-T TO RN-REC(RN-N)
    MOVE WS-REF TO RN-REF(RN-N)
    MOVE WS-CODE TO RN-CODE(RN-N)
    MOVE SPACES TO WS-CT-KEY
    STRING "rej:" WS-CODE DELIMITED BY SIZE INTO WS-CT-KEY
    PERFORM BUMP-COUNT
    .

COUNT-POSTED.
    ADD 1 TO TY-POST
    MOVE SPACES TO WS-CT-KEY
    STRING "ok:" WS-TXN DELIMITED BY SIZE INTO WS-CT-KEY
    PERFORM BUMP-COUNT
    .

BUMP-COUNT.
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > CT-N
        IF CT-KEY(WS-J) = WS-CT-KEY
            ADD 1 TO CT-CNT(WS-J)
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    ADD 1 TO CT-N
    MOVE WS-CT-KEY TO CT-KEY(CT-N)
    MOVE 1 TO CT-CNT(CT-N)
    .

*> ---------------------------------------------------------------- comparison

COMPARE-MASTER.
    MOVE SPACES TO WS-MAST-PATH
    STRING "master/master.g" WS-NIGHT DELIMITED BY SIZE INTO WS-MAST-PATH
    OPEN INPUT MASTER-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "generation" TO DF-WHAT
        MOVE WS-MAST-PATH TO DF-EXP
        MOVE "no such file (close aborted?)" TO DF-ACT
        PERFORM REPORT-DIFF
        DISPLAY "SIM-MODEL FAIL seed=" WS-SEED " night=" WS-NIGHT " no generation"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE 0 TO WS-EOF WS-K
    PERFORM UNTIL WS-EOF = 1
        READ MASTER-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-K
                PERFORM COMPARE-ONE-ACCT
        END-READ
    END-PERFORM
    CLOSE MASTER-FILE
    IF WS-K NOT = AC-N
        MOVE "account count" TO DF-WHAT
        MOVE AC-N TO WS-NUM-DISP
        MOVE WS-NUM-DISP TO DF-EXP
        MOVE WS-K TO WS-NUM-DISP
        MOVE WS-NUM-DISP TO DF-ACT
        PERFORM REPORT-DIFF
    END-IF
    .

COMPARE-ONE-ACCT.
    IF WS-K > AC-N
        EXIT PARAGRAPH
    END-IF
    IF MAST-ACCT-ID NOT = AC-ID(WS-K)
        MOVE "account order" TO DF-WHAT
        MOVE AC-ID(WS-K) TO DF-EXP
        MOVE MAST-ACCT-ID TO DF-ACT
        PERFORM REPORT-DIFF
        EXIT PARAGRAPH
    END-IF

    IF AC-MNY(WS-K) = 0
        MOVE 0 TO AC-MNY(WS-K)
    END-IF
    MOVE AC-MNY(WS-K) TO BX-MNY
    IF FD-RAW-BALANCE NOT = WS-BOX-RAW
        MOVE SPACES TO DF-WHAT
        STRING "balance " AC-ID(WS-K) DELIMITED BY SIZE INTO DF-WHAT
        MOVE BX-MNY-V99 TO WS-EDIT-MNY
        MOVE WS-EDIT-MNY TO DF-EXP
        IF MAST-BALANCE NOT NUMERIC
            MOVE "not a packed number" TO DF-ACT
        ELSE
            MOVE MAST-BALANCE TO WS-EDIT-MNY
            MOVE WS-EDIT-MNY TO DF-ACT
            IF MAST-BALANCE = BX-MNY-V99
                MOVE "same value, different sign or byte (negative zero?)" TO DF-ACT
            END-IF
        END-IF
        PERFORM REPORT-DIFF
    END-IF

    MOVE "overdraft limit" TO DF-WHAT
    MOVE AC-MNY-CRDT(WS-K) TO BX-MNY
    IF MAST-CREDIT-LIMIT NOT = BX-MNY-V99
        MOVE MAST-CREDIT-LIMIT TO WS-EDIT-MNY
        PERFORM REPORT-CAP-DIFF
    END-IF
    MOVE "daily limit" TO DF-WHAT
    MOVE AC-MNY-DAYCAP(WS-K) TO BX-MNY
    IF MAST-DAILY-LIMIT NOT = BX-MNY-V99
        MOVE MAST-DAILY-LIMIT TO WS-EDIT-MNY
        PERFORM REPORT-CAP-DIFF
    END-IF
    MOVE "transaction limit" TO DF-WHAT
    MOVE AC-MNY-TXNCAP(WS-K) TO BX-MNY
    IF MAST-TXN-LIMIT NOT = BX-MNY-V99
        MOVE MAST-TXN-LIMIT TO WS-EDIT-MNY
        PERFORM REPORT-CAP-DIFF
    END-IF
    MOVE "approval limit" TO DF-WHAT
    MOVE AC-MNY-HITL(WS-K) TO BX-MNY
    IF MAST-HITL-LIMIT NOT = BX-MNY-V99
        MOVE MAST-HITL-LIMIT TO WS-EDIT-MNY
        PERFORM REPORT-CAP-DIFF
    END-IF

    MOVE SPACES TO DF-EXP DF-ACT
    STRING AC-AGENT(WS-K) "|" AC-NAME(WS-K) "|" AC-CLASS(WS-K) "|" AC-TIER(WS-K)
           "|" AC-ST(WS-K) "|" AC-SEQ(WS-K) "|" AC-OPEN(WS-K) "|" AC-LAST(WS-K)
           "|" AC-POSTS(WS-K)
        DELIMITED BY SIZE INTO DF-EXP
    END-STRING
    MOVE MAST-LAST-SEQ TO WS-HDR-SEQ
    MOVE MAST-POST-COUNT TO ST-SEED
    STRING MAST-AGENT-ID "|" MAST-ACCT-NAME "|" MAST-CLASS "|" MAST-TIER
           "|" MAST-STATUS "|" WS-HDR-SEQ "|" MAST-OPEN-DATE "|" MAST-LAST-POST-DATE
           "|" ST-SEED
        DELIMITED BY SIZE INTO DF-ACT
    END-STRING
    IF DF-EXP NOT = DF-ACT
        MOVE SPACES TO DF-WHAT
        STRING "account " AC-ID(WS-K)
               " agent|name|class|tier|status|seq|opened|posted|lines"
            DELIMITED BY SIZE INTO DF-WHAT
        END-STRING
        PERFORM REPORT-DIFF
    END-IF
    .

REPORT-CAP-DIFF.
    MOVE WS-EDIT-MNY TO DF-ACT
    MOVE BX-MNY-V99 TO WS-EDIT-MNY
    MOVE WS-EDIT-MNY TO DF-EXP
    MOVE AC-ID(WS-K) TO DF-WHAT(20:8)
    PERFORM REPORT-DIFF
    .

COMPARE-HOLDS.
    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/holds.g" WS-NIGHT DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    MOVE 0 TO WS-K
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            ADD 1 TO WS-K
            MOVE FD-TEXT-REC TO HOLD-REC
            MOVE HOLD-REC(1:72) TO DF-ACT
            IF ST-PROBE(1:2) = "H-" AND HOLD-ID = "STORY-H"
                MOVE DF-ACT TO ST-HOLD-RAW
            END-IF
            MOVE SPACES TO DF-EXP
            IF WS-K <= HL-N
                STRING HL-ID(WS-K) HL-PAYER(WS-K) HL-PAYEE(WS-K) HL-MNY(WS-K)
                       HL-CREATE(WS-K) HL-EXPIRY(WS-K) HL-ST(WS-K) HL-AGENT(WS-K)
                    DELIMITED BY SIZE INTO DF-EXP
                END-STRING
            END-IF
            IF DF-EXP NOT = DF-ACT
                MOVE "hold id/payer/payee/cents/opened/expiry/status/agent" TO DF-WHAT
                PERFORM REPORT-DIFF
            END-IF
        END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM WS-K BY 1 UNTIL WS-J >= HL-N
        MOVE "missing hold" TO DF-WHAT
        MOVE HL(WS-J + 1) TO DF-EXP
        MOVE "(none)" TO DF-ACT
        PERFORM REPORT-DIFF
    END-PERFORM
    .

COMPARE-PENDING.
    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/pending.g" WS-NIGHT DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    MOVE 0 TO WS-K
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            ADD 1 TO WS-K
            MOVE FD-TEXT-REC TO PEND-REC
            MOVE PEND-REC(1:72) TO DF-ACT
            MOVE SPACES TO DF-EXP
            IF WS-K <= PD-N
                MOVE PD(WS-K) TO DF-EXP
            END-IF
            IF DF-EXP NOT = DF-ACT
                MOVE "pending id/agent/dr/cr/cents/opened/expiry/status" TO DF-WHAT
                PERFORM REPORT-DIFF
            END-IF
        END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM WS-K BY 1 UNTIL WS-J >= PD-N
        MOVE "missing pending item" TO DF-WHAT
        MOVE PD(WS-J + 1) TO DF-EXP
        MOVE "(none)" TO DF-ACT
        PERFORM REPORT-DIFF
    END-PERFORM
    .

*> Rejects and journal legs are compared as sorted lists; an entry on one side
*> only is one difference
COMPARE-REJECTS.
    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/rejects.g" WS-NIGHT DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            MOVE FD-TEXT-REC TO REJ-REC
            ADD 1 TO RA-N
            MOVE REJ-AGENT-ID TO RA-AGENT(RA-N)
            MOVE REJ-REC-NUM TO RA-REC(RA-N)
            MOVE REJ-TXN-REF TO RA-REF(RA-N)
            MOVE REJ-CODE TO RA-CODE(RA-N)
            IF REJ-GEN NOT = WS-NIGHT OR REJ-BUS-DATE NOT = WS-BUS-DATE
                MOVE "reject generation and date" TO DF-WHAT
                STRING WS-NIGHT WS-BUS-DATE DELIMITED BY SIZE INTO DF-EXP
                MOVE REJ-REC(1:12) TO DF-ACT
                PERFORM REPORT-DIFF
            END-IF
        END-IF
    END-PERFORM
    IF RN-N > 1
        SORT RN ON ASCENDING KEY RN-KEY
    END-IF
    IF RA-N > 1
        SORT RA ON ASCENDING KEY RA-KEY
    END-IF
    MOVE "reject agent/record/ref/code" TO DF-WHAT
    MOVE 1 TO WS-I WS-J
    PERFORM UNTIL WS-I > RN-N AND WS-J > RA-N
        MOVE HIGH-VALUES TO DF-EXP DF-ACT
        IF WS-I <= RN-N
            MOVE RN-KEY(WS-I) TO DF-EXP
        END-IF
        IF WS-J <= RA-N
            MOVE RA-KEY(WS-J) TO DF-ACT
        END-IF
        PERFORM MERGE-STEP
    END-PERFORM
    .

COMPARE-JOURNAL.
    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/journal.g" WS-NIGHT DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    MOVE SPACES TO WS-LINE
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            MOVE FD-TEXT-REC TO JRN-REC
            PERFORM LOAD-ACTUAL-LEG
        END-IF
    END-PERFORM
    IF JN-N > 1
        SORT JN ON ASCENDING KEY JN-KEY
    END-IF
    IF JA-N > 1
        SORT JA ON ASCENDING KEY JA-KEY
    END-IF
    MOVE "journal acct/ref/code/agent/counter/sign/cents/source" TO DF-WHAT
    MOVE 1 TO WS-I WS-J
    PERFORM UNTIL WS-I > JN-N AND WS-J > JA-N
        MOVE HIGH-VALUES TO DF-EXP DF-ACT
        IF WS-I <= JN-N
            MOVE JN-KEY(WS-I) TO DF-EXP
        END-IF
        IF WS-J <= JA-N
            MOVE JA-KEY(WS-J) TO DF-ACT
        END-IF
        PERFORM MERGE-STEP
    END-PERFORM
    .

*> The counts of the close itself: read = posted + held + rejected + skipped.
*> OBSERVED: a file that is absent counts as missing.
COMPARE-SUMMARY.
    MOVE JN-N TO TY-LEGS
    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/summary.g" WS-NIGHT DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM READ-TEXT
    MOVE FD-TEXT-REC TO SUMMARY-REC
    MOVE WS-TALLY TO DF-EXP
    MOVE SPACES TO DF-ACT
    STRING SUM-FILES-FOUND SUM-FILES-MISSING SUM-FILES-SKIPPED SUM-FILES-REJECTED
           SUM-RECS-READ SUM-RECS-POSTED SUM-RECS-HELD SUM-RECS-REJECTED
           SUM-RECS-SKIPPED SUM-JRN-LEGS
        DELIMITED BY SIZE INTO DF-ACT
    END-STRING
    IF DF-EXP NOT = DF-ACT
        MOVE "files found/missing/skipped/rejected, read/post/held/rej/skip, legs"
            TO DF-WHAT
        PERFORM REPORT-DIFF
    END-IF
    IF WS-EOF = 0
        CLOSE TEXT-FILE
    END-IF
    .

*> Also proves the documented file order (account, entry) and that each entry
*> number is used once
LOAD-ACTUAL-LEG.
    ADD 1 TO JA-N
    MOVE JRN-ACCT-ID TO JA-ACCT(JA-N)
    MOVE JRN-TXN-REF TO JA-REF(JA-N)
    MOVE JRN-TXN-CODE TO JA-CODE(JA-N)
    MOVE JRN-AGENT-ID TO JA-AGENT(JA-N)
    MOVE JRN-COUNTER-ACCT TO JA-CTR(JA-N)
    MOVE JRN-SIGN TO JA-SIGN(JA-N)
    MOVE JRN-AMOUNT TO BX-MNY-V99
    MOVE BX-MNY TO JA-MNY(JA-N)
    MOVE JRN-SOURCE TO JA-SRC(JA-N)
    MOVE SPACES TO DF-EXP
    STRING JRN-ACCT-ID JRN-ENTRY-SEQ DELIMITED BY SIZE INTO DF-EXP
    IF JRN-GEN NOT = WS-NIGHT OR JRN-BUS-DATE NOT = WS-BUS-DATE
        OR DF-EXP(1:14) <= WS-LINE(1:14)
        OR JRN-ENTRY-SEQ = 0 OR JRN-ENTRY-SEQ > 9999
        MOVE "journal generation, date or order" TO DF-WHAT
        MOVE JRN-REC(1:100) TO DF-ACT
        MOVE WS-LINE(1:14) TO DF-EXP
        PERFORM REPORT-DIFF
        EXIT PARAGRAPH
    END-IF
    MOVE DF-EXP(1:14) TO WS-LINE(1:14)
    IF WS-SEQ-SEEN(JRN-ENTRY-SEQ:1) = "Y"
        MOVE "journal entry number used twice" TO DF-WHAT
        MOVE "unique" TO DF-EXP
        MOVE JRN-REC(1:100) TO DF-ACT
        PERFORM REPORT-DIFF
    END-IF
    MOVE "Y" TO WS-SEQ-SEEN(JRN-ENTRY-SEQ:1)
    .

MERGE-STEP.
    IF DF-EXP = DF-ACT
        ADD 1 TO WS-I
        ADD 1 TO WS-J
        EXIT PARAGRAPH
    END-IF
    IF DF-EXP < DF-ACT
        ADD 1 TO WS-I
        MOVE "(none)" TO DF-ACT
    ELSE
        ADD 1 TO WS-J
        MOVE "(none)" TO DF-EXP
    END-IF
    PERFORM REPORT-DIFF
    .

REPORT-DIFF.
    ADD 1 TO WS-DIFFS
    IF WS-DIFFS > 40
        EXIT PARAGRAPH
    END-IF
    DISPLAY "DIFF seed=" WS-SEED " night=" WS-NIGHT " " FUNCTION TRIM(DF-WHAT)
            " expected=[" FUNCTION TRIM(DF-EXP) "] actual=["
            FUNCTION TRIM(DF-ACT) "]"
    .

*> Numbers are details for ok: and rej: keys, files for file-level codes
PRINT-PASS.
    IF CT-N > 1
        SORT CT ON ASCENDING KEY CT-KEY
    END-IF
    MOVE SPACES TO WS-LINE
    MOVE 1 TO WS-PTR
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > CT-N
        MOVE CT-CNT(WS-I) TO WS-NUM-DISP
        STRING " " FUNCTION TRIM(CT-KEY(WS-I)) "=" FUNCTION TRIM(WS-NUM-DISP)
            DELIMITED BY SIZE INTO WS-LINE WITH POINTER WS-PTR
        END-STRING
    END-PERFORM
    MOVE JN-N TO WS-NUM-DISP
    DISPLAY "SIM-MODEL PASS seed=" WS-SEED " night=" WS-NIGHT
            " legs=" FUNCTION TRIM(WS-NUM-DISP) FUNCTION TRIM(WS-LINE TRAILING)
    .

*> The ordinary comparisons have already proved the hold projection and
*> both sorted lists equal. Change one expected field, keeping its original
*> partner across the edit. A second sort could split one edit into two
*> missing rows. No target means the choice was removed from this candidate.
PROBE-ONE-FIELD.
    MOVE SPACES TO DF-EXP DF-ACT
    MOVE 20000001 TO ST-ACCT
    EVALUATE ST-PROBE(1:2)
        WHEN "H-"
            IF ST-CAP = 1 PERFORM PROBE-HOLD END-IF
        WHEN "R-"
            IF ST-DUP = 1 PERFORM PROBE-REJECTION END-IF
        WHEN "J-"
            PERFORM PROBE-JOURNAL
    END-EVALUATE
    IF DF-EXP = SPACES AND DF-ACT = SPACES EXIT PARAGRAPH END-IF
    IF DF-EXP = DF-ACT OR DF-EXP = SPACES OR DF-ACT = SPACES
        DISPLAY "SIM-MODEL ERROR: ineffective field probe" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE SPACES TO DF-WHAT
    STRING FUNCTION TRIM(ST-PROBE) " " ST-ACCT
        DELIMITED BY SIZE INTO DF-WHAT
    END-STRING
    DISPLAY "TEST-ONLY field probe " FUNCTION TRIM(ST-PROBE)
    PERFORM REPORT-DIFF
    .

PROBE-HOLD.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > HL-N
        IF HL-ID(WS-I) = "STORY-H" AND HL-ST(WS-I) = "C"
            MOVE ST-HOLD-RAW TO DF-ACT
            EVALUATE ST-PROBE
                WHEN "H-REF"     MOVE "STORY-P" TO HL-ID(WS-I)
                WHEN "H-PAYER"   MOVE HL-PAYEE(WS-I) TO HL-PAYER(WS-I)
                WHEN "H-PAYEE"   MOVE HL-PAYER(WS-I) TO HL-PAYEE(WS-I)
                WHEN "H-CENTS"   MOVE 0 TO HL-MNY(WS-I)
                WHEN "H-CREATED" MOVE WS-BUS-DATE TO HL-CREATE(WS-I)
                WHEN "H-EXPIRY"  MOVE HL-CREATE(WS-I) TO HL-EXPIRY(WS-I)
                WHEN "H-STATUS"  MOVE "O" TO HL-ST(WS-I)
                WHEN "H-OWNER"   MOVE "CODER" TO HL-AGENT(WS-I)
            END-EVALUATE
            MOVE HL(WS-I)(1:72) TO DF-EXP
            EXIT PERFORM
        END-IF
    END-PERFORM
    .

PROBE-REJECTION.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > RN-N
        IF RN-REF(WS-I) = "STORY-P" AND RN-CODE(WS-I) = "E035"
            MOVE RA-KEY(WS-I) TO DF-ACT
            EVALUATE ST-PROBE
                WHEN "R-AGENT" MOVE "OPERATOR" TO RN-AGENT(WS-I)
                WHEN "R-ROW"   MOVE 1 TO RN-REC(WS-I)
                WHEN "R-REF"   MOVE "STORY-H" TO RN-REF(WS-I)
                WHEN "R-CODE"  MOVE "E003" TO RN-CODE(WS-I)
            END-EVALUATE
            MOVE RN-KEY(WS-I) TO DF-EXP
            EXIT PERFORM
        END-IF
    END-PERFORM
    .

PROBE-JOURNAL.
    MOVE "STORY-H" TO ST-REF
    MOVE 20000002 TO ST-ACCT
    IF ST-PROBE = "J-AGENT" OR "J-COUNTER" OR "J-SIGN" OR "J-SOURCE"
        *> An unlinked transfer, slot 11. Its reference is stable even
        *> when every other transfer disappears.
        MOVE SPACES TO ST-REF
        STRING "X" WS-NIGHT(3:2) "0012" DELIMITED BY SIZE INTO ST-REF
        MOVE 20000004 TO ST-ACCT
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > JN-N
        IF JN-ACCT(WS-I) = ST-ACCT AND JN-REF(WS-I) = ST-REF
            MOVE JA-KEY(WS-I) TO DF-ACT
            EVALUATE ST-PROBE
                WHEN "J-ACCT"    MOVE JN-CTR(WS-I) TO JN-ACCT(WS-I)
                WHEN "J-REF"     MOVE "STORY-P" TO JN-REF(WS-I)
                WHEN "J-CODE"    MOVE "REL" TO JN-CODE(WS-I)
                WHEN "J-CENTS"   MOVE 0 TO JN-MNY(WS-I)
                WHEN "J-AGENT"   MOVE "DESIGNER" TO JN-AGENT(WS-I)
                WHEN "J-COUNTER" MOVE ST-ACCT TO JN-CTR(WS-I)
                WHEN "J-SIGN"    MOVE "+" TO JN-SIGN(WS-I)
                WHEN "J-SOURCE"  MOVE "ESCR" TO JN-SRC(WS-I)
            END-EVALUATE
            MOVE JN-KEY(WS-I) TO DF-EXP
            EXIT PERFORM
        END-IF
    END-PERFORM
    .
