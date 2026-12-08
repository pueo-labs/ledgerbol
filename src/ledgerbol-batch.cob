>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-BATCH.
*> Nightly double-entry batch engine for ledgerbol.
*> - Verifies opening master SHA-256 against master/control.dat
*> - Ingests registered agent inboxes (H/D/T + control totals + idempotency)
*> - Enforces per-account guardrails, freezes, HITL suspense, atomic CMP,
*>   double-entry escrow holds (HLD/CAP/REL/expiry), standing orders,
*>   tiered interest (MATH-INTEREST) and split fees (MATH-FEE + MATH-SPLIT)
*> - Sorts journal legs via COBOL SORT and performs old-master/new-master merge
*> - Proves all 7 invariants before sealing with SHA-256 and committing
*> - Supports DRY-RUN mode and generates per-agent settlement advice files

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OLD-MASTER-FILE ASSIGN TO WS-OLD-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-MASTER-FILE ASSIGN TO WS-NEW-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OLD-HOLD-FILE ASSIGN TO WS-OLD-HOLD-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-HOLD-FILE ASSIGN TO WS-NEW-HOLD-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OLD-PEND-FILE ASSIGN TO WS-OLD-PEND-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT PREV-JRN-FILE ASSIGN TO WS-PREV-JRN-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-PEND-FILE ASSIGN TO WS-NEW-PEND-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT INBOX-FILE ASSIGN TO WS-INBOX-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-INB-STAT.
    SELECT RATE-FILE ASSIGN TO "schedules/rates.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT FEE-FILE ASSIGN TO "schedules/fees.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT STND-FILE ASSIGN TO "schedules/standing.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT JRN-UNSORTED-FILE ASSIGN TO WS-JRN-UNSORT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT JRN-SORTED-FILE ASSIGN TO WS-NEW-JRN-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SORT-WORK-FILE ASSIGN TO "master/sort.wrk".
    SELECT REJ-FILE ASSIGN TO WS-NEW-REJ-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO WS-NEW-SUM-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT ADV-FILE ASSIGN TO WS-ADV-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  OLD-MASTER-FILE.
COPY "mast-rec.cpy" REPLACING LEADING ==MAST-== BY ==OM-==.

FD  NEW-MASTER-FILE.
COPY "mast-rec.cpy" REPLACING LEADING ==MAST-== BY ==NM-==.

FD  OLD-HOLD-FILE.
01  FD-OLD-HOLD-REC           PIC X(128).

FD  NEW-HOLD-FILE.
01  FD-NEW-HOLD-REC           PIC X(128).

FD  OLD-PEND-FILE.
01  FD-OLD-PEND-REC           PIC X(128).

FD  PREV-JRN-FILE.
01  FD-PREV-JRN-REC           PIC X(160).

FD  NEW-PEND-FILE.
01  FD-NEW-PEND-REC           PIC X(128).

FD  INBOX-FILE.
01  FD-INBOX-REC              PIC X(128).

FD  RATE-FILE.
01  FD-RATE-REC               PIC X(64).

FD  FEE-FILE.
01  FD-FEE-REC                PIC X(96).

FD  STND-FILE.
01  FD-STND-REC               PIC X(128).

FD  JRN-UNSORTED-FILE.
01  FD-JRN-UNSORT-REC         PIC X(160).

FD  JRN-SORTED-FILE.
01  FD-JRN-SORT-REC           PIC X(160).

SD  SORT-WORK-FILE.
01  SW-REC.
    05 SW-GEN                 PIC 9(4).
    05 SW-BUS-DATE            PIC 9(8).
    05 SW-ENTRY-SEQ           PIC 9(6).
    05 SW-TXN-REF             PIC X(12).
    05 SW-TXN-CODE            PIC X(3).
    05 SW-AGENT-ID            PIC X(12).
    05 SW-ACCT-ID             PIC 9(8).
    05 SW-COUNTER-ACCT        PIC 9(8).
    05 SW-SIGN                PIC X(1).
    05 SW-AMOUNT              PIC 9(13)V99.
    05 SW-SOURCE              PIC X(4).
    05 SW-MEMO                PIC X(79).

FD  REJ-FILE.
01  FD-REJ-REC                PIC X(160).

FD  SUM-FILE.
COPY "summary-rec.cpy".

FD  ADV-FILE.
01  FD-ADV-REC                PIC X(132).

WORKING-STORAGE SECTION.
COPY "inbox-rec.cpy".
COPY "jrn-rec.cpy".
COPY "hold-rec.cpy".
COPY "pend-rec.cpy".
COPY "rej-rec.cpy".
COPY "sched-rec.cpy".

01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-INB-STAT               PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-ABORT-FLAG             PIC 9 VALUE 0.

*> Command line and generation paths
01  WS-CMD-LINE               PIC X(128) VALUE SPACES.
01  WS-TOK1                   PIC X(32) VALUE SPACES.
01  WS-TOK2                   PIC X(32) VALUE SPACES.
01  WS-DRY-RUN                PIC X(1) VALUE "N".
01  WS-PREV-GEN               PIC 9(4) VALUE 0.
01  WS-NEXT-GEN               PIC 9(4) VALUE 0.
01  WS-PREV-GEN-STR           PIC 9(4) VALUE 0.
01  WS-NEXT-GEN-STR           PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-DATE-INT               PIC 9(9) COMP-5 VALUE 0.
01  WS-EXP-DATE-CALC          PIC 9(8) VALUE 0.

01  WS-OLD-MAST-PATH          PIC X(64) VALUE SPACES.
01  WS-NEW-MAST-PATH          PIC X(64) VALUE SPACES.
01  WS-OLD-HOLD-PATH          PIC X(64) VALUE SPACES.
01  WS-NEW-HOLD-PATH          PIC X(64) VALUE SPACES.
01  WS-OLD-PEND-PATH          PIC X(64) VALUE SPACES.
01  WS-PREV-JRN-PATH          PIC X(64) VALUE SPACES.
01  WS-NEW-PEND-PATH          PIC X(64) VALUE SPACES.
01  WS-JRN-UNSORT-PATH        PIC X(64) VALUE "master/jrn-unsorted.tmp".
01  WS-NEW-JRN-PATH           PIC X(64) VALUE SPACES.
01  WS-NEW-REJ-PATH           PIC X(64) VALUE SPACES.
01  WS-NEW-SUM-PATH           PIC X(64) VALUE SPACES.
01  WS-INBOX-PATH             PIC X(64) VALUE SPACES.
01  WS-ADV-PATH               PIC X(80) VALUE SPACES.

01  WS-PREV-MAST-HASH         PIC X(64) VALUE SPACES.
01  WS-PREV-CHAIN-HASH        PIC X(64) VALUE SPACES.
01  WS-CHECK-MAST-HASH        PIC X(64) VALUE SPACES.
01  WS-NEW-MAST-HASH          PIC X(64) VALUE SPACES.
01  WS-NEW-JRN-HASH           PIC X(64) VALUE SPACES.
01  WS-NEW-CHAIN-HASH         PIC X(64) VALUE SPACES.
01  WS-SHA-MODE               PIC X(1) VALUE "F".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-ERR                PIC 9 VALUE 0.

*> In-memory account table (sorted ascending by ACCT-ID)
01  WS-ACCT-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-ACCT-TBL.
    05 WS-ACCT-ITEM OCCURS 256 TIMES.
       10 WA-ACCT-ID          PIC 9(8).
       10 WA-AGENT-ID         PIC X(12).
       10 WA-ACCT-NAME        PIC X(24).
       10 WA-CLASS            PIC 9(1).
       10 WA-TIER             PIC X(4).
       10 WA-STATUS           PIC X(1).
       10 WA-MNY-OPEN-BAL     PIC S9(13)V99 COMP-3.
       10 WA-MNY-WORK-BAL     PIC S9(13)V99 COMP-3.
       10 WA-MNY-CLOSE-BAL    PIC S9(13)V99 COMP-3.
       10 WA-MNY-CREDIT-LIMIT PIC S9(13)V99 COMP-3.
       10 WA-MNY-DAILY-LIMIT  PIC S9(13)V99 COMP-3.
       10 WA-MNY-TXN-LIMIT    PIC S9(13)V99 COMP-3.
       10 WA-MNY-HITL-LIMIT   PIC S9(13)V99 COMP-3.
       10 WA-MNY-DAILY-DEBIT  PIC S9(13)V99 COMP-3.
       10 WA-MNY-POST-NET     PIC S9(13)V99 COMP-3.
       10 WA-LAST-SEQ         PIC 9(6) COMP-3.
       10 WA-NEW-SEQ          PIC 9(6) COMP-3.
       10 WA-OPEN-DATE        PIC 9(8).
       10 WA-LAST-POST-DATE   PIC 9(8).
       10 WA-POST-COUNT       PIC 9(9) COMP-3.

*> Registered agent list (distinct non-SYSTEM + OPERATOR)
01  WS-AGENT-CNT              PIC 9(3) COMP-5 VALUE 0.
01  WS-AGENT-TBL.
    05 WS-AGENT-ITEM OCCURS 64 TIMES.
       10 WAGT-ID             PIC X(12).
       10 WAGT-PRIM-IDX       PIC 9(4) COMP-5.

*> Hold register table
01  WS-HOLD-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-HOLD-TBL.
    05 WS-HOLD-ITEM OCCURS 256 TIMES.
       10 WH-ID               PIC X(12).
       10 WH-PAYER-ACCT       PIC 9(8).
       10 WH-PAYEE-ACCT       PIC 9(8).
       10 WH-MNY-AMT          PIC S9(13)V99 COMP-3.
       10 WH-CREATE-DATE      PIC 9(8).
       10 WH-EXPIRY-DATE      PIC 9(8).
       10 WH-STATUS           PIC X(1).
       10 WH-AGENT-ID         PIC X(12).
       10 WH-MEMO             PIC X(56).

*> HITL Pending approval table
01  WS-PEND-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-PEND-TBL.
    05 WS-PEND-ITEM OCCURS 256 TIMES.
       10 WP-ID               PIC X(12).
       10 WP-AGENT-ID         PIC X(12).
       10 WP-DR-ACCT          PIC 9(8).
       10 WP-CR-ACCT          PIC 9(8).
       10 WP-MNY-AMT          PIC S9(13)V99 COMP-3.
       10 WP-CREATE-DATE      PIC 9(8).
       10 WP-EXPIRY-DATE      PIC 9(8).
       10 WP-STATUS           PIC X(1).
       10 WP-MEMO             PIC X(56).

*> Schedules tables
01  WS-RATE-CNT               PIC 9(3) COMP-5 VALUE 0.
01  WS-RATE-TBL.
    05 WS-RATE-ITEM OCCURS 32 TIMES.
       10 WR-TIER             PIC X(4).
       10 WR-BAL-SIDE         PIC X(1).
       10 WR-ANNUAL           PIC 9V9(6) COMP-3.
       10 WR-OFFSET-ACCT      PIC 9(8).

01  WS-FSCHED-CNT                PIC 9(3) COMP-5 VALUE 0.
01  WS-FEE-TBL.
    05 WS-FEE-ITEM OCCURS 16 TIMES.
       10 WF-TXN-CODE         PIC X(3).
       10 WF-MNY-FLAT-FEE     PIC S9(13)V99 COMP-3.
       10 WF-BPS-RATE         PIC 9(4) COMP-3.
       10 WF-MNY-MIN-FEE      PIC S9(13)V99 COMP-3.
       10 WF-MNY-MAX-FEE      PIC S9(13)V99 COMP-3.
       10 WF-SPLIT-CNT        PIC 9(1).
       10 WF-SPLITS OCCURS 3 TIMES.
          15 WF-SPLIT-ACCT    PIC 9(8).
          15 WF-SPLIT-WT      PIC 9(4).

01  WS-STND-CNT               PIC 9(3) COMP-5 VALUE 0.
01  WS-STND-TBL.
    05 WS-STND-ITEM OCCURS 64 TIMES.
       10 WST-ID              PIC X(12).
       10 WST-RULE            PIC X(8).
       10 WST-DR-ACCT         PIC 9(8).
       10 WST-CR-ACCT         PIC 9(8).
       10 WST-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WST-MEMO            PIC X(77).

*> Inbox staging buffer for one agent file
01  WS-STG-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-STG-TBL.
    05 WS-STG-ITEM OCCURS 256 TIMES.
       10 WSG-REC-NO          PIC 9(6).
       10 WSG-TXN-REF         PIC X(12).
       10 WSG-TXN-CODE        PIC X(3).
       10 WSG-DR-ACCT         PIC 9(8).
       10 WSG-CR-ACCT         PIC 9(8).
       10 WSG-DC-FLAG         PIC X(1).
       10 WSG-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WSG-EXPIRY-DATE     PIC 9(8).
       10 WSG-FEE-CODE        PIC X(4).
       10 WSG-MEMO            PIC X(68).
       10 WSG-DONE            PIC 9.

*> Reject in-memory list (also written to rejects.gNNNN & advice files)
01  WS-REJ-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-REJ-TBL.
    05 WS-REJ-ITEM OCCURS 512 TIMES.
       10 WRJ-AGENT-ID        PIC X(12).
       10 WRJ-REC-NUM         PIC 9(6).
       10 WRJ-TXN-REF         PIC X(12).
       10 WRJ-CODE            PIC X(4).
       10 WRJ-DETAIL          PIC X(114).

*> Counters & invariants
01  WS-FILES-FOUND            PIC 9(6) VALUE 0.
01  WS-FILES-MISSING          PIC 9(6) VALUE 0.
01  WS-FILES-SKIPPED          PIC 9(6) VALUE 0.
01  WS-FILES-REJECTED         PIC 9(6) VALUE 0.
01  WS-RECS-READ              PIC 9(6) VALUE 0.
01  WS-RECS-POSTED            PIC 9(6) VALUE 0.
01  WS-RECS-HELD              PIC 9(6) VALUE 0.
01  WS-RECS-REJECTED          PIC 9(6) VALUE 0.
01  WS-RECS-SKIPPED           PIC 9(6) VALUE 0.
01  WS-JRN-SEQ                PIC 9(6) VALUE 0.

01  WS-INV-TXN-OK             PIC X(1) VALUE "Y".
01  WS-INV-TB-OK              PIC X(1) VALUE "Y".
01  WS-INV-ROLL-OK            PIC X(1) VALUE "Y".
01  WS-INV-CTRL-OK            PIC X(1) VALUE "Y".
01  WS-INV-ESCR-OK            PIC X(1) VALUE "Y".
01  WS-INV-HASH-OK            PIC X(1) VALUE "Y".
01  WS-INV-ZERO-OK            PIC X(1) VALUE "Y".

01  WS-MNY-TXN-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TRIAL-BAL          PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESCROW-GL          PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESCROW-REG         PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ROUND-BAL          PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-OPEN-HOLD-CNT          PIC 9(6) VALUE 0.
01  WS-OPEN-PEND-CNT          PIC 9(6) VALUE 0.

*> Working variables for inbox & posting
01  WS-CUR-AGENT              PIC X(12) VALUE SPACES.
01  WS-CUR-AGENT-IDX          PIC 9(3) COMP-5 VALUE 0.
01  WS-CUR-PRIM-IDX           PIC 9(4) COMP-5 VALUE 0.
01  WS-FILE-BAD               PIC 9 VALUE 0.
01  WS-HDR-SEEN               PIC 9 VALUE 0.
01  WS-TRL-SEEN               PIC 9 VALUE 0.
01  WS-FILE-SEQ               PIC 9(6) VALUE 0.
01  WS-FILE-REC-NO            PIC 9(6) VALUE 0.
01  WS-CALC-CNT               PIC 9(6) VALUE 0.
01  WS-MNY-CALC-AMT           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-CALC-HASH              PIC 9(16) VALUE 0.
01  WS-TRL-MNY-AMT            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-J                      PIC 9(4) COMP-5 VALUE 0.
01  WS-K                      PIC 9(4) COMP-5 VALUE 0.
01  WS-F-IDX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-DR-IDX                 PIC 9(4) COMP-5 VALUE 0.
01  WS-CR-IDX                 PIC 9(4) COMP-5 VALUE 0.
01  WS-ESC-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-FIND-ACCT              PIC 9(8) VALUE 0.
01  WS-FIND-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-HOLD-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-PEND-IDX               PIC 9(4) COMP-5 VALUE 0.

*> Posting helper fields
01  WS-P-REF                  PIC X(12) VALUE SPACES.
01  WS-P-CODE                 PIC X(3) VALUE SPACES.
01  WS-P-AGENT                PIC X(12) VALUE SPACES.
01  WS-P-ACCT                 PIC 9(8) VALUE 0.
01  WS-P-COUNTER              PIC 9(8) VALUE 0.
01  WS-P-SIGN                 PIC X(1) VALUE "+".
01  WS-P-MNY-AMT              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-P-SRC                  PIC X(4) VALUE SPACES.
01  WS-P-MEMO                 PIC X(79) VALUE SPACES.
01  WS-MNY-PROJ-BAL           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-PROJ-DAILY         PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-FEE-CALC           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-CMP-NET            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-CMP-DR-TOT         PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-CMP-BAD                PIC 9 VALUE 0.
01  WS-CMP-DUP                PIC 9 VALUE 0.
01  WS-OPN-POS                PIC 9(4) COMP-5 VALUE 0.
01  WS-SHIFT-IDX              PIC 9(4) COMP-5 VALUE 0.
01  WS-CLS-OPEN-HLD           PIC 9 VALUE 0.
01  WS-SPL-DR-CNT             PIC 9(2) COMP-5 VALUE 0.
01  WS-SPL-DR-ROW             PIC 9(4) COMP-5 VALUE 0.
01  WS-SPL-MNY-TOT            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-SPL-CR-CNT             PIC 9(2) COMP-5 VALUE 0.
01  WS-SPL-BAD                PIC 9 VALUE 0.
01  WS-REV-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-REV-BAD                PIC 9 VALUE 0.
01  WS-REV-EOF                PIC 9 VALUE 0.
01  WS-REV-SEEN-CNT           PIC 9(3) COMP-5 VALUE 0.
01  WS-REV-SEEN-REF           PIC X(12) OCCURS 64 TIMES.
01  WS-REV-TBL.
    05 WS-REV-ITEM OCCURS 64 TIMES.
       10 WRV-ACCT            PIC 9(8).
       10 WRV-COUNTER         PIC 9(8).
       10 WRV-SIGN            PIC X(1).
       10 WRV-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WRV-MEMO            PIC X(79).
01  WS-OPN-NUM-TMP            PIC 9(8) VALUE 0.
01  WS-MNY-OPN-TMP            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-CMP-REF                PIC X(12) VALUE SPACES.
01  WS-FEE-IDX                PIC 9(3) COMP-5 VALUE 0.
01  WS-MATH-ERR               PIC 9 VALUE 0.
01  WS-INT-DAYS               PIC 9(3) COMP-3 VALUE 1.
01  WS-MNY-INT-OUT            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ABS-INT            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-SPLIT-CNT              PIC 9(2) COMP-5 VALUE 0.
01  WS-SPLIT-TBL.
    05 WS-SPLIT-ITEM OCCURS 16 TIMES.
       10 WS-SP-ACCT          PIC 9(8).
       10 WS-SP-WT            PIC 9(9) COMP-3.
       10 WS-SP-MNY-SHARE     PIC S9(13)V99 COMP-3.
01  WS-REJ-CODE-W             PIC X(4) VALUE SPACES.
01  WS-REJ-REF-W              PIC X(12) VALUE SPACES.
01  WS-REJ-REC-W              PIC 9(6) VALUE 0.
01  WS-REJ-DTL-W              PIC X(114) VALUE SPACES.

*> Merge & advice helpers
01  WS-OM-EOF                 PIC 9 VALUE 0.
01  WS-JR-EOF                 PIC 9 VALUE 0.
01  WS-MNY-LEG-SIGNED         PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ROLL-EXP           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-AVAIL              PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-DISP-MNY1              PIC -(12)9.99.
01  WS-DISP-MNY2              PIC -(12)9.99.
01  WS-DISP-MNY3              PIC -(12)9.99.
01  WS-DISP-SEQ               PIC 9(6).
01  WS-TOT-RECS-CHK           PIC 9(6) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    PERFORM PARSE-COMMAND-LINE
    PERFORM LOAD-CONTROL-AND-VERIFY-OPENING
    IF WS-ABORT-FLAG = 1
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF

    PERFORM LOAD-OPENING-MASTER
    PERFORM BUILD-AGENT-LIST
    PERFORM LOAD-HOLDS-AND-PENDING
    PERFORM LOAD-SCHEDULES
    PERFORM BUILD-OUTPUT-PATHS

    OPEN OUTPUT JRN-UNSORTED-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "BATCH FATAL: Cannot open unsorted journal temp file"
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF

    PERFORM PROCESS-ALL-AGENT-INBOXES
    PERFORM PROCESS-STANDING-ORDERS
    PERFORM EXPIRE-HOLDS-AND-PENDING
    PERFORM ACCRUE-NIGHTLY-INTEREST

    CLOSE JRN-UNSORTED-FILE

    IF WS-ABORT-FLAG = 1
        DISPLAY "BATCH ABORTED: Arithmetic size error during posting"
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF

    PERFORM SORT-AND-MERGE-MASTER
    PERFORM WRITE-HOLDS-PENDING-REJECTS
    PERFORM PROVE-ALL-INVARIANTS

    IF WS-INV-TXN-OK NOT = "Y"
        OR WS-INV-TB-OK NOT = "Y"
        OR WS-INV-ROLL-OK NOT = "Y"
        OR WS-INV-CTRL-OK NOT = "Y"
        OR WS-INV-ESCR-OK NOT = "Y"
        OR WS-INV-HASH-OK NOT = "Y"
        OR WS-INV-ZERO-OK NOT = "Y"
        DISPLAY "BATCH ABORTED: One or more invariants FAILED! Control file unchanged."
        DISPLAY "  INV-1 TXN-BAL =" WS-INV-TXN-OK " sum=" WS-MNY-TXN-SUM
        DISPLAY "  INV-2 TRIAL   =" WS-INV-TB-OK " tb=" WS-MNY-TRIAL-BAL
        DISPLAY "  INV-3 ROLLFWD =" WS-INV-ROLL-OK
        DISPLAY "  INV-4 CONTROL =" WS-INV-CTRL-OK
                " read=" WS-RECS-READ " post=" WS-RECS-POSTED
                " held=" WS-RECS-HELD " rej=" WS-RECS-REJECTED
                " skip=" WS-RECS-SKIPPED
        DISPLAY "  INV-5 ESCROW  =" WS-INV-ESCR-OK
                " gl=" WS-MNY-ESCROW-GL " reg=" WS-MNY-ESCROW-REG
        DISPLAY "  INV-6 HASH    =" WS-INV-HASH-OK
        DISPLAY "  INV-7 ZERO    =" WS-INV-ZERO-OK
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF

    PERFORM COMPUTE-SEALS-AND-COMMIT
    PERFORM WRITE-AGENT-ADVICE-FILES

    DISPLAY "LEDGERBOL-BATCH COMPLETE: gen=" WS-NEXT-GEN
            " date=" WS-BUS-DATE " dry-run=" WS-DRY-RUN
    DISPLAY "  Posted=" WS-RECS-POSTED " Held=" WS-RECS-HELD
            " Rejected=" WS-RECS-REJECTED " Skipped=" WS-RECS-SKIPPED
            " Legs=" WS-JRN-SEQ
    DISPLAY "  Chain Seal: " WS-NEW-CHAIN-HASH
    MOVE 0 TO RETURN-CODE
    STOP RUN.

PARSE-COMMAND-LINE.
    ACCEPT WS-CMD-LINE FROM COMMAND-LINE
    UNSTRING FUNCTION TRIM(WS-CMD-LINE) DELIMITED BY ALL SPACE
        INTO WS-TOK1 WS-TOK2
    END-UNSTRING
    EVALUATE TRUE
        WHEN FUNCTION UPPER-CASE(FUNCTION TRIM(WS-TOK1)) = "DRY-RUN"
            MOVE "Y" TO WS-DRY-RUN
        WHEN WS-TOK1(1:8) IS NUMERIC
            MOVE WS-TOK1(1:8) TO WS-BUS-DATE
    END-EVALUATE
    EVALUATE TRUE
        WHEN FUNCTION UPPER-CASE(FUNCTION TRIM(WS-TOK2)) = "DRY-RUN"
            MOVE "Y" TO WS-DRY-RUN
        WHEN WS-TOK2(1:8) IS NUMERIC
            MOVE WS-TOK2(1:8) TO WS-BUS-DATE
    END-EVALUATE
    .

LOAD-CONTROL-AND-VERIFY-OPENING.
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "BATCH FATAL: Cannot open master/control.dat (status=" WS-FSTAT ")"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    READ CTRL-FILE
        AT END
            DISPLAY "BATCH FATAL: Empty master/control.dat"
            MOVE 1 TO WS-ABORT-FLAG
            CLOSE CTRL-FILE
            EXIT PARAGRAPH
    END-READ
    CLOSE CTRL-FILE

    MOVE CTRL-GEN-NUM     TO WS-PREV-GEN
    MOVE CTRL-MASTER-HASH TO WS-PREV-MAST-HASH
    MOVE CTRL-CHAIN-HASH  TO WS-PREV-CHAIN-HASH
    COMPUTE WS-NEXT-GEN = WS-PREV-GEN + 1

    IF WS-BUS-DATE = 0
        COMPUTE WS-DATE-INT = FUNCTION INTEGER-OF-DATE(CTRL-BUS-DATE) + 1
        COMPUTE WS-BUS-DATE = FUNCTION DATE-OF-INTEGER(WS-DATE-INT)
    END-IF

    MOVE WS-PREV-GEN TO WS-PREV-GEN-STR
    MOVE SPACES TO WS-OLD-MAST-PATH WS-OLD-HOLD-PATH WS-OLD-PEND-PATH WS-PREV-JRN-PATH
    STRING "master/master.g"  WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-MAST-PATH
    STRING "master/holds.g"   WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-HOLD-PATH
    STRING "master/pending.g" WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-PEND-PATH
    STRING "master/journal.g" WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-PREV-JRN-PATH

    *> Invariant 6: Verify opening master SHA-256 matches control.dat
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-OLD-MAST-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-OLD-MAST-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                        WS-CHECK-MAST-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 OR WS-CHECK-MAST-HASH NOT = WS-PREV-MAST-HASH
        MOVE "N" TO WS-INV-HASH-OK
        DISPLAY "BATCH FATAL [INV-6]: Opening master SHA-256 mismatch!"
        DISPLAY "  Expected: " WS-PREV-MAST-HASH
        DISPLAY "  Actual  : " WS-CHECK-MAST-HASH
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    .

BUILD-OUTPUT-PATHS.
    MOVE WS-NEXT-GEN TO WS-NEXT-GEN-STR
    MOVE SPACES TO WS-NEW-MAST-PATH WS-NEW-HOLD-PATH WS-NEW-PEND-PATH
                   WS-NEW-JRN-PATH WS-NEW-REJ-PATH WS-NEW-SUM-PATH
    IF WS-DRY-RUN = "Y"
        MOVE "master/dryrun.master"  TO WS-NEW-MAST-PATH
        MOVE "master/dryrun.holds"   TO WS-NEW-HOLD-PATH
        MOVE "master/dryrun.pending" TO WS-NEW-PEND-PATH
        MOVE "master/dryrun.journal" TO WS-NEW-JRN-PATH
        MOVE "master/dryrun.rejects" TO WS-NEW-REJ-PATH
        MOVE "master/dryrun.summary" TO WS-NEW-SUM-PATH
    ELSE
        STRING "master/master.g"  WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-MAST-PATH
        STRING "master/holds.g"   WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-HOLD-PATH
        STRING "master/pending.g" WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-PEND-PATH
        STRING "master/journal.g" WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-JRN-PATH
        STRING "master/rejects.g" WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-REJ-PATH
        STRING "master/summary.g" WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-SUM-PATH
    END-IF
    .

LOAD-OPENING-MASTER.
    OPEN INPUT OLD-MASTER-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "BATCH FATAL: Cannot open " FUNCTION TRIM(WS-OLD-MAST-PATH)
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-ACCT-CNT
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ OLD-MASTER-FILE
            AT END
                MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-ACCT-CNT
                MOVE OM-ACCT-ID        TO WA-ACCT-ID(WS-ACCT-CNT)
                MOVE OM-AGENT-ID       TO WA-AGENT-ID(WS-ACCT-CNT)
                MOVE OM-ACCT-NAME      TO WA-ACCT-NAME(WS-ACCT-CNT)
                MOVE OM-CLASS          TO WA-CLASS(WS-ACCT-CNT)
                MOVE OM-TIER           TO WA-TIER(WS-ACCT-CNT)
                MOVE OM-STATUS         TO WA-STATUS(WS-ACCT-CNT)
                MOVE OM-BALANCE        TO WA-MNY-OPEN-BAL(WS-ACCT-CNT)
                MOVE OM-BALANCE        TO WA-MNY-WORK-BAL(WS-ACCT-CNT)
                MOVE OM-BALANCE        TO WA-MNY-CLOSE-BAL(WS-ACCT-CNT)
                MOVE OM-CREDIT-LIMIT   TO WA-MNY-CREDIT-LIMIT(WS-ACCT-CNT)
                MOVE OM-DAILY-LIMIT    TO WA-MNY-DAILY-LIMIT(WS-ACCT-CNT)
                MOVE OM-TXN-LIMIT      TO WA-MNY-TXN-LIMIT(WS-ACCT-CNT)
                MOVE OM-HITL-LIMIT     TO WA-MNY-HITL-LIMIT(WS-ACCT-CNT)
                MOVE 0                 TO WA-MNY-DAILY-DEBIT(WS-ACCT-CNT)
                MOVE 0                 TO WA-MNY-POST-NET(WS-ACCT-CNT)
                MOVE OM-LAST-SEQ       TO WA-LAST-SEQ(WS-ACCT-CNT)
                MOVE OM-LAST-SEQ       TO WA-NEW-SEQ(WS-ACCT-CNT)
                MOVE OM-OPEN-DATE      TO WA-OPEN-DATE(WS-ACCT-CNT)
                MOVE OM-LAST-POST-DATE TO WA-LAST-POST-DATE(WS-ACCT-CNT)
                MOVE OM-POST-COUNT     TO WA-POST-COUNT(WS-ACCT-CNT)
                IF OM-ACCT-ID = 29000000
                    MOVE WS-ACCT-CNT TO WS-ESC-IDX
                END-IF
        END-READ
    END-PERFORM
    CLOSE OLD-MASTER-FILE
    .

BUILD-AGENT-LIST.
    *> Register OPERATOR first (tracks sequence on 12000000 Inter-Batch Clearing)
    MOVE 12000000 TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE 1 TO WS-AGENT-CNT
    MOVE "OPERATOR" TO WAGT-ID(1)
    MOVE WS-FIND-IDX TO WAGT-PRIM-IDX(1)

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        IF WA-AGENT-ID(WS-I) NOT = "SYSTEM"
            MOVE 0 TO WS-K
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-AGENT-CNT
                IF WAGT-ID(WS-J) = WA-AGENT-ID(WS-I)
                    MOVE WS-J TO WS-K
                    EXIT PERFORM
                END-IF
            END-PERFORM
            IF WS-K = 0 AND WS-AGENT-CNT < 64
                ADD 1 TO WS-AGENT-CNT
                MOVE WA-AGENT-ID(WS-I) TO WAGT-ID(WS-AGENT-CNT)
                MOVE WS-I TO WAGT-PRIM-IDX(WS-AGENT-CNT)
            END-IF
        END-IF
    END-PERFORM
    .

LOAD-HOLDS-AND-PENDING.
    MOVE 0 TO WS-HOLD-CNT
    OPEN INPUT OLD-HOLD-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ OLD-HOLD-FILE INTO HOLD-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF HOLD-ID NOT = SPACES AND WS-HOLD-CNT < 256
                        ADD 1 TO WS-HOLD-CNT
                        MOVE HOLD-ID          TO WH-ID(WS-HOLD-CNT)
                        MOVE HOLD-PAYER-ACCT  TO WH-PAYER-ACCT(WS-HOLD-CNT)
                        MOVE HOLD-PAYEE-ACCT  TO WH-PAYEE-ACCT(WS-HOLD-CNT)
                        MOVE HOLD-AMOUNT      TO WH-MNY-AMT(WS-HOLD-CNT)
                        MOVE HOLD-CREATE-DATE TO WH-CREATE-DATE(WS-HOLD-CNT)
                        MOVE HOLD-EXPIRY-DATE TO WH-EXPIRY-DATE(WS-HOLD-CNT)
                        MOVE HOLD-STATUS      TO WH-STATUS(WS-HOLD-CNT)
                        MOVE HOLD-AGENT-ID    TO WH-AGENT-ID(WS-HOLD-CNT)
                        MOVE HOLD-MEMO        TO WH-MEMO(WS-HOLD-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE OLD-HOLD-FILE
    END-IF

    MOVE 0 TO WS-PEND-CNT
    OPEN INPUT OLD-PEND-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ OLD-PEND-FILE INTO PEND-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF PEND-ID NOT = SPACES AND WS-PEND-CNT < 256
                        ADD 1 TO WS-PEND-CNT
                        MOVE PEND-ID          TO WP-ID(WS-PEND-CNT)
                        MOVE PEND-AGENT-ID    TO WP-AGENT-ID(WS-PEND-CNT)
                        MOVE PEND-DR-ACCT     TO WP-DR-ACCT(WS-PEND-CNT)
                        MOVE PEND-CR-ACCT     TO WP-CR-ACCT(WS-PEND-CNT)
                        MOVE PEND-AMOUNT      TO WP-MNY-AMT(WS-PEND-CNT)
                        MOVE PEND-CREATE-DATE TO WP-CREATE-DATE(WS-PEND-CNT)
                        MOVE PEND-EXPIRY-DATE TO WP-EXPIRY-DATE(WS-PEND-CNT)
                        MOVE PEND-STATUS      TO WP-STATUS(WS-PEND-CNT)
                        MOVE PEND-MEMO        TO WP-MEMO(WS-PEND-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE OLD-PEND-FILE
    END-IF
    .

LOAD-SCHEDULES.
    MOVE 0 TO WS-RATE-CNT
    OPEN INPUT RATE-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ RATE-FILE INTO RATE-SCHED-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF RATE-TIER NOT = SPACES AND WS-RATE-CNT < 32
                        ADD 1 TO WS-RATE-CNT
                        MOVE RATE-TIER        TO WR-TIER(WS-RATE-CNT)
                        MOVE RATE-BAL-SIDE    TO WR-BAL-SIDE(WS-RATE-CNT)
                        MOVE RATE-ANNUAL      TO WR-ANNUAL(WS-RATE-CNT)
                        MOVE RATE-OFFSET-ACCT TO WR-OFFSET-ACCT(WS-RATE-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE RATE-FILE
    END-IF

    MOVE 0 TO WS-FSCHED-CNT
    OPEN INPUT FEE-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ FEE-FILE INTO FEE-SCHED-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FEE-TXN-CODE NOT = SPACES AND WS-FSCHED-CNT < 16
                        ADD 1 TO WS-FSCHED-CNT
                        MOVE FEE-TXN-CODE   TO WF-TXN-CODE(WS-FSCHED-CNT)
                        MOVE FEE-FLAT-AMT   TO WF-MNY-FLAT-FEE(WS-FSCHED-CNT)
                        MOVE FEE-BPS-RATE   TO WF-BPS-RATE(WS-FSCHED-CNT)
                        MOVE FEE-MIN-AMT    TO WF-MNY-MIN-FEE(WS-FSCHED-CNT)
                        MOVE FEE-MAX-AMT    TO WF-MNY-MAX-FEE(WS-FSCHED-CNT)
                        MOVE FEE-SPLIT-CNT  TO WF-SPLIT-CNT(WS-FSCHED-CNT)
                        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 3
                            MOVE FEE-SPLIT-ACCT(WS-I) TO WF-SPLIT-ACCT(WS-FSCHED-CNT, WS-I)
                            MOVE FEE-SPLIT-WT(WS-I)   TO WF-SPLIT-WT(WS-FSCHED-CNT, WS-I)
                        END-PERFORM
                    END-IF
            END-READ
        END-PERFORM
        CLOSE FEE-FILE
    END-IF

    MOVE 0 TO WS-STND-CNT
    OPEN INPUT STND-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ STND-FILE INTO STND-SCHED-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF STND-ID NOT = SPACES AND WS-STND-CNT < 64
                        ADD 1 TO WS-STND-CNT
                        MOVE STND-ID      TO WST-ID(WS-STND-CNT)
                        MOVE STND-RULE    TO WST-RULE(WS-STND-CNT)
                        MOVE STND-DR-ACCT TO WST-DR-ACCT(WS-STND-CNT)
                        MOVE STND-CR-ACCT TO WST-CR-ACCT(WS-STND-CNT)
                        MOVE STND-AMOUNT  TO WST-MNY-AMT(WS-STND-CNT)
                        MOVE STND-MEMO    TO WST-MEMO(WS-STND-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE STND-FILE
    END-IF
    .

PROCESS-ALL-AGENT-INBOXES.
    PERFORM VARYING WS-CUR-AGENT-IDX FROM 1 BY 1
            UNTIL WS-CUR-AGENT-IDX > WS-AGENT-CNT
        MOVE WAGT-ID(WS-CUR-AGENT-IDX) TO WS-CUR-AGENT
        MOVE WAGT-PRIM-IDX(WS-CUR-AGENT-IDX) TO WS-CUR-PRIM-IDX
        PERFORM PROCESS-ONE-INBOX
    END-PERFORM
    .

PROCESS-ONE-INBOX.
    MOVE SPACES TO WS-INBOX-PATH
    STRING "inbox/" FUNCTION TRIM(WS-CUR-AGENT) ".txn"
        DELIMITED BY SIZE INTO WS-INBOX-PATH
    END-STRING

    OPEN INPUT INBOX-FILE
    IF WS-INB-STAT = "35"
        ADD 1 TO WS-FILES-MISSING
        EXIT PARAGRAPH
    END-IF
    IF WS-INB-STAT NOT = "00"
        ADD 1 TO WS-FILES-REJECTED
        MOVE "E001" TO WS-REJ-CODE-W
        MOVE "FILE-OPEN" TO WS-REJ-REF-W
        MOVE 0 TO WS-REJ-REC-W
        MOVE "Cannot open agent inbox file" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    ADD 1 TO WS-FILES-FOUND
    MOVE 0 TO WS-EOF WS-FILE-BAD WS-HDR-SEEN WS-TRL-SEEN
    MOVE 0 TO WS-FILE-SEQ WS-FILE-REC-NO WS-STG-CNT
    MOVE 0 TO WS-CALC-CNT WS-MNY-CALC-AMT WS-CALC-HASH

    PERFORM UNTIL WS-EOF = 1
        READ INBOX-FILE INTO INBOX-REC
            AT END
                MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-FILE-REC-NO
                PERFORM STAGE-INBOX-LINE
        END-READ
    END-PERFORM
    CLOSE INBOX-FILE

    IF WS-HDR-SEEN = 0 AND WS-FILE-BAD = 0
        MOVE 1 TO WS-FILE-BAD
        ADD 1 TO WS-FILES-REJECTED
        MOVE "E001" TO WS-REJ-CODE-W
        MOVE "HEADER" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Missing H header record" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        ADD WS-STG-CNT TO WS-RECS-REJECTED
        EXIT PARAGRAPH
    END-IF

    IF WS-FILE-BAD = 2
        *> Idempotent sequence skip (E003)
        ADD 1 TO WS-FILES-SKIPPED
        ADD WS-STG-CNT TO WS-RECS-SKIPPED
        EXIT PARAGRAPH
    END-IF

    IF WS-TRL-SEEN = 0 AND WS-FILE-BAD = 0
        MOVE 1 TO WS-FILE-BAD
        ADD 1 TO WS-FILES-REJECTED
        MOVE "E004" TO WS-REJ-CODE-W
        MOVE "TRAILER" TO WS-REJ-REF-W
        MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
        MOVE "Missing T trailer record" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        ADD WS-STG-CNT TO WS-RECS-REJECTED
        EXIT PARAGRAPH
    END-IF

    IF WS-FILE-BAD = 1
        ADD 1 TO WS-FILES-REJECTED
        ADD WS-STG-CNT TO WS-RECS-REJECTED
        EXIT PARAGRAPH
    END-IF

    *> File control totals passed! Advance idempotency sequence & post details
    IF WS-CUR-PRIM-IDX > 0
        MOVE WS-FILE-SEQ TO WA-NEW-SEQ(WS-CUR-PRIM-IDX)
    END-IF
    PERFORM POST-STAGED-DETAILS
    .

STAGE-INBOX-LINE.
    IF WS-FILE-BAD = 2
        IF INB-REC-TYPE = "D"
            ADD 1 TO WS-STG-CNT
            ADD 1 TO WS-RECS-READ
        END-IF
        EXIT PARAGRAPH
    END-IF

    EVALUATE INB-REC-TYPE
        WHEN "H"
            IF WS-FILE-REC-NO NOT = 1 OR WS-HDR-SEEN = 1
                MOVE 1 TO WS-FILE-BAD
                MOVE "E001" TO WS-REJ-CODE-W
                MOVE "HEADER" TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Duplicate or misplaced H header record" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
                EXIT PARAGRAPH
            END-IF
            MOVE 1 TO WS-HDR-SEEN
            IF FUNCTION TRIM(HDR-AGENT-ID) NOT = FUNCTION TRIM(WS-CUR-AGENT)
                MOVE 1 TO WS-FILE-BAD
                MOVE "E002" TO WS-REJ-CODE-W
                MOVE "HEADER" TO WS-REJ-REF-W
                MOVE 1 TO WS-REJ-REC-W
                MOVE "Header agent ID does not match inbox file owner" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
                EXIT PARAGRAPH
            END-IF
            IF HDR-BATCH-SEQ IS NOT NUMERIC
                MOVE 1 TO WS-FILE-BAD
                MOVE "E001" TO WS-REJ-CODE-W
                MOVE "HEADER" TO WS-REJ-REF-W
                MOVE 1 TO WS-REJ-REC-W
                MOVE "Non-numeric batch sequence in header" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
                EXIT PARAGRAPH
            END-IF
            MOVE HDR-BATCH-SEQ TO WS-FILE-SEQ
            IF WS-CUR-PRIM-IDX > 0 AND WS-FILE-SEQ <= WA-LAST-SEQ(WS-CUR-PRIM-IDX)
                MOVE 2 TO WS-FILE-BAD
                MOVE "E003" TO WS-REJ-CODE-W
                MOVE "IDEMPOTENT" TO WS-REJ-REF-W
                MOVE 1 TO WS-REJ-REC-W
                MOVE "Batch sequence already posted (idempotent skip)" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
                EXIT PARAGRAPH
            END-IF

        WHEN "D"
            ADD 1 TO WS-RECS-READ
            IF WS-TRL-SEEN = 1
                MOVE 1 TO WS-FILE-BAD
                MOVE "E004" TO WS-REJ-CODE-W
                MOVE DTL-TXN-REF TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Detail record after T trailer" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
                EXIT PARAGRAPH
            END-IF
            IF DTL-DR-ACCT IS NOT NUMERIC
                OR DTL-CR-ACCT IS NOT NUMERIC
                OR DTL-AMOUNT IS NOT NUMERIC
                OR DTL-EXPIRY-DATE IS NOT NUMERIC
                MOVE 1 TO WS-FILE-BAD
                MOVE "E008" TO WS-REJ-CODE-W
                MOVE DTL-TXN-REF TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Non-numeric field in detail record" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
                EXIT PARAGRAPH
            END-IF
            ADD 1 TO WS-CALC-CNT
            ADD DTL-AMOUNT TO WS-MNY-CALC-AMT
                ON SIZE ERROR
                    MOVE 1 TO WS-ABORT-FLAG
            END-ADD
            ADD DTL-DR-ACCT TO WS-CALC-HASH
            ADD DTL-CR-ACCT TO WS-CALC-HASH
            IF WS-STG-CNT < 256
                ADD 1 TO WS-STG-CNT
                MOVE WS-FILE-REC-NO  TO WSG-REC-NO(WS-STG-CNT)
                MOVE DTL-TXN-REF     TO WSG-TXN-REF(WS-STG-CNT)
                MOVE DTL-TXN-CODE    TO WSG-TXN-CODE(WS-STG-CNT)
                MOVE DTL-DR-ACCT     TO WSG-DR-ACCT(WS-STG-CNT)
                MOVE DTL-CR-ACCT     TO WSG-CR-ACCT(WS-STG-CNT)
                MOVE DTL-DC-FLAG     TO WSG-DC-FLAG(WS-STG-CNT)
                MOVE DTL-AMOUNT      TO WSG-MNY-AMT(WS-STG-CNT)
                MOVE DTL-EXPIRY-DATE TO WSG-EXPIRY-DATE(WS-STG-CNT)
                MOVE DTL-FEE-CODE    TO WSG-FEE-CODE(WS-STG-CNT)
                MOVE DTL-MEMO        TO WSG-MEMO(WS-STG-CNT)
                MOVE 0               TO WSG-DONE(WS-STG-CNT)
            ELSE
                MOVE 1 TO WS-FILE-BAD
                ADD 1 TO WS-RECS-REJECTED
                MOVE "E008" TO WS-REJ-CODE-W
                MOVE DTL-TXN-REF TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Inbox exceeds maximum 256 detail records (file rejected)" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
            END-IF

        WHEN "T"
            MOVE 1 TO WS-TRL-SEEN
            IF TRL-DETAIL-COUNT IS NOT NUMERIC
                OR TRL-AMOUNT-SUM IS NOT NUMERIC
                OR TRL-ACCT-HASH IS NOT NUMERIC
                MOVE 1 TO WS-FILE-BAD
                MOVE "E004" TO WS-REJ-CODE-W
                MOVE "TRAILER" TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Malformed non-numeric trailer fields" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
                EXIT PARAGRAPH
            END-IF
            MOVE TRL-AMOUNT-SUM TO WS-TRL-MNY-AMT
            EVALUATE TRUE
                WHEN TRL-DETAIL-COUNT NOT = WS-CALC-CNT
                    MOVE 1 TO WS-FILE-BAD
                    MOVE "E005" TO WS-REJ-CODE-W
                    MOVE "TRAILER" TO WS-REJ-REF-W
                    MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                    MOVE "Trailer detail count mismatch (entire file rejected)" TO WS-REJ-DTL-W
                    PERFORM RECORD-REJECT
                WHEN WS-TRL-MNY-AMT NOT = WS-MNY-CALC-AMT
                    MOVE 1 TO WS-FILE-BAD
                    MOVE "E006" TO WS-REJ-CODE-W
                    MOVE "TRAILER" TO WS-REJ-REF-W
                    MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                    MOVE "Trailer amount control total mismatch (entire file rejected)" TO WS-REJ-DTL-W
                    PERFORM RECORD-REJECT
                WHEN TRL-ACCT-HASH NOT = WS-CALC-HASH
                    MOVE 1 TO WS-FILE-BAD
                    MOVE "E007" TO WS-REJ-CODE-W
                    MOVE "TRAILER" TO WS-REJ-REF-W
                    MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                    MOVE "Trailer account hash total mismatch (entire file rejected)" TO WS-REJ-DTL-W
                    PERFORM RECORD-REJECT
            END-EVALUATE

        WHEN OTHER
            MOVE 1 TO WS-FILE-BAD
            MOVE "E008" TO WS-REJ-CODE-W
            MOVE "RECORD" TO WS-REJ-REF-W
            MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
            MOVE "Invalid inbox record type (expected H, D, or T)" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
    END-EVALUATE
    .

POST-STAGED-DETAILS.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STG-CNT
        IF WSG-DONE(WS-I) = 0
            EVALUATE WSG-TXN-CODE(WS-I)
                WHEN "XFR"
                    PERFORM HANDLE-XFR
                WHEN "CMP"
                    PERFORM HANDLE-CMP-GROUP
                WHEN "HLD"
                    PERFORM HANDLE-HLD
                WHEN "CAP"
                    PERFORM HANDLE-CAP
                WHEN "REL"
                    PERFORM HANDLE-REL
                WHEN "APR"
                    PERFORM HANDLE-APR
                WHEN "REJ"
                    PERFORM HANDLE-REJ-HITL
                WHEN "FRZ"
                    PERFORM HANDLE-FRZ-UFR
                WHEN "UFR"
                    PERFORM HANDLE-FRZ-UFR
                WHEN "OPN"
                    PERFORM HANDLE-OPN
                WHEN "LIM"
                    PERFORM HANDLE-LIM
                WHEN "CLS"
                    PERFORM HANDLE-CLS
                WHEN "SPL"
                    PERFORM HANDLE-SPL-GROUP
                WHEN "REV"
                    PERFORM HANDLE-REV
                WHEN OTHER
                    MOVE 1 TO WSG-DONE(WS-I)
                    ADD 1 TO WS-RECS-REJECTED
                    MOVE "E008" TO WS-REJ-CODE-W
                    MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
                    MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
                    MOVE "Unknown transaction code" TO WS-REJ-DTL-W
                    PERFORM RECORD-REJECT
            END-EVALUATE
        END-IF
    END-PERFORM
    .

HANDLE-XFR.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WSG-MNY-AMT(WS-I) <= 0
        PERFORM REJECT-CURR-E017
        EXIT PARAGRAPH
    END-IF

    MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE WS-FIND-IDX TO WS-DR-IDX

    MOVE WSG-CR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE WS-FIND-IDX TO WS-CR-IDX

    IF WS-DR-IDX = 0 OR WS-CR-IDX = 0
        PERFORM REJECT-CURR-E010
        EXIT PARAGRAPH
    END-IF
    IF WA-STATUS(WS-DR-IDX) NOT = "A"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E011" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Debit account no longer active for HITL approval" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WA-STATUS(WS-CR-IDX) NOT = "A" AND WA-STATUS(WS-CR-IDX) NOT = "F"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E012" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Credit account suspended or closed for HITL approval" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    IF WA-STATUS(WS-DR-IDX) = "F"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E011" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Debit account is frozen" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WA-STATUS(WS-DR-IDX) NOT = "A"
        OR (WA-STATUS(WS-CR-IDX) NOT = "A" AND WA-STATUS(WS-CR-IDX) NOT = "F")
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E012" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Account is suspended or closed" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WA-AGENT-ID(WS-DR-IDX) NOT = WS-CUR-AGENT
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E013" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Unauthorized debit account for submitting agent" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WA-MNY-TXN-LIMIT(WS-DR-IDX) > 0
        AND WSG-MNY-AMT(WS-I) > WA-MNY-TXN-LIMIT(WS-DR-IDX)
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E014" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Single-transaction cap exceeded" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    ADD WA-MNY-DAILY-DEBIT(WS-DR-IDX) WSG-MNY-AMT(WS-I) GIVING WS-MNY-PROJ-DAILY
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-ADD
    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WA-MNY-DAILY-LIMIT(WS-DR-IDX) > 0
        AND WS-MNY-PROJ-DAILY > WA-MNY-DAILY-LIMIT(WS-DR-IDX)
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E015" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Daily velocity cap exceeded" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> HITL Suspense check before posting (reject duplicate IDs or full queue)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WA-MNY-HITL-LIMIT(WS-DR-IDX) > 0
        AND WSG-MNY-AMT(WS-I) > WA-MNY-HITL-LIMIT(WS-DR-IDX)
        MOVE 0 TO WS-CMP-DUP
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
            IF WP-ID(WS-J) = WSG-TXN-REF(WS-I)
                MOVE 1 TO WS-CMP-DUP
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF WS-CMP-DUP = 1 OR WS-PEND-CNT >= 256
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E021" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Duplicate HITL ref or pending approval queue full" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        ADD 1 TO WS-PEND-CNT
        MOVE WSG-TXN-REF(WS-I)  TO WP-ID(WS-PEND-CNT)
        MOVE WS-CUR-AGENT       TO WP-AGENT-ID(WS-PEND-CNT)
        MOVE WSG-DR-ACCT(WS-I)  TO WP-DR-ACCT(WS-PEND-CNT)
        MOVE WSG-CR-ACCT(WS-I)  TO WP-CR-ACCT(WS-PEND-CNT)
        MOVE WSG-MNY-AMT(WS-I)  TO WP-MNY-AMT(WS-PEND-CNT)
        MOVE WS-BUS-DATE        TO WP-CREATE-DATE(WS-PEND-CNT)
        COMPUTE WS-DATE-INT = FUNCTION INTEGER-OF-DATE(WS-BUS-DATE) + 3
        COMPUTE WS-EXP-DATE-CALC = FUNCTION DATE-OF-INTEGER(WS-DATE-INT)
        MOVE WS-EXP-DATE-CALC   TO WP-EXPIRY-DATE(WS-PEND-CNT)
        MOVE "P"                TO WP-STATUS(WS-PEND-CNT)
        MOVE WSG-MEMO(WS-I)(1:56) TO WP-MEMO(WS-PEND-CNT)
        ADD 1 TO WS-RECS-HELD
        MOVE "H001" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Exceeds HITL limit; routed to pending approval queue" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> Compute applicable fee before checking funds
    MOVE 0 TO WS-MNY-FEE-CALC
    IF WSG-FEE-CODE(WS-I) NOT = "NONE" AND WS-CUR-AGENT NOT = "OPERATOR"
        MOVE "XFR" TO WS-P-CODE
        MOVE WSG-MNY-AMT(WS-I) TO WS-P-MNY-AMT
        PERFORM COMPUTE-TXN-FEE
    END-IF

    IF WA-CLASS(WS-DR-IDX) = 2
        ADD WA-MNY-WORK-BAL(WS-DR-IDX) WSG-MNY-AMT(WS-I) GIVING WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        ADD WS-MNY-FEE-CALC TO WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        IF WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-DR-IDX)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E016" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Insufficient funds or credit limit exceeded" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    END-IF

    *> Post transfer legs
    MOVE WSG-TXN-REF(WS-I) TO WS-P-REF
    MOVE "XFR"             TO WS-P-CODE
    MOVE WS-CUR-AGENT      TO WS-P-AGENT
    MOVE "INBX"            TO WS-P-SRC
    MOVE WSG-MEMO(WS-I)    TO WS-P-MEMO

    MOVE WSG-DR-ACCT(WS-I) TO WS-P-ACCT
    MOVE WSG-CR-ACCT(WS-I) TO WS-P-COUNTER
    MOVE "+"               TO WS-P-SIGN
    MOVE WSG-MNY-AMT(WS-I) TO WS-P-MNY-AMT
    PERFORM EMIT-JOURNAL-LEG

    MOVE WSG-CR-ACCT(WS-I) TO WS-P-ACCT
    MOVE WSG-DR-ACCT(WS-I) TO WS-P-COUNTER
    MOVE "-"               TO WS-P-SIGN
    MOVE WSG-MNY-AMT(WS-I) TO WS-P-MNY-AMT
    PERFORM EMIT-JOURNAL-LEG

    ADD WSG-MNY-AMT(WS-I) TO WA-MNY-DAILY-DEBIT(WS-DR-IDX)
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-ADD
    ADD 1 TO WS-RECS-POSTED

    *> Post fee split if fee > 0
    IF WS-MNY-FEE-CALC > 0
        PERFORM POST-FEE-SPLIT
    END-IF
    .

HANDLE-CMP-GROUP.
    *> Gather all staged CMP rows sharing WSG-TXN-REF(WS-I), verify sum = 0,
    *> AND enforce ownership, status, txn cap, daily cap, HITL cap & funds!
    MOVE WSG-TXN-REF(WS-I) TO WS-CMP-REF
    MOVE 0 TO WS-MNY-CMP-NET WS-MNY-CMP-DR-TOT WS-CMP-BAD

    PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J > WS-STG-CNT
        IF WSG-DONE(WS-J) = 0
            AND WSG-TXN-CODE(WS-J) = "CMP"
            AND WSG-TXN-REF(WS-J) = WS-CMP-REF
            IF WSG-MNY-AMT(WS-J) <= 0
                MOVE 1 TO WS-CMP-BAD
            END-IF
            EVALUATE WSG-DC-FLAG(WS-J)
                WHEN "D"
                    MOVE WSG-DR-ACCT(WS-J) TO WS-FIND-ACCT
                    PERFORM FIND-ACCOUNT
                    IF WS-FIND-IDX = 0
                        MOVE 1 TO WS-CMP-BAD
                    ELSE
                        IF WA-STATUS(WS-FIND-IDX) NOT = "A"
                            MOVE 1 TO WS-CMP-BAD
                        END-IF
                        IF WS-CUR-AGENT NOT = "OPERATOR"
                            AND WA-AGENT-ID(WS-FIND-IDX) NOT = WS-CUR-AGENT
                            MOVE 1 TO WS-CMP-BAD
                        END-IF
                        ADD WSG-MNY-AMT(WS-J) TO WS-MNY-CMP-DR-TOT
                            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                        END-ADD
                        IF WS-CUR-AGENT NOT = "OPERATOR"
                            IF WA-MNY-TXN-LIMIT(WS-FIND-IDX) > 0
                                AND WS-MNY-CMP-DR-TOT > WA-MNY-TXN-LIMIT(WS-FIND-IDX)
                                MOVE 1 TO WS-CMP-BAD
                            END-IF
                            IF WA-MNY-HITL-LIMIT(WS-FIND-IDX) > 0
                                AND WS-MNY-CMP-DR-TOT > WA-MNY-HITL-LIMIT(WS-FIND-IDX)
                                MOVE 1 TO WS-CMP-BAD
                            END-IF
                            ADD WA-MNY-DAILY-DEBIT(WS-FIND-IDX) WS-MNY-CMP-DR-TOT
                                GIVING WS-MNY-PROJ-DAILY
                                ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                            END-ADD
                            IF WA-MNY-DAILY-LIMIT(WS-FIND-IDX) > 0
                                AND WS-MNY-PROJ-DAILY > WA-MNY-DAILY-LIMIT(WS-FIND-IDX)
                                MOVE 1 TO WS-CMP-BAD
                            END-IF
                        END-IF
                        IF WA-CLASS(WS-FIND-IDX) = 2
                            ADD WA-MNY-WORK-BAL(WS-FIND-IDX) WS-MNY-CMP-DR-TOT
                                GIVING WS-MNY-PROJ-BAL
                                ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                            END-ADD
                            IF WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-FIND-IDX)
                                MOVE 1 TO WS-CMP-BAD
                            END-IF
                        END-IF
                    END-IF
                    ADD WSG-MNY-AMT(WS-J) TO WS-MNY-CMP-NET
                        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                    END-ADD
                WHEN "C"
                    MOVE WSG-CR-ACCT(WS-J) TO WS-FIND-ACCT
                    PERFORM FIND-ACCOUNT
                    IF WS-FIND-IDX = 0
                        MOVE 1 TO WS-CMP-BAD
                    ELSE
                        IF WA-STATUS(WS-FIND-IDX) NOT = "A"
                            AND WA-STATUS(WS-FIND-IDX) NOT = "F"
                            MOVE 1 TO WS-CMP-BAD
                        END-IF
                    END-IF
                    SUBTRACT WSG-MNY-AMT(WS-J) FROM WS-MNY-CMP-NET
                        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                    END-SUBTRACT
                WHEN OTHER
                    MOVE 1 TO WS-CMP-BAD
            END-EVALUATE
        END-IF
    END-PERFORM

    IF WS-CMP-BAD = 1 OR WS-MNY-CMP-NET NOT = 0
        PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J > WS-STG-CNT
            IF WSG-DONE(WS-J) = 0
                AND WSG-TXN-CODE(WS-J) = "CMP"
                AND WSG-TXN-REF(WS-J) = WS-CMP-REF
                MOVE 1 TO WSG-DONE(WS-J)
                ADD 1 TO WS-RECS-REJECTED
                MOVE "E018" TO WS-REJ-CODE-W
                MOVE WS-CMP-REF TO WS-REJ-REF-W
                MOVE WSG-REC-NO(WS-J) TO WS-REJ-REC-W
                MOVE "Compound entry unbalanced or invalid leg (group rejected)"
                    TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
            END-IF
        END-PERFORM
        EXIT PARAGRAPH
    END-IF

    *> Balanced compound group: emit all legs atomically
    PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J > WS-STG-CNT
        IF WSG-DONE(WS-J) = 0
            AND WSG-TXN-CODE(WS-J) = "CMP"
            AND WSG-TXN-REF(WS-J) = WS-CMP-REF
            MOVE 1 TO WSG-DONE(WS-J)
            MOVE WS-CMP-REF      TO WS-P-REF
            MOVE "CMP"           TO WS-P-CODE
            MOVE WS-CUR-AGENT    TO WS-P-AGENT
            MOVE "INBX"          TO WS-P-SRC
            MOVE WSG-MEMO(WS-J)  TO WS-P-MEMO
            MOVE WSG-MNY-AMT(WS-J) TO WS-P-MNY-AMT
            IF WSG-DC-FLAG(WS-J) = "D"
                MOVE WSG-DR-ACCT(WS-J) TO WS-P-ACCT
                MOVE WSG-CR-ACCT(WS-J) TO WS-P-COUNTER
                MOVE "+"               TO WS-P-SIGN
                MOVE WSG-DR-ACCT(WS-J) TO WS-FIND-ACCT
                PERFORM FIND-ACCOUNT
                IF WS-FIND-IDX > 0
                    ADD WSG-MNY-AMT(WS-J) TO WA-MNY-DAILY-DEBIT(WS-FIND-IDX)
                        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                    END-ADD
                END-IF
            ELSE
                MOVE WSG-CR-ACCT(WS-J) TO WS-P-ACCT
                MOVE WSG-DR-ACCT(WS-J) TO WS-P-COUNTER
                MOVE "-"               TO WS-P-SIGN
            END-IF
            PERFORM EMIT-JOURNAL-LEG
            ADD 1 TO WS-RECS-POSTED
        END-IF
    END-PERFORM
    .

HANDLE-HLD.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WSG-MNY-AMT(WS-I) <= 0
        PERFORM REJECT-CURR-E017
        EXIT PARAGRAPH
    END-IF

    *> Check duplicate hold ID
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HOLD-CNT
        IF WH-ID(WS-J) = WSG-TXN-REF(WS-I)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E021" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Duplicate escrow hold ID" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    END-PERFORM

    MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE WS-FIND-IDX TO WS-DR-IDX
    MOVE WSG-CR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE WS-FIND-IDX TO WS-CR-IDX

    IF WS-DR-IDX = 0 OR WS-CR-IDX = 0 OR WS-ESC-IDX = 0
        PERFORM REJECT-CURR-E010
        EXIT PARAGRAPH
    END-IF
    IF WS-HOLD-CNT >= 256
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E021" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow hold register at capacity" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WA-STATUS(WS-DR-IDX) = "F"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E011" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Debit account frozen for escrow hold" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WA-STATUS(WS-DR-IDX) NOT = "A"
        OR (WA-STATUS(WS-CR-IDX) NOT = "A" AND WA-STATUS(WS-CR-IDX) NOT = "F")
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E012" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Account suspended or closed for escrow hold" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WA-AGENT-ID(WS-DR-IDX) NOT = WS-CUR-AGENT
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E013" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Unauthorized escrow hold payer" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND ((WA-MNY-TXN-LIMIT(WS-DR-IDX) > 0 AND WSG-MNY-AMT(WS-I) > WA-MNY-TXN-LIMIT(WS-DR-IDX))
          OR (WA-MNY-HITL-LIMIT(WS-DR-IDX) > 0 AND WSG-MNY-AMT(WS-I) > WA-MNY-HITL-LIMIT(WS-DR-IDX)))
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E014" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow hold exceeds single-txn or HITL limit" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    ADD WA-MNY-DAILY-DEBIT(WS-DR-IDX) WSG-MNY-AMT(WS-I) GIVING WS-MNY-PROJ-DAILY
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-ADD
    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WA-MNY-DAILY-LIMIT(WS-DR-IDX) > 0
        AND WS-MNY-PROJ-DAILY > WA-MNY-DAILY-LIMIT(WS-DR-IDX)
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E015" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow hold exceeds daily velocity limit" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-MNY-FEE-CALC
    IF WSG-FEE-CODE(WS-I) NOT = "NONE" AND WS-CUR-AGENT NOT = "OPERATOR"
        MOVE "HLD" TO WS-P-CODE
        MOVE WSG-MNY-AMT(WS-I) TO WS-P-MNY-AMT
        PERFORM COMPUTE-TXN-FEE
    END-IF

    IF WA-CLASS(WS-DR-IDX) = 2
        ADD WA-MNY-WORK-BAL(WS-DR-IDX) WSG-MNY-AMT(WS-I) GIVING WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        ADD WS-MNY-FEE-CALC TO WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        IF WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-DR-IDX)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E016" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Insufficient funds for escrow hold" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    END-IF

    *> Lock funds on-ledger: DR payer, CR 29000000 Escrow Liability
    MOVE WSG-TXN-REF(WS-I) TO WS-P-REF
    MOVE "HLD"             TO WS-P-CODE
    MOVE WS-CUR-AGENT      TO WS-P-AGENT
    MOVE "ESCR"            TO WS-P-SRC
    MOVE WSG-MEMO(WS-I)    TO WS-P-MEMO

    MOVE WSG-DR-ACCT(WS-I) TO WS-P-ACCT
    MOVE 29000000          TO WS-P-COUNTER
    MOVE "+"               TO WS-P-SIGN
    MOVE WSG-MNY-AMT(WS-I) TO WS-P-MNY-AMT
    PERFORM EMIT-JOURNAL-LEG

    MOVE 29000000          TO WS-P-ACCT
    MOVE WSG-DR-ACCT(WS-I) TO WS-P-COUNTER
    MOVE "-"               TO WS-P-SIGN
    MOVE WSG-MNY-AMT(WS-I) TO WS-P-MNY-AMT
    PERFORM EMIT-JOURNAL-LEG

    IF WS-HOLD-CNT < 256
        ADD 1 TO WS-HOLD-CNT
        MOVE WSG-TXN-REF(WS-I)     TO WH-ID(WS-HOLD-CNT)
        MOVE WSG-DR-ACCT(WS-I)     TO WH-PAYER-ACCT(WS-HOLD-CNT)
        MOVE WSG-CR-ACCT(WS-I)     TO WH-PAYEE-ACCT(WS-HOLD-CNT)
        MOVE WSG-MNY-AMT(WS-I)     TO WH-MNY-AMT(WS-HOLD-CNT)
        MOVE WS-BUS-DATE           TO WH-CREATE-DATE(WS-HOLD-CNT)
        MOVE WSG-EXPIRY-DATE(WS-I) TO WH-EXPIRY-DATE(WS-HOLD-CNT)
        MOVE "O"                   TO WH-STATUS(WS-HOLD-CNT)
        MOVE WS-CUR-AGENT          TO WH-AGENT-ID(WS-HOLD-CNT)
        MOVE WSG-MEMO(WS-I)(1:56)  TO WH-MEMO(WS-HOLD-CNT)
    END-IF

    ADD WSG-MNY-AMT(WS-I) TO WA-MNY-DAILY-DEBIT(WS-DR-IDX)
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-ADD
    ADD 1 TO WS-RECS-POSTED

    IF WS-MNY-FEE-CALC > 0
        PERFORM POST-FEE-SPLIT
    END-IF
    .

HANDLE-CAP.
    MOVE 1 TO WSG-DONE(WS-I)
    MOVE 0 TO WS-HOLD-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HOLD-CNT
        IF WH-ID(WS-J) = WSG-TXN-REF(WS-I) AND WH-STATUS(WS-J) = "O"
            MOVE WS-J TO WS-HOLD-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-HOLD-IDX = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E020" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow hold ID not found or not open" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WH-AGENT-ID(WS-HOLD-IDX) NOT = WS-CUR-AGENT
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E022" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Unauthorized escrow capture" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE "C" TO WH-STATUS(WS-HOLD-IDX)
    MOVE WH-ID(WS-HOLD-IDX)         TO WS-P-REF
    MOVE "CAP"                      TO WS-P-CODE
    MOVE WS-CUR-AGENT               TO WS-P-AGENT
    MOVE "ESCR"                     TO WS-P-SRC
    MOVE WSG-MEMO(WS-I)             TO WS-P-MEMO
    MOVE WH-MNY-AMT(WS-HOLD-IDX)    TO WS-P-MNY-AMT

    MOVE 29000000                   TO WS-P-ACCT
    MOVE WH-PAYEE-ACCT(WS-HOLD-IDX) TO WS-P-COUNTER
    MOVE "+"                        TO WS-P-SIGN
    PERFORM EMIT-JOURNAL-LEG

    MOVE WH-PAYEE-ACCT(WS-HOLD-IDX) TO WS-P-ACCT
    MOVE 29000000                   TO WS-P-COUNTER
    MOVE "-"                        TO WS-P-SIGN
    PERFORM EMIT-JOURNAL-LEG
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-REL.
    MOVE 1 TO WSG-DONE(WS-I)
    MOVE 0 TO WS-HOLD-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HOLD-CNT
        IF WH-ID(WS-J) = WSG-TXN-REF(WS-I) AND WH-STATUS(WS-J) = "O"
            MOVE WS-J TO WS-HOLD-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-HOLD-IDX = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E020" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow hold ID not found or not open" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    MOVE WH-PAYEE-ACCT(WS-HOLD-IDX) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    IF WS-CUR-AGENT NOT = "OPERATOR"
        AND WH-AGENT-ID(WS-HOLD-IDX) NOT = WS-CUR-AGENT
        AND (WS-FIND-IDX = 0 OR WA-AGENT-ID(WS-FIND-IDX) NOT = WS-CUR-AGENT)
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E022" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Unauthorized escrow release" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE "R" TO WH-STATUS(WS-HOLD-IDX)
    MOVE WH-ID(WS-HOLD-IDX)         TO WS-P-REF
    MOVE "REL"                      TO WS-P-CODE
    MOVE WS-CUR-AGENT               TO WS-P-AGENT
    MOVE "ESCR"                     TO WS-P-SRC
    MOVE WSG-MEMO(WS-I)             TO WS-P-MEMO
    MOVE WH-MNY-AMT(WS-HOLD-IDX)    TO WS-P-MNY-AMT

    MOVE 29000000                   TO WS-P-ACCT
    MOVE WH-PAYER-ACCT(WS-HOLD-IDX) TO WS-P-COUNTER
    MOVE "+"                        TO WS-P-SIGN
    PERFORM EMIT-JOURNAL-LEG

    MOVE WH-PAYER-ACCT(WS-HOLD-IDX) TO WS-P-ACCT
    MOVE 29000000                   TO WS-P-COUNTER
    MOVE "-"                        TO WS-P-SIGN
    PERFORM EMIT-JOURNAL-LEG
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-APR.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        PERFORM REJECT-CURR-E031
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-PEND-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
        IF WP-ID(WS-J) = WSG-TXN-REF(WS-I) AND WP-STATUS(WS-J) = "P"
            MOVE WS-J TO WS-PEND-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-PEND-IDX = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E030" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Pending HITL approval ID not found or not pending" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE WP-DR-ACCT(WS-PEND-IDX) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE WS-FIND-IDX TO WS-DR-IDX
    MOVE WP-CR-ACCT(WS-PEND-IDX) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE WS-FIND-IDX TO WS-CR-IDX
    IF WS-DR-IDX = 0 OR WS-CR-IDX = 0
        PERFORM REJECT-CURR-E010
        EXIT PARAGRAPH
    END-IF
    IF WA-STATUS(WS-DR-IDX) NOT = "A"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E011" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Debit account no longer active for HITL approval" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WA-STATUS(WS-CR-IDX) NOT = "A" AND WA-STATUS(WS-CR-IDX) NOT = "F"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E012" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Credit account suspended or closed for HITL approval" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WA-CLASS(WS-DR-IDX) = 2
        ADD WA-MNY-WORK-BAL(WS-DR-IDX) WP-MNY-AMT(WS-PEND-IDX) GIVING WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        IF WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-DR-IDX)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E016" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Insufficient funds when posting approved HITL item" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    END-IF

    MOVE "A" TO WP-STATUS(WS-PEND-IDX)
    MOVE WP-ID(WS-PEND-IDX)       TO WS-P-REF
    MOVE "APR"                    TO WS-P-CODE
    MOVE WP-AGENT-ID(WS-PEND-IDX) TO WS-P-AGENT
    MOVE "HITL"                   TO WS-P-SRC
    MOVE WP-MEMO(WS-PEND-IDX)     TO WS-P-MEMO
    MOVE WP-MNY-AMT(WS-PEND-IDX)  TO WS-P-MNY-AMT

    MOVE WP-DR-ACCT(WS-PEND-IDX)  TO WS-P-ACCT
    MOVE WP-CR-ACCT(WS-PEND-IDX)  TO WS-P-COUNTER
    MOVE "+"                      TO WS-P-SIGN
    PERFORM EMIT-JOURNAL-LEG

    MOVE WP-CR-ACCT(WS-PEND-IDX)  TO WS-P-ACCT
    MOVE WP-DR-ACCT(WS-PEND-IDX)  TO WS-P-COUNTER
    MOVE "-"                      TO WS-P-SIGN
    PERFORM EMIT-JOURNAL-LEG
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-REJ-HITL.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        PERFORM REJECT-CURR-E031
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-PEND-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
        IF WP-ID(WS-J) = WSG-TXN-REF(WS-I) AND WP-STATUS(WS-J) = "P"
            MOVE WS-J TO WS-PEND-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-PEND-IDX = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E030" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Pending HITL approval ID not found or not pending" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    MOVE "D" TO WP-STATUS(WS-PEND-IDX)
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-FRZ-UFR.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        PERFORM REJECT-CURR-E031
        EXIT PARAGRAPH
    END-IF
    MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    IF WS-FIND-IDX = 0
        PERFORM REJECT-CURR-E010
        EXIT PARAGRAPH
    END-IF
    IF WSG-TXN-CODE(WS-I) = "FRZ"
        IF WA-STATUS(WS-FIND-IDX) = "C"
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E012" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Cannot freeze a closed account" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        MOVE "F" TO WA-STATUS(WS-FIND-IDX)
    ELSE
        IF WA-STATUS(WS-FIND-IDX) = "C"
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E012" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Cannot unfreeze a closed account" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        MOVE "A" TO WA-STATUS(WS-FIND-IDX)
    END-IF
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-OPN.
    *> OPERATOR-only dynamic account opening (20xxxxxx operating or 21xxxxxx reserve).
    *> Inserts into WS-ACCT-TBL in strictly ascending WA-ACCT-ID order.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        PERFORM REJECT-CURR-E031
        EXIT PARAGRAPH
    END-IF
    IF WS-ACCT-CNT >= 256
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E021" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Account master at 256-account capacity" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WSG-DR-ACCT(WS-I) < 20000001 OR WSG-DR-ACCT(WS-I) > 21999999
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E008" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "New agent account must be in 20000001..21999999 range" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    IF WS-FIND-IDX > 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E021" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Account ID already exists" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF FUNCTION TRIM(WSG-MEMO(WS-I)(1:12)) = SPACES
        OR FUNCTION TRIM(WSG-MEMO(WS-I)(1:12)) = "SYSTEM"
        OR FUNCTION TRIM(WSG-MEMO(WS-I)(1:12)) = "OPERATOR"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E008" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Invalid agent ID for OPN account" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> Find sorted insertion index WS-OPN-POS
    COMPUTE WS-OPN-POS = WS-ACCT-CNT + 1
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-ACCT-CNT
        IF WA-ACCT-ID(WS-J) > WSG-DR-ACCT(WS-I)
            MOVE WS-J TO WS-OPN-POS
            EXIT PERFORM
        END-IF
    END-PERFORM

    *> Shift entries >= WS-OPN-POS up by 1
    PERFORM VARYING WS-SHIFT-IDX FROM WS-ACCT-CNT BY -1
            UNTIL WS-SHIFT-IDX < WS-OPN-POS
        MOVE WS-ACCT-ITEM(WS-SHIFT-IDX) TO WS-ACCT-ITEM(WS-SHIFT-IDX + 1)
    END-PERFORM
    ADD 1 TO WS-ACCT-CNT

    *> Adjust cached indices shifted by insertion
    IF WS-ESC-IDX >= WS-OPN-POS
        ADD 1 TO WS-ESC-IDX
    END-IF
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-AGENT-CNT
        IF WAGT-PRIM-IDX(WS-J) >= WS-OPN-POS
            ADD 1 TO WAGT-PRIM-IDX(WS-J)
        END-IF
    END-PERFORM
    IF WS-CUR-PRIM-IDX >= WS-OPN-POS
        ADD 1 TO WS-CUR-PRIM-IDX
    END-IF

    INITIALIZE WS-ACCT-ITEM(WS-OPN-POS)
    MOVE WSG-DR-ACCT(WS-I)        TO WA-ACCT-ID(WS-OPN-POS)
    MOVE WSG-MEMO(WS-I)(1:12)     TO WA-AGENT-ID(WS-OPN-POS)
    MOVE WSG-MEMO(WS-I)(13:24)    TO WA-ACCT-NAME(WS-OPN-POS)
    MOVE 2                        TO WA-CLASS(WS-OPN-POS)
    IF WSG-MEMO(WS-I)(37:4) = "RSRV"
        MOVE "RSRV" TO WA-TIER(WS-OPN-POS)
    ELSE
        MOVE "OPER" TO WA-TIER(WS-OPN-POS)
    END-IF
    MOVE "A"                      TO WA-STATUS(WS-OPN-POS)
    MOVE 0                        TO WA-MNY-OPEN-BAL(WS-OPN-POS)
                                     WA-MNY-WORK-BAL(WS-OPN-POS)
                                     WA-MNY-CLOSE-BAL(WS-OPN-POS)
                                     WA-MNY-DAILY-DEBIT(WS-OPN-POS)
                                     WA-MNY-POST-NET(WS-OPN-POS)
    MOVE WSG-MNY-AMT(WS-I)        TO WA-MNY-TXN-LIMIT(WS-OPN-POS)
    *> Parse optional whole-dollar credit/daily/HITL limits from memo(41..64)
    MOVE 0 TO WA-MNY-CREDIT-LIMIT(WS-OPN-POS)
              WA-MNY-DAILY-LIMIT(WS-OPN-POS)
              WA-MNY-HITL-LIMIT(WS-OPN-POS)
    IF WSG-MEMO(WS-I)(41:8) IS NUMERIC
        MOVE WSG-MEMO(WS-I)(41:8) TO WS-OPN-NUM-TMP
        MOVE WS-OPN-NUM-TMP       TO WA-MNY-CREDIT-LIMIT(WS-OPN-POS)
    END-IF
    IF WSG-MEMO(WS-I)(49:8) IS NUMERIC
        MOVE WSG-MEMO(WS-I)(49:8) TO WS-OPN-NUM-TMP
        MOVE WS-OPN-NUM-TMP       TO WA-MNY-DAILY-LIMIT(WS-OPN-POS)
    END-IF
    IF WSG-MEMO(WS-I)(57:8) IS NUMERIC
        MOVE WSG-MEMO(WS-I)(57:8) TO WS-OPN-NUM-TMP
        MOVE WS-OPN-NUM-TMP       TO WA-MNY-HITL-LIMIT(WS-OPN-POS)
    END-IF
    MOVE 0                        TO WA-LAST-SEQ(WS-OPN-POS)
                                     WA-NEW-SEQ(WS-OPN-POS)
                                     WA-POST-COUNT(WS-OPN-POS)
    MOVE WS-BUS-DATE              TO WA-OPEN-DATE(WS-OPN-POS)
                                     WA-LAST-POST-DATE(WS-OPN-POS)
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-LIM.
    *> OPERATOR-only dynamic guardrail update (FEE-CODE = TXN / DAY / HITL / CRDT)
    MOVE 1 TO WSG-DONE(WS-I)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        PERFORM REJECT-CURR-E031
        EXIT PARAGRAPH
    END-IF
    MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    IF WS-FIND-IDX = 0
        PERFORM REJECT-CURR-E010
        EXIT PARAGRAPH
    END-IF
    EVALUATE FUNCTION TRIM(WSG-FEE-CODE(WS-I))
        WHEN "TXN"
            MOVE WSG-MNY-AMT(WS-I) TO WA-MNY-TXN-LIMIT(WS-FIND-IDX)
        WHEN "DAY"
            MOVE WSG-MNY-AMT(WS-I) TO WA-MNY-DAILY-LIMIT(WS-FIND-IDX)
        WHEN "HITL"
            MOVE WSG-MNY-AMT(WS-I) TO WA-MNY-HITL-LIMIT(WS-FIND-IDX)
        WHEN "CRDT"
            MOVE WSG-MNY-AMT(WS-I) TO WA-MNY-CREDIT-LIMIT(WS-FIND-IDX)
        WHEN OTHER
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E008" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Invalid LIM policy selector (expected TXN, DAY, HITL, or CRDT)"
                TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
    END-EVALUATE
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-CLS.
    *> OPERATOR-only safe account closure: requires balance = 0.00 & 0 open holds.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        PERFORM REJECT-CURR-E031
        EXIT PARAGRAPH
    END-IF
    MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    IF WS-FIND-IDX = 0
        PERFORM REJECT-CURR-E010
        EXIT PARAGRAPH
    END-IF
    IF WA-AGENT-ID(WS-FIND-IDX) = "SYSTEM"
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E032" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "System accounts cannot be closed" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WA-MNY-WORK-BAL(WS-FIND-IDX) NOT = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E032" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Cannot close account with non-zero balance" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-CLS-OPEN-HLD
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HOLD-CNT
        IF WH-STATUS(WS-J) = "O"
            AND (WH-PAYER-ACCT(WS-J) = WSG-DR-ACCT(WS-I)
              OR WH-PAYEE-ACCT(WS-J) = WSG-DR-ACCT(WS-I))
            MOVE 1 TO WS-CLS-OPEN-HLD
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-CLS-OPEN-HLD = 1
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E032" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Cannot close account with active open escrow holds" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    MOVE "C" TO WA-STATUS(WS-FIND-IDX)
    ADD 1 TO WS-RECS-POSTED
    .

HANDLE-SPL-GROUP.
    *> Weighted multi-party exact split using Largest-Remainder (MATH-SPLIT).
    *> One DC-FLAG='D' row specifies payer DR-ACCT and total AMOUNT;
    *> 1..15 DC-FLAG='C' rows specify CR-ACCT and integer weight in EXPIRY-DATE.
    MOVE WSG-TXN-REF(WS-I) TO WS-CMP-REF
    MOVE 0 TO WS-SPL-DR-CNT WS-SPL-DR-ROW WS-SPL-MNY-TOT WS-SPL-CR-CNT WS-SPL-BAD
    MOVE 0 TO WS-DR-IDX

    PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J > WS-STG-CNT
        IF WSG-DONE(WS-J) = 0
            AND WSG-TXN-CODE(WS-J) = "SPL"
            AND WSG-TXN-REF(WS-J) = WS-CMP-REF
            EVALUATE WSG-DC-FLAG(WS-J)
                WHEN "D"
                    ADD 1 TO WS-SPL-DR-CNT
                    MOVE WS-J TO WS-SPL-DR-ROW
                    MOVE WSG-MNY-AMT(WS-J) TO WS-SPL-MNY-TOT
                    IF WSG-MNY-AMT(WS-J) <= 0
                        MOVE 1 TO WS-SPL-BAD
                    END-IF
                    MOVE WSG-DR-ACCT(WS-J) TO WS-FIND-ACCT
                    PERFORM FIND-ACCOUNT
                    MOVE WS-FIND-IDX TO WS-DR-IDX
                    IF WS-DR-IDX = 0
                        MOVE 1 TO WS-SPL-BAD
                    ELSE
                        IF WA-STATUS(WS-DR-IDX) NOT = "A"
                            MOVE 1 TO WS-SPL-BAD
                        END-IF
                        IF WS-CUR-AGENT NOT = "OPERATOR"
                            AND WA-AGENT-ID(WS-DR-IDX) NOT = WS-CUR-AGENT
                            MOVE 1 TO WS-SPL-BAD
                        END-IF
                    END-IF
                WHEN "C"
                    IF WS-SPL-CR-CNT >= 16 OR WSG-EXPIRY-DATE(WS-J) = 0
                        MOVE 1 TO WS-SPL-BAD
                    ELSE
                        MOVE WSG-CR-ACCT(WS-J) TO WS-FIND-ACCT
                        PERFORM FIND-ACCOUNT
                        IF WS-FIND-IDX = 0
                            MOVE 1 TO WS-SPL-BAD
                        ELSE
                            IF WA-STATUS(WS-FIND-IDX) NOT = "A"
                                AND WA-STATUS(WS-FIND-IDX) NOT = "F"
                                MOVE 1 TO WS-SPL-BAD
                            END-IF
                        END-IF
                        ADD 1 TO WS-SPL-CR-CNT
                        MOVE WSG-CR-ACCT(WS-J)     TO WS-SP-ACCT(WS-SPL-CR-CNT)
                        MOVE WSG-EXPIRY-DATE(WS-J) TO WS-SP-WT(WS-SPL-CR-CNT)
                        MOVE 0                     TO WS-SP-MNY-SHARE(WS-SPL-CR-CNT)
                    END-IF
                WHEN OTHER
                    MOVE 1 TO WS-SPL-BAD
            END-EVALUATE
        END-IF
    END-PERFORM

    IF WS-SPL-DR-CNT NOT = 1 OR WS-SPL-CR-CNT = 0 OR WS-DR-IDX = 0
        MOVE 1 TO WS-SPL-BAD
    END-IF

    *> Enforce single-txn, HITL, daily velocity, and credit limits on payer
    IF WS-SPL-BAD = 0 AND WS-CUR-AGENT NOT = "OPERATOR"
        IF (WA-MNY-TXN-LIMIT(WS-DR-IDX) > 0 AND WS-SPL-MNY-TOT > WA-MNY-TXN-LIMIT(WS-DR-IDX))
            OR (WA-MNY-HITL-LIMIT(WS-DR-IDX) > 0 AND WS-SPL-MNY-TOT > WA-MNY-HITL-LIMIT(WS-DR-IDX))
            MOVE 1 TO WS-SPL-BAD
        END-IF
        ADD WA-MNY-DAILY-DEBIT(WS-DR-IDX) WS-SPL-MNY-TOT GIVING WS-MNY-PROJ-DAILY
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        IF WA-MNY-DAILY-LIMIT(WS-DR-IDX) > 0
            AND WS-MNY-PROJ-DAILY > WA-MNY-DAILY-LIMIT(WS-DR-IDX)
            MOVE 1 TO WS-SPL-BAD
        END-IF
    END-IF
    IF WS-SPL-BAD = 0 AND WA-CLASS(WS-DR-IDX) = 2
        ADD WA-MNY-WORK-BAL(WS-DR-IDX) WS-SPL-MNY-TOT GIVING WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        IF WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-DR-IDX)
            MOVE 1 TO WS-SPL-BAD
        END-IF
    END-IF

    IF WS-SPL-BAD = 0
        MOVE WS-SPL-CR-CNT TO WS-SPLIT-CNT
        MOVE 0 TO WS-MATH-ERR
        CALL "MATH-SPLIT" USING WS-SPL-MNY-TOT WS-SPLIT-CNT WS-SPLIT-TBL WS-MATH-ERR
        IF WS-MATH-ERR NOT = 0
            MOVE 1 TO WS-SPL-BAD
        END-IF
    END-IF

    IF WS-SPL-BAD = 1
        PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J > WS-STG-CNT
            IF WSG-DONE(WS-J) = 0
                AND WSG-TXN-CODE(WS-J) = "SPL"
                AND WSG-TXN-REF(WS-J) = WS-CMP-REF
                MOVE 1 TO WSG-DONE(WS-J)
                ADD 1 TO WS-RECS-REJECTED
                MOVE "E018" TO WS-REJ-CODE-W
                MOVE WS-CMP-REF TO WS-REJ-REF-W
                MOVE WSG-REC-NO(WS-J) TO WS-REJ-REC-W
                MOVE "Weighted split group invalid or exceeds account limits"
                    TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
            END-IF
        END-PERFORM
        EXIT PARAGRAPH
    END-IF

    *> Emit balanced debit + exact largest-remainder credit legs
    MOVE WS-CMP-REF                TO WS-P-REF
    MOVE "SPL"                     TO WS-P-CODE
    MOVE WS-CUR-AGENT              TO WS-P-AGENT
    MOVE "INBX"                    TO WS-P-SRC
    MOVE WSG-MEMO(WS-SPL-DR-ROW)   TO WS-P-MEMO
    MOVE WSG-DR-ACCT(WS-SPL-DR-ROW) TO WS-P-ACCT
    MOVE WS-SP-ACCT(1)             TO WS-P-COUNTER
    MOVE "+"                       TO WS-P-SIGN
    MOVE WS-SPL-MNY-TOT            TO WS-P-MNY-AMT
    PERFORM EMIT-JOURNAL-LEG

    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WS-SPL-CR-CNT
        IF WS-SP-MNY-SHARE(WS-K) > 0
            MOVE WS-SP-ACCT(WS-K)           TO WS-P-ACCT
            MOVE WSG-DR-ACCT(WS-SPL-DR-ROW) TO WS-P-COUNTER
            MOVE "-"                        TO WS-P-SIGN
            MOVE WS-SP-MNY-SHARE(WS-K)      TO WS-P-MNY-AMT
            PERFORM EMIT-JOURNAL-LEG
        END-IF
    END-PERFORM

    ADD WS-SPL-MNY-TOT TO WA-MNY-DAILY-DEBIT(WS-DR-IDX)
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-ADD

    PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J > WS-STG-CNT
        IF WSG-DONE(WS-J) = 0
            AND WSG-TXN-CODE(WS-J) = "SPL"
            AND WSG-TXN-REF(WS-J) = WS-CMP-REF
            MOVE 1 TO WSG-DONE(WS-J)
            ADD 1 TO WS-RECS-POSTED
        END-IF
    END-PERFORM
    .

HANDLE-REV.
    *> OPERATOR-only immutable reversal of a TXN-REF from master/journal.g<prev>.
    MOVE 1 TO WSG-DONE(WS-I)
    IF WS-CUR-AGENT NOT = "OPERATOR"
        PERFORM REJECT-CURR-E031
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-REV-CNT WS-REV-BAD WS-REV-EOF
    *> Block duplicate reversal of the same TXN-REF in one batch
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-SEEN-CNT
        IF WS-REV-SEEN-REF(WS-J) = WSG-TXN-REF(WS-I)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E021" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Duplicate reversal of same TXN-REF in one batch" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    OPEN INPUT PREV-JRN-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-REV-EOF = 1
            READ PREV-JRN-FILE INTO JRN-REC
                AT END MOVE 1 TO WS-REV-EOF
                NOT AT END
                    IF JRN-TXN-REF = WSG-TXN-REF(WS-I) AND WS-REV-CNT < 64
                        IF JRN-SOURCE = "CLSE"
                            MOVE 1 TO WS-REV-BAD
                        END-IF
                        ADD 1 TO WS-REV-CNT
                        MOVE JRN-ACCT-ID      TO WRV-ACCT(WS-REV-CNT)
                        MOVE JRN-COUNTER-ACCT TO WRV-COUNTER(WS-REV-CNT)
                        MOVE JRN-SIGN         TO WRV-SIGN(WS-REV-CNT)
                        MOVE JRN-AMOUNT       TO WRV-MNY-AMT(WS-REV-CNT)
                        MOVE JRN-MEMO         TO WRV-MEMO(WS-REV-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE PREV-JRN-FILE
    END-IF
    IF WS-REV-CNT = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E033" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Reversal target TXN-REF not found in previous generation journal"
            TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-CNT
        MOVE WRV-ACCT(WS-J) TO WS-FIND-ACCT
        PERFORM FIND-ACCOUNT
        IF WS-FIND-IDX = 0 OR WA-STATUS(WS-FIND-IDX) = "C" OR WA-STATUS(WS-FIND-IDX) = "S"
            MOVE 1 TO WS-REV-BAD
        END-IF
    END-PERFORM
    IF WS-REV-BAD = 1
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E012" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Cannot reverse transaction touching closed or suspended account"
            TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-CNT
        MOVE SPACES TO WS-P-REF
        STRING "REV-" WSG-TXN-REF(WS-I)(1:8) DELIMITED BY SIZE INTO WS-P-REF
        MOVE "REV"               TO WS-P-CODE
        MOVE "OPERATOR"          TO WS-P-AGENT
        MOVE "REVS"              TO WS-P-SRC
        MOVE WRV-ACCT(WS-J)      TO WS-P-ACCT
        MOVE WRV-COUNTER(WS-J)   TO WS-P-COUNTER
        MOVE WRV-MNY-AMT(WS-J)   TO WS-P-MNY-AMT
        IF WRV-SIGN(WS-J) = "+"
            MOVE "-" TO WS-P-SIGN
        ELSE
            MOVE "+" TO WS-P-SIGN
        END-IF
        MOVE SPACES TO WS-P-MEMO
        STRING "REVERSAL OF " FUNCTION TRIM(WSG-TXN-REF(WS-I)) " " WSG-MEMO(WS-I)(1:50)
            DELIMITED BY SIZE INTO WS-P-MEMO
        END-STRING
        PERFORM EMIT-JOURNAL-LEG
    END-PERFORM
    IF WS-REV-SEEN-CNT < 64
        ADD 1 TO WS-REV-SEEN-CNT
        MOVE WSG-TXN-REF(WS-I) TO WS-REV-SEEN-REF(WS-REV-SEEN-CNT)
    END-IF
    ADD 1 TO WS-RECS-POSTED
    .

COMPUTE-TXN-FEE.
    MOVE 0 TO WS-MNY-FEE-CALC WS-FEE-IDX
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WS-FSCHED-CNT
        IF WF-TXN-CODE(WS-K) = WS-P-CODE
            MOVE WS-K TO WS-FEE-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-FEE-IDX = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-MATH-ERR
    CALL "MATH-FEE" USING WS-P-MNY-AMT
                          WF-MNY-FLAT-FEE(WS-FEE-IDX)
                          WF-BPS-RATE(WS-FEE-IDX)
                          WF-MNY-MIN-FEE(WS-FEE-IDX)
                          WF-MNY-MAX-FEE(WS-FEE-IDX)
                          WS-MNY-FEE-CALC
                          WS-MATH-ERR
    IF WS-MATH-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
    END-IF
    .

POST-FEE-SPLIT.
    IF WS-FEE-IDX = 0 OR WS-MNY-FEE-CALC <= 0
        EXIT PARAGRAPH
    END-IF
    MOVE WF-SPLIT-CNT(WS-FEE-IDX) TO WS-SPLIT-CNT
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WS-SPLIT-CNT
        MOVE WF-SPLIT-ACCT(WS-FEE-IDX, WS-K) TO WS-SP-ACCT(WS-K)
        MOVE WF-SPLIT-WT(WS-FEE-IDX, WS-K)   TO WS-SP-WT(WS-K)
        MOVE 0                                TO WS-SP-MNY-SHARE(WS-K)
    END-PERFORM
    MOVE 0 TO WS-MATH-ERR
    CALL "MATH-SPLIT" USING WS-MNY-FEE-CALC WS-SPLIT-CNT WS-SPLIT-TBL WS-MATH-ERR
    IF WS-MATH-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    *> Debit payer for total fee
    MOVE WSG-TXN-REF(WS-I) TO WS-P-REF
    MOVE "FEE"             TO WS-P-CODE
    MOVE WS-CUR-AGENT      TO WS-P-AGENT
    MOVE "FEE "            TO WS-P-SRC
    MOVE "SCHEDULED TRANSACTION FEE" TO WS-P-MEMO
    MOVE WSG-DR-ACCT(WS-I) TO WS-P-ACCT
    MOVE WS-SP-ACCT(1)     TO WS-P-COUNTER
    MOVE "+"               TO WS-P-SIGN
    MOVE WS-MNY-FEE-CALC   TO WS-P-MNY-AMT
    PERFORM EMIT-JOURNAL-LEG

    *> Credit each split revenue account
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WS-SPLIT-CNT
        IF WS-SP-MNY-SHARE(WS-K) > 0
            MOVE WS-SP-ACCT(WS-K)      TO WS-P-ACCT
            MOVE WSG-DR-ACCT(WS-I)     TO WS-P-COUNTER
            MOVE "-"                   TO WS-P-SIGN
            MOVE WS-SP-MNY-SHARE(WS-K) TO WS-P-MNY-AMT
            PERFORM EMIT-JOURNAL-LEG
        END-IF
    END-PERFORM
    .

PROCESS-STANDING-ORDERS.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STND-CNT
        IF FUNCTION TRIM(WST-RULE(WS-I)) = "DAILY" AND WST-MNY-AMT(WS-I) > 0
            MOVE WST-DR-ACCT(WS-I) TO WS-FIND-ACCT
            PERFORM FIND-ACCOUNT
            MOVE WS-FIND-IDX TO WS-DR-IDX
            MOVE WST-CR-ACCT(WS-I) TO WS-FIND-ACCT
            PERFORM FIND-ACCOUNT
            MOVE WS-FIND-IDX TO WS-CR-IDX
            IF WS-DR-IDX > 0 AND WS-CR-IDX > 0 AND WA-STATUS(WS-CR-IDX) = "A"
                MOVE WST-ID(WS-I)      TO WS-P-REF
                MOVE "STD"             TO WS-P-CODE
                MOVE "SYSTEM"          TO WS-P-AGENT
                MOVE "STND"            TO WS-P-SRC
                MOVE WST-MEMO(WS-I)    TO WS-P-MEMO
                MOVE WST-MNY-AMT(WS-I) TO WS-P-MNY-AMT

                MOVE WST-DR-ACCT(WS-I) TO WS-P-ACCT
                MOVE WST-CR-ACCT(WS-I) TO WS-P-COUNTER
                MOVE "+"               TO WS-P-SIGN
                PERFORM EMIT-JOURNAL-LEG

                MOVE WST-CR-ACCT(WS-I) TO WS-P-ACCT
                MOVE WST-DR-ACCT(WS-I) TO WS-P-COUNTER
                MOVE "-"               TO WS-P-SIGN
                PERFORM EMIT-JOURNAL-LEG
            END-IF
        END-IF
    END-PERFORM
    .

EXPIRE-HOLDS-AND-PENDING.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-HOLD-CNT
        IF WH-STATUS(WS-I) = "O"
            AND WH-EXPIRY-DATE(WS-I) > 0
            AND WH-EXPIRY-DATE(WS-I) <= WS-BUS-DATE
            MOVE "E" TO WH-STATUS(WS-I)
            MOVE WH-ID(WS-I)          TO WS-P-REF
            MOVE "EXP"                TO WS-P-CODE
            MOVE "SYSTEM"             TO WS-P-AGENT
            MOVE "ESCR"               TO WS-P-SRC
            MOVE "AUTO-EXPIRED ESCROW HOLD RETURNED TO PAYER" TO WS-P-MEMO
            MOVE WH-MNY-AMT(WS-I)     TO WS-P-MNY-AMT

            MOVE 29000000             TO WS-P-ACCT
            MOVE WH-PAYER-ACCT(WS-I)  TO WS-P-COUNTER
            MOVE "+"                  TO WS-P-SIGN
            PERFORM EMIT-JOURNAL-LEG

            MOVE WH-PAYER-ACCT(WS-I)  TO WS-P-ACCT
            MOVE 29000000             TO WS-P-COUNTER
            MOVE "-"                  TO WS-P-SIGN
            PERFORM EMIT-JOURNAL-LEG
        END-IF
    END-PERFORM

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-PEND-CNT
        IF WP-STATUS(WS-I) = "P"
            AND WP-EXPIRY-DATE(WS-I) > 0
            AND WP-EXPIRY-DATE(WS-I) <= WS-BUS-DATE
            MOVE "E" TO WP-STATUS(WS-I)
        END-IF
    END-PERFORM
    .

ACCRUE-NIGHTLY-INTEREST.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        IF (WA-STATUS(WS-I) = "A" OR WA-STATUS(WS-I) = "F")
            AND WA-MNY-WORK-BAL(WS-I) NOT = 0
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-RATE-CNT
                IF WR-TIER(WS-J) = WA-TIER(WS-I)
                    AND ((WR-BAL-SIDE(WS-J) = "C" AND WA-MNY-WORK-BAL(WS-I) < 0)
                      OR (WR-BAL-SIDE(WS-J) = "D" AND WA-MNY-WORK-BAL(WS-I) > 0))
                    MOVE 0 TO WS-MNY-INT-OUT WS-MATH-ERR
                    MOVE 1 TO WS-INT-DAYS
                    CALL "MATH-INTEREST" USING WA-MNY-WORK-BAL(WS-I)
                                               WR-ANNUAL(WS-J)
                                               WS-INT-DAYS
                                               WS-MNY-INT-OUT
                                               WS-MATH-ERR
                    IF WS-MATH-ERR NOT = 0
                        MOVE 1 TO WS-ABORT-FLAG
                        EXIT PARAGRAPH
                    END-IF
                    IF WS-MNY-INT-OUT NOT = 0
                        MOVE "INT-ACCRUAL" TO WS-P-REF
                        MOVE "INT"         TO WS-P-CODE
                        MOVE "SYSTEM"      TO WS-P-AGENT
                        MOVE "INTR"        TO WS-P-SRC
                        IF WS-MNY-INT-OUT < 0
                            *> Deposit interest: CR customer, DR expense
                            SUBTRACT WS-MNY-INT-OUT FROM 0 GIVING WS-MNY-ABS-INT
                                ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                            END-SUBTRACT
                            MOVE "DAILY DEPOSIT INTEREST ACCRUAL" TO WS-P-MEMO
                            MOVE WS-MNY-ABS-INT       TO WS-P-MNY-AMT
                            MOVE WR-OFFSET-ACCT(WS-J) TO WS-P-ACCT
                            MOVE WA-ACCT-ID(WS-I)     TO WS-P-COUNTER
                            MOVE "+"                  TO WS-P-SIGN
                            PERFORM EMIT-JOURNAL-LEG

                            MOVE WA-ACCT-ID(WS-I)     TO WS-P-ACCT
                            MOVE WR-OFFSET-ACCT(WS-J) TO WS-P-COUNTER
                            MOVE "-"                  TO WS-P-SIGN
                            PERFORM EMIT-JOURNAL-LEG
                        ELSE
                            *> Overdraft interest: DR customer, CR revenue
                            MOVE "DAILY CREDIT LINE INTEREST CHARGE" TO WS-P-MEMO
                            MOVE WS-MNY-INT-OUT       TO WS-P-MNY-AMT
                            MOVE WA-ACCT-ID(WS-I)     TO WS-P-ACCT
                            MOVE WR-OFFSET-ACCT(WS-J) TO WS-P-COUNTER
                            MOVE "+"                  TO WS-P-SIGN
                            PERFORM EMIT-JOURNAL-LEG

                            MOVE WR-OFFSET-ACCT(WS-J) TO WS-P-ACCT
                            MOVE WA-ACCT-ID(WS-I)     TO WS-P-COUNTER
                            MOVE "-"                  TO WS-P-SIGN
                            PERFORM EMIT-JOURNAL-LEG
                        END-IF
                    END-IF
                    EXIT PERFORM
                END-IF
            END-PERFORM
        END-IF
    END-PERFORM
    .

EMIT-JOURNAL-LEG.
    ADD 1 TO WS-JRN-SEQ
    INITIALIZE JRN-REC
    MOVE WS-NEXT-GEN  TO JRN-GEN
    MOVE WS-BUS-DATE  TO JRN-BUS-DATE
    MOVE WS-JRN-SEQ   TO JRN-ENTRY-SEQ
    MOVE WS-P-REF     TO JRN-TXN-REF
    MOVE WS-P-CODE    TO JRN-TXN-CODE
    MOVE WS-P-AGENT   TO JRN-AGENT-ID
    MOVE WS-P-ACCT    TO JRN-ACCT-ID
    MOVE WS-P-COUNTER TO JRN-COUNTER-ACCT
    MOVE WS-P-SIGN    TO JRN-SIGN
    MOVE WS-P-MNY-AMT TO JRN-AMOUNT
    MOVE WS-P-SRC     TO JRN-SOURCE
    MOVE WS-P-MEMO    TO JRN-MEMO
    MOVE JRN-REC TO FD-JRN-UNSORT-REC
    WRITE FD-JRN-UNSORT-REC

    *> Maintain running working balance and transaction-balance sum
    MOVE WS-P-ACCT TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    IF WS-P-SIGN = "+"
        ADD WS-P-MNY-AMT TO WS-MNY-TXN-SUM
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-ADD
        IF WS-FIND-IDX > 0
            ADD WS-P-MNY-AMT TO WA-MNY-WORK-BAL(WS-FIND-IDX)
                ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
            END-ADD
        END-IF
    ELSE
        SUBTRACT WS-P-MNY-AMT FROM WS-MNY-TXN-SUM
            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
        END-SUBTRACT
        IF WS-FIND-IDX > 0
            SUBTRACT WS-P-MNY-AMT FROM WA-MNY-WORK-BAL(WS-FIND-IDX)
                ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
            END-SUBTRACT
        END-IF
    END-IF
    .

SORT-AND-MERGE-MASTER.
    *> Classic COBOL SORT by ascending account ID and entry sequence
    SORT SORT-WORK-FILE
        ON ASCENDING KEY SW-ACCT-ID SW-ENTRY-SEQ
        USING JRN-UNSORTED-FILE
        GIVING JRN-SORTED-FILE

    *> Sequential master + sorted-journal -> new-master merge (supports OPN/LIM/CLS)
    OPEN INPUT JRN-SORTED-FILE
    OPEN OUTPUT NEW-MASTER-FILE

    MOVE 0 TO WS-JR-EOF
    PERFORM READ-NEXT-JRN

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        INITIALIZE NM-REC
        MOVE WA-ACCT-ID(WS-I)           TO NM-ACCT-ID
        MOVE WA-AGENT-ID(WS-I)          TO NM-AGENT-ID
        MOVE WA-ACCT-NAME(WS-I)         TO NM-ACCT-NAME
        MOVE WA-CLASS(WS-I)             TO NM-CLASS
        MOVE WA-TIER(WS-I)              TO NM-TIER
        MOVE WA-STATUS(WS-I)            TO NM-STATUS
        MOVE WA-MNY-OPEN-BAL(WS-I)      TO NM-BALANCE
        MOVE WA-MNY-CREDIT-LIMIT(WS-I)  TO NM-CREDIT-LIMIT
        MOVE WA-MNY-DAILY-LIMIT(WS-I)   TO NM-DAILY-LIMIT
        MOVE WA-MNY-TXN-LIMIT(WS-I)     TO NM-TXN-LIMIT
        MOVE WA-MNY-HITL-LIMIT(WS-I)    TO NM-HITL-LIMIT
        MOVE WA-NEW-SEQ(WS-I)           TO NM-LAST-SEQ
        MOVE WA-OPEN-DATE(WS-I)         TO NM-OPEN-DATE
        MOVE WA-LAST-POST-DATE(WS-I)    TO NM-LAST-POST-DATE
        MOVE WA-POST-COUNT(WS-I)        TO NM-POST-COUNT
        MOVE 0 TO WA-MNY-POST-NET(WS-I)

        PERFORM UNTIL WS-JR-EOF = 1 OR JRN-ACCT-ID > NM-ACCT-ID
            IF JRN-ACCT-ID = NM-ACCT-ID
                MOVE JRN-AMOUNT TO WS-MNY-LEG-SIGNED
                IF JRN-SIGN = "-"
                    SUBTRACT WS-MNY-LEG-SIGNED FROM 0 GIVING WS-MNY-LEG-SIGNED
                        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                    END-SUBTRACT
                END-IF
                ADD WS-MNY-LEG-SIGNED TO NM-BALANCE
                    ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                END-ADD
                ADD WS-MNY-LEG-SIGNED TO WA-MNY-POST-NET(WS-I)
                    ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                END-ADD
                MOVE WS-BUS-DATE TO NM-LAST-POST-DATE
                ADD 1 TO NM-POST-COUNT
            END-IF
            PERFORM READ-NEXT-JRN
        END-PERFORM

        *> Invariant 7: Normalize zero balance to positive zero (+0.00)
        IF NM-BALANCE = 0
            MOVE 0 TO NM-BALANCE
        END-IF
        MOVE NM-BALANCE        TO WA-MNY-CLOSE-BAL(WS-I)
        MOVE NM-LAST-POST-DATE TO WA-LAST-POST-DATE(WS-I)
        MOVE NM-POST-COUNT     TO WA-POST-COUNT(WS-I)
        WRITE NM-REC
    END-PERFORM

    CLOSE JRN-SORTED-FILE
    CLOSE NEW-MASTER-FILE
    .

READ-NEXT-JRN.
    READ JRN-SORTED-FILE INTO JRN-REC
        AT END
            MOVE 1 TO WS-JR-EOF
            MOVE 99999999 TO JRN-ACCT-ID
    END-READ
    .

WRITE-HOLDS-PENDING-REJECTS.
    OPEN OUTPUT NEW-HOLD-FILE
    MOVE 0 TO WS-OPEN-HOLD-CNT
    MOVE 0 TO WS-MNY-ESCROW-REG
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-HOLD-CNT
        INITIALIZE HOLD-REC
        MOVE WH-ID(WS-I)          TO HOLD-ID
        MOVE WH-PAYER-ACCT(WS-I)  TO HOLD-PAYER-ACCT
        MOVE WH-PAYEE-ACCT(WS-I)  TO HOLD-PAYEE-ACCT
        MOVE WH-MNY-AMT(WS-I)     TO HOLD-AMOUNT
        MOVE WH-CREATE-DATE(WS-I) TO HOLD-CREATE-DATE
        MOVE WH-EXPIRY-DATE(WS-I) TO HOLD-EXPIRY-DATE
        MOVE WH-STATUS(WS-I)      TO HOLD-STATUS
        MOVE WH-AGENT-ID(WS-I)    TO HOLD-AGENT-ID
        MOVE WH-MEMO(WS-I)        TO HOLD-MEMO
        MOVE HOLD-REC TO FD-NEW-HOLD-REC
        WRITE FD-NEW-HOLD-REC
        IF WH-STATUS(WS-I) = "O"
            ADD 1 TO WS-OPEN-HOLD-CNT
            ADD WH-MNY-AMT(WS-I) TO WS-MNY-ESCROW-REG
                ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
            END-ADD
        END-IF
    END-PERFORM
    CLOSE NEW-HOLD-FILE

    OPEN OUTPUT NEW-PEND-FILE
    MOVE 0 TO WS-OPEN-PEND-CNT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-PEND-CNT
        INITIALIZE PEND-REC
        MOVE WP-ID(WS-I)          TO PEND-ID
        MOVE WP-AGENT-ID(WS-I)    TO PEND-AGENT-ID
        MOVE WP-DR-ACCT(WS-I)     TO PEND-DR-ACCT
        MOVE WP-CR-ACCT(WS-I)     TO PEND-CR-ACCT
        MOVE WP-MNY-AMT(WS-I)     TO PEND-AMOUNT
        MOVE WP-CREATE-DATE(WS-I) TO PEND-CREATE-DATE
        MOVE WP-EXPIRY-DATE(WS-I) TO PEND-EXPIRY-DATE
        MOVE WP-STATUS(WS-I)      TO PEND-STATUS
        MOVE WP-MEMO(WS-I)        TO PEND-MEMO
        MOVE PEND-REC TO FD-NEW-PEND-REC
        WRITE FD-NEW-PEND-REC
        IF WP-STATUS(WS-I) = "P"
            ADD 1 TO WS-OPEN-PEND-CNT
        END-IF
    END-PERFORM
    CLOSE NEW-PEND-FILE

    OPEN OUTPUT REJ-FILE
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-REJ-CNT
        INITIALIZE REJ-REC
        MOVE WS-NEXT-GEN        TO REJ-GEN
        MOVE WS-BUS-DATE        TO REJ-BUS-DATE
        MOVE WRJ-AGENT-ID(WS-I) TO REJ-AGENT-ID
        MOVE WRJ-REC-NUM(WS-I)  TO REJ-REC-NUM
        MOVE WRJ-TXN-REF(WS-I)  TO REJ-TXN-REF
        MOVE WRJ-CODE(WS-I)     TO REJ-CODE
        MOVE WRJ-DETAIL(WS-I)   TO REJ-DETAIL
        MOVE REJ-REC TO FD-REJ-REC
        WRITE FD-REJ-REC
    END-PERFORM
    CLOSE REJ-FILE
    .

PROVE-ALL-INVARIANTS.
    *> Invariant 1: Transaction balance
    IF WS-MNY-TXN-SUM NOT = 0
        MOVE "N" TO WS-INV-TXN-OK
    END-IF

    *> Invariants 2, 3, 5, 7: Trial balance, Roll-forward, Escrow conservation, Zero norm
    MOVE 0 TO WS-MNY-TRIAL-BAL WS-MNY-ESCROW-GL WS-MNY-ROUND-BAL
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        ADD WA-MNY-CLOSE-BAL(WS-I) TO WS-MNY-TRIAL-BAL
            ON SIZE ERROR MOVE "N" TO WS-INV-TB-OK
        END-ADD
        ADD WA-MNY-OPEN-BAL(WS-I) WA-MNY-POST-NET(WS-I) GIVING WS-MNY-ROLL-EXP
            ON SIZE ERROR MOVE "N" TO WS-INV-ROLL-OK
        END-ADD
        IF WS-MNY-ROLL-EXP NOT = WA-MNY-CLOSE-BAL(WS-I)
            MOVE "N" TO WS-INV-ROLL-OK
        END-IF
        IF WA-ACCT-ID(WS-I) = 29000000
            SUBTRACT WA-MNY-CLOSE-BAL(WS-I) FROM 0 GIVING WS-MNY-ESCROW-GL
                ON SIZE ERROR MOVE "N" TO WS-INV-ESCR-OK
            END-SUBTRACT
        END-IF
        IF WA-ACCT-ID(WS-I) = 39990000
            MOVE WA-MNY-CLOSE-BAL(WS-I) TO WS-MNY-ROUND-BAL
        END-IF
    END-PERFORM

    IF WS-MNY-TRIAL-BAL NOT = 0
        MOVE "N" TO WS-INV-TB-OK
    END-IF

    *> Invariant 4: Control totals conservation
    COMPUTE WS-TOT-RECS-CHK = WS-RECS-POSTED + WS-RECS-HELD
                            + WS-RECS-REJECTED + WS-RECS-SKIPPED
    IF WS-TOT-RECS-CHK NOT = WS-RECS-READ
        MOVE "N" TO WS-INV-CTRL-OK
    END-IF

    *> Invariant 5: Escrow conservation (-GL(29000000) = sum of open holds)
    IF WS-MNY-ESCROW-GL NOT = WS-MNY-ESCROW-REG
        MOVE "N" TO WS-INV-ESCR-OK
    END-IF
    .

COMPUTE-SEALS-AND-COMMIT.
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-MAST-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-MAST-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                        WS-NEW-MAST-HASH WS-SHA-ERR

    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-JRN-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-JRN-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                        WS-NEW-JRN-HASH WS-SHA-ERR

    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING WS-PREV-CHAIN-HASH "|" WS-NEXT-GEN-STR "|" WS-BUS-DATE "|"
           WS-NEW-MAST-HASH "|" WS-NEW-JRN-HASH
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE 208 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                        WS-NEW-CHAIN-HASH WS-SHA-ERR

    *> Write generation summary scorecard
    OPEN OUTPUT SUM-FILE
    INITIALIZE SUMMARY-REC
    MOVE WS-NEXT-GEN         TO SUM-GEN-NUM
    MOVE WS-BUS-DATE         TO SUM-BUS-DATE
    MOVE WS-DRY-RUN          TO SUM-DRY-RUN
    MOVE WS-FILES-FOUND      TO SUM-FILES-FOUND
    MOVE WS-FILES-MISSING    TO SUM-FILES-MISSING
    MOVE WS-FILES-SKIPPED    TO SUM-FILES-SKIPPED
    MOVE WS-FILES-REJECTED   TO SUM-FILES-REJECTED
    MOVE WS-RECS-READ        TO SUM-RECS-READ
    MOVE WS-RECS-POSTED      TO SUM-RECS-POSTED
    MOVE WS-RECS-HELD        TO SUM-RECS-HELD
    MOVE WS-RECS-REJECTED    TO SUM-RECS-REJECTED
    MOVE WS-RECS-SKIPPED     TO SUM-RECS-SKIPPED
    MOVE WS-JRN-SEQ          TO SUM-JRN-LEGS
    MOVE WS-INV-TXN-OK       TO SUM-INV-TXN-OK
    MOVE WS-INV-TB-OK        TO SUM-INV-TB-OK
    MOVE WS-INV-ROLL-OK      TO SUM-INV-ROLL-OK
    MOVE WS-INV-CTRL-OK      TO SUM-INV-CTRL-OK
    MOVE WS-INV-ESCR-OK      TO SUM-INV-ESCR-OK
    MOVE WS-INV-HASH-OK      TO SUM-INV-HASH-OK
    MOVE WS-INV-ZERO-OK      TO SUM-INV-ZERO-OK
    MOVE WS-MNY-TRIAL-BAL    TO SUM-MNY-TRIAL-BAL
    MOVE WS-MNY-ESCROW-GL    TO SUM-MNY-ESCROW-GL
    MOVE WS-MNY-ESCROW-REG   TO SUM-MNY-ESCROW-REG
    MOVE WS-MNY-ROUND-BAL    TO SUM-MNY-ROUND-BAL
    MOVE WS-PREV-CHAIN-HASH  TO SUM-PREV-CHAIN-HASH
    MOVE WS-NEW-MAST-HASH    TO SUM-MAST-HASH
    MOVE WS-NEW-JRN-HASH     TO SUM-JRN-HASH
    MOVE WS-NEW-CHAIN-HASH   TO SUM-CHAIN-HASH
    WRITE SUMMARY-REC
    CLOSE SUM-FILE

    *> Commit control.dat ONLY if NOT DRY-RUN
    IF WS-DRY-RUN = "N"
        OPEN OUTPUT CTRL-FILE
        INITIALIZE CTRL-REC
        MOVE WS-NEXT-GEN       TO CTRL-GEN-NUM
        MOVE WS-BUS-DATE       TO CTRL-BUS-DATE
        MOVE WS-NEW-MAST-HASH  TO CTRL-MASTER-HASH
        MOVE WS-NEW-CHAIN-HASH TO CTRL-CHAIN-HASH
        MOVE WS-ACCT-CNT       TO CTRL-ACCT-COUNT
        MOVE WS-OPEN-HOLD-CNT  TO CTRL-HOLD-COUNT
        MOVE WS-OPEN-PEND-CNT  TO CTRL-PEND-COUNT
        MOVE "OK"              TO CTRL-STATUS
        WRITE CTRL-REC
        CLOSE CTRL-FILE
    END-IF
    .

WRITE-AGENT-ADVICE-FILES.
    IF WS-DRY-RUN = "Y"
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-AGENT-CNT
        IF WAGT-ID(WS-I) NOT = "OPERATOR"
            MOVE SPACES TO WS-ADV-PATH
            STRING "reports/advice/" FUNCTION TRIM(WAGT-ID(WS-I))
                   ".g" WS-NEXT-GEN-STR ".txt"
                DELIMITED BY SIZE INTO WS-ADV-PATH
            END-STRING
            OPEN OUTPUT ADV-FILE
            IF WS-FSTAT = "00"
                MOVE SPACES TO FD-ADV-REC
                STRING "LEDGERBOL SETTLEMENT ADVICE  AGENT="
                       FUNCTION TRIM(WAGT-ID(WS-I))
                       "  GEN=" WS-NEXT-GEN-STR
                       "  DATE=" WS-BUS-DATE
                    DELIMITED BY SIZE INTO FD-ADV-REC
                END-STRING
                WRITE FD-ADV-REC
                MOVE SPACES TO FD-ADV-REC
                STRING "CHAIN-SEAL=" WS-NEW-CHAIN-HASH
                    DELIMITED BY SIZE INTO FD-ADV-REC
                END-STRING
                WRITE FD-ADV-REC
                MOVE ALL "-" TO FD-ADV-REC(1:96)
                WRITE FD-ADV-REC

                PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-ACCT-CNT
                    IF WA-AGENT-ID(WS-J) = WAGT-ID(WS-I)
                        MOVE WA-MNY-OPEN-BAL(WS-J)  TO WS-DISP-MNY1
                        MOVE WA-MNY-CLOSE-BAL(WS-J) TO WS-DISP-MNY2
                        IF WA-STATUS(WS-J) = "A"
                            SUBTRACT WA-MNY-CLOSE-BAL(WS-J) FROM WA-MNY-CREDIT-LIMIT(WS-J)
                                GIVING WS-MNY-AVAIL
                                ON SIZE ERROR MOVE 0 TO WS-MNY-AVAIL
                            END-SUBTRACT
                        ELSE
                            MOVE 0 TO WS-MNY-AVAIL
                        END-IF
                        MOVE WS-MNY-AVAIL           TO WS-DISP-MNY3
                        MOVE WA-NEW-SEQ(WS-J)       TO WS-DISP-SEQ
                        MOVE SPACES TO FD-ADV-REC
                        STRING "ACCT " WA-ACCT-ID(WS-J) " (" WA-STATUS(WS-J) ")"
                               " OPEN=" FUNCTION TRIM(WS-DISP-MNY1)
                               " CLOSE=" FUNCTION TRIM(WS-DISP-MNY2)
                               " AVAIL=" FUNCTION TRIM(WS-DISP-MNY3)
                               " LAST-SEQ=" WS-DISP-SEQ
                            DELIMITED BY SIZE INTO FD-ADV-REC
                        END-STRING
                        WRITE FD-ADV-REC
                    END-IF
                END-PERFORM

                PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REJ-CNT
                    IF WRJ-AGENT-ID(WS-J) = WAGT-ID(WS-I)
                        MOVE SPACES TO FD-ADV-REC
                        STRING "NOTICE [" WRJ-CODE(WS-J) "] REF="
                               FUNCTION TRIM(WRJ-TXN-REF(WS-J)) " "
                               FUNCTION TRIM(WRJ-DETAIL(WS-J))
                            DELIMITED BY SIZE INTO FD-ADV-REC
                        END-STRING
                        WRITE FD-ADV-REC
                    END-IF
                END-PERFORM

                CLOSE ADV-FILE
            END-IF
        END-IF
    END-PERFORM
    .

FIND-ACCOUNT.
    MOVE 0 TO WS-FIND-IDX
    PERFORM VARYING WS-F-IDX FROM 1 BY 1 UNTIL WS-F-IDX > WS-ACCT-CNT
        IF WA-ACCT-ID(WS-F-IDX) = WS-FIND-ACCT
            MOVE WS-F-IDX TO WS-FIND-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    .

RECORD-REJECT.
    IF WS-REJ-CNT < 512
        ADD 1 TO WS-REJ-CNT
        MOVE WS-CUR-AGENT  TO WRJ-AGENT-ID(WS-REJ-CNT)
        MOVE WS-REJ-REC-W  TO WRJ-REC-NUM(WS-REJ-CNT)
        MOVE WS-REJ-REF-W  TO WRJ-TXN-REF(WS-REJ-CNT)
        MOVE WS-REJ-CODE-W TO WRJ-CODE(WS-REJ-CNT)
        MOVE WS-REJ-DTL-W  TO WRJ-DETAIL(WS-REJ-CNT)
    END-IF
    .

REJECT-CURR-E010.
    ADD 1 TO WS-RECS-REJECTED
    MOVE "E010" TO WS-REJ-CODE-W
    MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
    MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
    MOVE "Unknown debit or credit account" TO WS-REJ-DTL-W
    PERFORM RECORD-REJECT
    .

REJECT-CURR-E017.
    ADD 1 TO WS-RECS-REJECTED
    MOVE "E017" TO WS-REJ-CODE-W
    MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
    MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
    MOVE "Transaction amount must be strictly positive" TO WS-REJ-DTL-W
    PERFORM RECORD-REJECT
    .

REJECT-CURR-E031.
    ADD 1 TO WS-RECS-REJECTED
    MOVE "E031" TO WS-REJ-CODE-W
    MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
    MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
    MOVE "Operator-only transaction code submitted by non-operator" TO WS-REJ-DTL-W
    PERFORM RECORD-REJECT
    .
