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
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS TEXT-ONLY IS X"20" THRU X"FF"
    CLASS PLAIN-ASCII IS X"20" THRU X"7E".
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
    SELECT SORT-WORK-FILE ASSIGN TO WS-SORT-WRK-PATH.
    SELECT REJ-FILE ASSIGN TO WS-NEW-REJ-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO WS-NEW-SUM-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT ADV-FILE ASSIGN TO WS-ADV-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT PQ-KEYS-FILE ASSIGN TO "schedules/pq-keys.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT QUORUM-FILE ASSIGN TO "schedules/quorum.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SIG-FILE ASSIGN TO WS-SIG-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-SIG-STAT.
    SELECT OLD-HTLC-FILE ASSIGN TO WS-OLD-HTLC-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-HTLC-FILE ASSIGN TO WS-NEW-HTLC-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MERK-FILE ASSIGN TO WS-NEW-MERK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT LOCK-FILE ASSIGN TO "master/batch.lock"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-LOCK-STAT.
    SELECT HWM-FILE ASSIGN TO "/proc/self/status"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-HWM-STAT.
    SELECT PAST-JRN-FILE ASSIGN TO WS-PAST-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OLD-REPLAY-FILE ASSIGN TO WS-OLD-REPLAY-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-REPLAY-FILE ASSIGN TO WS-NEW-REPLAY-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT PQ-SNAP-FILE ASSIGN TO WS-NEW-PQSNAP-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-RATE-FILE ASSIGN TO WS-NEW-RATES-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-FEE-FILE ASSIGN TO WS-NEW-FEES-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-STND-FILE ASSIGN TO WS-NEW-STND-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MANIFEST-FILE ASSIGN TO WS-NEW-MANIF-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT METRICS-FILE ASSIGN TO WS-NEW-METRIC-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT PQ-POLICY-FILE ASSIGN TO "schedules/pq-policy.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT REVOKED-FILE ASSIGN TO "schedules/revoked.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT REPEAT-FILE ASSIGN TO "schedules/repeat-hold.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OLD-RPT-FILE ASSIGN TO WS-OLD-RPT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-RPT-FILE ASSIGN TO WS-NEW-RPT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OLD-GRP-FILE ASSIGN TO WS-OLD-GRP-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-GRP-FILE ASSIGN TO WS-NEW-GRP-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SEAL-CFG-FILE ASSIGN TO "schedules/seal-inputs.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OLD-INBOX-FILE ASSIGN TO WS-OLD-INBOX-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT NEW-INBOX-FILE ASSIGN TO WS-NEW-INBOX-PATH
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

FD  PQ-KEYS-FILE.
01  FD-PQ-REC                 PIC X(128).

FD  QUORUM-FILE.
01  FD-QRM-REC                PIC X(128).

FD  SIG-FILE.
01  FD-SIG-REC                PIC X(160).

FD  OLD-HTLC-FILE.
01  FD-OLD-HTLC-REC           PIC X(80).

FD  NEW-HTLC-FILE.
01  FD-NEW-HTLC-REC           PIC X(80).

FD  MERK-FILE.
01  FD-MERK-REC               PIC X(160).

FD  LOCK-FILE.
01  FD-LOCK-REC               PIC X(128).

FD  HWM-FILE.
01  FD-HWM-REC                PIC X(256).

FD  PAST-JRN-FILE.
01  FD-PAST-JRN-REC           PIC X(160).

FD  OLD-REPLAY-FILE.
01  FD-OLD-REPLAY-REC         PIC X(128).

FD  NEW-REPLAY-FILE.
01  FD-NEW-REPLAY-REC         PIC X(128).

FD  PQ-SNAP-FILE.
01  FD-PQ-SNAP-REC            PIC X(128).

FD  NEW-RATE-FILE.
01  FD-NEW-RATE-REC           PIC X(64).

FD  NEW-FEE-FILE.
01  FD-NEW-FEE-REC            PIC X(96).

FD  NEW-STND-FILE.
01  FD-NEW-STND-REC           PIC X(128).

FD  MANIFEST-FILE.
01  FD-MANIF-REC              PIC X(160).

FD  METRICS-FILE.
01  FD-METRIC-REC             PIC X(160).

FD  PQ-POLICY-FILE.
01  FD-POL-REC                PIC X(128).

FD  REVOKED-FILE.
01  FD-REV-REC                PIC X(128).

FD  REPEAT-FILE.
01  FD-RPT-REC                PIC X(64).

FD  OLD-RPT-FILE.
01  FD-OLD-RPT-REC            PIC X(64).

FD  NEW-RPT-FILE.
01  FD-NEW-RPT-REC            PIC X(64).

FD  OLD-GRP-FILE.
01  FD-OLD-GRP-REC            PIC X(256).

FD  NEW-GRP-FILE.
01  FD-NEW-GRP-REC            PIC X(256).

FD  SEAL-CFG-FILE.
01  FD-SEAL-CFG-REC           PIC X(64).

FD  OLD-INBOX-FILE.
01  FD-OLD-INBOX-REC          PIC X(256).

FD  NEW-INBOX-FILE.
01  FD-NEW-INBOX-REC          PIC X(256).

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
01  WS-CALC-OVER              PIC 9 VALUE 0.
01  WS-LOCK-OPEN              PIC X(4) VALUE SPACES.
01  WS-PEND-HEX               PIC X(64) VALUE SPACES.
01  WS-REPLAY-DUE             PIC 9 VALUE 0.
01  WS-CFG-LINES              PIC 9(9) COMP-5 VALUE 0.
01  WS-CFG-READS              PIC 9(9) COMP-5 VALUE 0.
01  WS-CFG-CUT                PIC 9 VALUE 0.
01  WS-CFG-SKIP               PIC 9 VALUE 0.
01  WS-CFG-CH                 PIC X(1) VALUE SPACE.
01  WS-CFG-NAME               PIC X(12) VALUE SPACES.
01  WS-CFG-WEIGHT             PIC 9(6) COMP-5 VALUE 0.
01  WS-CFG-KNOWN              PIC 9 VALUE 0.
01  WS-SIG-ENDED              PIC 9 VALUE 0.
01  WS-SIG-LINES              PIC 9(9) COMP-5 VALUE 0.
01  WS-REV-REFUSE             PIC 9 VALUE 0.
01  WS-OPEN-NOW               PIC 9(4) COMP-5 VALUE 0.
01  WS-DROP-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-DROP-ID                PIC X(12) VALUE SPACES.
01  WS-PAYER-OWNER            PIC X(12) VALUE SPACES.
*> A projection too large to hold is above every limit, so it takes this value
*> and the ordinary limit check refuses the one transaction. Only totals that
*> already passed those checks may stop the batch.
01  WS-MNY-TOP                PIC S9(13)V99 COMP-3 VALUE 9999999999999.99.

*> Command line and generation paths
01  WS-CMD-LINE               PIC X(128) VALUE SPACES.
01  WS-TOK1                   PIC X(32) VALUE SPACES.
01  WS-TOK2                   PIC X(32) VALUE SPACES.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-VAL                PIC X(256) VALUE SPACES.
01  WS-ARG-UP                 PIC X(256) VALUE SPACES.
01  WS-DATE-SEEN              PIC 9 VALUE 0.
01  WS-DRY-SEEN               PIC 9 VALUE 0.
01  WS-SEAL-OPT               PIC 9 VALUE 0.
01  WS-EXPECT-OUTDIR          PIC 9 VALUE 0.
01  WS-OUT-DIR                PIC X(192) VALUE SPACES.
01  WS-DRY-RUN                PIC X(1) VALUE "N".
01  WS-LOCK-STAT              PIC XX VALUE SPACES.
01  WS-LOCK-HELD              PIC 9 VALUE 0.
01  WS-MUTEX                  PIC 9 VALUE 0.
01  WS-MUTEX-OP               PIC X(1) VALUE "T".
01  WS-END-RC                 PIC S9(4) COMP-5 VALUE 0.
01  WS-OPEN-OK                PIC 9 VALUE 0.
01  WS-OPEN-WHY               PIC X(64) VALUE SPACES.
01  WS-SORT-WRK-PATH          PIC X(256) VALUE "master/sort.wrk".
01  WS-OLD-REPLAY-PATH        PIC X(256) VALUE SPACES.
01  WS-NEW-REPLAY-PATH        PIC X(256) VALUE SPACES.
01  WS-NEW-PQSNAP-PATH        PIC X(256) VALUE SPACES.
01  WS-NEW-RATES-PATH         PIC X(256) VALUE SPACES.
01  WS-NEW-FEES-PATH          PIC X(256) VALUE SPACES.
01  WS-NEW-STND-PATH          PIC X(256) VALUE SPACES.
01  WS-OLD-RPT-PATH           PIC X(256) VALUE SPACES.
01  WS-NEW-RPT-PATH           PIC X(256) VALUE SPACES.
01  WS-OLD-GRP-PATH           PIC X(256) VALUE SPACES.
01  WS-NEW-GRP-PATH           PIC X(256) VALUE SPACES.
01  WS-OLD-INBOX-PATH         PIC X(256) VALUE SPACES.
01  WS-NEW-INBOX-PATH         PIC X(256) VALUE SPACES.
01  WS-NEW-MANIF-PATH         PIC X(256) VALUE SPACES.
01  WS-NEW-METRIC-PATH        PIC X(256) VALUE SPACES.
01  WS-REPLAY-CNT             PIC 9(4) COMP-5 VALUE 0.
01  WS-REPLAY-TBL.
    05 WS-REPLAY-ITEM OCCURS 256 TIMES.
       10 WRP-AGENT-ID        PIC X(12).
       10 WRP-SEQ             PIC 9(6).
       10 WRP-HASH            PIC X(64).
*> The files this close accepts. A key rotation does not touch this list.
01  WS-ACC-CNT                PIC 9(3) COMP-5 VALUE 0.
01  WS-DISP-ACC               PIC 9(3) VALUE 0.
01  WS-ACC-TBL.
    05 WS-ACC-ITEM OCCURS 64 TIMES.
       10 WAC-AGENT-ID        PIC X(12).
       10 WAC-SEQ             PIC 9(6).
       10 WAC-HASH            PIC X(64).
01  WS-CUR-INB-HASH           PIC X(64) VALUE SPACES.
01  WS-REPLAY-MATCH           PIC 9 VALUE 0.
01  WS-MF-H-HOLD              PIC X(64) VALUE SPACES.
01  WS-MF-H-PEND              PIC X(64) VALUE SPACES.
01  WS-MF-H-REJ               PIC X(64) VALUE SPACES.
01  WS-MF-H-HTLC              PIC X(64) VALUE SPACES.
01  WS-MF-H-MERK              PIC X(64) VALUE SPACES.
01  WS-MF-H-PQ                PIC X(64) VALUE SPACES.
01  WS-MF-H-RPL               PIC X(64) VALUE SPACES.
01  WS-MF-H-SUM               PIC X(64) VALUE SPACES.
01  WS-MF-H-RATES             PIC X(64) VALUE SPACES.
01  WS-MF-H-FEES              PIC X(64) VALUE SPACES.
01  WS-MF-H-STND              PIC X(64) VALUE SPACES.
01  WS-MF-H-RPT               PIC X(64) VALUE SPACES.
01  WS-MF-H-GRP               PIC X(64) VALUE SPACES.
01  WS-MF-H-INBOX             PIC X(64) VALUE SPACES.
01  WS-MF-SEAL                PIC X(64) VALUE SPACES.
01  WS-USE-MF-V3              PIC 9 VALUE 0.
01  WS-USE-MF-V4              PIC 9 VALUE 0.
01  WS-SEAL-CFG-SEEN          PIC 9 VALUE 0.
01  WS-SEAL-CFG-VAL           PIC X(8) VALUE SPACES.
01  WS-IB-FILE-CNT            PIC 9(4) VALUE 0.
01  WS-IB-HAS-TXN-TBL.
    05 WS-IB-HAS-TXN          PIC 9 OCCURS 64 TIMES VALUE 0.
    05 WS-IB-HAS-SIG          PIC 9 OCCURS 64 TIMES VALUE 0.
01  WS-IB-TXN-HASH            PIC X(64) VALUE SPACES.
01  WS-IB-SIG-HASH            PIC X(64) VALUE SPACES.
01  WS-IB-TXN-RECS            PIC 9(6) VALUE 0.
01  WS-IB-SIG-RECS            PIC 9(6) VALUE 0.
01  WS-IB-CUR-RECS            PIC 9(6) VALUE 0.
01  WS-IB-TAG                 PIC X(1) VALUE "T".
01  WS-IB-HEX-TAG             PIC X(1) VALUE "X".
01  WS-IB-SRC-PATH            PIC X(256) VALUE SPACES.
01  WS-IB-BLK-OP              PIC X(1) VALUE "O".
01  WS-IB-BLK-PATH            PIC X(512) VALUE SPACES.
01  WS-IB-BLK-BUF             PIC X(4096) VALUE SPACES.
01  WS-IB-BLK-LEN             USAGE BINARY-LONG UNSIGNED VALUE 0.
01  WS-IB-BLK-ERR             PIC 9 VALUE 0.
01  WS-IB-POS                 PIC 9(5) COMP-5 VALUE 0.
01  WS-IB-CH                  PIC X(1) VALUE SPACE.
01  WS-IB-LINE                PIC X(204) VALUE SPACES.
01  WS-IB-LLEN                PIC 9(4) COMP-5 VALUE 0.
01  WS-IB-PRINT               PIC 9 VALUE 1.
01  WS-IB-HEX-ACTIVE          PIC 9 VALUE 0.
01  WS-IB-OFF                 PIC 9(4) COMP-5 VALUE 0.
01  WS-IB-CHUNK               PIC 9(4) COMP-5 VALUE 0.
01  WS-IB-CHUNK-D             PIC 9(4) VALUE 0.
01  WS-IB-HEX-MODE            PIC X(1) VALUE "E".
01  WS-IB-HEX-BYTES           PIC X(4096) VALUE SPACES.
01  WS-IB-HEX-LEN             PIC 9(4) COMP-5 VALUE 0.
01  WS-IB-HEX-OUT             PIC X(8192) VALUE SPACES.
01  WS-IB-HEX-ERR             PIC 9 VALUE 0.
01  WS-IB-HEX-CHARS           PIC 9(4) COMP-5 VALUE 0.
01  WS-HAS-CFG-PQKEYS         PIC 9 VALUE 0.
01  WS-HAS-CFG-QUORUM         PIC 9 VALUE 0.
01  WS-HAS-CFG-POLICY         PIC 9 VALUE 0.
01  WS-HAS-CFG-REVOKED        PIC 9 VALUE 0.
01  WS-IB-CFG-KIND            PIC X(12) VALUE SPACES.
01  WS-IB-CFG-HASH            PIC X(64) VALUE SPACES.
01  WS-IB-CFG-RECS            PIC 9(6) VALUE 0.
01  WS-RPT-FILE-PRESENT       PIC 9 VALUE 0.
01  WS-RPT-K                  PIC 9(4) COMP-5 VALUE 0.
01  WS-RPT-K-DISP             PIC 9(4) VALUE 0.
01  WS-RPT-K-3                PIC 9(3) VALUE 0.
01  WS-RPT-CNT-4              PIC 9(4) VALUE 0.
01  WS-RPT-TOT-4              PIC 9(4) VALUE 0.
01  WS-RPT-SEQ-4              PIC 9(4) VALUE 0.
01  WS-RPT-K-STR              PIC X(16) VALUE SPACES.
01  WS-RPT-K-LEN              PIC 9(4) COMP-5 VALUE 0.
01  WS-RPT-K-SEEN             PIC 9 VALUE 0.
01  WS-GEN-GRP-SEQ            PIC 9(3) VALUE 0.
01  WS-GRP-ID-W               PIC X(12) VALUE SPACES.
01  WS-GRP-HASH               PIC X(64) VALUE SPACES.
01  WS-GRP-MNY-EA             PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-GRP-MNY-TOT            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-GRP-CENTS-15           PIC 9(15) VALUE 0.
01  WS-GRP-OVER               PIC 9 VALUE 0.
01  WS-GRP-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-FOUND              PIC 9 VALUE 0.
01  WS-GRP-G                  PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-M                  PIC 9(5) COMP-5 VALUE 0.
01  WS-GRP-PRIOR              PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-TOTAL-CNT          PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-CAND-OK            PIC 9 VALUE 0.
01  WS-GRP-DUP-REF            PIC 9 VALUE 0.
01  WS-GRP-MEM-CNT            PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-KEEP               PIC 9 VALUE 0.
01  WS-GRP-PARSE-ID           PIC X(12) VALUE SPACES.
01  WS-GRP-PARSE-CENTS        PIC 9(15) VALUE 0.
01  WS-GRP-PARSE-SEQ          PIC 9(4) VALUE 0.
01  WS-GRP-PARSE-REC          PIC 9(6) VALUE 0.
01  WS-GRP-DISP-EA            PIC Z,ZZZ,ZZZ,ZZ9.99.
01  WS-GRP-DISP-TOT           PIC Z,ZZZ,ZZZ,ZZ9.99.
*> Same-day posted XFR repeat counts (per agent, DR, CR, amount)
01  WS-DAY-RPT-CNT            PIC 9(4) COMP-5 VALUE 0.
01  WS-DAY-RPT-TBL.
    05 WS-DAY-RPT-ITEM OCCURS 512 TIMES.
       10 WDR-AGENT           PIC X(12).
       10 WDR-DR              PIC 9(8).
       10 WDR-CR              PIC 9(8).
       10 WDR-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WDR-CNT             PIC 9(4) COMP-5.
*> Per-file candidate repeat groups
01  WS-STG-CAND-TBL.
    05 WS-STG-CAND            PIC 9 OCCURS 256 TIMES.
01  WS-FG-CNT                 PIC 9(4) COMP-5 VALUE 0.
01  WS-FG-TBL.
    05 WS-FG-ITEM OCCURS 256 TIMES.
       10 WFG-DR              PIC 9(8).
       10 WFG-CR              PIC 9(8).
       10 WFG-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WFG-CNT             PIC 9(4) COMP-5.
*> Pending repeating-group headers and member rows (sealed in master/groups.gNNNN)
01  WS-GRP-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-TBL.
    05 WS-GRP-ITEM OCCURS 64 TIMES.
       10 WGH-ID              PIC X(12).
       10 WGH-AGENT           PIC X(12).
       10 WGH-DR              PIC 9(8).
       10 WGH-CR              PIC 9(8).
       10 WGH-MNY-EA          PIC S9(13)V99 COMP-3.
       10 WGH-CNT             PIC 9(4) COMP-5.
       10 WGH-K               PIC 9(4) COMP-5.
       10 WGH-DIGEST          PIC X(64).
01  WS-GM-CNT                 PIC 9(5) COMP-5 VALUE 0.
01  WS-GM-TBL.
    05 WS-GM-ITEM OCCURS 2048 TIMES.
       10 WGM-GRP-ID          PIC X(12).
       10 WGM-SEQ             PIC 9(4) COMP-5.
       10 WGM-REC-NO          PIC 9(6).
       10 WGM-TXN-REF         PIC X(12).
       10 WGM-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WGM-FEE-CODE        PIC X(4).
       10 WGM-MEMO            PIC X(68).
*> Per-group single-line advice notices emitted this generation
01  WS-ADV-GRP-CNT            PIC 9(4) COMP-5 VALUE 0.
01  WS-ADV-GRP-TBL.
    05 WS-ADV-GRP-ITEM OCCURS 64 TIMES.
       10 WAG-AGENT           PIC X(12).
       10 WAG-ID              PIC X(12).
       10 WAG-CR              PIC 9(8).
       10 WAG-CNT             PIC 9(4).
       10 WAG-TOT-CNT         PIC 9(4).
       10 WAG-K               PIC 9(4).
       10 WAG-MNY-EA          PIC S9(13)V99 COMP-3.
       10 WAG-MNY-TOT         PIC S9(13)V99 COMP-3.
       10 WAG-DIGEST          PIC X(16).
01  WS-T-START                PIC X(21) VALUE SPACES.
01  WS-T-LOAD                 PIC X(21) VALUE SPACES.
01  WS-T-INGEST               PIC X(21) VALUE SPACES.
01  WS-T-POST                 PIC X(21) VALUE SPACES.
01  WS-T-SORT                 PIC X(21) VALUE SPACES.
01  WS-T-INV                  PIC X(21) VALUE SPACES.
01  WS-T-COMMIT               PIC X(21) VALUE SPACES.
01  WS-T-END                  PIC X(21) VALUE SPACES.
*> Peak resident memory (KB) at the end of each phase, from VmHWM in
*> /proc/self/status. Observation only: "NA" where the host has no such file.
01  WS-HWM-LINE               PIC X(80) VALUE SPACES.
01  WS-HWM-STAT               PIC XX VALUE SPACES.
01  WS-HWM-NOW                PIC X(9) VALUE "NA".
01  WS-HWM-NUM                PIC 9(9) VALUE 0.
01  WS-HWM-LOAD               PIC X(9) VALUE "NA".
01  WS-HWM-INGEST             PIC X(9) VALUE "NA".
01  WS-HWM-POST               PIC X(9) VALUE "NA".
01  WS-HWM-SORT               PIC X(9) VALUE "NA".
01  WS-HWM-INV                PIC X(9) VALUE "NA".
01  WS-HWM-COMMIT             PIC X(9) VALUE "NA".
01  WS-T-CS-A                 PIC 9(9) COMP-5 VALUE 0.
01  WS-T-CS-B                 PIC 9(9) COMP-5 VALUE 0.
01  WS-T-TMP                  PIC X(21) VALUE SPACES.
01  WS-MS-LOAD                PIC 9(7) VALUE 0.
01  WS-MS-INGEST              PIC 9(7) VALUE 0.
01  WS-MS-POST                PIC 9(7) VALUE 0.
01  WS-MS-SORT                PIC 9(7) VALUE 0.
01  WS-MS-INV                 PIC 9(7) VALUE 0.
01  WS-MS-COMMIT              PIC 9(7) VALUE 0.
01  WS-MS-TOTAL               PIC 9(7) VALUE 0.
01  WS-MET-ACCTS-D            PIC 9(4) VALUE 0.
01  WS-MET-AGTS-D             PIC 9(4) VALUE 0.
01  WS-PREV-GEN               PIC 9(4) VALUE 0.
01  WS-NEXT-GEN               PIC 9(4) VALUE 0.
01  WS-PREV-GEN-STR           PIC 9(4) VALUE 0.
01  WS-NEXT-GEN-STR           PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-DATE-INT               PIC 9(9) COMP-5 VALUE 0.
01  WS-EXP-DATE-CALC          PIC 9(8) VALUE 0.

01  WS-OLD-MAST-PATH          PIC X(256) VALUE SPACES.
01  WS-NEW-MAST-PATH          PIC X(256) VALUE SPACES.
01  WS-OLD-HOLD-PATH          PIC X(256) VALUE SPACES.
01  WS-NEW-HOLD-PATH          PIC X(256) VALUE SPACES.
01  WS-OLD-PEND-PATH          PIC X(256) VALUE SPACES.
01  WS-PREV-JRN-PATH          PIC X(256) VALUE SPACES.
01  WS-NEW-PEND-PATH          PIC X(256) VALUE SPACES.
01  WS-JRN-UNSORT-PATH        PIC X(256) VALUE "master/jrn-unsorted.tmp".
01  WS-NEW-JRN-PATH           PIC X(256) VALUE SPACES.
01  WS-NEW-REJ-PATH           PIC X(256) VALUE SPACES.
01  WS-NEW-SUM-PATH           PIC X(256) VALUE SPACES.
01  WS-INBOX-PATH             PIC X(256) VALUE SPACES.
01  WS-SIG-PATH               PIC X(256) VALUE SPACES.
01  WS-SIG-STAT               PIC XX VALUE SPACES.
01  WS-OLD-HTLC-PATH          PIC X(256) VALUE SPACES.
01  WS-NEW-HTLC-PATH          PIC X(256) VALUE SPACES.
01  WS-NEW-MERK-PATH          PIC X(256) VALUE SPACES.
01  WS-ADV-PATH               PIC X(256) VALUE SPACES.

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

*> References used in the last 30 generations (E035). A close posts at most 16384
*> details, so 30 of them fit. Open addressing: a free slot is spaces.
01  WS-REF-SLOTS              CONSTANT AS 524287.
01  WS-REF-AREA               PIC X(9437166) VALUE SPACES.
01  WS-REF-TBL REDEFINES WS-REF-AREA.
    05 WRF-ITEM OCCURS 524287 TIMES.
       10 WRF-KEY.
          15 WRF-AGENT        PIC 9(2).
          15 WRF-REF          PIC X(12).
       10 WRF-GEN             PIC 9(4).
01  WS-REF-CNT                PIC 9(6) COMP-5 VALUE 0.
01  WS-REF-KEY.
    05 WS-REF-AGENT           PIC 9(2) VALUE 0.
    05 WS-REF-TEXT            PIC X(12) VALUE SPACES.
01  WS-REF-PARTS REDEFINES WS-REF-KEY.
    05 WS-REF-P1              USAGE BINARY-LONG UNSIGNED.
    05 WS-REF-P2              USAGE BINARY-LONG UNSIGNED.
    05 WS-REF-P3              USAGE BINARY-LONG UNSIGNED.
    05 WS-REF-P4              USAGE BINARY-SHORT UNSIGNED.
*> From the chain seal and the clock, so they are new every night and nobody knows them. Fixed ones let an agent choose
*> references that all start at one slot, and every close would crawl for 30 nights.
*> The sum is taken modulo a prime above 2 to the 32, or parts that differ by a
*> multiple of the number of slots would meet under every multiplier.
01  WS-REF-PRIME              CONSTANT AS 4294967311.
01  WS-REF-MULT               USAGE BINARY-DOUBLE UNSIGNED OCCURS 4 TIMES VALUE 1.
01  WS-REF-HASH               USAGE BINARY-DOUBLE UNSIGNED VALUE 0.
01  WS-REF-SALT               PIC X(80) VALUE SPACES.
01  WS-REF-QUOT               PIC 9(18) COMP-5 VALUE 0.
01  WS-REF-AT                 PIC 9(6) COMP-5 VALUE 0.
01  WS-REF-GEN                PIC 9(4) VALUE 0.
01  WS-REF-NEW-GEN            PIC 9(4) VALUE 0.
01  WS-REF-USED               PIC 9 VALUE 0.
01  WS-REF-CODE               PIC X(3) VALUE SPACES.
01  WS-PAST-PATH              PIC X(256) VALUE SPACES.
01  WS-PAST-GEN               PIC 9(4) VALUE 0.
01  WS-PAST-BACK              PIC 9(4) COMP-5 VALUE 0.
01  WS-PAST-ROWS              PIC 9(6) COMP-5 VALUE 0.
01  WS-PAST-SAME-DAY          PIC 9 VALUE 0.
01  WS-MNY-PAST-NET           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-SHARE                  CONSTANT AS 64.
01  WS-OWN-OPEN               PIC 9(4) COMP-5 VALUE 0.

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
       10 WR-DESC             PIC X(44).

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
    05 WS-REJ-ITEM OCCURS 16384 TIMES.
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
01  WS-F-LO                   PIC 9(4) COMP-5 VALUE 0.
01  WS-F-HI                   PIC 9(4) COMP-5 VALUE 0.
01  WS-F-MID                  PIC 9(4) COMP-5 VALUE 0.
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
*> Wave 13: Post-Quantum Keys, M-of-N Operator Quorum, HTLC Locks & Merkle Sum
01  WS-PQ-KEY-CNT             PIC 9(3) COMP-5 VALUE 0.
01  WS-PQ-KEYS-MODIFIED       PIC 9 VALUE 0.
01  WS-COMMIT-OP              PIC X(1) VALUE SPACES.
01  WS-COMMIT-REC             PIC X(160) VALUE SPACES.
01  WS-COMMIT-ERR             PIC 9 VALUE 0.

*> What this program wrote to each output file, proved before the commit
01  WS-OUT-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-OUT-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-OUT-LEN                PIC 9(4) COMP-5 VALUE 0.
01  WS-OUT-OP                 PIC X(1) VALUE SPACES.
01  WS-OUT-ERR                PIC 9 VALUE 0.
01  WS-OUT-NAME               PIC X(256) VALUE SPACES.
01  WS-OUT-TBL.
    05 WS-OUT OCCURS 24 TIMES.
       10 WO-PATH             PIC X(256).
       10 WO-RECS             PIC 9(9) COMP-5.
       10 WO-BYTES            PIC 9(9) COMP-5.
01  WS-PQ-TBL.
    05 WS-PQ-ITEM OCCURS 64 TIMES.
       10 WPQ-AGENT-ID        PIC X(12).
       10 WPQ-HEIGHT          PIC 9(2).
       10 WPQ-ROOT            PIC X(64).

01  WS-QUORUM-M               PIC 9(2) COMP-5 VALUE 0.
01  WS-QUORUM-N               PIC 9(2) COMP-5 VALUE 0.
01  WS-QRM-CNT                PIC 9(2) COMP-5 VALUE 0.
01  WS-QRM-TBL.
    05 WS-QRM-ITEM OCCURS 16 TIMES.
       10 WQM-SIGNER          PIC X(12).
       10 WQM-HEIGHT          PIC 9(2).
       10 WQM-ROOT            PIC X(64).
       10 WQM-USED            PIC 9.

01  WS-HTLC-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-HTLC-TBL.
    05 WS-HTLC-ITEM OCCURS 256 TIMES.
       10 WHT-HOLD-ID         PIC X(12).
       10 WHT-LOCK            PIC X(64).

01  WS-PQ-AUTH-OK             PIC 9 VALUE 1.
01  WS-PQ-OP                  PIC X(1) VALUE "V".
01  WS-PQ-SEED-DUMMY          PIC X(64) VALUE SPACES.
01  WS-PQ-H                   PIC 9(2) COMP-5 VALUE 0.
01  WS-PQ-LEAF                PIC 9(4) COMP-5 VALUE 0.
01  WS-PQ-MSG                 PIC X(64) VALUE SPACES.
01  WS-PQ-ROOT-CHK            PIC X(64) VALUE SPACES.
01  WS-PQ-SIG-TBL.
    05 WS-PQ-SIG-ITEM         PIC X(64) OCCURS 133 TIMES.
01  WS-PQ-AUTH-TBL.
    05 WS-PQ-AUTH-ITEM        PIC X(64) OCCURS 10 TIMES.
01  WS-PQ-STAT                PIC 9 VALUE 0.
01  WS-PQ-TEXT                PIC X(379) VALUE SPACES.
*> 1 = L-LMS-SHA256, 2 = standard LMS, 0 = unknown
01  WS-PQ-SCHEME              PIC 9 VALUE 0.
01  WS-LMS-MODE               PIC X(1) VALUE "V".
01  WS-LMS-PUB-HEX            PIC X(112) VALUE SPACES.
01  WS-LMS-SIG-HEX            PIC X(5120) VALUE SPACES.
01  WS-LMS-SIG-LEN            PIC 9(4) COMP-5 VALUE 0.
01  WS-SIG-EOF                PIC 9 VALUE 0.
01  WS-SIG-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-SIG-SIGNER             PIC X(12) VALUE SPACES.
01  WS-SIG-IN-BLK             PIC 9 VALUE 0.
01  WS-QRM-VALID-CNT          PIC 9(2) COMP-5 VALUE 0.
01  WS-QRM-MATCH              PIC 9(2) COMP-5 VALUE 0.
01  WS-PQ-REG-IDX             PIC 9(3) COMP-5 VALUE 0.
01  WS-HTLC-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-PREIMG-HASH            PIC X(64) VALUE SPACES.
01  WS-ROT-H                  PIC 9(2) COMP-5 VALUE 0.
01  WS-HEX-OK                 PIC 9 VALUE 0.
01  WS-HEX-STR                PIC X(64) VALUE SPACES.
01  WS-HEX-POS                PIC 9(2) COMP-5 VALUE 0.
01  WS-HEX-CH                 PIC X(1) VALUE SPACE.

*> Wave 17: Hardened PQ policy, revocation list, and v2 dual-hash envelope state
01  WS-POL-STRICT             PIC 9 VALUE 0.
01  WS-POL-REQ-V2             PIC 9 VALUE 0.
01  WS-POL-REQ-DUAL           PIC 9 VALUE 0.
01  WS-POL-LEDGER-ID          PIC X(24) VALUE "LEDGERBOL-SYNTHETIC-V3".
01  WS-REV-AGENT-CNT          PIC 9(2) COMP-5 VALUE 0.
01  WS-REV-AGENT-TBL.
    05 WRA-ID                 PIC X(12) OCCURS 32 TIMES.
01  WS-REV-ROOT-CNT           PIC 9(2) COMP-5 VALUE 0.
01  WS-REV-ROOT-TBL.
    05 WRR-ROOT               PIC X(64) OCCURS 32 TIMES.
01  WS-IS-REVOKED             PIC 9 VALUE 0.
01  WS-SIG-VER                PIC 9 VALUE 1.
01  WS-SIG-LEDGER             PIC X(24) VALUE SPACES.
01  WS-SIG-PURPOSE            PIC X(16) VALUE SPACES.
01  WS-SIG-ALGO               PIC X(24) VALUE SPACES.
01  WS-SIG-EXPIRY             PIC X(8) VALUE SPACES.
01  WS-SIG-EXP-NUM            PIC 9(8) VALUE 0.
01  WS-SIG-SHA512-FILE        PIC X(128) VALUE SPACES.
01  WS-ACT-SHA512             PIC X(128) VALUE SPACES.
01  WS-SIG-SHA3-FILE          PIC X(128) VALUE SPACES.
01  WS-ACT-SHA3               PIC X(128) VALUE SPACES.
01  WS-ACT-SHA256             PIC X(64) VALUE SPACES.

*> Merkle Sum Tree output buffers
01  WS-MST-OP                 PIC X(1) VALUE "B".
01  WS-MST-TGT                PIC 9(4) COMP-5 VALUE 1.
01  WS-MST-LEAVES.
    05 WS-MST-LEAF OCCURS 256 TIMES.
       10 WML-ACCT-ID         PIC 9(8).
       10 WML-AGENT-ID        PIC X(12).
       10 WML-STATUS          PIC X(1).
       10 WML-MNY-BAL         PIC S9(13)V99 COMP-3.
01  WS-MST-DEPTH              PIC 9(2) COMP-5 VALUE 0.
01  WS-MST-DEPTH-D            PIC 9(2) VALUE 0.
01  WS-MST-CNT-D              PIC 9(4) VALUE 0.
01  WS-MST-ROOT               PIC X(64) VALUE SPACES.
01  WS-MST-MNY-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MST-PROOF-DUMMY.
    05 WS-MST-P-STEP OCCURS 8 TIMES.
       10 WMP-DIR             PIC X(1).
       10 WMP-HASH            PIC X(64).
       10 WMP-MNY-SUM         PIC S9(13)V99 COMP-3.
01  WS-MST-STAT               PIC 9 VALUE 0.
01  WS-MST-BAL-FMT            PIC S9(13)V99 SIGN LEADING SEPARATE.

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
01  WS-OPN-AGENTS             PIC 9(4) COMP-5 VALUE 0.
*> One for each record that fits in the operator's file
01  WS-REV-SEEN-CNT           PIC 9(3) COMP-5 VALUE 0.
01  WS-REV-SEEN-ITEM OCCURS 256 TIMES.
    05 WS-REV-SEEN-REF        PIC X(12).
    05 WS-REV-SEEN-AGENT      PIC X(12).
01  WS-REV-AGENT              PIC X(12) VALUE SPACES.
01  WS-REV-TAG                PIC 9(3) VALUE 0.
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
    MOVE FUNCTION CURRENT-DATE TO WS-T-START
    PERFORM PARSE-COMMAND-LINE
    PERFORM ACQUIRE-WRITER-LOCK
    PERFORM LOAD-CONTROL-AND-VERIFY-OPENING
    IF WS-ABORT-FLAG = 1
        PERFORM RELEASE-LOCK-ABORT
        MOVE 2 TO RETURN-CODE
        PERFORM END-RUN
    END-IF

    PERFORM LOAD-OPENING-MASTER
    IF WS-ABORT-FLAG = 1
        PERFORM RELEASE-LOCK-ABORT
        MOVE 2 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    PERFORM BUILD-AGENT-LIST
    PERFORM LOAD-HOLDS-AND-PENDING
    PERFORM LOAD-SCHEDULES
    PERFORM LOAD-PQ-AND-HTLC
    PERFORM LOAD-REPLAY-TABLE
    PERFORM LOAD-PAST-JOURNALS
    IF WS-ABORT-FLAG = 1
        PERFORM RELEASE-LOCK-ABORT
        MOVE 2 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    PERFORM BUILD-OUTPUT-PATHS
    MOVE FUNCTION CURRENT-DATE TO WS-T-LOAD
    PERFORM READ-PEAK-MEMORY
    MOVE WS-HWM-NOW TO WS-HWM-LOAD

    IF WS-USE-MF-V4 = 1
        PERFORM SEAL-AGENT-INBOXES
        IF WS-ABORT-FLAG = 1
            DISPLAY "BATCH FATAL: Cannot seal agent inbox bundle" UPON SYSERR
            PERFORM RELEASE-LOCK-ABORT
            MOVE 2 TO RETURN-CODE
            PERFORM END-RUN
        END-IF
    END-IF

    MOVE WS-NEW-JRN-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT JRN-UNSORTED-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "BATCH FATAL: Cannot open unsorted journal temp file (status=" WS-FSTAT ")"
            UPON SYSERR
        PERFORM RELEASE-LOCK-ABORT
        MOVE 2 TO RETURN-CODE
        PERFORM END-RUN
    END-IF

    PERFORM PROCESS-ALL-AGENT-INBOXES
    MOVE FUNCTION CURRENT-DATE TO WS-T-INGEST
    PERFORM READ-PEAK-MEMORY
    MOVE WS-HWM-NOW TO WS-HWM-INGEST
    PERFORM PROCESS-STANDING-ORDERS
    PERFORM EXPIRE-HOLDS-AND-PENDING
    PERFORM ACCRUE-NIGHTLY-INTEREST
    MOVE FUNCTION CURRENT-DATE TO WS-T-POST
    PERFORM READ-PEAK-MEMORY
    MOVE WS-HWM-NOW TO WS-HWM-POST

    CLOSE JRN-UNSORTED-FILE

    IF WS-ABORT-FLAG = 1
        DISPLAY "BATCH ABORTED: Arithmetic size error or I/O failure during posting"
            UPON SYSERR
        PERFORM RELEASE-LOCK-ABORT
        MOVE 2 TO RETURN-CODE
        PERFORM END-RUN
    END-IF

    PERFORM SORT-AND-MERGE-MASTER
    MOVE FUNCTION CURRENT-DATE TO WS-T-SORT
    PERFORM READ-PEAK-MEMORY
    MOVE WS-HWM-NOW TO WS-HWM-SORT
    PERFORM WRITE-HOLDS-PENDING-REJECTS
    PERFORM PROVE-ALL-INVARIANTS
    MOVE FUNCTION CURRENT-DATE TO WS-T-INV
    PERFORM READ-PEAK-MEMORY
    MOVE WS-HWM-NOW TO WS-HWM-INV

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
        PERFORM RELEASE-LOCK-ABORT
        MOVE 1 TO RETURN-CODE
        PERFORM END-RUN
    END-IF

    PERFORM COMPUTE-SEALS-AND-COMMIT
    IF WS-ABORT-FLAG = 1
        DISPLAY "BATCH FATAL: Commit/seal I/O error; run ledgerbol-recover before retry"
            UPON SYSERR
        MOVE 4 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    MOVE FUNCTION CURRENT-DATE TO WS-T-COMMIT
    PERFORM READ-PEAK-MEMORY
    MOVE WS-HWM-NOW TO WS-HWM-COMMIT
    PERFORM WRITE-AGENT-ADVICE-FILES
    MOVE FUNCTION CURRENT-DATE TO WS-T-END
    PERFORM WRITE-PHASE-METRICS
    PERFORM RELEASE-LOCK-OK

    DISPLAY "LEDGERBOL-BATCH COMPLETE: gen=" WS-NEXT-GEN
            " date=" WS-BUS-DATE " dry-run=" WS-DRY-RUN
    DISPLAY "  Posted=" WS-RECS-POSTED " Held=" WS-RECS-HELD
            " Rejected=" WS-RECS-REJECTED " Skipped=" WS-RECS-SKIPPED
            " Legs=" WS-JRN-SEQ
    DISPLAY "  Chain Seal: " WS-NEW-CHAIN-HASH
    MOVE 0 TO RETURN-CODE
    PERFORM END-RUN.

*> RETURN-CODE would be lost in the CALL
END-RUN.
    MOVE RETURN-CODE TO WS-END-RC
    MOVE "R" TO WS-MUTEX-OP
    CALL "WRITER-MUTEX" USING WS-MUTEX-OP WS-MUTEX
    MOVE WS-END-RC TO RETURN-CODE
    STOP RUN
    .

PARSE-COMMAND-LINE.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    MOVE 0 TO WS-DATE-SEEN WS-DRY-SEEN WS-SEAL-OPT WS-EXPECT-OUTDIR
    MOVE SPACES TO WS-OUT-DIR

    PERFORM VARYING WS-ARG-I FROM 1 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-ARG-VAL WS-ARG-UP
        ACCEPT WS-ARG-VAL FROM ARGUMENT-VALUE
        MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG-VAL)) TO WS-ARG-UP

        EVALUATE TRUE
            WHEN WS-EXPECT-OUTDIR = 1
                IF FUNCTION TRIM(WS-ARG-VAL) = SPACES
                    DISPLAY "BATCH USAGE ERROR: --out-dir requires a directory path"
                        UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    PERFORM END-RUN
                END-IF
                MOVE FUNCTION TRIM(WS-ARG-VAL) TO WS-OUT-DIR
                MOVE 0 TO WS-EXPECT-OUTDIR
            WHEN WS-ARG-UP = "--OUT-DIR"
                IF WS-OUT-DIR NOT = SPACES
                    DISPLAY "BATCH USAGE ERROR: Duplicate --out-dir option"
                        UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    PERFORM END-RUN
                END-IF
                MOVE 1 TO WS-EXPECT-OUTDIR
            WHEN WS-ARG-UP = "DRY-RUN"
                IF WS-DRY-SEEN = 1
                    DISPLAY "BATCH USAGE ERROR: Duplicate DRY-RUN argument"
                        UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    PERFORM END-RUN
                END-IF
                MOVE 1 TO WS-DRY-SEEN
                MOVE "Y" TO WS-DRY-RUN
            WHEN WS-ARG-UP = "--SEAL-INPUTS"
                IF WS-SEAL-OPT = 1
                    DISPLAY "BATCH USAGE ERROR: Duplicate --seal-inputs argument"
                        UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    PERFORM END-RUN
                END-IF
                MOVE 1 TO WS-SEAL-OPT
            WHEN FUNCTION LENGTH(FUNCTION TRIM(WS-ARG-VAL)) = 8
                 AND FUNCTION TRIM(WS-ARG-VAL) IS NUMERIC
                IF WS-DATE-SEEN = 1
                    DISPLAY "BATCH USAGE ERROR: Duplicate business date argument"
                        UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    PERFORM END-RUN
                END-IF
                MOVE WS-ARG-VAL(1:8) TO WS-BUS-DATE
                IF FUNCTION TEST-DATE-YYYYMMDD(WS-BUS-DATE) NOT = 0
                    DISPLAY "BATCH USAGE ERROR: Invalid calendar date " WS-BUS-DATE
                        UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    PERFORM END-RUN
                END-IF
                MOVE 1 TO WS-DATE-SEEN
            WHEN OTHER
                DISPLAY "BATCH USAGE ERROR: Unrecognized argument: "
                        FUNCTION TRIM(WS-ARG-VAL)
                    UPON SYSERR
                DISPLAY "USAGE: ledgerbol-batch [YYYYMMDD] [--seal-inputs] [DRY-RUN [--out-dir <dir>]]"
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                PERFORM END-RUN
        END-EVALUATE
    END-PERFORM

    IF WS-EXPECT-OUTDIR = 1
        DISPLAY "BATCH USAGE ERROR: Missing value after --out-dir"
            UPON SYSERR
        MOVE 2 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    IF WS-OUT-DIR NOT = SPACES AND WS-DRY-RUN NOT = "Y"
        DISPLAY "BATCH USAGE ERROR: --out-dir is only permitted with DRY-RUN"
            UPON SYSERR
        MOVE 2 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    .

READ-PEAK-MEMORY.
    MOVE "NA" TO WS-HWM-NOW
    OPEN INPUT HWM-FILE
    IF WS-HWM-STAT NOT = "00"
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-HWM-STAT(1:1) NOT = "0"
        READ HWM-FILE INTO WS-HWM-LINE
            AT END CONTINUE
            NOT AT END
                IF WS-HWM-LINE(1:6) = "VmHWM:"
                    INSPECT WS-HWM-LINE REPLACING ALL X"09" BY SPACE
                    INSPECT WS-HWM-LINE REPLACING ALL "kB" BY "  "
                    MOVE FUNCTION NUMVAL(WS-HWM-LINE(7:40)) TO WS-HWM-NUM
                    MOVE WS-HWM-NUM TO WS-HWM-NOW
                    EXIT PERFORM
                END-IF
        END-READ
    END-PERFORM
    CLOSE HWM-FILE
    .

ACQUIRE-WRITER-LOCK.
    IF WS-DRY-RUN = "Y"
        EXIT PARAGRAPH
    END-IF
    CALL "WRITER-MUTEX" USING WS-MUTEX-OP WS-MUTEX
    IF WS-MUTEX = 1
        DISPLAY "BATCH REFUSED: another program is writing to this ledger" UPON SYSERR
        MOVE 3 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    IF WS-MUTEX = 2
        DISPLAY "BATCH FATAL: Cannot create master/writer.lock" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    MOVE "Q" TO WS-COMMIT-OP
    CALL "COMMIT-CONTROL" USING WS-COMMIT-OP WS-COMMIT-REC WS-COMMIT-ERR
    IF WS-COMMIT-ERR NOT = 0
        DISPLAY "BATCH REFUSED: an interrupted commit was never finished; use ledgerbol-recover"
            UPON SYSERR
        MOVE 3 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    OPEN INPUT LOCK-FILE
    IF WS-LOCK-STAT = "00"
        MOVE SPACES TO FD-LOCK-REC
        READ LOCK-FILE
            AT END CONTINUE
        END-READ
        CLOSE LOCK-FILE
        IF FD-LOCK-REC(1:7) = "LOCKED|"
            DISPLAY "BATCH REFUSED: Active writer lock or interrupted close detected"
                UPON SYSERR
            DISPLAY "  Lock record: " FUNCTION TRIM(FD-LOCK-REC)
                UPON SYSERR
            DISPLAY "  If no close is running, use ledgerbol-recover to find and restore the standing generation"
                UPON SYSERR
            MOVE 3 TO RETURN-CODE
            PERFORM END-RUN
        END-IF
    END-IF
    *> The lock names the generation this close started from, so recovery can
    *> tell for certain whether it committed
    MOVE "????" TO WS-LOCK-OPEN
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT = "00"
        READ CTRL-FILE
            AT END CONTINUE
            NOT AT END MOVE CTRL-REC(1:4) TO WS-LOCK-OPEN
        END-READ
        CLOSE CTRL-FILE
    END-IF
    OPEN OUTPUT LOCK-FILE
    IF WS-LOCK-STAT NOT = "00"
        DISPLAY "BATCH FATAL: Cannot create master/batch.lock (status=" WS-LOCK-STAT ")"
            UPON SYSERR
        MOVE 4 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    MOVE SPACES TO FD-LOCK-REC
    STRING "LOCKED|START=" WS-T-START(1:16) "|WRITER=LEDGERBOL-BATCH|OPEN="
           WS-LOCK-OPEN
        DELIMITED BY SIZE INTO FD-LOCK-REC
    END-STRING
    *> A lock that did not reach the disk excludes nobody
    MOVE "P" TO WS-OUT-OP
    MOVE "master/batch.lock" TO WS-OUT-NAME
    MOVE 1 TO WO-RECS(1)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-LOCK-REC TRAILING)) TO WO-BYTES(1)
    WRITE FD-LOCK-REC
    CLOSE LOCK-FILE
    CALL "FILE-PROOF" USING WS-OUT-OP WS-OUT-NAME WO-RECS(1) WO-BYTES(1) WS-OUT-ERR
    IF WS-OUT-ERR NOT = 0
        DISPLAY "FATAL: Cannot write master/batch.lock (disk full?)" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    MOVE 1 TO WS-LOCK-HELD
    *> A leftover control.next must never describe an earlier commit
    MOVE "E" TO WS-COMMIT-OP
    CALL "COMMIT-CONTROL" USING WS-COMMIT-OP WS-COMMIT-REC WS-COMMIT-ERR
    IF WS-COMMIT-ERR NOT = 0
        DISPLAY "BATCH FATAL: Cannot remove master/control.next" UPON SYSERR
        PERFORM RELEASE-LOCK-ABORT
        MOVE 4 TO RETURN-CODE
        PERFORM END-RUN
    END-IF
    .

RELEASE-LOCK-OK.
    IF WS-LOCK-HELD = 0
        EXIT PARAGRAPH
    END-IF
    OPEN OUTPUT LOCK-FILE
    IF WS-LOCK-STAT = "00"
        MOVE SPACES TO FD-LOCK-REC
        STRING "FREE|GEN=" WS-NEXT-GEN-STR "|DATE=" WS-BUS-DATE "|STATUS=COMMITTED"
            DELIMITED BY SIZE INTO FD-LOCK-REC
        END-STRING
        WRITE FD-LOCK-REC
        CLOSE LOCK-FILE
    END-IF
    MOVE 0 TO WS-LOCK-HELD
    .

RELEASE-LOCK-ABORT.
    IF WS-LOCK-HELD = 0
        EXIT PARAGRAPH
    END-IF
    OPEN OUTPUT LOCK-FILE
    IF WS-LOCK-STAT = "00"
        MOVE SPACES TO FD-LOCK-REC
        STRING "FREE|GEN=" WS-PREV-GEN-STR "|STATUS=ABORTED-PRE-CUTOVER"
            DELIMITED BY SIZE INTO FD-LOCK-REC
        END-STRING
        WRITE FD-LOCK-REC
        CLOSE LOCK-FILE
    END-IF
    MOVE 0 TO WS-LOCK-HELD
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

    IF WS-LOCK-HELD = 1 AND CTRL-REC(1:4) NOT = WS-LOCK-OPEN
        DISPLAY "BATCH FATAL: Another close committed while this one started" UPON SYSERR
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    IF WS-BUS-DATE NOT = 0 AND WS-BUS-DATE < CTRL-BUS-DATE
        DISPLAY "BATCH REFUSED: business date " WS-BUS-DATE
                " is before the committed date " CTRL-BUS-DATE UPON SYSERR
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    MOVE CTRL-GEN-NUM     TO WS-PREV-GEN
    MOVE CTRL-MASTER-HASH TO WS-PREV-MAST-HASH
    MOVE CTRL-CHAIN-HASH  TO WS-PREV-CHAIN-HASH
    IF WS-PREV-GEN = 9999
        DISPLAY "BATCH FATAL: Generation ceiling g9999 reached; rollover required"
            UPON SYSERR
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-NEXT-GEN = WS-PREV-GEN + 1

    IF WS-BUS-DATE = 0
        COMPUTE WS-DATE-INT = FUNCTION INTEGER-OF-DATE(CTRL-BUS-DATE) + 1
        COMPUTE WS-BUS-DATE = FUNCTION DATE-OF-INTEGER(WS-DATE-INT)
        IF WS-BUS-DATE < CTRL-BUS-DATE
            DISPLAY "BATCH REFUSED: there is no business date after " CTRL-BUS-DATE UPON SYSERR
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PARAGRAPH
        END-IF
    END-IF

    MOVE WS-PREV-GEN TO WS-PREV-GEN-STR
    MOVE SPACES TO WS-OLD-MAST-PATH WS-OLD-HOLD-PATH WS-OLD-PEND-PATH
                   WS-PREV-JRN-PATH WS-OLD-HTLC-PATH WS-OLD-REPLAY-PATH
                   WS-OLD-RPT-PATH WS-OLD-GRP-PATH WS-OLD-INBOX-PATH
    STRING "master/master.g"  WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-MAST-PATH
    STRING "master/holds.g"   WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-HOLD-PATH
    STRING "master/pending.g" WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-PEND-PATH
    STRING "master/journal.g" WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-PREV-JRN-PATH
    STRING "master/htlc.g"    WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-HTLC-PATH
    STRING "master/replay.g"  WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-REPLAY-PATH
    STRING "master/repeat.g"  WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-RPT-PATH
    STRING "master/groups.g"  WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-GRP-PATH
    STRING "master/inbox.g"   WS-PREV-GEN-STR DELIMITED BY SIZE INTO WS-OLD-INBOX-PATH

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
    CALL "OPEN-CHECK" USING CTRL-REC WS-OPEN-OK WS-OPEN-WHY
    IF WS-OPEN-OK = 0
        MOVE "N" TO WS-INV-HASH-OK
        DISPLAY "BATCH FATAL [INV-6]: g" WS-PREV-GEN-STR " does not match its manifest ("
                FUNCTION TRIM(WS-OPEN-WHY) "). Nothing was closed" UPON SYSERR
        MOVE 1 TO WS-ABORT-FLAG
    END-IF
    .

BUILD-OUTPUT-PATHS.
    MOVE WS-NEXT-GEN TO WS-NEXT-GEN-STR
    MOVE SPACES TO WS-NEW-MAST-PATH WS-NEW-HOLD-PATH WS-NEW-PEND-PATH
                   WS-NEW-JRN-PATH WS-NEW-REJ-PATH WS-NEW-SUM-PATH
                   WS-NEW-HTLC-PATH WS-NEW-MERK-PATH WS-NEW-REPLAY-PATH
                   WS-NEW-PQSNAP-PATH WS-NEW-RATES-PATH WS-NEW-FEES-PATH
                    WS-NEW-STND-PATH WS-NEW-RPT-PATH WS-NEW-GRP-PATH
                    WS-NEW-INBOX-PATH WS-NEW-MANIF-PATH WS-NEW-METRIC-PATH
                    WS-JRN-UNSORT-PATH WS-SORT-WRK-PATH
    IF WS-DRY-RUN = "Y"
        IF WS-OUT-DIR NOT = SPACES
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.master"  DELIMITED BY SIZE INTO WS-NEW-MAST-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.holds"   DELIMITED BY SIZE INTO WS-NEW-HOLD-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.pending" DELIMITED BY SIZE INTO WS-NEW-PEND-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.journal" DELIMITED BY SIZE INTO WS-NEW-JRN-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.rejects" DELIMITED BY SIZE INTO WS-NEW-REJ-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.summary" DELIMITED BY SIZE INTO WS-NEW-SUM-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.htlc"    DELIMITED BY SIZE INTO WS-NEW-HTLC-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.merkle"  DELIMITED BY SIZE INTO WS-NEW-MERK-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.replay"  DELIMITED BY SIZE INTO WS-NEW-REPLAY-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.pqkeys"  DELIMITED BY SIZE INTO WS-NEW-PQSNAP-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.rates"    DELIMITED BY SIZE INTO WS-NEW-RATES-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.fees"     DELIMITED BY SIZE INTO WS-NEW-FEES-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.standing" DELIMITED BY SIZE INTO WS-NEW-STND-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.repeat"   DELIMITED BY SIZE INTO WS-NEW-RPT-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.groups"   DELIMITED BY SIZE INTO WS-NEW-GRP-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.inbox"    DELIMITED BY SIZE INTO WS-NEW-INBOX-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.manifest" DELIMITED BY SIZE INTO WS-NEW-MANIF-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.metrics" DELIMITED BY SIZE INTO WS-NEW-METRIC-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.unsort"  DELIMITED BY SIZE INTO WS-JRN-UNSORT-PATH
            STRING FUNCTION TRIM(WS-OUT-DIR) "/dryrun.sort"    DELIMITED BY SIZE INTO WS-SORT-WRK-PATH
        ELSE
            MOVE "master/dryrun.master"   TO WS-NEW-MAST-PATH
            MOVE "master/dryrun.holds"    TO WS-NEW-HOLD-PATH
            MOVE "master/dryrun.pending"  TO WS-NEW-PEND-PATH
            MOVE "master/dryrun.journal"  TO WS-NEW-JRN-PATH
            MOVE "master/dryrun.rejects"  TO WS-NEW-REJ-PATH
            MOVE "master/dryrun.summary"  TO WS-NEW-SUM-PATH
            MOVE "master/dryrun.htlc"     TO WS-NEW-HTLC-PATH
            MOVE "master/dryrun.merkle"   TO WS-NEW-MERK-PATH
            MOVE "master/dryrun.replay"   TO WS-NEW-REPLAY-PATH
            MOVE "master/dryrun.pqkeys"   TO WS-NEW-PQSNAP-PATH
            MOVE "master/dryrun.rates"    TO WS-NEW-RATES-PATH
            MOVE "master/dryrun.fees"     TO WS-NEW-FEES-PATH
            MOVE "master/dryrun.standing" TO WS-NEW-STND-PATH
            MOVE "master/dryrun.repeat"   TO WS-NEW-RPT-PATH
            MOVE "master/dryrun.groups"   TO WS-NEW-GRP-PATH
            MOVE "master/dryrun.inbox"    TO WS-NEW-INBOX-PATH
            MOVE "master/dryrun.manifest" TO WS-NEW-MANIF-PATH
            MOVE "master/dryrun.metrics"  TO WS-NEW-METRIC-PATH
            MOVE "master/dryrun.unsort" TO WS-JRN-UNSORT-PATH
            MOVE "master/dryrun.sort" TO WS-SORT-WRK-PATH
        END-IF
    ELSE
        STRING "master/master.g"   WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-MAST-PATH
        STRING "master/holds.g"    WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-HOLD-PATH
        STRING "master/pending.g"  WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-PEND-PATH
        STRING "master/journal.g"  WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-JRN-PATH
        STRING "master/rejects.g"  WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-REJ-PATH
        STRING "master/summary.g"  WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-SUM-PATH
        STRING "master/htlc.g"     WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-HTLC-PATH
        STRING "master/merkle.g"   WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-MERK-PATH
        STRING "master/replay.g"   WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-REPLAY-PATH
        STRING "master/pq-keys.g"  WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-PQSNAP-PATH
        STRING "master/rates.g"    WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-RATES-PATH
        STRING "master/fees.g"     WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-FEES-PATH
        STRING "master/standing.g" WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-STND-PATH
        STRING "master/repeat.g"   WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-RPT-PATH
        STRING "master/groups.g"   WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-GRP-PATH
        STRING "master/inbox.g"    WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-INBOX-PATH
        STRING "master/manifest.g" WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-MANIF-PATH
        STRING "master/metrics.g"  WS-NEXT-GEN-STR DELIMITED BY SIZE INTO WS-NEW-METRIC-PATH
        MOVE "master/jrn-unsorted.tmp" TO WS-JRN-UNSORT-PATH
        MOVE "master/sort.wrk"         TO WS-SORT-WRK-PATH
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
                IF WS-ACCT-CNT >= 256
                    DISPLAY "BATCH FATAL: Master exceeds maximum 256 account capacity"
                        UPON SYSERR
                    MOVE 1 TO WS-ABORT-FLAG
                    EXIT PERFORM
                END-IF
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
            *> OPN allows no more, but a ledger from before v5.5.0 can have them
            IF WS-K = 0 AND WS-AGENT-CNT = 64
                DISPLAY "BATCH WARNING: the files of agent " FUNCTION TRIM(WA-AGENT-ID(WS-I))
                        " are not read. A close serves 64 agents" UPON SYSERR
            END-IF
            IF WS-K = 0 AND WS-AGENT-CNT < 64
                ADD 1 TO WS-AGENT-CNT
                MOVE WA-AGENT-ID(WS-I) TO WAGT-ID(WS-AGENT-CNT)
                MOVE WS-I TO WAGT-PRIM-IDX(WS-AGENT-CNT)
            END-IF
            *> The file number is kept on the lowest account. If the operator opened
            *> a lower one since, it is still on the old one, and starting again at
            *> 0 would post the last file a second time.
            IF WS-K > 0
                IF WA-LAST-SEQ(WS-I) > WA-LAST-SEQ(WAGT-PRIM-IDX(WS-K))
                    MOVE WA-LAST-SEQ(WS-I) TO WA-LAST-SEQ(WAGT-PRIM-IDX(WS-K))
                                              WA-NEW-SEQ(WAGT-PRIM-IDX(WS-K))
                END-IF
            END-IF
        END-IF
    END-PERFORM
    .

LOAD-HOLDS-AND-PENDING.
    MOVE 0 TO WS-HOLD-CNT
    MOVE 0 TO WS-CFG-LINES
    OPEN INPUT OLD-HOLD-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ OLD-HOLD-FILE INTO HOLD-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    PERFORM COUNT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF HOLD-REC NOT = SPACES AND WS-HOLD-CNT < 256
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
    MOVE 0 TO WS-CFG-LINES
    OPEN INPUT OLD-PEND-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ OLD-PEND-FILE INTO PEND-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    PERFORM COUNT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF PEND-REC NOT = SPACES AND WS-PEND-CNT < 256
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

    *> Load sealed repeating-group members and MF-VER|4 carryover from prior generation
    MOVE 0 TO WS-GRP-CNT WS-GM-CNT WS-USE-MF-V3 WS-USE-MF-V4
    OPEN INPUT OLD-INBOX-FILE
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-USE-MF-V4 WS-USE-MF-V3
        CLOSE OLD-INBOX-FILE
    END-IF
    OPEN INPUT OLD-RPT-FILE
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-USE-MF-V3
        CLOSE OLD-RPT-FILE
    END-IF
    OPEN INPUT OLD-GRP-FILE
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-USE-MF-V3
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-OLD-GRP-REC
            READ OLD-GRP-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-OLD-GRP-REC(1:8) = "GRP-HDR|" AND WS-GRP-CNT < 64
                        ADD 1 TO WS-GRP-CNT
                        MOVE FD-OLD-GRP-REC(9:12)  TO WGH-ID(WS-GRP-CNT)
                        MOVE FD-OLD-GRP-REC(22:12) TO WGH-AGENT(WS-GRP-CNT)
                        MOVE FD-OLD-GRP-REC(35:8)  TO WGH-DR(WS-GRP-CNT)
                        MOVE FD-OLD-GRP-REC(44:8)  TO WGH-CR(WS-GRP-CNT)
                        MOVE FD-OLD-GRP-REC(53:15) TO WS-GRP-PARSE-CENTS
                        COMPUTE WGH-MNY-EA(WS-GRP-CNT) ROUNDED MODE IS NEAREST-EVEN =
                            WS-GRP-PARSE-CENTS / 100
                            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                        END-COMPUTE
                        MOVE FD-OLD-GRP-REC(69:4)  TO WGH-CNT(WS-GRP-CNT)
                        MOVE FD-OLD-GRP-REC(74:4)  TO WGH-K(WS-GRP-CNT)
                        MOVE FD-OLD-GRP-REC(79:64) TO WGH-DIGEST(WS-GRP-CNT)
                    END-IF
                    IF FD-OLD-GRP-REC(1:8) = "GRP-MEM|" AND WS-GM-CNT < 2048
                        ADD 1 TO WS-GM-CNT
                        MOVE FD-OLD-GRP-REC(9:12)  TO WGM-GRP-ID(WS-GM-CNT)
                        MOVE FD-OLD-GRP-REC(22:4)  TO WS-GRP-PARSE-SEQ
                        MOVE WS-GRP-PARSE-SEQ      TO WGM-SEQ(WS-GM-CNT)
                        MOVE FD-OLD-GRP-REC(27:6)  TO WS-GRP-PARSE-REC
                        MOVE WS-GRP-PARSE-REC      TO WGM-REC-NO(WS-GM-CNT)
                        MOVE FD-OLD-GRP-REC(34:12) TO WGM-TXN-REF(WS-GM-CNT)
                        MOVE FD-OLD-GRP-REC(47:15) TO WS-GRP-PARSE-CENTS
                        COMPUTE WGM-MNY-AMT(WS-GM-CNT) ROUNDED MODE IS NEAREST-EVEN =
                            WS-GRP-PARSE-CENTS / 100
                            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                        END-COMPUTE
                        MOVE FD-OLD-GRP-REC(63:4)  TO WGM-FEE-CODE(WS-GM-CNT)
                        MOVE FD-OLD-GRP-REC(68:68) TO WGM-MEMO(WS-GM-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE OLD-GRP-FILE
    END-IF
    .

*> GnuCOBOL never reports the end of a file whose last byte is a carriage return
COUNT-CONFIG-LINE.
    ADD 1 TO WS-CFG-LINES
    IF WS-CFG-LINES > 5000
        DISPLAY "BATCH FATAL: a schedule or register file has too many lines or no proper end" UPON SYSERR
        MOVE 1 TO WS-ABORT-FLAG
    END-IF
    .

*> A row that does not fit would be ignored, and a key or a revocation that is
*> ignored lets the wrong file through
REFUSE-LONG-CONFIG.
    DISPLAY "BATCH FATAL: too many rows in " FUNCTION TRIM(WS-OUT-NAME) UPON SYSERR
    MOVE 1 TO WS-ABORT-FLAG
    .

*> The same for a row or a file that cannot be read. A spelling mistake must not
*> switch off a quorum, a policy or a revocation.
REFUSE-CONFIG-ROW.
    DISPLAY "BATCH FATAL: line " WS-CFG-LINES " of " FUNCTION TRIM(WS-OUT-NAME)
            " is not valid. Nothing was closed" UPON SYSERR
    MOVE 1 TO WS-ABORT-FLAG
    .

*> For all files in schedules/. WS-CFG-CH is the first
*> character. WS-CFG-SKIP is 1 for a comment, which may be longer than the record
*> (status 06) and then comes in pieces. A longer row is not valid.
NEXT-CONFIG-LINE.
    ADD 1 TO WS-CFG-READS
    IF WS-CFG-READS > 5000
        MOVE 5000 TO WS-CFG-LINES
        PERFORM COUNT-CONFIG-LINE
        EXIT PARAGRAPH
    END-IF
    IF WS-CFG-CUT = 1
        MOVE 1 TO WS-CFG-SKIP
    ELSE
        PERFORM COUNT-CONFIG-LINE
        MOVE 0 TO WS-CFG-SKIP
        IF WS-CFG-CH = "#" MOVE 1 TO WS-CFG-SKIP END-IF
    END-IF
    MOVE 0 TO WS-CFG-CUT
    IF WS-FSTAT = "06"
        MOVE 1 TO WS-CFG-CUT
        IF WS-CFG-SKIP = 0 PERFORM REFUSE-CONFIG-ROW END-IF
    END-IF
    .

*> The name of an agent or of a quorum signer. One that differs from a known one only
*> in upper and lower case, or has a character that cannot be seen, is a mistake. An
*> unknown one may belong to an account that is opened later, so it is only pointed out.
CHECK-CONFIG-AGENT.
    MOVE 0 TO WS-CFG-KNOWN
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-AGENT-CNT OR WS-CFG-KNOWN = 1
        IF FUNCTION TRIM(WAGT-ID(WS-J)) = FUNCTION TRIM(WS-CFG-NAME) MOVE 1 TO WS-CFG-KNOWN END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-QRM-CNT OR WS-CFG-KNOWN = 1
        IF FUNCTION TRIM(WQM-SIGNER(WS-J)) = FUNCTION TRIM(WS-CFG-NAME) MOVE 1 TO WS-CFG-KNOWN END-IF
    END-PERFORM
    IF WS-CFG-KNOWN = 1 EXIT PARAGRAPH END-IF
    IF WS-CFG-NAME IS NOT PLAIN-ASCII
        PERFORM REFUSE-CONFIG-ROW
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-QRM-CNT
        IF FUNCTION UPPER-CASE(FUNCTION TRIM(WQM-SIGNER(WS-J)))
            = FUNCTION UPPER-CASE(FUNCTION TRIM(WS-CFG-NAME))
            PERFORM REFUSE-CONFIG-ROW
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-AGENT-CNT
        IF FUNCTION UPPER-CASE(FUNCTION TRIM(WAGT-ID(WS-J)))
            = FUNCTION UPPER-CASE(FUNCTION TRIM(WS-CFG-NAME))
            PERFORM REFUSE-CONFIG-ROW
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    DISPLAY "BATCH NOTE: line " WS-CFG-LINES " of " FUNCTION TRIM(WS-OUT-NAME) " names "
            FUNCTION TRIM(WS-CFG-NAME) ", which is no agent of an account and no quorum signer" UPON SYSERR
    .

*> Only a file that does not exist may be left out
CHECK-CONFIG-OPEN.
    MOVE 0 TO WS-CFG-READS WS-CFG-CUT
    IF WS-FSTAT NOT = "00" AND WS-FSTAT NOT = "05" AND WS-FSTAT NOT = "35"
        DISPLAY "BATCH FATAL: cannot read " FUNCTION TRIM(WS-OUT-NAME)
                " (status=" WS-FSTAT ")" UPON SYSERR
        MOVE 1 TO WS-ABORT-FLAG
    END-IF
    .

LOAD-SCHEDULES.
    MOVE 0 TO WS-RATE-CNT
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/rates.dat" TO WS-OUT-NAME
    OPEN INPUT RATE-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ RATE-FILE INTO RATE-SCHED-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE RATE-SCHED-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    IF RATE-SCHED-REC NOT = SPACES
                        PERFORM CHECK-RATE-ROW
                        IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                        IF WS-RATE-CNT = 32
                            PERFORM REFUSE-LONG-CONFIG
                            EXIT PERFORM
                        END-IF
                        ADD 1 TO WS-RATE-CNT
                        MOVE RATE-TIER        TO WR-TIER(WS-RATE-CNT)
                        MOVE RATE-BAL-SIDE    TO WR-BAL-SIDE(WS-RATE-CNT)
                        MOVE RATE-ANNUAL      TO WR-ANNUAL(WS-RATE-CNT)
                        MOVE RATE-OFFSET-ACCT TO WR-OFFSET-ACCT(WS-RATE-CNT)
                        MOVE RATE-DESC        TO WR-DESC(WS-RATE-CNT)
                    END-IF
            END-READ
            *> A tab or another character that no record can have
            IF WS-FSTAT(1:1) NOT = "0" AND WS-EOF = 0
                ADD 1 TO WS-CFG-LINES
                PERFORM REFUSE-CONFIG-ROW
                EXIT PERFORM
            END-IF
        END-PERFORM
        CLOSE RATE-FILE
    END-IF

    MOVE 0 TO WS-FSCHED-CNT
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/fees.dat" TO WS-OUT-NAME
    OPEN INPUT FEE-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ FEE-FILE INTO FEE-SCHED-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE FEE-SCHED-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    IF FEE-SCHED-REC NOT = SPACES
                        PERFORM CHECK-FEE-ROW
                        IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                        IF WS-FSCHED-CNT = 16
                            PERFORM REFUSE-LONG-CONFIG
                            EXIT PERFORM
                        END-IF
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
            *> A tab or another character that no record can have
            IF WS-FSTAT(1:1) NOT = "0" AND WS-EOF = 0
                ADD 1 TO WS-CFG-LINES
                PERFORM REFUSE-CONFIG-ROW
                EXIT PERFORM
            END-IF
        END-PERFORM
        CLOSE FEE-FILE
    END-IF

    MOVE 0 TO WS-STND-CNT
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/standing.dat" TO WS-OUT-NAME
    OPEN INPUT STND-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ STND-FILE INTO STND-SCHED-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE STND-SCHED-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    IF STND-SCHED-REC NOT = SPACES
                        PERFORM CHECK-STND-ROW
                        IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                        IF WS-STND-CNT = 64
                            PERFORM REFUSE-LONG-CONFIG
                            EXIT PERFORM
                        END-IF
                        ADD 1 TO WS-STND-CNT
                        MOVE STND-ID      TO WST-ID(WS-STND-CNT)
                        MOVE STND-RULE    TO WST-RULE(WS-STND-CNT)
                        MOVE STND-DR-ACCT TO WST-DR-ACCT(WS-STND-CNT)
                        MOVE STND-CR-ACCT TO WST-CR-ACCT(WS-STND-CNT)
                        MOVE STND-AMOUNT  TO WST-MNY-AMT(WS-STND-CNT)
                        MOVE STND-MEMO    TO WST-MEMO(WS-STND-CNT)
                    END-IF
            END-READ
            *> A tab or another character that no record can have
            IF WS-FSTAT(1:1) NOT = "0" AND WS-EOF = 0
                ADD 1 TO WS-CFG-LINES
                PERFORM REFUSE-CONFIG-ROW
                EXIT PERFORM
            END-IF
        END-PERFORM
        CLOSE STND-FILE
    END-IF

    *> Optional repeating-payment-group hold rule: schedules/repeat-hold.dat
    *> Format: REPEAT-HOLD|<K> (K in 0..255; 0 disables rule)
    MOVE 0 TO WS-RPT-K WS-RPT-FILE-PRESENT WS-RPT-K-SEEN
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/repeat-hold.dat" TO WS-OUT-NAME
    OPEN INPUT REPEAT-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-RPT-FILE-PRESENT WS-USE-MF-V3
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-RPT-REC
            READ REPEAT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE FD-RPT-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    IF FD-RPT-REC NOT = SPACES
                        IF WS-RPT-K-SEEN = 1
                            PERFORM REFUSE-LONG-CONFIG
                            EXIT PERFORM
                        END-IF
                        IF FD-RPT-REC(1:12) NOT = "REPEAT-HOLD|"
                            PERFORM REFUSE-CONFIG-ROW
                            EXIT PERFORM
                        END-IF
                        MOVE FUNCTION TRIM(FD-RPT-REC(13:)) TO WS-RPT-K-STR
                        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-RPT-K-STR)) TO WS-RPT-K-LEN
                        IF WS-RPT-K-LEN < 1 OR WS-RPT-K-LEN > 4
                            OR WS-RPT-K-STR(1:WS-RPT-K-LEN) IS NOT NUMERIC
                            PERFORM REFUSE-CONFIG-ROW
                            EXIT PERFORM
                        END-IF
                        MOVE FUNCTION NUMVAL(WS-RPT-K-STR(1:WS-RPT-K-LEN)) TO WS-RPT-K
                        IF WS-RPT-K > 255
                            PERFORM REFUSE-CONFIG-ROW
                            EXIT PERFORM
                        END-IF
                        MOVE 1 TO WS-RPT-K-SEEN
                    END-IF
            END-READ
            IF WS-FSTAT(1:1) NOT = "0" AND WS-EOF = 0
                ADD 1 TO WS-CFG-LINES
                PERFORM REFUSE-CONFIG-ROW
                EXIT PERFORM
            END-IF
        END-PERFORM
        CLOSE REPEAT-FILE
    END-IF

    *> Optional sealed agent inputs switch: schedules/seal-inputs.dat
    *> Format: SEAL-INPUTS|1 (enables MF-VER|4; once entered, stays active)
    MOVE 0 TO WS-SEAL-CFG-SEEN WS-CFG-LINES
    MOVE "schedules/seal-inputs.dat" TO WS-OUT-NAME
    OPEN INPUT SEAL-CFG-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-SEAL-CFG-REC
            READ SEAL-CFG-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE FD-SEAL-CFG-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    IF FD-SEAL-CFG-REC NOT = SPACES
                        IF WS-SEAL-CFG-SEEN = 1
                            PERFORM REFUSE-LONG-CONFIG
                            EXIT PERFORM
                        END-IF
                        IF FD-SEAL-CFG-REC(1:12) NOT = "SEAL-INPUTS|"
                            PERFORM REFUSE-CONFIG-ROW
                            EXIT PERFORM
                        END-IF
                        MOVE FUNCTION TRIM(FD-SEAL-CFG-REC(13:)) TO WS-SEAL-CFG-VAL
                        IF WS-SEAL-CFG-VAL = "1"
                            MOVE 1 TO WS-USE-MF-V4 WS-USE-MF-V3
                        ELSE
                            IF WS-SEAL-CFG-VAL NOT = "0"
                                PERFORM REFUSE-CONFIG-ROW
                                EXIT PERFORM
                            END-IF
                        END-IF
                        MOVE 1 TO WS-SEAL-CFG-SEEN
                    END-IF
            END-READ
            IF WS-FSTAT(1:1) NOT = "0" AND WS-EOF = 0
                ADD 1 TO WS-CFG-LINES
                PERFORM REFUSE-CONFIG-ROW
                EXIT PERFORM
            END-IF
        END-PERFORM
        CLOSE SEAL-CFG-FILE
    END-IF
    IF WS-SEAL-OPT = 1
        MOVE 1 TO WS-USE-MF-V4 WS-USE-MF-V3
    END-IF
    .

*> A number with a decimal point or spaces would be read as another number
CHECK-RATE-ROW.
    MOVE 1 TO WS-FIND-IDX
    MOVE 0 TO WS-FIND-ACCT
    IF RATE-OFFSET-ACCT IS NUMERIC
        MOVE RATE-OFFSET-ACCT TO WS-FIND-ACCT
        PERFORM FIND-ACCOUNT
    END-IF
    IF (RATE-TIER NOT = "OPER" AND RATE-TIER NOT = "RSRV" AND RATE-TIER NOT = "SYST") OR (RATE-BAL-SIDE NOT = "C" AND RATE-BAL-SIDE NOT = "D")
        OR RATE-ANNUAL IS NOT NUMERIC OR RATE-OFFSET-ACCT IS NOT NUMERIC OR WS-FIND-IDX = 0
        OR WS-FIND-ACCT = 29000000
        PERFORM REFUSE-CONFIG-ROW
    END-IF
    .

CHECK-FEE-ROW.
    MOVE 0 TO WS-CFG-KNOWN
    IF FEE-FLAT-AMT IS NUMERIC AND FEE-BPS-RATE IS NUMERIC AND FEE-MIN-AMT IS NUMERIC
        AND FEE-MAX-AMT IS NUMERIC AND FEE-SPLIT-CNT IS NUMERIC AND FEE-SPLIT-CNT >= 1
        AND FEE-SPLIT-CNT <= 3 AND (FEE-TXN-CODE = "XFR" OR FEE-TXN-CODE = "HLD")
        MOVE 1 TO WS-CFG-KNOWN
        MOVE 0 TO WS-CFG-WEIGHT
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > FEE-SPLIT-CNT
            IF FEE-SPLIT-ACCT(WS-I) IS NOT NUMERIC OR FEE-SPLIT-WT(WS-I) IS NOT NUMERIC
                MOVE 0 TO WS-CFG-KNOWN
            ELSE
                MOVE FEE-SPLIT-ACCT(WS-I) TO WS-FIND-ACCT
                PERFORM FIND-ACCOUNT
                IF WS-FIND-IDX = 0 OR FEE-SPLIT-ACCT(WS-I) = 29000000 MOVE 0 TO WS-CFG-KNOWN END-IF
                ADD FEE-SPLIT-WT(WS-I) TO WS-CFG-WEIGHT
            END-IF
        END-PERFORM
        *> Weights of zero cannot split anything, and would stop the close at the first fee
        IF WS-CFG-WEIGHT = 0 MOVE 0 TO WS-CFG-KNOWN END-IF
    END-IF
    IF WS-CFG-KNOWN = 0 PERFORM REFUSE-CONFIG-ROW END-IF
    .

CHECK-STND-ROW.
    MOVE 0 TO WS-CFG-KNOWN
    IF STND-RULE = "DAILY" AND STND-DR-ACCT IS NUMERIC AND STND-CR-ACCT IS NUMERIC
        AND STND-AMOUNT IS NUMERIC AND STND-DR-ACCT NOT = 29000000 AND STND-CR-ACCT NOT = 29000000
        MOVE STND-DR-ACCT TO WS-FIND-ACCT
        PERFORM FIND-ACCOUNT
        IF WS-FIND-IDX > 0
            MOVE STND-CR-ACCT TO WS-FIND-ACCT
            PERFORM FIND-ACCOUNT
        END-IF
        IF WS-FIND-IDX > 0 MOVE 1 TO WS-CFG-KNOWN END-IF
    END-IF
    *> A tab or the like in the memo could not be written to the journal
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > LENGTH OF STND-SCHED-REC
        IF STND-SCHED-REC(WS-J:1) < SPACE MOVE 0 TO WS-CFG-KNOWN END-IF
    END-PERFORM
    IF WS-CFG-KNOWN = 0 PERFORM REFUSE-CONFIG-ROW END-IF
    .

SEAL-AGENT-INBOXES.
    *> Issue #36: Seal every present agent inbox (.txn and optional .sig) in
    *> canonical WS-AGENT-TBL order into master/inbox.gNNNN before posting.
    MOVE 0 TO WS-IB-FILE-CNT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-AGENT-CNT
        MOVE 0 TO WS-IB-HAS-TXN(WS-I) WS-IB-HAS-SIG(WS-I)
        MOVE SPACES TO WS-INBOX-PATH
        STRING "inbox/" FUNCTION TRIM(WAGT-ID(WS-I)) ".txn"
            DELIMITED BY SIZE INTO WS-INBOX-PATH
        END-STRING
        OPEN INPUT INBOX-FILE
        IF WS-INB-STAT = "00"
            CLOSE INBOX-FILE
            MOVE 1 TO WS-IB-HAS-TXN(WS-I)
            ADD 1 TO WS-IB-FILE-CNT
            MOVE SPACES TO WS-SIG-PATH
            STRING "inbox/" FUNCTION TRIM(WAGT-ID(WS-I)) ".sig"
                DELIMITED BY SIZE INTO WS-SIG-PATH
            END-STRING
            OPEN INPUT SIG-FILE
            IF WS-SIG-STAT = "00"
                CLOSE SIG-FILE
                MOVE 1 TO WS-IB-HAS-SIG(WS-I)
            END-IF
        ELSE
            IF WS-INB-STAT NOT = "35"
                MOVE 1 TO WS-ABORT-FLAG
                EXIT PARAGRAPH
            END-IF
        END-IF
    END-PERFORM

    MOVE WS-NEW-INBOX-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT NEW-INBOX-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    MOVE SPACES TO FD-NEW-INBOX-REC
    STRING "INBOX-V1|GEN=" WS-NEXT-GEN-STR "|DATE=" WS-BUS-DATE
           "|FILES=" WS-IB-FILE-CNT
        DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-INBOX-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-NEW-INBOX-REC
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        CLOSE NEW-INBOX-FILE
        EXIT PARAGRAPH
    END-IF

    IF WS-HAS-CFG-PQKEYS = 1 AND WS-ABORT-FLAG = 0
        MOVE "PQ-KEYS"               TO WS-IB-CFG-KIND
        MOVE "schedules/pq-keys.dat" TO WS-IB-SRC-PATH
        PERFORM SEAL-ONE-PQ-CONFIG
    END-IF
    IF WS-HAS-CFG-QUORUM = 1 AND WS-ABORT-FLAG = 0
        MOVE "QUORUM"                TO WS-IB-CFG-KIND
        MOVE "schedules/quorum.dat"  TO WS-IB-SRC-PATH
        PERFORM SEAL-ONE-PQ-CONFIG
    END-IF
    IF WS-HAS-CFG-POLICY = 1 AND WS-ABORT-FLAG = 0
        MOVE "PQ-POLICY"               TO WS-IB-CFG-KIND
        MOVE "schedules/pq-policy.dat" TO WS-IB-SRC-PATH
        PERFORM SEAL-ONE-PQ-CONFIG
    END-IF
    IF WS-HAS-CFG-REVOKED = 1 AND WS-ABORT-FLAG = 0
        MOVE "REVOKED"               TO WS-IB-CFG-KIND
        MOVE "schedules/revoked.dat" TO WS-IB-SRC-PATH
        PERFORM SEAL-ONE-PQ-CONFIG
    END-IF

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-AGENT-CNT OR WS-ABORT-FLAG = 1
        IF WS-IB-HAS-TXN(WS-I) = 1
            PERFORM SEAL-ONE-AGENT-INBOX
        END-IF
    END-PERFORM

    IF WS-ABORT-FLAG = 0
        MOVE SPACES TO FD-NEW-INBOX-REC
        STRING "INBOX-END|" WS-IB-FILE-CNT DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-INBOX-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-INBOX-REC
        IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
    END-IF
    CLOSE NEW-INBOX-FILE
    .

SEAL-ONE-PQ-CONFIG.
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-IB-SRC-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-IB-SRC-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-IB-CFG-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    MOVE SPACES TO FD-NEW-INBOX-REC
    STRING "INBOX-CFG|" WS-IB-CFG-KIND "|" WS-IB-CFG-HASH
        DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-INBOX-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-NEW-INBOX-REC
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    MOVE "C" TO WS-IB-TAG
    MOVE "Z" TO WS-IB-HEX-TAG
    PERFORM STREAM-FILE-TO-BUNDLE
    IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF
    MOVE WS-IB-CUR-RECS TO WS-IB-CFG-RECS

    MOVE SPACES TO FD-NEW-INBOX-REC
    STRING "INBOX-CFG-END|" WS-IB-CFG-KIND "|" WS-IB-CFG-RECS
        DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-INBOX-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-NEW-INBOX-REC
    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
    .

SEAL-ONE-AGENT-INBOX.
    MOVE SPACES TO WS-IB-SRC-PATH
    STRING "inbox/" FUNCTION TRIM(WAGT-ID(WS-I)) ".txn"
        DELIMITED BY SIZE INTO WS-IB-SRC-PATH
    END-STRING
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-IB-SRC-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-IB-SRC-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-IB-TXN-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    IF WS-IB-HAS-SIG(WS-I) = 1
        MOVE SPACES TO WS-SIG-PATH
        STRING "inbox/" FUNCTION TRIM(WAGT-ID(WS-I)) ".sig"
            DELIMITED BY SIZE INTO WS-SIG-PATH
        END-STRING
        MOVE "F" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        MOVE WS-SIG-PATH TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SIG-PATH)) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-IB-SIG-HASH WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PARAGRAPH
        END-IF
    ELSE
        MOVE ALL "0" TO WS-IB-SIG-HASH
    END-IF

    MOVE SPACES TO FD-NEW-INBOX-REC
    STRING "INBOX-FILE|" WAGT-ID(WS-I) "|" WS-IB-TXN-HASH "|"
           WS-IB-HAS-SIG(WS-I) "|" WS-IB-SIG-HASH
        DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-INBOX-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-NEW-INBOX-REC
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    MOVE "T" TO WS-IB-TAG
    MOVE "X" TO WS-IB-HEX-TAG
    PERFORM STREAM-FILE-TO-BUNDLE
    IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF
    MOVE WS-IB-CUR-RECS TO WS-IB-TXN-RECS

    MOVE 0 TO WS-IB-SIG-RECS
    IF WS-IB-HAS-SIG(WS-I) = 1
        MOVE WS-SIG-PATH TO WS-IB-SRC-PATH
        MOVE "S" TO WS-IB-TAG
        MOVE "Y" TO WS-IB-HEX-TAG
        PERFORM STREAM-FILE-TO-BUNDLE
        IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF
        MOVE WS-IB-CUR-RECS TO WS-IB-SIG-RECS
    END-IF

    MOVE SPACES TO FD-NEW-INBOX-REC
    STRING "INBOX-FILE-END|" WAGT-ID(WS-I) "|" WS-IB-TXN-RECS "|" WS-IB-SIG-RECS
        DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-INBOX-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-NEW-INBOX-REC
    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
    .

STREAM-FILE-TO-BUNDLE.
    MOVE 0 TO WS-IB-CUR-RECS WS-IB-LLEN WS-IB-HEX-ACTIVE
    MOVE 1 TO WS-IB-PRINT
    MOVE SPACES TO WS-IB-LINE
    MOVE WS-IB-SRC-PATH TO WS-IB-BLK-PATH
    MOVE "O" TO WS-IB-BLK-OP
    CALL "FILE-BLOCK" USING WS-IB-BLK-OP WS-IB-BLK-PATH WS-IB-BLK-BUF WS-IB-BLK-LEN WS-IB-BLK-ERR
    IF WS-IB-BLK-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    MOVE "N" TO WS-IB-BLK-OP
    PERFORM UNTIL WS-IB-BLK-ERR NOT = 0 OR WS-ABORT-FLAG = 1
        CALL "FILE-BLOCK" USING WS-IB-BLK-OP WS-IB-BLK-PATH WS-IB-BLK-BUF WS-IB-BLK-LEN WS-IB-BLK-ERR
        IF WS-IB-BLK-ERR NOT = 0
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PERFORM
        END-IF
        IF WS-IB-BLK-LEN = 0
            EXIT PERFORM
        END-IF
        PERFORM VARYING WS-IB-POS FROM 1 BY 1 UNTIL WS-IB-POS > WS-IB-BLK-LEN OR WS-ABORT-FLAG = 1
            MOVE WS-IB-BLK-BUF(WS-IB-POS:1) TO WS-IB-CH
            IF WS-IB-CH = X"0A"
                IF WS-IB-PRINT = 1 AND WS-IB-HEX-ACTIVE = 0
                    MOVE SPACES TO FD-NEW-INBOX-REC
                    IF WS-IB-LLEN = 0
                        STRING WS-IB-TAG "||" DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
                    ELSE
                        STRING WS-IB-TAG "|" WS-IB-LINE(1:WS-IB-LLEN) "|"
                            DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
                    END-IF
                    COMPUTE WS-OUT-LEN = WS-IB-LLEN + 3
                    PERFORM NOTE-RECORD
                    WRITE FD-NEW-INBOX-REC
                    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
                    ADD 1 TO WS-IB-CUR-RECS
                ELSE
                    ADD 1 TO WS-IB-LLEN
                    MOVE X"0A" TO WS-IB-LINE(WS-IB-LLEN:1)
                    PERFORM FLUSH-IB-LINE-HEX
                END-IF
                MOVE 0 TO WS-IB-LLEN WS-IB-HEX-ACTIVE
                MOVE 1 TO WS-IB-PRINT
                MOVE SPACES TO WS-IB-LINE
            ELSE
                IF WS-IB-LLEN = 200
                    PERFORM FLUSH-IB-LINE-HEX
                    MOVE 0 TO WS-IB-LLEN
                    MOVE 1 TO WS-IB-HEX-ACTIVE
                    MOVE SPACES TO WS-IB-LINE
                END-IF
                ADD 1 TO WS-IB-LLEN
                MOVE WS-IB-CH TO WS-IB-LINE(WS-IB-LLEN:1)
                IF WS-IB-CH < SPACE OR WS-IB-CH > "~"
                    MOVE 0 TO WS-IB-PRINT
                END-IF
            END-IF
        END-PERFORM
    END-PERFORM
    IF WS-ABORT-FLAG = 0 AND WS-IB-LLEN > 0
        PERFORM FLUSH-IB-LINE-HEX
    END-IF
    .

FLUSH-IB-LINE-HEX.
    MOVE 1 TO WS-IB-OFF
    PERFORM UNTIL WS-IB-OFF > WS-IB-LLEN OR WS-ABORT-FLAG = 1
        COMPUTE WS-IB-CHUNK = WS-IB-LLEN - WS-IB-OFF + 1
        IF WS-IB-CHUNK > 64 MOVE 64 TO WS-IB-CHUNK END-IF
        MOVE "E" TO WS-IB-HEX-MODE
        MOVE SPACES TO WS-IB-HEX-BYTES WS-IB-HEX-OUT
        MOVE WS-IB-LINE(WS-IB-OFF:WS-IB-CHUNK) TO WS-IB-HEX-BYTES(1:WS-IB-CHUNK)
        MOVE WS-IB-CHUNK TO WS-IB-HEX-LEN
        CALL "HEX-CODEC" USING WS-IB-HEX-MODE WS-IB-HEX-BYTES WS-IB-HEX-LEN
                               WS-IB-HEX-OUT WS-IB-HEX-ERR
        IF WS-IB-HEX-ERR NOT = 0
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PERFORM
        END-IF
        MOVE WS-IB-CHUNK TO WS-IB-CHUNK-D
        COMPUTE WS-IB-HEX-CHARS = WS-IB-CHUNK * 2
        MOVE SPACES TO FD-NEW-INBOX-REC
        STRING WS-IB-HEX-TAG "|" WS-IB-CHUNK-D "|" WS-IB-HEX-OUT(1:WS-IB-HEX-CHARS)
            DELIMITED BY SIZE INTO FD-NEW-INBOX-REC
        END-STRING
        COMPUTE WS-OUT-LEN = 7 + WS-IB-HEX-CHARS
        PERFORM NOTE-RECORD
        WRITE FD-NEW-INBOX-REC
        IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
        ADD 1 TO WS-IB-CUR-RECS
        ADD WS-IB-CHUNK TO WS-IB-OFF
    END-PERFORM
    .

PROCESS-ALL-AGENT-INBOXES.
    PERFORM VARYING WS-CUR-AGENT-IDX FROM 1 BY 1
            UNTIL WS-CUR-AGENT-IDX > WS-AGENT-CNT
        MOVE WAGT-ID(WS-CUR-AGENT-IDX) TO WS-CUR-AGENT
        MOVE WAGT-PRIM-IDX(WS-CUR-AGENT-IDX) TO WS-CUR-PRIM-IDX
        PERFORM PROCESS-ONE-INBOX
    END-PERFORM
    MOVE 0 TO WS-HDR-SEEN WS-FILE-SEQ
    .

PROCESS-ONE-INBOX.
    MOVE 0 TO WS-HDR-SEEN WS-FILE-SEQ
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
    MOVE 0 TO WS-EOF WS-FILE-BAD WS-HDR-SEEN WS-TRL-SEEN WS-REPLAY-DUE
    MOVE 0 TO WS-FILE-SEQ WS-FILE-REC-NO WS-STG-CNT
    MOVE 0 TO WS-CALC-CNT WS-MNY-CALC-AMT WS-CALC-HASH WS-CALC-OVER

    PERFORM UNTIL WS-EOF = 1
        READ INBOX-FILE INTO INBOX-REC
            AT END
                MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-FILE-REC-NO
                PERFORM STAGE-INBOX-LINE
                *> GnuCOBOL never reports the end of a file whose last byte is a
                *> carriage return. The largest valid file has 258 lines.
                IF WS-FILE-REC-NO >= 1000
                    MOVE 1 TO WS-EOF
                    MOVE 0 TO WS-REPLAY-DUE
                    MOVE "E008" TO WS-REJ-CODE-W
                    MOVE "FILE" TO WS-REJ-REF-W
                    MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                    MOVE "Inbox has too many lines or no proper end" TO WS-REJ-DTL-W
                    PERFORM REFUSE-FILE
                END-IF
        END-READ
    END-PERFORM
    CLOSE INBOX-FILE
    IF WS-REPLAY-DUE = 1
        PERFORM CHECK-REPLAY-OR-CONFLICT
    END-IF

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

    *> Wave 13: Verify post-quantum L-LMS-SHA256 signature / M-of-N quorum if configured
    PERFORM VERIFY-INBOX-PQ-AUTH
    IF WS-PQ-AUTH-OK = 0
        ADD 1 TO WS-FILES-REJECTED
        ADD WS-STG-CNT TO WS-RECS-REJECTED
        EXIT PARAGRAPH
    END-IF

    *> File control totals and PQ auth passed! Advance sequence, record replay digest & post details
    IF WS-CUR-PRIM-IDX > 0
        MOVE WS-FILE-SEQ TO WA-NEW-SEQ(WS-CUR-PRIM-IDX)
    END-IF
    PERFORM RECORD-REPLAY-ENTRY
    PERFORM POST-STAGED-DETAILS
    .

STAGE-INBOX-LINE.
    IF WS-REPLAY-DUE = 1
        IF INB-REC-TYPE = "D"
            ADD 1 TO WS-STG-CNT
            ADD 1 TO WS-RECS-READ
        END-IF
        EXIT PARAGRAPH
    END-IF

    *> Control characters cannot be stored in the journal, so they stop here
    IF INBOX-REC IS NOT TEXT-ONLY
        IF INB-REC-TYPE = "D"
            ADD 1 TO WS-RECS-READ
            ADD 1 TO WS-RECS-REJECTED
        END-IF
        MOVE "E008" TO WS-REJ-CODE-W
        MOVE "RECORD" TO WS-REJ-REF-W
        MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
        MOVE "Control character in inbox record" TO WS-REJ-DTL-W
        PERFORM REFUSE-FILE
        EXIT PARAGRAPH
    END-IF

    EVALUATE INB-REC-TYPE
        WHEN "H"
            IF WS-FILE-REC-NO NOT = 1 OR WS-HDR-SEEN = 1
                MOVE "E001" TO WS-REJ-CODE-W
                MOVE "HEADER" TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Duplicate or misplaced H header record" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
                EXIT PARAGRAPH
            END-IF
            MOVE 1 TO WS-HDR-SEEN
            IF FUNCTION TRIM(HDR-AGENT-ID) NOT = FUNCTION TRIM(WS-CUR-AGENT)
                MOVE "E002" TO WS-REJ-CODE-W
                MOVE "HEADER" TO WS-REJ-REF-W
                MOVE 1 TO WS-REJ-REC-W
                MOVE "Header agent ID does not match inbox file owner" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
                EXIT PARAGRAPH
            END-IF
            IF HDR-BATCH-SEQ IS NOT NUMERIC
                MOVE "E001" TO WS-REJ-CODE-W
                MOVE "HEADER" TO WS-REJ-REF-W
                MOVE 1 TO WS-REJ-REC-W
                MOVE "Non-numeric batch sequence in header" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
                EXIT PARAGRAPH
            END-IF
            IF HDR-BUS-DATE IS NOT NUMERIC OR HDR-PRIMARY-ACCT IS NOT NUMERIC
                MOVE "E001" TO WS-REJ-CODE-W
                MOVE "HEADER" TO WS-REJ-REF-W
                MOVE 1 TO WS-REJ-REC-W
                MOVE "Non-numeric date or account in header" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
                EXIT PARAGRAPH
            END-IF
            MOVE HDR-BATCH-SEQ TO WS-FILE-SEQ
            IF WS-CUR-PRIM-IDX > 0 AND WS-FILE-SEQ <= WA-LAST-SEQ(WS-CUR-PRIM-IDX)
                *> Hashing waits until the whole file proved to be short
                MOVE 1 TO WS-REPLAY-DUE
                EXIT PARAGRAPH
            END-IF

        WHEN "D"
            ADD 1 TO WS-RECS-READ
            IF WS-TRL-SEEN = 1
                ADD 1 TO WS-RECS-REJECTED
                MOVE "E004" TO WS-REJ-CODE-W
                MOVE DTL-TXN-REF TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Detail record after T trailer" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
                EXIT PARAGRAPH
            END-IF
            *> A hold or approval is found again only by its reference
            IF DTL-TXN-REF = SPACES
                OR DTL-DR-ACCT IS NOT NUMERIC
                OR DTL-CR-ACCT IS NOT NUMERIC
                OR DTL-AMOUNT IS NOT NUMERIC
                OR DTL-EXPIRY-DATE IS NOT NUMERIC
                ADD 1 TO WS-RECS-REJECTED
                MOVE "E008" TO WS-REJ-CODE-W
                MOVE DTL-TXN-REF TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Non-numeric field or blank reference in detail record" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
                EXIT PARAGRAPH
            END-IF
            ADD 1 TO WS-CALC-CNT
            ADD DTL-AMOUNT TO WS-MNY-CALC-AMT
                ON SIZE ERROR
                    MOVE 1 TO WS-CALC-OVER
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
                ADD 1 TO WS-RECS-REJECTED
                MOVE "E008" TO WS-REJ-CODE-W
                MOVE DTL-TXN-REF TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Inbox exceeds maximum 256 detail records (file rejected)" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
            END-IF

        WHEN "T"
            MOVE 1 TO WS-TRL-SEEN
            IF TRL-DETAIL-COUNT IS NOT NUMERIC
                OR TRL-AMOUNT-SUM IS NOT NUMERIC
                OR TRL-ACCT-HASH IS NOT NUMERIC
                MOVE "E004" TO WS-REJ-CODE-W
                MOVE "TRAILER" TO WS-REJ-REF-W
                MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                MOVE "Malformed non-numeric trailer fields" TO WS-REJ-DTL-W
                PERFORM REFUSE-FILE
                EXIT PARAGRAPH
            END-IF
            MOVE TRL-AMOUNT-SUM TO WS-TRL-MNY-AMT
            EVALUATE TRUE
                WHEN TRL-DETAIL-COUNT NOT = WS-CALC-CNT
                    MOVE "E005" TO WS-REJ-CODE-W
                    MOVE "TRAILER" TO WS-REJ-REF-W
                    MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                    MOVE "Trailer detail count mismatch (entire file rejected)" TO WS-REJ-DTL-W
                    PERFORM REFUSE-FILE
                WHEN WS-CALC-OVER = 1 OR WS-TRL-MNY-AMT NOT = WS-MNY-CALC-AMT
                    MOVE "E006" TO WS-REJ-CODE-W
                    MOVE "TRAILER" TO WS-REJ-REF-W
                    MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                    MOVE "Trailer amount control total mismatch (entire file rejected)" TO WS-REJ-DTL-W
                    PERFORM REFUSE-FILE
                WHEN TRL-ACCT-HASH NOT = WS-CALC-HASH
                    MOVE "E007" TO WS-REJ-CODE-W
                    MOVE "TRAILER" TO WS-REJ-REF-W
                    MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
                    MOVE "Trailer account hash total mismatch (entire file rejected)" TO WS-REJ-DTL-W
                    PERFORM REFUSE-FILE
            END-EVALUATE

        WHEN OTHER
            MOVE "E008" TO WS-REJ-CODE-W
            MOVE "RECORD" TO WS-REJ-REF-W
            MOVE WS-FILE-REC-NO TO WS-REJ-REC-W
            MOVE "Invalid inbox record type (expected H, D, or T)" TO WS-REJ-DTL-W
            PERFORM REFUSE-FILE
    END-EVALUATE
    .

REFUSE-FILE.
    *> One refused file gets one register row, for the first fault found. Later
    *> faults are often only a consequence of it.
    IF WS-FILE-BAD = 0
        MOVE 1 TO WS-FILE-BAD
        PERFORM RECORD-REJECT
    END-IF
    .

POST-STAGED-DETAILS.
    IF WS-RPT-K > 0 AND WS-CUR-AGENT NOT = "OPERATOR" AND WS-STG-CNT > 0
        PERFORM DETECT-REPEAT-GROUPS
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STG-CNT
        IF WSG-DONE(WS-I) = 0 PERFORM CHECK-REFERENCE END-IF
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
                WHEN "ROT"
                    PERFORM HANDLE-ROT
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

*> One reference, one payment (E035). A payment that posted, or still waits for
*> approval, is not made again under the same reference.
CHECK-REFERENCE.
    IF WSG-TXN-CODE(WS-I) NOT = "XFR" AND WSG-TXN-CODE(WS-I) NOT = "CMP"
        AND WSG-TXN-CODE(WS-I) NOT = "SPL" AND WSG-TXN-CODE(WS-I) NOT = "HLD"
        EXIT PARAGRAPH
    END-IF
    MOVE WS-CUR-AGENT-IDX TO WS-REF-AGENT
    MOVE WSG-TXN-REF(WS-I) TO WS-REF-TEXT
    MOVE SPACES TO WS-REJ-DTL-W
    PERFORM FIND-REFERENCE
    IF WS-REF-USED = 1
        MOVE WRF-GEN(WS-REF-AT) TO WS-REF-GEN
        STRING "Reference already used by a payment in g" WS-REF-GEN DELIMITED BY SIZE
            INTO WS-REJ-DTL-W
        END-STRING
    ELSE
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
            IF WP-STATUS(WS-J) = "P"
                AND WP-EXPIRY-DATE(WS-J) >= WS-BUS-DATE
                AND WP-AGENT-ID(WS-J) = WS-CUR-AGENT
                IF WP-ID(WS-J) = WS-REF-TEXT
                    MOVE 1 TO WS-REF-USED
                    MOVE "Reference belongs to a payment that waits for approval" TO WS-REJ-DTL-W
                    EXIT PERFORM
                END-IF
                IF WP-MEMO(WS-J)(1:7) = "RPTGRP|"
                    PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > WS-GM-CNT
                        IF WGM-GRP-ID(WS-GRP-M) = WP-ID(WS-J)
                            AND WGM-TXN-REF(WS-GRP-M) = WS-REF-TEXT
                            MOVE 1 TO WS-REF-USED
                            MOVE "Reference belongs to a repeating group that waits for approval" TO WS-REJ-DTL-W
                            EXIT PERFORM
                        END-IF
                    END-PERFORM
                    IF WS-REF-USED = 1 EXIT PERFORM END-IF
                END-IF
            END-IF
        END-PERFORM
    END-IF
    IF WS-REF-USED = 0 EXIT PARAGRAPH END-IF

    *> All legs of a group are refused together
    MOVE WSG-TXN-CODE(WS-I) TO WS-REF-CODE
    MOVE "E035" TO WS-REJ-CODE-W
    PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J > WS-STG-CNT
        IF WS-J = WS-I
            OR ((WS-REF-CODE = "CMP" OR WS-REF-CODE = "SPL") AND WSG-DONE(WS-J) = 0
                AND WSG-TXN-CODE(WS-J) = WS-REF-CODE AND WSG-TXN-REF(WS-J) = WS-REF-TEXT)
            MOVE 1 TO WSG-DONE(WS-J)
            ADD 1 TO WS-RECS-REJECTED
            MOVE WS-REF-TEXT TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-J) TO WS-REJ-REC-W
            PERFORM RECORD-REJECT
        END-IF
    END-PERFORM
    .

*> Sets WS-REF-AT to the slot of WS-REF-KEY, or to the free slot where it belongs
FIND-REFERENCE.
    MOVE 0 TO WS-REF-USED
    COMPUTE WS-REF-HASH = FUNCTION MOD(WS-REF-P1 * WS-REF-MULT(1) + WS-REF-P2 * WS-REF-MULT(2)
        + WS-REF-P3 * WS-REF-MULT(3) + WS-REF-P4 * WS-REF-MULT(4), WS-REF-PRIME)
    DIVIDE WS-REF-HASH BY WS-REF-SLOTS GIVING WS-REF-QUOT REMAINDER WS-REF-AT
    ADD 1 TO WS-REF-AT
    PERFORM UNTIL WRF-ITEM(WS-REF-AT) = SPACES
        IF WRF-KEY(WS-REF-AT) = WS-REF-KEY
            MOVE 1 TO WS-REF-USED
            EXIT PERFORM
        END-IF
        ADD 1 TO WS-REF-AT
        IF WS-REF-AT > WS-REF-SLOTS MOVE 1 TO WS-REF-AT END-IF
    END-PERFORM
    .

*> Notes WS-REF-KEY as used in WS-REF-NEW-GEN. The newest generation stays.
NOTE-REFERENCE.
    PERFORM FIND-REFERENCE
    IF WS-REF-USED = 0
        IF WS-REF-CNT >= 520000
            DISPLAY "BATCH FATAL: too many references in the last 30 generations" UPON SYSERR
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PARAGRAPH
        END-IF
        ADD 1 TO WS-REF-CNT
        MOVE WS-REF-KEY TO WRF-KEY(WS-REF-AT)
        MOVE WS-REF-NEW-GEN TO WRF-GEN(WS-REF-AT)
    END-IF
    .

*> The payments of the last 30 generations, newest first, for E035. Also what
*> earlier closes for the same business date already took from the daily limits.
LOAD-PAST-JOURNALS.
    *> The time changes only where a reference stands in the table, never a result.
    *> Four characters of it go to each multiplier.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 4
        MOVE WS-PREV-CHAIN-HASH((WS-I - 1) * 16 + 1:16) TO WS-REF-SALT((WS-I - 1) * 20 + 1:16)
        MOVE FUNCTION CURRENT-DATE(13:4) TO WS-REF-SALT((WS-I - 1) * 20 + 17:4)
    END-PERFORM
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 4
        MOVE 0 TO WS-REF-HASH
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > 20
            COMPUTE WS-REF-HASH = FUNCTION MOD(WS-REF-HASH * 65599
                + FUNCTION ORD(WS-REF-SALT((WS-I - 1) * 20 + WS-J:1)), WS-REF-PRIME)
        END-PERFORM
        COMPUTE WS-REF-MULT(WS-I) = FUNCTION MAX(WS-REF-HASH, 1)
    END-PERFORM
    MOVE WS-PREV-GEN TO WS-PAST-GEN
    MOVE 1 TO WS-PAST-SAME-DAY
    PERFORM VARYING WS-PAST-BACK FROM 1 BY 1
        UNTIL WS-PAST-GEN = 0 OR WS-ABORT-FLAG = 1
            OR (WS-PAST-BACK > 30 AND WS-PAST-SAME-DAY = 0)
        PERFORM READ-PAST-JOURNAL
        SUBTRACT 1 FROM WS-PAST-GEN
    END-PERFORM
    .

READ-PAST-JOURNAL.
    MOVE SPACES TO WS-PAST-PATH
    STRING "master/journal.g" WS-PAST-GEN DELIMITED BY SIZE INTO WS-PAST-PATH
    MOVE 0 TO WS-PAST-ROWS WS-MNY-PAST-NET
    OPEN INPUT PAST-JRN-FILE
    PERFORM UNTIL WS-ABORT-FLAG = 1
        IF WS-FSTAT = "00"
            MOVE SPACES TO FD-PAST-JRN-REC
            READ PAST-JRN-FILE INTO JRN-REC END-READ
            IF WS-FSTAT = "10" EXIT PERFORM END-IF
        END-IF
        ADD 1 TO WS-PAST-ROWS
        IF WS-FSTAT NOT = "00" OR WS-PAST-ROWS > 200000
            OR JRN-GEN NOT = WS-PAST-GEN OR JRN-AMOUNT IS NOT NUMERIC
            MOVE 1 TO WS-ABORT-FLAG
        ELSE
            PERFORM TAKE-PAST-ROW
        END-IF
    END-PERFORM
    CLOSE PAST-JRN-FILE
    PERFORM CHECK-PAST-COUNT
    IF WS-ABORT-FLAG = 1 OR WS-MNY-PAST-NET NOT = 0
        DISPLAY "BATCH FATAL: " FUNCTION TRIM(WS-PAST-PATH)
                " is missing or damaged. Run ledgerbol-verify" UPON SYSERR
        MOVE 1 TO WS-ABORT-FLAG
    END-IF
    .

*> An emptied journal balances too, and its payments could then be made again. The
*> summary has the number of legs. Checking the digests of 30 journals here would take
*> longer than the close, so a changed reference is left to ledgerbol-verify.
CHECK-PAST-COUNT.
    MOVE SPACES TO WS-PAST-PATH
    STRING "master/summary.g" WS-PAST-GEN DELIMITED BY SIZE INTO WS-PAST-PATH
    MOVE SPACES TO FD-PAST-JRN-REC
    OPEN INPUT PAST-JRN-FILE
    IF WS-FSTAT = "00"
        READ PAST-JRN-FILE END-READ
        CLOSE PAST-JRN-FILE
    END-IF
    *> Generation in 1 to 4, SUM-JRN-LEGS in 68 to 73
    IF FD-PAST-JRN-REC(1:4) NOT = WS-PAST-GEN OR FD-PAST-JRN-REC(68:6) IS NOT NUMERIC
        MOVE 1 TO WS-ABORT-FLAG
    ELSE
        IF FUNCTION NUMVAL(FD-PAST-JRN-REC(68:6)) NOT = WS-PAST-ROWS
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
    END-IF
    MOVE SPACES TO WS-PAST-PATH
    STRING "master/journal.g" WS-PAST-GEN DELIMITED BY SIZE INTO WS-PAST-PATH
    .

TAKE-PAST-ROW.
    IF JRN-SIGN = "+"
        ADD JRN-AMOUNT TO WS-MNY-PAST-NET ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG END-ADD
    ELSE
        SUBTRACT JRN-AMOUNT FROM WS-MNY-PAST-NET ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG END-SUBTRACT
    END-IF
    IF JRN-BUS-DATE NOT = WS-BUS-DATE MOVE 0 TO WS-PAST-SAME-DAY END-IF
    IF JRN-TXN-CODE NOT = "XFR" AND JRN-TXN-CODE NOT = "CMP" AND JRN-TXN-CODE NOT = "SPL"
        AND JRN-TXN-CODE NOT = "HLD" AND JRN-TXN-CODE NOT = "APR"
        EXIT PARAGRAPH
    END-IF
    IF WS-PAST-BACK <= 30
        *> Rows of one agent mostly follow each other
        IF WS-REF-AGENT = 0 OR WS-REF-AGENT > WS-AGENT-CNT MOVE 1 TO WS-REF-AGENT END-IF
        IF WAGT-ID(WS-REF-AGENT) NOT = JRN-AGENT-ID
            MOVE 0 TO WS-REF-AGENT
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-AGENT-CNT
                IF WAGT-ID(WS-J) = JRN-AGENT-ID
                    MOVE WS-J TO WS-REF-AGENT
                    EXIT PERFORM
                END-IF
            END-PERFORM
        END-IF
        IF WS-REF-AGENT > 0
            MOVE JRN-TXN-REF TO WS-REF-TEXT
            MOVE WS-PAST-GEN TO WS-REF-NEW-GEN
            PERFORM NOTE-REFERENCE
        END-IF
    END-IF
    *> The same amounts that the handlers add. An approval is not among them.
    IF JRN-BUS-DATE = WS-BUS-DATE AND JRN-SIGN = "+" AND JRN-TXN-CODE NOT = "APR"
        MOVE JRN-ACCT-ID TO WS-FIND-ACCT
        PERFORM FIND-ACCOUNT
        IF WS-FIND-IDX > 0
            ADD JRN-AMOUNT TO WA-MNY-DAILY-DEBIT(WS-FIND-IDX)
                ON SIZE ERROR MOVE WS-MNY-TOP TO WA-MNY-DAILY-DEBIT(WS-FIND-IDX)
            END-ADD
        END-IF
        IF JRN-TXN-CODE = "XFR" AND JRN-AGENT-ID NOT = "OPERATOR"
            PERFORM NOTE-DAY-REPEAT-COUNT
        END-IF
    END-IF
    .

NOTE-DAY-REPEAT-COUNT.
    MOVE 0 TO WS-GRP-FOUND
    PERFORM VARYING WS-GRP-G FROM 1 BY 1 UNTIL WS-GRP-G > WS-DAY-RPT-CNT
        IF WDR-AGENT(WS-GRP-G) = JRN-AGENT-ID
            AND WDR-DR(WS-GRP-G) = JRN-ACCT-ID
            AND WDR-CR(WS-GRP-G) = JRN-COUNTER-ACCT
            AND WDR-MNY-AMT(WS-GRP-G) = JRN-AMOUNT
            ADD 1 TO WDR-CNT(WS-GRP-G)
            MOVE 1 TO WS-GRP-FOUND
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-GRP-FOUND = 0 AND WS-DAY-RPT-CNT < 512
        ADD 1 TO WS-DAY-RPT-CNT
        MOVE JRN-AGENT-ID     TO WDR-AGENT(WS-DAY-RPT-CNT)
        MOVE JRN-ACCT-ID      TO WDR-DR(WS-DAY-RPT-CNT)
        MOVE JRN-COUNTER-ACCT TO WDR-CR(WS-DAY-RPT-CNT)
        MOVE JRN-AMOUNT       TO WDR-MNY-AMT(WS-DAY-RPT-CNT)
        MOVE 1                TO WDR-CNT(WS-DAY-RPT-CNT)
    END-IF
    .

*> Issue #33: Count candidate XFR payments per (DR, CR, AMOUNT) before posting.
*> When same-day posted + file count > K, hold ALL members of that group in
*> this file as ONE pending group item (H002) bound by an incremental SHA-256
*> member digest so one operator APR or REJ decides the whole group.
DETECT-REPEAT-GROUPS.
    MOVE 0 TO WS-FG-CNT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STG-CNT
        MOVE 0 TO WS-STG-CAND(WS-I)
        IF WSG-DONE(WS-I) = 0 AND WSG-TXN-CODE(WS-I) = "XFR"
            AND WSG-MNY-AMT(WS-I) > 0
            AND WSG-DR-ACCT(WS-I) NOT = 29000000
            AND WSG-CR-ACCT(WS-I) NOT = 29000000
            MOVE 1 TO WS-GRP-CAND-OK
            *> Do not count references that E035 will refuse
            MOVE WS-CUR-AGENT-IDX TO WS-REF-AGENT
            MOVE WSG-TXN-REF(WS-I) TO WS-REF-TEXT
            PERFORM FIND-REFERENCE
            IF WS-REF-USED = 1
                MOVE 0 TO WS-GRP-CAND-OK
            END-IF
            IF WS-GRP-CAND-OK = 1
                PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
                    IF WP-STATUS(WS-J) = "P"
                        AND WP-EXPIRY-DATE(WS-J) >= WS-BUS-DATE
                        AND WP-AGENT-ID(WS-J) = WS-CUR-AGENT
                        IF WP-ID(WS-J) = WS-REF-TEXT
                            MOVE 0 TO WS-GRP-CAND-OK
                            EXIT PERFORM
                        END-IF
                        IF WP-MEMO(WS-J)(1:7) = "RPTGRP|"
                            PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > WS-GM-CNT
                                IF WGM-GRP-ID(WS-GRP-M) = WP-ID(WS-J)
                                    AND WGM-TXN-REF(WS-GRP-M) = WS-REF-TEXT
                                    MOVE 0 TO WS-GRP-CAND-OK
                                    EXIT PERFORM
                                END-IF
                            END-PERFORM
                            IF WS-GRP-CAND-OK = 0 EXIT PERFORM END-IF
                        END-IF
                    END-IF
                END-PERFORM
            END-IF
            IF WS-GRP-CAND-OK = 1
                MOVE 0 TO WS-GRP-DUP-REF
                PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J >= WS-I
                    IF WSG-DONE(WS-J) = 0 AND WSG-TXN-REF(WS-J) = WS-REF-TEXT
                        AND (WSG-TXN-CODE(WS-J) = "XFR" OR WSG-TXN-CODE(WS-J) = "CMP"
                             OR WSG-TXN-CODE(WS-J) = "SPL" OR WSG-TXN-CODE(WS-J) = "HLD")
                        MOVE 1 TO WS-GRP-DUP-REF
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-GRP-DUP-REF = 1 MOVE 0 TO WS-GRP-CAND-OK END-IF
            END-IF
            IF WS-GRP-CAND-OK = 1
                MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
                PERFORM FIND-ACCOUNT
                MOVE WS-FIND-IDX TO WS-DR-IDX
                MOVE WSG-CR-ACCT(WS-I) TO WS-FIND-ACCT
                PERFORM FIND-ACCOUNT
                MOVE WS-FIND-IDX TO WS-CR-IDX
                IF WS-DR-IDX = 0 OR WS-CR-IDX = 0
                    OR WA-STATUS(WS-DR-IDX) NOT = "A"
                    OR (WA-STATUS(WS-CR-IDX) NOT = "A" AND WA-STATUS(WS-CR-IDX) NOT = "F")
                    OR WA-AGENT-ID(WS-DR-IDX) NOT = WS-CUR-AGENT
                    MOVE 0 TO WS-GRP-CAND-OK
                ELSE
                    IF WA-MNY-TXN-LIMIT(WS-DR-IDX) > 0
                        AND WSG-MNY-AMT(WS-I) > WA-MNY-TXN-LIMIT(WS-DR-IDX)
                        MOVE 0 TO WS-GRP-CAND-OK
                    END-IF
                END-IF
            END-IF
            IF WS-GRP-CAND-OK = 1
                MOVE 1 TO WS-STG-CAND(WS-I)
                MOVE 0 TO WS-GRP-FOUND
                PERFORM VARYING WS-GRP-G FROM 1 BY 1 UNTIL WS-GRP-G > WS-FG-CNT
                    IF WFG-DR(WS-GRP-G) = WSG-DR-ACCT(WS-I)
                        AND WFG-CR(WS-GRP-G) = WSG-CR-ACCT(WS-I)
                        AND WFG-MNY-AMT(WS-GRP-G) = WSG-MNY-AMT(WS-I)
                        ADD 1 TO WFG-CNT(WS-GRP-G)
                        MOVE 1 TO WS-GRP-FOUND
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-GRP-FOUND = 0 AND WS-FG-CNT < 256
                    ADD 1 TO WS-FG-CNT
                    MOVE WSG-DR-ACCT(WS-I) TO WFG-DR(WS-FG-CNT)
                    MOVE WSG-CR-ACCT(WS-I) TO WFG-CR(WS-FG-CNT)
                    MOVE WSG-MNY-AMT(WS-I) TO WFG-MNY-AMT(WS-FG-CNT)
                    MOVE 1                 TO WFG-CNT(WS-FG-CNT)
                END-IF
            END-IF
        END-IF
    END-PERFORM

    PERFORM VARYING WS-GRP-G FROM 1 BY 1 UNTIL WS-GRP-G > WS-FG-CNT
        MOVE 0 TO WS-GRP-PRIOR
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-DAY-RPT-CNT
            IF WDR-AGENT(WS-J) = WS-CUR-AGENT
                AND WDR-DR(WS-J) = WFG-DR(WS-GRP-G)
                AND WDR-CR(WS-J) = WFG-CR(WS-GRP-G)
                AND WDR-MNY-AMT(WS-J) = WFG-MNY-AMT(WS-GRP-G)
                MOVE WDR-CNT(WS-J) TO WS-GRP-PRIOR
                EXIT PERFORM
            END-IF
        END-PERFORM
        COMPUTE WS-GRP-TOTAL-CNT = WS-GRP-PRIOR + WFG-CNT(WS-GRP-G)
        IF WS-GRP-TOTAL-CNT > WS-RPT-K
            PERFORM HOLD-ONE-REPEAT-GROUP
        END-IF
    END-PERFORM
    .

HOLD-ONE-REPEAT-GROUP.
    *> Enforce per-agent pending share and global table bounds
    MOVE 0 TO WS-OWN-OPEN
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
        IF WP-STATUS(WS-J) = "P" AND WP-AGENT-ID(WS-J) = WS-CUR-AGENT
            ADD 1 TO WS-OWN-OPEN
        END-IF
    END-PERFORM
    IF WS-PEND-CNT >= 256
        PERFORM DROP-OLDEST-CLOSED-PENDING
    END-IF
    IF WS-OWN-OPEN >= WS-SHARE OR WS-PEND-CNT >= 256 OR WS-GRP-CNT >= 64
        OR (WS-GM-CNT + WFG-CNT(WS-GRP-G)) > 2048
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STG-CNT
            IF WS-STG-CAND(WS-I) = 1 AND WSG-DONE(WS-I) = 0
                AND WSG-DR-ACCT(WS-I) = WFG-DR(WS-GRP-G)
                AND WSG-CR-ACCT(WS-I) = WFG-CR(WS-GRP-G)
                AND WSG-MNY-AMT(WS-I) = WFG-MNY-AMT(WS-GRP-G)
                MOVE 1 TO WSG-DONE(WS-I)
                ADD 1 TO WS-RECS-REJECTED
                MOVE "E021" TO WS-REJ-CODE-W
                MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
                MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
                MOVE "Pending approval or group capacity full" TO WS-REJ-DTL-W
                PERFORM RECORD-REJECT
            END-IF
        END-PERFORM
        EXIT PARAGRAPH
    END-IF

    *> Sum group total with ON SIZE ERROR
    MOVE 0 TO WS-GRP-MNY-TOT WS-GRP-OVER
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STG-CNT
        IF WS-STG-CAND(WS-I) = 1 AND WSG-DONE(WS-I) = 0
            AND WSG-DR-ACCT(WS-I) = WFG-DR(WS-GRP-G)
            AND WSG-CR-ACCT(WS-I) = WFG-CR(WS-GRP-G)
            AND WSG-MNY-AMT(WS-I) = WFG-MNY-AMT(WS-GRP-G)
            ADD WSG-MNY-AMT(WS-I) TO WS-GRP-MNY-TOT
                ON SIZE ERROR MOVE 1 TO WS-GRP-OVER
            END-ADD
        END-IF
    END-PERFORM
    IF WS-GRP-OVER = 1
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    ADD 1 TO WS-GEN-GRP-SEQ
    MOVE SPACES TO WS-GRP-ID-W
    STRING "GRP-" WS-NEXT-GEN-STR "-" WS-GEN-GRP-SEQ
        DELIMITED BY SIZE INTO WS-GRP-ID-W
    END-STRING

    MOVE WFG-MNY-AMT(WS-GRP-G) TO WS-GRP-MNY-EA
    COMPUTE WS-GRP-CENTS-15 ROUNDED MODE IS NEAREST-EVEN = WS-GRP-MNY-EA * 100
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-COMPUTE
    MOVE WFG-CNT(WS-GRP-G) TO WS-RPT-CNT-4
    MOVE WS-GRP-TOTAL-CNT  TO WS-RPT-TOT-4
    MOVE WS-RPT-K          TO WS-RPT-K-DISP WS-RPT-K-3

    *> Domain-separated incremental SHA-256 over group header and every member
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING "RPTGRP-V1|" WS-GRP-ID-W "|" WS-CUR-AGENT "|"
           WFG-DR(WS-GRP-G) "|" WFG-CR(WS-GRP-G) "|"
           WS-GRP-CENTS-15 "|" WS-RPT-CNT-4 "|" WS-RPT-K-DISP
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE 0 TO WS-GRP-MEM-CNT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STG-CNT
        IF WS-STG-CAND(WS-I) = 1 AND WSG-DONE(WS-I) = 0
            AND WSG-DR-ACCT(WS-I) = WFG-DR(WS-GRP-G)
            AND WSG-CR-ACCT(WS-I) = WFG-CR(WS-GRP-G)
            AND WSG-MNY-AMT(WS-I) = WFG-MNY-AMT(WS-GRP-G)
            ADD 1 TO WS-GRP-MEM-CNT WS-GM-CNT
            MOVE WS-GRP-ID-W       TO WGM-GRP-ID(WS-GM-CNT)
            MOVE WS-GRP-MEM-CNT    TO WGM-SEQ(WS-GM-CNT) WS-RPT-SEQ-4
            MOVE WSG-REC-NO(WS-I)  TO WGM-REC-NO(WS-GM-CNT)
            MOVE WSG-TXN-REF(WS-I) TO WGM-TXN-REF(WS-GM-CNT)
            MOVE WSG-MNY-AMT(WS-I) TO WGM-MNY-AMT(WS-GM-CNT)
            MOVE WSG-FEE-CODE(WS-I) TO WGM-FEE-CODE(WS-GM-CNT)
            MOVE WSG-MEMO(WS-I)    TO WGM-MEMO(WS-GM-CNT)

            MOVE SPACES TO WS-SHA-DATA
            STRING "RPTGRP-MEM|" WS-GRP-HASH "|" WS-RPT-SEQ-4 "|"
                   WSG-TXN-REF(WS-I) "|" WS-GRP-CENTS-15 "|"
                   WSG-FEE-CODE(WS-I) "|" FUNCTION TRIM(WSG-MEMO(WS-I) TRAILING)
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
            CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
            IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PERFORM END-IF

            MOVE 1 TO WSG-DONE(WS-I)
            ADD 1 TO WS-RECS-HELD
            MOVE "H002" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE SPACES TO WS-REJ-DTL-W
            STRING "Held in repeating group " WS-GRP-ID-W
                   " (count " WS-RPT-TOT-4 " > K=" WS-RPT-K-3 ")"
                DELIMITED BY SIZE INTO WS-REJ-DTL-W
            END-STRING
            PERFORM RECORD-REJECT
        END-IF
    END-PERFORM
    IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF

    ADD 1 TO WS-GRP-CNT
    MOVE WS-GRP-ID-W        TO WGH-ID(WS-GRP-CNT)
    MOVE WS-CUR-AGENT       TO WGH-AGENT(WS-GRP-CNT)
    MOVE WFG-DR(WS-GRP-G)   TO WGH-DR(WS-GRP-CNT)
    MOVE WFG-CR(WS-GRP-G)   TO WGH-CR(WS-GRP-CNT)
    MOVE WS-GRP-MNY-EA      TO WGH-MNY-EA(WS-GRP-CNT)
    MOVE WS-GRP-MEM-CNT     TO WGH-CNT(WS-GRP-CNT)
    MOVE WS-RPT-K           TO WGH-K(WS-GRP-CNT)
    MOVE WS-GRP-HASH        TO WGH-DIGEST(WS-GRP-CNT)

    ADD 1 TO WS-PEND-CNT
    MOVE WS-GRP-ID-W        TO WP-ID(WS-PEND-CNT)
    MOVE WS-CUR-AGENT       TO WP-AGENT-ID(WS-PEND-CNT)
    MOVE WFG-DR(WS-GRP-G)   TO WP-DR-ACCT(WS-PEND-CNT)
    MOVE WFG-CR(WS-GRP-G)   TO WP-CR-ACCT(WS-PEND-CNT)
    MOVE WS-GRP-MNY-TOT     TO WP-MNY-AMT(WS-PEND-CNT)
    MOVE WS-BUS-DATE        TO WP-CREATE-DATE(WS-PEND-CNT)
    COMPUTE WS-DATE-INT = FUNCTION INTEGER-OF-DATE(WS-BUS-DATE) + 3
    COMPUTE WS-EXP-DATE-CALC = FUNCTION DATE-OF-INTEGER(WS-DATE-INT)
    MOVE WS-EXP-DATE-CALC   TO WP-EXPIRY-DATE(WS-PEND-CNT)
    MOVE "P"                TO WP-STATUS(WS-PEND-CNT)
    MOVE SPACES             TO WP-MEMO(WS-PEND-CNT)
    STRING "RPTGRP|CNT=" WS-RPT-CNT-4 "|K=" WS-RPT-K-3 "|DIG=" WS-GRP-HASH(1:30)
        DELIMITED BY SIZE INTO WP-MEMO(WS-PEND-CNT)
    END-STRING

    IF WS-ADV-GRP-CNT < 64
        ADD 1 TO WS-ADV-GRP-CNT
        MOVE WS-CUR-AGENT       TO WAG-AGENT(WS-ADV-GRP-CNT)
        MOVE WS-GRP-ID-W        TO WAG-ID(WS-ADV-GRP-CNT)
        MOVE WFG-CR(WS-GRP-G)   TO WAG-CR(WS-ADV-GRP-CNT)
        MOVE WS-GRP-MEM-CNT     TO WAG-CNT(WS-ADV-GRP-CNT)
        MOVE WS-GRP-TOTAL-CNT   TO WAG-TOT-CNT(WS-ADV-GRP-CNT)
        MOVE WS-RPT-K           TO WAG-K(WS-ADV-GRP-CNT)
        MOVE WS-GRP-MNY-EA      TO WAG-MNY-EA(WS-ADV-GRP-CNT)
        MOVE WS-GRP-MNY-TOT     TO WAG-MNY-TOT(WS-ADV-GRP-CNT)
        MOVE WS-GRP-HASH(1:16)  TO WAG-DIGEST(WS-ADV-GRP-CNT)
    END-IF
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
    *> Only holds may move escrow, or INV-5 would stop every agent's night
    IF WSG-DR-ACCT(WS-I) = 29000000 OR WSG-CR-ACCT(WS-I) = 29000000
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E013" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow account 29000000 accepts no direct entries" TO WS-REJ-DTL-W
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
        ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-DAILY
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
        *> One agent must not fill the register that all agents share
        MOVE 0 TO WS-OWN-OPEN
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
            IF WP-STATUS(WS-J) = "P" AND WP-AGENT-ID(WS-J) = WS-CUR-AGENT ADD 1 TO WS-OWN-OPEN END-IF
        END-PERFORM
        IF WS-OWN-OPEN >= WS-SHARE
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E021" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "This agent already has 64 items waiting for approval" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        IF WS-CMP-DUP = 0 AND WS-PEND-CNT >= 256
            PERFORM DROP-OLDEST-CLOSED-PENDING
        END-IF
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
            ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
        END-ADD
        ADD WS-MNY-FEE-CALC TO WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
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
                OR (WSG-DC-FLAG(WS-J) = "D" AND WSG-DR-ACCT(WS-J) = 29000000)
                OR (WSG-DC-FLAG(WS-J) = "C" AND WSG-CR-ACCT(WS-J) = 29000000)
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
                        *> What this account pays in the group so far
                        MOVE 0 TO WS-MNY-CMP-DR-TOT
                        PERFORM VARYING WS-K FROM WS-I BY 1 UNTIL WS-K > WS-J
                            IF WSG-DONE(WS-K) = 0 AND WSG-TXN-CODE(WS-K) = "CMP"
                                AND WSG-TXN-REF(WS-K) = WS-CMP-REF AND WSG-DC-FLAG(WS-K) = "D"
                                AND WSG-DR-ACCT(WS-K) = WSG-DR-ACCT(WS-J)
                                ADD WSG-MNY-AMT(WS-K) TO WS-MNY-CMP-DR-TOT
                                    ON SIZE ERROR MOVE 1 TO WS-CMP-BAD
                                END-ADD
                            END-IF
                        END-PERFORM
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
                                ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-DAILY
                            END-ADD
                            IF WA-MNY-DAILY-LIMIT(WS-FIND-IDX) > 0
                                AND WS-MNY-PROJ-DAILY > WA-MNY-DAILY-LIMIT(WS-FIND-IDX)
                                MOVE 1 TO WS-CMP-BAD
                            END-IF
                        END-IF
                        IF WA-CLASS(WS-FIND-IDX) = 2
                            ADD WA-MNY-WORK-BAL(WS-FIND-IDX) WS-MNY-CMP-DR-TOT
                                GIVING WS-MNY-PROJ-BAL
                                ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
                            END-ADD
                            IF WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-FIND-IDX)
                                MOVE 1 TO WS-CMP-BAD
                            END-IF
                        END-IF
                    END-IF
                    ADD WSG-MNY-AMT(WS-J) TO WS-MNY-CMP-NET
                        ON SIZE ERROR MOVE 1 TO WS-CMP-BAD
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
                        ON SIZE ERROR MOVE 1 TO WS-CMP-BAD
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

    *> A date that does not exist never comes, or comes on another day than meant
    IF WSG-EXPIRY-DATE(WS-I) NOT = 0
        AND FUNCTION TEST-DATE-YYYYMMDD(WSG-EXPIRY-DATE(WS-I)) NOT = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E008" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Expiry date of the hold is not a date" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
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
    *> Only holds may move escrow, or INV-5 would stop every agent's night
    IF WSG-DR-ACCT(WS-I) = 29000000 OR WSG-CR-ACCT(WS-I) = 29000000
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E013" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow account 29000000 accepts no direct entries" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    PERFORM COUNT-OPEN-HOLDS
    IF WS-CUR-AGENT NOT = "OPERATOR" AND WS-OWN-OPEN >= WS-SHARE
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E021" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "This agent already has 64 open holds" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WS-OPEN-NOW >= 256
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E021" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow hold register holds 256 open items" TO WS-REJ-DTL-W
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
        ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-DAILY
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
    IF WSG-FEE-CODE(WS-I) NOT = "NONE"
        AND WSG-FEE-CODE(WS-I) NOT = "HTLC"
        AND WS-CUR-AGENT NOT = "OPERATOR"
        MOVE "HLD" TO WS-P-CODE
        MOVE WSG-MNY-AMT(WS-I) TO WS-P-MNY-AMT
        PERFORM COMPUTE-TXN-FEE
    END-IF

    IF WA-CLASS(WS-DR-IDX) = 2
        ADD WA-MNY-WORK-BAL(WS-DR-IDX) WSG-MNY-AMT(WS-I) GIVING WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
        END-ADD
        ADD WS-MNY-FEE-CALC TO WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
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

    *> Wave 13: Validate 64-hex SHA-256 hashlock before locking funds if HTLC
    IF WSG-FEE-CODE(WS-I) = "HTLC"
        MOVE WSG-MEMO(WS-I)(1:64) TO WS-HEX-STR
        PERFORM CHECK-HEX-64
        IF WS-HEX-OK = 0
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E042" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Invalid 64-hex HTLC hashlock" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    END-IF

    IF WS-HOLD-CNT >= 256
        PERFORM DROP-OLDEST-CLOSED-HOLD
    END-IF
    *> A hash-locked hold without its lock could be captured by the payer
    IF WSG-FEE-CODE(WS-I) = "HTLC" AND WS-HTLC-CNT >= 256
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E042" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "HTLC table full" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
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

    *> Wave 13: If FEE-CODE = "HTLC", bind 64-hex SHA-256 hashlock from DTL-MEMO
    IF WSG-FEE-CODE(WS-I) = "HTLC" AND WS-HTLC-CNT < 256
        ADD 1 TO WS-HTLC-CNT
        MOVE WSG-TXN-REF(WS-I)    TO WHT-HOLD-ID(WS-HTLC-CNT)
        MOVE WSG-MEMO(WS-I)(1:64) TO WHT-LOCK(WS-HTLC-CNT)
    END-IF

    ADD WSG-MNY-AMT(WS-I) TO WA-MNY-DAILY-DEBIT(WS-DR-IDX)
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-ADD
    ADD 1 TO WS-RECS-POSTED

    IF WS-MNY-FEE-CALC > 0
        PERFORM POST-FEE-SPLIT
    END-IF
    .

COUNT-OPEN-HOLDS.
    MOVE 0 TO WS-OPEN-NOW WS-OWN-OPEN
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HOLD-CNT
        IF WH-STATUS(WS-J) = "O"
            ADD 1 TO WS-OPEN-NOW
            IF WH-AGENT-ID(WS-J) = WS-CUR-AGENT ADD 1 TO WS-OWN-OPEN END-IF
        END-IF
    END-PERFORM
    .

DROP-OLDEST-CLOSED-HOLD.
    *> The register keeps the newest 256 holds. Open holds are never dropped,
    *> and the journal keeps every entry of a dropped one.
    MOVE 0 TO WS-DROP-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HOLD-CNT OR WS-DROP-IDX > 0
        IF WH-STATUS(WS-J) NOT = "O"
            MOVE WS-J TO WS-DROP-IDX
        END-IF
    END-PERFORM
    IF WS-DROP-IDX = 0
        EXIT PARAGRAPH
    END-IF
    MOVE WH-ID(WS-DROP-IDX) TO WS-DROP-ID
    PERFORM VARYING WS-J FROM WS-DROP-IDX BY 1 UNTIL WS-J >= WS-HOLD-CNT
        MOVE WS-HOLD-ITEM(WS-J + 1) TO WS-HOLD-ITEM(WS-J)
    END-PERFORM
    SUBTRACT 1 FROM WS-HOLD-CNT
    MOVE 0 TO WS-DROP-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HTLC-CNT OR WS-DROP-IDX > 0
        IF WHT-HOLD-ID(WS-J) = WS-DROP-ID
            MOVE WS-J TO WS-DROP-IDX
        END-IF
    END-PERFORM
    IF WS-DROP-IDX > 0
        PERFORM VARYING WS-J FROM WS-DROP-IDX BY 1 UNTIL WS-J >= WS-HTLC-CNT
            MOVE WS-HTLC-ITEM(WS-J + 1) TO WS-HTLC-ITEM(WS-J)
        END-PERFORM
        SUBTRACT 1 FROM WS-HTLC-CNT
    END-IF
    .

DROP-OLDEST-CLOSED-PENDING.
    MOVE 0 TO WS-DROP-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT OR WS-DROP-IDX > 0
        IF WP-STATUS(WS-J) NOT = "P"
            MOVE WS-J TO WS-DROP-IDX
        END-IF
    END-PERFORM
    IF WS-DROP-IDX = 0
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-J FROM WS-DROP-IDX BY 1 UNTIL WS-J >= WS-PEND-CNT
        MOVE WS-PEND-ITEM(WS-J + 1) TO WS-PEND-ITEM(WS-J)
    END-PERFORM
    SUBTRACT 1 FROM WS-PEND-CNT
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
    *> Expiry runs after the files. If nights were skipped, the hold ended before this one.
    IF WH-EXPIRY-DATE(WS-HOLD-IDX) > 0 AND WH-EXPIRY-DATE(WS-HOLD-IDX) < WS-BUS-DATE
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E020" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow hold expired before this business date" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    MOVE WH-PAYER-ACCT(WS-HOLD-IDX) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE SPACES TO WS-PAYER-OWNER
    IF WS-FIND-IDX > 0
        MOVE WA-AGENT-ID(WS-FIND-IDX) TO WS-PAYER-OWNER
    END-IF
    *> Check whether hold is HTLC hash-locked (allows trustless preimage capture!)
    MOVE 0 TO WS-HTLC-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HTLC-CNT
        IF WHT-HOLD-ID(WS-J) = WH-ID(WS-HOLD-IDX)
            MOVE WS-J TO WS-HTLC-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM

    IF WS-HTLC-IDX > 0
        *> Hash trimmed preimage from DTL-MEMO and compare to HOLD-HASHLOCK
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        MOVE FUNCTION TRIM(WSG-MEMO(WS-I)) TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WSG-MEMO(WS-I))) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                            WS-PREIMG-HASH WS-SHA-ERR
        IF WS-PREIMG-HASH NOT = WHT-LOCK(WS-HTLC-IDX)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E042" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "HTLC preimage SHA-256 does not match hashlock" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    ELSE
        IF WS-CUR-AGENT NOT = "OPERATOR"
            AND WS-PAYER-OWNER NOT = WS-CUR-AGENT
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E022" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Unauthorized escrow capture" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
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
    MOVE WH-PAYER-ACCT(WS-HOLD-IDX) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    MOVE SPACES TO WS-PAYER-OWNER
    IF WS-FIND-IDX > 0
        MOVE WA-AGENT-ID(WS-FIND-IDX) TO WS-PAYER-OWNER
    END-IF
    MOVE WH-PAYEE-ACCT(WS-HOLD-IDX) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    *> Check whether this hold is HTLC hash-locked
    MOVE 0 TO WS-HTLC-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-HTLC-CNT
        IF WHT-HOLD-ID(WS-J) = WH-ID(WS-HOLD-IDX)
            MOVE WS-J TO WS-HTLC-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-HTLC-IDX > 0
        *> HTLC atomicity: payer may NOT cancel before expiry; only payee or OPERATOR may release early
        IF WS-CUR-AGENT NOT = "OPERATOR"
            AND (WS-FIND-IDX = 0 OR WA-AGENT-ID(WS-FIND-IDX) NOT = WS-CUR-AGENT)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E022" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "HTLC hold cannot be cancelled early by payer (wait for expiry)" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
    ELSE
        IF WS-CUR-AGENT NOT = "OPERATOR"
            AND WS-PAYER-OWNER NOT = WS-CUR-AGENT
            AND (WS-FIND-IDX = 0 OR WA-AGENT-ID(WS-FIND-IDX) NOT = WS-CUR-AGENT)
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E022" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Unauthorized escrow release" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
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

    IF WP-EXPIRY-DATE(WS-PEND-IDX) < WS-BUS-DATE
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E030" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Approval came after the item expired" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> The approval must be for this item exactly as the approver saw it
    MOVE WS-PEND-IDX TO WS-J
    PERFORM BUILD-PEND-REC
    CALL "PEND-DIGEST" USING PEND-REC WS-PEND-HEX WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    IF FUNCTION LOWER-CASE(WSG-MEMO(WS-I)) NOT = WS-PEND-HEX
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E034" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Approval digest is missing or belongs to other details" TO WS-REJ-DTL-W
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
    IF WP-DR-ACCT(WS-PEND-IDX) = 29000000 OR WP-CR-ACCT(WS-PEND-IDX) = 29000000
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E013" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow account 29000000 accepts no direct entries" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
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
            ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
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

    IF WP-MEMO(WS-PEND-IDX)(1:7) = "RPTGRP|"
        PERFORM APPROVE-REPEAT-GROUP
        EXIT PARAGRAPH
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

APPROVE-REPEAT-GROUP.
    *> Verify sealed member list matches group header digest, pending memo digest, and total
    MOVE 0 TO WS-GRP-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-GRP-CNT
        IF WGH-ID(WS-J) = WP-ID(WS-PEND-IDX)
            MOVE WS-J TO WS-GRP-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-GRP-IDX = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E034" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Repeating group member list missing" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    MOVE WGH-MNY-EA(WS-GRP-IDX) TO WS-GRP-MNY-EA
    COMPUTE WS-GRP-CENTS-15 ROUNDED MODE IS NEAREST-EVEN = WS-GRP-MNY-EA * 100
        ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
    END-COMPUTE
    MOVE WGH-CNT(WS-GRP-IDX) TO WS-RPT-CNT-4
    MOVE WGH-K(WS-GRP-IDX)   TO WS-RPT-K-DISP
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING "RPTGRP-V1|" WGH-ID(WS-GRP-IDX) "|" WGH-AGENT(WS-GRP-IDX) "|"
           WGH-DR(WS-GRP-IDX) "|" WGH-CR(WS-GRP-IDX) "|"
           WS-GRP-CENTS-15 "|" WS-RPT-CNT-4 "|" WS-RPT-K-DISP
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE 0 TO WS-GRP-MEM-CNT WS-GRP-MNY-TOT WS-GRP-OVER
    PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > WS-GM-CNT
        IF WGM-GRP-ID(WS-GRP-M) = WP-ID(WS-PEND-IDX)
            ADD 1 TO WS-GRP-MEM-CNT
            MOVE WGM-SEQ(WS-GRP-M) TO WS-RPT-SEQ-4
            COMPUTE WS-GRP-CENTS-15 ROUNDED MODE IS NEAREST-EVEN =
                WGM-MNY-AMT(WS-GRP-M) * 100
                ON SIZE ERROR MOVE 1 TO WS-GRP-OVER
            END-COMPUTE
            ADD WGM-MNY-AMT(WS-GRP-M) TO WS-GRP-MNY-TOT
                ON SIZE ERROR MOVE 1 TO WS-GRP-OVER
            END-ADD
            MOVE SPACES TO WS-SHA-DATA
            STRING "RPTGRP-MEM|" WS-GRP-HASH "|" WS-RPT-SEQ-4 "|"
                   WGM-TXN-REF(WS-GRP-M) "|" WS-GRP-CENTS-15 "|"
                   WGM-FEE-CODE(WS-GRP-M) "|" FUNCTION TRIM(WGM-MEMO(WS-GRP-M) TRAILING)
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
            CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
            IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PERFORM END-IF
        END-IF
    END-PERFORM
    IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF

    IF WS-GRP-OVER = 1
        OR WS-GRP-MEM-CNT NOT = WGH-CNT(WS-GRP-IDX)
        OR WS-GRP-MNY-TOT NOT = WP-MNY-AMT(WS-PEND-IDX)
        OR WS-GRP-HASH NOT = WGH-DIGEST(WS-GRP-IDX)
        OR WS-GRP-HASH(1:30) NOT = WP-MEMO(WS-PEND-IDX)(27:30)
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E034" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Repeating group member digest or total mismatch" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE "A" TO WP-STATUS(WS-PEND-IDX)
    PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > WS-GM-CNT
        IF WGM-GRP-ID(WS-GRP-M) = WP-ID(WS-PEND-IDX)
            MOVE WGM-TXN-REF(WS-GRP-M)    TO WS-P-REF
            MOVE "APR"                    TO WS-P-CODE
            MOVE WP-AGENT-ID(WS-PEND-IDX) TO WS-P-AGENT
            MOVE "HITL"                   TO WS-P-SRC
            MOVE WGM-MEMO(WS-GRP-M)       TO WS-P-MEMO
            MOVE WGM-MNY-AMT(WS-GRP-M)    TO WS-P-MNY-AMT

            MOVE WP-DR-ACCT(WS-PEND-IDX)  TO WS-P-ACCT
            MOVE WP-CR-ACCT(WS-PEND-IDX)  TO WS-P-COUNTER
            MOVE "+"                      TO WS-P-SIGN
            PERFORM EMIT-JOURNAL-LEG

            MOVE WP-CR-ACCT(WS-PEND-IDX)  TO WS-P-ACCT
            MOVE WP-DR-ACCT(WS-PEND-IDX)  TO WS-P-COUNTER
            MOVE "-"                      TO WS-P-SIGN
            PERFORM EMIT-JOURNAL-LEG
        END-IF
    END-PERFORM
    ADD 1 TO WS-RECS-POSTED
    .

BUILD-PEND-REC.
    INITIALIZE PEND-REC
    MOVE WP-ID(WS-J)          TO PEND-ID
    MOVE WP-AGENT-ID(WS-J)    TO PEND-AGENT-ID
    MOVE WP-DR-ACCT(WS-J)     TO PEND-DR-ACCT
    MOVE WP-CR-ACCT(WS-J)     TO PEND-CR-ACCT
    MOVE WP-MNY-AMT(WS-J)     TO PEND-AMOUNT
    MOVE WP-CREATE-DATE(WS-J) TO PEND-CREATE-DATE
    MOVE WP-EXPIRY-DATE(WS-J) TO PEND-EXPIRY-DATE
    MOVE WP-STATUS(WS-J)      TO PEND-STATUS
    MOVE WP-MEMO(WS-J)        TO PEND-MEMO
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
    *> A name is a file name in inbox/ and a word in the memo of a reversal
    MOVE 0 TO WS-K
    INSPECT FUNCTION TRIM(WSG-MEMO(WS-I)(1:12) TRAILING) TALLYING WS-K FOR ALL SPACE ALL "/"
    IF FUNCTION TRIM(WSG-MEMO(WS-I)(1:12)) = SPACES OR WS-K > 0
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

    *> A limit that cannot be read would become no limit
    IF (WSG-MEMO(WS-I)(41:8) NOT = SPACES AND WSG-MEMO(WS-I)(41:8) IS NOT NUMERIC)
        OR (WSG-MEMO(WS-I)(49:8) NOT = SPACES AND WSG-MEMO(WS-I)(49:8) IS NOT NUMERIC)
        OR (WSG-MEMO(WS-I)(57:8) NOT = SPACES AND WSG-MEMO(WS-I)(57:8) IS NOT NUMERIC)
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E008" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "A limit in the OPN memo is not 8 digits" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    PERFORM COUNT-AGENTS
    IF WS-OPN-AGENTS >= 64
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E008" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "A close serves 64 agents with OPERATOR, and this would be one more" TO WS-REJ-DTL-W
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

*> Agents with an account, and OPERATOR. 0 if the agent of this OPN is one of them.
COUNT-AGENTS.
    MOVE 1 TO WS-OPN-AGENTS
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-ACCT-CNT
        IF WA-AGENT-ID(WS-J) = WSG-MEMO(WS-I)(1:12)
            MOVE 0 TO WS-OPN-AGENTS
            EXIT PARAGRAPH
        END-IF
        IF WA-AGENT-ID(WS-J) NOT = "SYSTEM" AND WA-AGENT-ID(WS-J) NOT = "OPERATOR"
            PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K >= WS-J
                IF WA-AGENT-ID(WS-K) = WA-AGENT-ID(WS-J) EXIT PERFORM END-IF
            END-PERFORM
            IF WS-K >= WS-J ADD 1 TO WS-OPN-AGENTS END-IF
        END-IF
    END-PERFORM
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
                    IF WSG-MNY-AMT(WS-J) <= 0 OR WSG-DR-ACCT(WS-J) = 29000000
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
                        OR WSG-CR-ACCT(WS-J) = 29000000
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
            ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-DAILY
        END-ADD
        IF WA-MNY-DAILY-LIMIT(WS-DR-IDX) > 0
            AND WS-MNY-PROJ-DAILY > WA-MNY-DAILY-LIMIT(WS-DR-IDX)
            MOVE 1 TO WS-SPL-BAD
        END-IF
    END-IF
    IF WS-SPL-BAD = 0 AND WA-CLASS(WS-DR-IDX) = 2
        ADD WA-MNY-WORK-BAL(WS-DR-IDX) WS-SPL-MNY-TOT GIVING WS-MNY-PROJ-BAL
            ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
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
    MOVE 0 TO WS-REV-CNT WS-REV-BAD WS-REV-EOF WS-REV-REFUSE
    MOVE SPACES TO WS-REV-AGENT
    *> Two agents may use one reference. AGENT= at the start of the memo names the one
    *> that sent the payment. Without it, only the reference of a single agent is reversed.
    IF WSG-MEMO(WS-I)(1:6) = "AGENT="
        UNSTRING WSG-MEMO(WS-I)(7:) DELIMITED BY SPACE INTO WS-REV-AGENT
        IF WS-REV-AGENT = SPACES MOVE "?" TO WS-REV-AGENT END-IF
    END-IF
    OPEN INPUT PREV-JRN-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-REV-EOF = 1
            READ PREV-JRN-FILE INTO JRN-REC
                AT END MOVE 1 TO WS-REV-EOF
                NOT AT END
                    IF JRN-TXN-REF NOT = WSG-TXN-REF(WS-I) EXIT PERFORM CYCLE END-IF
                    IF WS-REV-AGENT = SPACES MOVE JRN-AGENT-ID TO WS-REV-AGENT END-IF
                    IF JRN-AGENT-ID NOT = WS-REV-AGENT
                        IF WSG-MEMO(WS-I)(1:6) NOT = "AGENT=" MOVE 2 TO WS-REV-REFUSE END-IF
                        EXIT PERFORM CYCLE
                    END-IF
                    IF (JRN-ACCT-ID = 29000000 OR WS-REV-CNT = 64) AND WS-REV-REFUSE = 0
                        MOVE 1 TO WS-REV-REFUSE
                    END-IF
                    IF WS-REV-CNT < 64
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
    *> Block duplicate reversal of the same payment in one batch
    MOVE 0 TO WS-REV-TAG
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-SEEN-CNT
        IF WS-REV-SEEN-REF(WS-J) = WSG-TXN-REF(WS-I) AND WS-REV-SEEN-AGENT(WS-J) = WS-REV-AGENT
            ADD 1 TO WS-RECS-REJECTED
            MOVE "E021" TO WS-REJ-CODE-W
            MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
            MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
            MOVE "Duplicate reversal of same TXN-REF in one batch" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        IF WS-REV-SEEN-REF(WS-J)(1:8) = WSG-TXN-REF(WS-I)(1:8) MOVE WS-J TO WS-REV-TAG END-IF
    END-PERFORM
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
    IF WS-REV-REFUSE = 2
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E033" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Several agents used this reference: begin the memo with AGENT=name" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WS-REV-REFUSE = 1
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E033" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Escrow entries and entries over 64 legs cannot be reversed" TO WS-REJ-DTL-W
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
        *> The name holds 8 characters. A second one that would be the same gets a number.
        IF WS-REV-TAG = 0
            STRING "REV-" WSG-TXN-REF(WS-I)(1:8) DELIMITED BY SIZE INTO WS-P-REF
        ELSE
            STRING "REV-" WSG-TXN-REF(WS-I)(1:4) "#" WS-REV-TAG DELIMITED BY SIZE INTO WS-P-REF
        END-IF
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
    ADD 1 TO WS-REV-SEEN-CNT
    MOVE WSG-TXN-REF(WS-I) TO WS-REV-SEEN-REF(WS-REV-SEEN-CNT)
    MOVE WS-REV-AGENT      TO WS-REV-SEEN-AGENT(WS-REV-SEEN-CNT)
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
        *> Only an amount too large to price fails here; no account can fund it
        MOVE WS-MNY-TOP TO WS-MNY-FEE-CALC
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
            IF WS-DR-IDX > 0 AND WS-CR-IDX > 0
                AND WA-STATUS(WS-DR-IDX) = "A"
                AND WA-STATUS(WS-CR-IDX) = "A"
                PERFORM CHECK-STANDING-FUNDS
                IF WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-DR-IDX) AND WA-CLASS(WS-DR-IDX) = 2
                    EXIT PERFORM CYCLE
                END-IF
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

*> An order must not take an agent past its credit limit, night after night
CHECK-STANDING-FUNDS.
    ADD WA-MNY-WORK-BAL(WS-DR-IDX) WST-MNY-AMT(WS-I) GIVING WS-MNY-PROJ-BAL
        ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
    END-ADD
    IF WA-CLASS(WS-DR-IDX) = 2 AND WS-MNY-PROJ-BAL > WA-MNY-CREDIT-LIMIT(WS-DR-IDX)
        *> Not in the count of refused records, which covers what the inbox files hold
        MOVE "SYSTEM" TO WS-CUR-AGENT
        MOVE "E016" TO WS-REJ-CODE-W
        MOVE WST-ID(WS-I) TO WS-REJ-REF-W
        MOVE 0 TO WS-REJ-REC-W
        MOVE "Insufficient funds or credit limit exceeded for standing order" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
    END-IF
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

NOTE-POSTED-REFERENCE.
    MOVE WS-CUR-AGENT-IDX TO WS-REF-AGENT
    *> An approval is entered by the operator and is a payment of the agent
    IF WS-P-AGENT NOT = WS-CUR-AGENT
        MOVE 0 TO WS-REF-AGENT
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-AGENT-CNT
            IF WAGT-ID(WS-J) = WS-P-AGENT
                MOVE WS-J TO WS-REF-AGENT
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF WS-REF-AGENT = 0 EXIT PARAGRAPH END-IF
    END-IF
    MOVE WS-P-REF TO WS-REF-TEXT
    MOVE WS-NEXT-GEN TO WS-REF-NEW-GEN
    PERFORM NOTE-REFERENCE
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
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-JRN-UNSORT-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-JRN-UNSORT-REC
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
    END-IF
    IF WS-P-CODE = "XFR" OR WS-P-CODE = "CMP" OR WS-P-CODE = "SPL" OR WS-P-CODE = "HLD" OR WS-P-CODE = "APR"
        PERFORM NOTE-POSTED-REFERENCE
    END-IF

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
    IF SORT-RETURN NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
    END-IF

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
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
    END-PERFORM

    CLOSE JRN-SORTED-FILE
    CLOSE NEW-MASTER-FILE
    .

READ-NEXT-JRN.
    READ JRN-SORTED-FILE INTO JRN-REC
        AT END
            MOVE 1 TO WS-JR-EOF
            MOVE 99999999 TO JRN-ACCT-ID
        NOT AT END
            IF JRN-GEN NOT = WS-NEXT-GEN OR JRN-BUS-DATE NOT = WS-BUS-DATE
                DISPLAY "BATCH FATAL: another program changed the working files of this close" UPON SYSERR
                MOVE 1 TO WS-ABORT-FLAG
            END-IF
    END-READ
    .

WRITE-HOLDS-PENDING-REJECTS.
    MOVE WS-NEW-HOLD-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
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
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-HOLD-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-HOLD-REC
        IF WH-STATUS(WS-I) = "O"
            ADD 1 TO WS-OPEN-HOLD-CNT
            ADD WH-MNY-AMT(WS-I) TO WS-MNY-ESCROW-REG
                ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
            END-ADD
        END-IF
    END-PERFORM
    CLOSE NEW-HOLD-FILE

    MOVE WS-NEW-PEND-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT NEW-PEND-FILE
    MOVE 0 TO WS-OPEN-PEND-CNT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-PEND-CNT
        MOVE WS-I TO WS-J
        PERFORM BUILD-PEND-REC
        MOVE PEND-REC TO FD-NEW-PEND-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-PEND-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-PEND-REC
        IF WP-STATUS(WS-I) = "P"
            ADD 1 TO WS-OPEN-PEND-CNT
        END-IF
    END-PERFORM
    CLOSE NEW-PEND-FILE

    MOVE WS-NEW-REJ-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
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
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-REJ-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-REJ-REC
    END-PERFORM
    CLOSE REJ-FILE

    *> Wave 13: Persist HTLC hashlocks for all holds
    MOVE WS-NEW-HTLC-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT NEW-HTLC-FILE
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-HTLC-CNT
        MOVE SPACES TO FD-NEW-HTLC-REC
        STRING WHT-HOLD-ID(WS-I) WHT-LOCK(WS-I)
            DELIMITED BY SIZE INTO FD-NEW-HTLC-REC
        END-STRING
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-HTLC-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-HTLC-REC
    END-PERFORM
    CLOSE NEW-HTLC-FILE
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
    IF WS-SHA-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-JRN-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-JRN-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                        WS-NEW-JRN-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING WS-PREV-CHAIN-HASH "|" WS-NEXT-GEN-STR "|" WS-BUS-DATE "|"
           WS-NEW-MAST-HASH "|" WS-NEW-JRN-HASH
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE 208 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                        WS-NEW-CHAIN-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    *> Write generation summary scorecard
    MOVE WS-NEW-SUM-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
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
    MOVE FUNCTION LENGTH(FUNCTION TRIM(SUMMARY-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE SUMMARY-REC
    CLOSE SUM-FILE

    *> Wave 13: Publish Maxwell Merkle Sum Tree root (master/merkle.gNNNN)
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        MOVE WA-ACCT-ID(WS-I)        TO WML-ACCT-ID(WS-I)
        MOVE WA-AGENT-ID(WS-I)       TO WML-AGENT-ID(WS-I)
        MOVE WA-STATUS(WS-I)         TO WML-STATUS(WS-I)
        MOVE WA-MNY-CLOSE-BAL(WS-I)  TO WML-MNY-BAL(WS-I)
    END-PERFORM
    MOVE "B" TO WS-MST-OP
    MOVE 1   TO WS-MST-TGT
    CALL "MERKLE-SUM" USING WS-MST-OP WS-ACCT-CNT WS-MST-TGT WS-MST-LEAVES
                            WS-MST-DEPTH WS-MST-ROOT WS-MST-MNY-SUM
                            WS-MST-PROOF-DUMMY WS-MST-STAT
    IF WS-MST-STAT = 0
        MOVE WS-MST-DEPTH   TO WS-MST-DEPTH-D
        MOVE WS-ACCT-CNT    TO WS-MST-CNT-D
        MOVE WS-MST-MNY-SUM TO WS-MST-BAL-FMT
        MOVE WS-NEW-MERK-PATH TO WS-OUT-NAME
        PERFORM BEGIN-OUTPUT
        OPEN OUTPUT MERK-FILE
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PARAGRAPH
        END-IF
        MOVE SPACES TO FD-MERK-REC
        STRING "MST-RTV2|" WS-NEXT-GEN-STR "|" WS-MST-DEPTH-D "|"
               WS-MST-CNT-D "|" WS-MST-BAL-FMT "|" WS-MST-ROOT
            DELIMITED BY SIZE INTO FD-MERK-REC
        END-STRING
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MERK-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-MERK-REC
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
        CLOSE MERK-FILE
    ELSE
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF

    *> Wave 15: Write generation-scoped PQ key snapshot (master/pq-keys.gNNNN)
    MOVE WS-NEW-PQSNAP-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT PQ-SNAP-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-PQ-KEY-CNT
        MOVE SPACES TO FD-PQ-SNAP-REC
        STRING WPQ-AGENT-ID(WS-I) "|" WPQ-HEIGHT(WS-I) "|" WPQ-ROOT(WS-I)
            DELIMITED BY SIZE INTO FD-PQ-SNAP-REC
        END-STRING
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-PQ-SNAP-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-PQ-SNAP-REC
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
    END-PERFORM
    CLOSE PQ-SNAP-FILE

    *> Wave 15: Write generation-scoped replay digest table (master/replay.gNNNN)
    MOVE WS-NEW-REPLAY-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT NEW-REPLAY-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-REPLAY-CNT
        MOVE SPACES TO FD-NEW-REPLAY-REC
        STRING WRP-AGENT-ID(WS-I) "|" WRP-SEQ(WS-I) "|" WRP-HASH(WS-I)
            DELIMITED BY SIZE INTO FD-NEW-REPLAY-REC
        END-STRING
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-REPLAY-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-REPLAY-REC
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
    END-PERFORM
    *> This line is there even when nothing was accepted, so that a reader can tell
    *> "none" from a generation that kept no list
    MOVE WS-ACC-CNT TO WS-DISP-ACC
    MOVE SPACES TO FD-NEW-REPLAY-REC
    STRING "FILES-ACCEPTED|" WS-DISP-ACC DELIMITED BY SIZE INTO FD-NEW-REPLAY-REC
    PERFORM VARYING WS-I FROM 0 BY 1 UNTIL WS-I > WS-ACC-CNT
        IF WS-I > 0
            MOVE SPACES TO FD-NEW-REPLAY-REC
            STRING WAC-AGENT-ID(WS-I) "|" WAC-SEQ(WS-I) "|" WAC-HASH(WS-I)
                DELIMITED BY SIZE INTO FD-NEW-REPLAY-REC
        END-IF
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-REPLAY-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-REPLAY-REC
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
    END-PERFORM
    CLOSE NEW-REPLAY-FILE

    *> Issue #29: Seal generation-scoped schedule snapshots (rates, fees, standing)
    PERFORM WRITE-SCHEDULE-SNAPSHOTS
    IF WS-ABORT-FLAG = 1
        EXIT PARAGRAPH
    END-IF

    *> Wave 15 / Issue #29: Build canonical self-sealing v2 generation manifest (master/manifest.gNNNN)
    PERFORM WRITE-GENERATION-MANIFEST
    IF WS-ABORT-FLAG = 1
        EXIT PARAGRAPH
    END-IF

    *> Commit control.dat ONLY if NOT DRY-RUN and ALL artifacts + manifest succeeded
    IF WS-DRY-RUN = "N"
        PERFORM PROVE-OUTPUTS
        IF WS-ABORT-FLAG = 1
            EXIT PARAGRAPH
        END-IF
        INITIALIZE CTRL-REC
        MOVE WS-NEXT-GEN       TO CTRL-GEN-NUM
        MOVE WS-BUS-DATE       TO CTRL-BUS-DATE
        MOVE WS-NEW-MAST-HASH  TO CTRL-MASTER-HASH
        MOVE WS-NEW-CHAIN-HASH TO CTRL-CHAIN-HASH
        MOVE WS-ACCT-CNT       TO CTRL-ACCT-COUNT
        MOVE WS-OPEN-HOLD-CNT  TO CTRL-HOLD-COUNT
        MOVE WS-OPEN-PEND-CNT  TO CTRL-PEND-COUNT
        MOVE "OK"              TO CTRL-STATUS
        MOVE CTRL-REC TO WS-COMMIT-REC
        MOVE "C" TO WS-COMMIT-OP
        CALL "COMMIT-CONTROL" USING WS-COMMIT-OP WS-COMMIT-REC WS-COMMIT-ERR
        IF WS-COMMIT-ERR NOT = 0
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PARAGRAPH
        END-IF

        *> Sync schedules/pq-keys.dat ONLY AFTER authoritative control.dat cutover
        IF WS-PQ-KEYS-MODIFIED = 1
            *> A failure here keeps the lock, so ledgerbol-recover restores the
            *> registry from the snapshot and the old key never comes back.
            MOVE "schedules/pq-keys.dat" TO WS-OUT-NAME
            PERFORM BEGIN-OUTPUT
            OPEN OUTPUT PQ-KEYS-FILE
            IF WS-FSTAT NOT = "00"
                MOVE 1 TO WS-ABORT-FLAG
            ELSE
                PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-PQ-KEY-CNT
                    MOVE SPACES TO FD-PQ-REC
                    STRING WPQ-AGENT-ID(WS-I) "|" WPQ-HEIGHT(WS-I) "|" WPQ-ROOT(WS-I)
                        DELIMITED BY SIZE INTO FD-PQ-REC
                    END-STRING
                    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-PQ-REC TRAILING)) TO WS-OUT-LEN
                    PERFORM NOTE-RECORD
                    WRITE FD-PQ-REC
                    IF WS-FSTAT NOT = "00"
                        MOVE 1 TO WS-ABORT-FLAG
                    END-IF
                END-PERFORM
                CLOSE PQ-KEYS-FILE
                *> An empty registry would switch signature checks off
                MOVE "P" TO WS-OUT-OP
                CALL "FILE-PROOF" USING WS-OUT-OP WO-PATH(WS-OUT-CNT)
                    WO-RECS(WS-OUT-CNT) WO-BYTES(WS-OUT-CNT) WS-OUT-ERR
                IF WS-OUT-ERR NOT = 0
                    MOVE 1 TO WS-ABORT-FLAG
                END-IF
            END-IF
        END-IF
        *> Nothing is left to finish. From here on recovery must not touch the
        *> key registry again, because the operator may have edited it.
        IF WS-ABORT-FLAG = 0
            MOVE "E" TO WS-COMMIT-OP
            CALL "COMMIT-CONTROL" USING WS-COMMIT-OP WS-COMMIT-REC WS-COMMIT-ERR
            IF WS-COMMIT-ERR NOT = 0
                MOVE 1 TO WS-ABORT-FLAG
            END-IF
        END-IF
    END-IF
    .

BEGIN-OUTPUT.
    ADD 1 TO WS-OUT-CNT
    MOVE WS-OUT-NAME TO WO-PATH(WS-OUT-CNT)
    MOVE 0 TO WO-RECS(WS-OUT-CNT) WO-BYTES(WS-OUT-CNT)
    .

NOTE-RECORD.
    ADD 1 TO WO-RECS(WS-OUT-CNT)
    ADD WS-OUT-LEN TO WO-BYTES(WS-OUT-CNT)
    .

PROVE-OUTPUTS.
    *> The master is fixed length and every WRITE to it is checked
    MOVE "S" TO WS-OUT-OP
    MOVE WS-NEW-MAST-PATH TO WS-OUT-NAME
    CALL "FILE-PROOF" USING WS-OUT-OP WS-OUT-NAME WO-RECS(1) WO-BYTES(1) WS-OUT-ERR
    IF WS-OUT-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG END-IF
    MOVE "P" TO WS-OUT-OP
    PERFORM VARYING WS-OUT-I FROM 1 BY 1 UNTIL WS-OUT-I > WS-OUT-CNT
        CALL "FILE-PROOF" USING WS-OUT-OP WO-PATH(WS-OUT-I)
            WO-RECS(WS-OUT-I) WO-BYTES(WS-OUT-I) WS-OUT-ERR
        IF WS-OUT-ERR NOT = 0
            DISPLAY "FATAL: " FUNCTION TRIM(WO-PATH(WS-OUT-I))
                    " does not hold what was written to it (disk full?)" UPON SYSERR
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
    END-PERFORM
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
                MOVE SPACES TO FD-ADV-REC
                STRING "MERKLE-SUM-ROOT=" WS-MST-ROOT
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
                    IF WRJ-AGENT-ID(WS-J) = WAGT-ID(WS-I) AND WRJ-CODE(WS-J) NOT = "H002"
                        MOVE SPACES TO FD-ADV-REC
                        STRING "NOTICE [" WRJ-CODE(WS-J) "] REF="
                               FUNCTION TRIM(WRJ-TXN-REF(WS-J)) " "
                               FUNCTION TRIM(WRJ-DETAIL(WS-J)(1:104))
                            DELIMITED BY SIZE INTO FD-ADV-REC
                        END-STRING
                        WRITE FD-ADV-REC
                    END-IF
                END-PERFORM
                PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-ADV-GRP-CNT
                    IF WAG-AGENT(WS-J) = WAGT-ID(WS-I)
                        MOVE WAG-MNY-EA(WS-J)  TO WS-GRP-DISP-EA
                        MOVE WAG-MNY-TOT(WS-J) TO WS-GRP-DISP-TOT
                        MOVE WAG-K(WS-J)       TO WS-RPT-K-3
                        MOVE SPACES TO FD-ADV-REC
                        STRING "NOTICE [H002] REF=" WAG-ID(WS-J)
                               " Repeat-group hold: " WAG-CNT(WS-J) " x "
                               FUNCTION TRIM(WS-GRP-DISP-EA) " to " WAG-CR(WS-J)
                               " (day count " WAG-TOT-CNT(WS-J) " > K=" WS-RPT-K-3
                               "), total " FUNCTION TRIM(WS-GRP-DISP-TOT)
                               " dig=" WAG-DIGEST(WS-J)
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
    *> Wave 16: O(log N) binary search over strictly ascending WS-ACCT-TBL
    MOVE 0 TO WS-FIND-IDX
    IF WS-ACCT-CNT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-F-LO
    MOVE WS-ACCT-CNT TO WS-F-HI
    PERFORM UNTIL WS-F-LO > WS-F-HI
        COMPUTE WS-F-MID = (WS-F-LO + WS-F-HI) / 2
        EVALUATE TRUE
            WHEN WA-ACCT-ID(WS-F-MID) = WS-FIND-ACCT
                MOVE WS-F-MID TO WS-FIND-IDX
                EXIT PERFORM
            WHEN WA-ACCT-ID(WS-F-MID) < WS-FIND-ACCT
                COMPUTE WS-F-LO = WS-F-MID + 1
            WHEN OTHER
                IF WS-F-MID = 1
                    EXIT PERFORM
                END-IF
                COMPUTE WS-F-HI = WS-F-MID - 1
        END-EVALUATE
    END-PERFORM
    .

RECORD-REJECT.
    *> 64 agents with at most 256 rows each always fit
    IF WS-REJ-CNT >= 16384
        MOVE 1 TO WS-ABORT-FLAG
    ELSE
        ADD 1 TO WS-REJ-CNT
        MOVE WS-CUR-AGENT  TO WRJ-AGENT-ID(WS-REJ-CNT)
        MOVE WS-REJ-REC-W  TO WRJ-REC-NUM(WS-REJ-CNT)
        MOVE WS-REJ-REF-W  TO WRJ-TXN-REF(WS-REJ-CNT)
        MOVE WS-REJ-CODE-W TO WRJ-CODE(WS-REJ-CNT)
        MOVE WS-REJ-DTL-W  TO WRJ-DETAIL(WS-REJ-CNT)
        *> The file number lets an agent look up what became of its file
        IF WS-HDR-SEEN = 1 AND WS-FILE-SEQ > 0
            MOVE SPACES TO WRJ-DETAIL(WS-REJ-CNT)(105:10)
            STRING "SEQ=" WS-FILE-SEQ DELIMITED BY SIZE INTO WRJ-DETAIL(WS-REJ-CNT)(105:10)
        END-IF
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

LOAD-PQ-AND-HTLC.
    *> Optional PQ agent key registry: schedules/pq-keys.dat
    *> Format: AGENT(12)|HH(2)|ROOT(64)
    MOVE 0 TO WS-PQ-KEY-CNT WS-PQ-KEYS-MODIFIED
    MOVE 0 TO WS-HAS-CFG-PQKEYS WS-HAS-CFG-QUORUM WS-HAS-CFG-POLICY WS-HAS-CFG-REVOKED
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/pq-keys.dat" TO WS-OUT-NAME
    OPEN INPUT PQ-KEYS-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-HAS-CFG-PQKEYS
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ PQ-KEYS-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE FD-PQ-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    IF FD-PQ-REC(1:1) NOT = "#" AND FD-PQ-REC NOT = SPACES
                        IF WS-PQ-KEY-CNT = 64
                            MOVE "schedules/pq-keys.dat" TO WS-OUT-NAME
                            PERFORM REFUSE-LONG-CONFIG
                            EXIT PERFORM
                        END-IF
                        ADD 1 TO WS-PQ-KEY-CNT
                        MOVE FD-PQ-REC(1:12)  TO WPQ-AGENT-ID(WS-PQ-KEY-CNT)
                        MOVE FD-PQ-REC(14:2)  TO WPQ-HEIGHT(WS-PQ-KEY-CNT)
                        MOVE FD-PQ-REC(17:64) TO WPQ-ROOT(WS-PQ-KEY-CNT) WS-HEX-STR
                        PERFORM CHECK-HEX-64
                        IF WS-HEX-OK = 0 OR FD-PQ-REC(1:12) = SPACES OR FD-PQ-REC(81:) NOT = SPACES
                            OR FD-PQ-REC(13:1) NOT = "|" OR FD-PQ-REC(16:1) NOT = "|"
                            OR FD-PQ-REC(14:2) IS NOT NUMERIC
                            OR FD-PQ-REC(14:2) < "01" OR FD-PQ-REC(14:2) > "10"
                            PERFORM REFUSE-CONFIG-ROW
                            EXIT PERFORM
                        END-IF
                        MOVE FD-PQ-REC(1:12) TO WS-CFG-NAME
                        PERFORM CHECK-CONFIG-AGENT
                        *> With two keys for one agent it is unclear which one counts
                        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J >= WS-PQ-KEY-CNT
                            IF FUNCTION TRIM(WPQ-AGENT-ID(WS-J)) = FUNCTION TRIM(WS-CFG-NAME)
                                PERFORM REFUSE-CONFIG-ROW
                            END-IF
                        END-PERFORM
                        IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    END-IF
            END-READ
        END-PERFORM
        CLOSE PQ-KEYS-FILE
    END-IF

    *> Optional M-of-N PQ operator quorum: schedules/quorum.dat
    MOVE 0 TO WS-QUORUM-M WS-QUORUM-N WS-QRM-CNT
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/quorum.dat" TO WS-OUT-NAME
    OPEN INPUT QUORUM-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-HAS-CFG-QUORUM
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ QUORUM-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE FD-QRM-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    EVALUATE FD-QRM-REC(1:6)
                        WHEN "Q-HDR|"
                            IF FD-QRM-REC(7:2) IS NOT NUMERIC OR FD-QRM-REC(9:1) NOT = "|"
                                OR FD-QRM-REC(10:2) IS NOT NUMERIC OR FD-QRM-REC(12:) NOT = SPACES
                                OR FD-QRM-REC(7:2) = "00" OR FD-QRM-REC(7:2) > FD-QRM-REC(10:2)
                                OR WS-QUORUM-M > 0
                                PERFORM REFUSE-CONFIG-ROW
                                EXIT PERFORM
                            END-IF
                            MOVE FUNCTION NUMVAL(FD-QRM-REC(7:2))  TO WS-QUORUM-M
                            MOVE FUNCTION NUMVAL(FD-QRM-REC(10:2)) TO WS-QUORUM-N
                        WHEN "Q-KEY|"
                            IF WS-QRM-CNT = 16
                                MOVE "schedules/quorum.dat" TO WS-OUT-NAME
                                PERFORM REFUSE-LONG-CONFIG
                                EXIT PERFORM
                            END-IF
                            ADD 1 TO WS-QRM-CNT
                            MOVE FD-QRM-REC(7:12)  TO WQM-SIGNER(WS-QRM-CNT)
                            MOVE FD-QRM-REC(20:2)  TO WQM-HEIGHT(WS-QRM-CNT)
                            MOVE FD-QRM-REC(23:64) TO WQM-ROOT(WS-QRM-CNT)
                            MOVE 0                 TO WQM-USED(WS-QRM-CNT)
                            MOVE FD-QRM-REC(23:64) TO WS-HEX-STR
                            PERFORM CHECK-HEX-64
                            IF WS-HEX-OK = 0 OR FD-QRM-REC(7:12) = SPACES OR FD-QRM-REC(87:) NOT = SPACES
                                OR FD-QRM-REC(19:1) NOT = "|" OR FD-QRM-REC(22:1) NOT = "|"
                                OR FD-QRM-REC(20:2) IS NOT NUMERIC
                                OR FD-QRM-REC(20:2) < "01" OR FD-QRM-REC(20:2) > "10"
                                OR FD-QRM-REC(7:12) IS NOT PLAIN-ASCII
                                PERFORM REFUSE-CONFIG-ROW
                                EXIT PERFORM
                            END-IF
                            *> One operator or one key listed twice would count as two
                            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J >= WS-QRM-CNT
                                IF FUNCTION TRIM(WQM-SIGNER(WS-J)) = FUNCTION TRIM(WQM-SIGNER(WS-QRM-CNT))
                                    OR WQM-ROOT(WS-J) = WQM-ROOT(WS-QRM-CNT)
                                    PERFORM REFUSE-CONFIG-ROW
                                END-IF
                            END-PERFORM
                            IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                        WHEN OTHER
                            IF FD-QRM-REC(1:1) NOT = "#" AND FD-QRM-REC NOT = SPACES
                                PERFORM REFUSE-CONFIG-ROW
                                EXIT PERFORM
                            END-IF
                    END-EVALUATE
            END-READ
        END-PERFORM
        CLOSE QUORUM-FILE
        IF WS-ABORT-FLAG = 0 AND (WS-QUORUM-M = 0 OR WS-QRM-CNT NOT = WS-QUORUM-N)
            DISPLAY "BATCH FATAL: schedules/quorum.dat needs one Q-HDR row and as many Q-KEY rows as it says"
                UPON SYSERR
            MOVE 1 TO WS-ABORT-FLAG
        END-IF
    END-IF

    *> Optional previous-generation HTLC hashlocks: master/htlc.g<prev>
    MOVE 0 TO WS-HTLC-CNT
    MOVE 0 TO WS-CFG-LINES
    OPEN INPUT OLD-HTLC-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ OLD-HTLC-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    PERFORM COUNT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF FD-OLD-HTLC-REC NOT = SPACES AND WS-HTLC-CNT < 256
                        ADD 1 TO WS-HTLC-CNT
                        MOVE FD-OLD-HTLC-REC(1:12)  TO WHT-HOLD-ID(WS-HTLC-CNT)
                        MOVE FD-OLD-HTLC-REC(13:64) TO WHT-LOCK(WS-HTLC-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE OLD-HTLC-FILE
    END-IF

    *> Wave 17: Optional hardened PQ policy (schedules/pq-policy.dat)
    MOVE 0 TO WS-POL-STRICT WS-POL-REQ-V2 WS-POL-REQ-DUAL
    MOVE "LEDGERBOL-SYNTHETIC-V3" TO WS-POL-LEDGER-ID
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/pq-policy.dat" TO WS-OUT-NAME
    OPEN INPUT PQ-POLICY-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-HAS-CFG-POLICY
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ PQ-POLICY-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE FD-POL-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    EVALUATE TRUE
                        WHEN FD-POL-REC = "POLICY|STRICT"
                            MOVE 1 TO WS-POL-STRICT
                        WHEN FD-POL-REC(1:10) = "LEDGER-ID|" AND FD-POL-REC(11:24) NOT = SPACES
                             AND FD-POL-REC(35:) = SPACES
                            MOVE FUNCTION TRIM(FD-POL-REC(11:24)) TO WS-POL-LEDGER-ID
                        WHEN FD-POL-REC = "REQUIRE-V2|Y"
                            MOVE 1 TO WS-POL-REQ-V2
                        WHEN FD-POL-REC = "REQUIRE-DUAL-HASH|Y"
                            MOVE 1 TO WS-POL-REQ-DUAL
                        WHEN FD-POL-REC = "REQUIRE-TRIPLE-HASH|Y"
                            MOVE 1 TO WS-POL-REQ-DUAL
                        WHEN FD-POL-REC(1:1) = "#" OR FD-POL-REC = SPACES
                            CONTINUE
                        WHEN FD-POL-REC = "REQUIRE-V2|N" OR FD-POL-REC = "REQUIRE-DUAL-HASH|N"
                             OR FD-POL-REC = "REQUIRE-TRIPLE-HASH|N"
                            CONTINUE
                        WHEN OTHER
                            PERFORM REFUSE-CONFIG-ROW
                            EXIT PERFORM
                    END-EVALUATE
            END-READ
        END-PERFORM
        CLOSE PQ-POLICY-FILE
    END-IF

    *> Wave 17: Optional revocation list (schedules/revoked.dat)
    MOVE 0 TO WS-REV-AGENT-CNT WS-REV-ROOT-CNT
    MOVE 0 TO WS-CFG-LINES
    MOVE "schedules/revoked.dat" TO WS-OUT-NAME
    OPEN INPUT REVOKED-FILE
    PERFORM CHECK-CONFIG-OPEN
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-HAS-CFG-REVOKED
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ REVOKED-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    MOVE FD-REV-REC(1:1) TO WS-CFG-CH
                    PERFORM NEXT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    IF WS-CFG-SKIP = 1 EXIT PERFORM CYCLE END-IF
                    EVALUATE TRUE
                        WHEN FD-REV-REC(1:10) = "REV-AGENT|"
                            IF WS-REV-AGENT-CNT = 32
                                MOVE "schedules/revoked.dat" TO WS-OUT-NAME
                                PERFORM REFUSE-LONG-CONFIG
                                EXIT PERFORM
                            END-IF
                            ADD 1 TO WS-REV-AGENT-CNT
                            MOVE FD-REV-REC(11:12) TO WRA-ID(WS-REV-AGENT-CNT)
                            IF FD-REV-REC(11:12) = SPACES OR FD-REV-REC(23:) NOT = SPACES
                                PERFORM REFUSE-CONFIG-ROW
                                EXIT PERFORM
                            END-IF
                            MOVE FD-REV-REC(11:12) TO WS-CFG-NAME
                            PERFORM CHECK-CONFIG-AGENT
                            IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                        WHEN FD-REV-REC(1:9) = "REV-ROOT|"
                            IF WS-REV-ROOT-CNT = 32
                                MOVE "schedules/revoked.dat" TO WS-OUT-NAME
                                PERFORM REFUSE-LONG-CONFIG
                                EXIT PERFORM
                            END-IF
                            ADD 1 TO WS-REV-ROOT-CNT
                            MOVE FD-REV-REC(10:64) TO WRR-ROOT(WS-REV-ROOT-CNT) WS-HEX-STR
                            PERFORM CHECK-HEX-64
                            IF WS-HEX-OK = 0 OR FD-REV-REC(74:) NOT = SPACES
                                PERFORM REFUSE-CONFIG-ROW
                                EXIT PERFORM
                            END-IF
                        WHEN FD-REV-REC(1:1) NOT = "#" AND FD-REV-REC NOT = SPACES
                            PERFORM REFUSE-CONFIG-ROW
                            EXIT PERFORM
                    END-EVALUATE
            END-READ
        END-PERFORM
        CLOSE REVOKED-FILE
    END-IF
    .

VERIFY-INBOX-PQ-AUTH.
    MOVE 1 TO WS-PQ-AUTH-OK

    *> 0. Check explicit principal revocation (schedules/revoked.dat)
    MOVE 0 TO WS-IS-REVOKED
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-AGENT-CNT
        IF FUNCTION TRIM(WRA-ID(WS-J)) = FUNCTION TRIM(WS-CUR-AGENT)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-IS-REVOKED = 1
        MOVE 0 TO WS-PQ-AUTH-OK
        MOVE "E045" TO WS-REJ-CODE-W
        MOVE "REVOKED" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Submitting principal is explicitly revoked (schedules/revoked.dat)" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> 1. Operator M-of-N PQ quorum enforcement
    IF WS-CUR-AGENT = "OPERATOR" AND WS-QUORUM-M > 0
        PERFORM VERIFY-OPERATOR-QUORUM
        EXIT PARAGRAPH
    END-IF

    *> 2. Agent PQ key enforcement (registered OR POLICY|STRICT fail-closed!)
    MOVE 0 TO WS-PQ-REG-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PQ-KEY-CNT
        IF FUNCTION TRIM(WPQ-AGENT-ID(WS-J)) = FUNCTION TRIM(WS-CUR-AGENT)
            MOVE WS-J TO WS-PQ-REG-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-PQ-REG-IDX > 0
        *> Check explicit key root revocation
        MOVE 0 TO WS-IS-REVOKED
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-ROOT-CNT
            IF WRR-ROOT(WS-J) = WPQ-ROOT(WS-PQ-REG-IDX)
                MOVE 1 TO WS-IS-REVOKED
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF WS-IS-REVOKED = 1
            MOVE 0 TO WS-PQ-AUTH-OK
            MOVE "E045" TO WS-REJ-CODE-W
            MOVE "REVOKED" TO WS-REJ-REF-W
            MOVE 1 TO WS-REJ-REC-W
            MOVE "Registered PQ key root is explicitly revoked (schedules/revoked.dat)" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        PERFORM VERIFY-AGENT-PQ-SIG
    ELSE
        IF WS-POL-STRICT = 1
            MOVE 0 TO WS-PQ-AUTH-OK
            MOVE "E047" TO WS-REJ-CODE-W
            MOVE "STRICT" TO WS-REJ-REF-W
            MOVE 1 TO WS-REJ-REC-W
            MOVE "POLICY|STRICT rejected unregistered or unsigned principal" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
        END-IF
    END-IF
    .

VERIFY-AGENT-PQ-SIG.
    MOVE 0 TO WS-PQ-AUTH-OK
    MOVE SPACES TO WS-SIG-PATH
    STRING "inbox/" FUNCTION TRIM(WS-CUR-AGENT) ".sig"
        DELIMITED BY SIZE INTO WS-SIG-PATH
    END-STRING

    OPEN INPUT SIG-FILE
    IF WS-SIG-STAT NOT = "00"
        IF WS-POL-STRICT = 1
            MOVE "E047" TO WS-REJ-CODE-W
        ELSE
            MOVE "E040" TO WS-REJ-CODE-W
        END-IF
        MOVE "PQ-SIG" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Missing required post-quantum .sig envelope for registered agent" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> Hash canonical inbox file (SHA-256 always; SHA-512 when v2/dual-hash)
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-INBOX-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-INBOX-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ACT-SHA256 WS-SHA-ERR
    MOVE WS-ACT-SHA256 TO WS-PQ-MSG

    INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
    PERFORM CLEAR-LMS-PARTS
    MOVE 1 TO WS-SIG-VER
    MOVE SPACES TO WS-SIG-LEDGER WS-SIG-PURPOSE WS-SIG-ALGO WS-SIG-EXPIRY
                   WS-SIG-SHA512-FILE WS-SIG-SHA3-FILE
    MOVE 0 TO WS-SIG-EOF WS-SIG-IDX WS-PQ-H WS-PQ-LEAF WS-SIG-LINES WS-SIG-ENDED
    PERFORM UNTIL WS-SIG-EOF = 1
        READ SIG-FILE
            AT END MOVE 1 TO WS-SIG-EOF
            NOT AT END
                ADD 1 TO WS-SIG-LINES
                *> One signature has about 150 lines
                IF WS-SIG-LINES > 1000 EXIT PERFORM END-IF
                EVALUATE TRUE
                    WHEN FD-SIG-REC(1:9) = "SIG-VER|2"
                        MOVE 2 TO WS-SIG-VER
                    WHEN FD-SIG-REC(1:9) = "SIG-META|"
                        MOVE FD-SIG-REC(10:24) TO WS-SIG-LEDGER
                        MOVE FD-SIG-REC(35:16) TO WS-SIG-PURPOSE
                        MOVE FD-SIG-REC(52:21) TO WS-SIG-ALGO
                        MOVE FD-SIG-REC(74:8)  TO WS-SIG-EXPIRY
                    WHEN FD-SIG-REC(1:11) = "SIG-SHA512|"
                        MOVE FD-SIG-REC(12:128) TO WS-SIG-SHA512-FILE
                    WHEN FD-SIG-REC(1:9) = "SIG-SHA3|"
                        MOVE FD-SIG-REC(10:128) TO WS-SIG-SHA3-FILE
                    WHEN FD-SIG-REC(1:8) = "SIG-HDR|"
                        INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
                        PERFORM CLEAR-LMS-PARTS
                        MOVE FUNCTION NUMVAL(FD-SIG-REC(22:2)) TO WS-PQ-H
                        MOVE FUNCTION NUMVAL(FD-SIG-REC(25:4)) TO WS-PQ-LEAF
                        MOVE 0 TO WS-SIG-IDX
                    WHEN FD-SIG-REC(1:8) = "SIG-PUB|"
                        MOVE FD-SIG-REC(9:112) TO WS-LMS-PUB-HEX
                    WHEN FD-SIG-REC(1:8) = "SIG-LMS|"
                        PERFORM ADD-LMS-LINE
                    WHEN FD-SIG-REC(1:8) = "SIG-WOT|"
                        IF WS-SIG-IDX < 133
                            ADD 1 TO WS-SIG-IDX
                            MOVE FD-SIG-REC(9:64) TO WS-PQ-SIG-ITEM(WS-SIG-IDX)
                        END-IF
                    WHEN FD-SIG-REC(1:8) = "SIG-AUT|"
                        IF WS-SIG-IDX >= 133
                            ADD 1 TO WS-SIG-IDX
                            IF WS-SIG-IDX - 133 <= 10
                                MOVE FD-SIG-REC(9:64) TO WS-PQ-AUTH-ITEM(WS-SIG-IDX - 133)
                            END-IF
                        END-IF
                    WHEN FD-SIG-REC(1:8) = "SIG-END "
                        MOVE 1 TO WS-SIG-EOF WS-SIG-ENDED
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE SIG-FILE
    *> A file without a proper end does not count as signed
    IF WS-SIG-ENDED = 0
        INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
        PERFORM CLEAR-LMS-PARTS
    END-IF

    *> Wave 17: Enforce versioned v2 policy, anti-downgrade, domain binding & dual-hash
    IF WS-POL-REQ-V2 = 1 AND WS-SIG-VER < 2
        MOVE "E047" TO WS-REJ-CODE-W
        MOVE "PQ-DOWNGRD" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Envelope downgrade rejected: POLICY requires SIG-VER|2 dual-hash envelope"
            TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    IF WS-SIG-VER = 2
        IF FUNCTION TRIM(WS-SIG-LEDGER) NOT = FUNCTION TRIM(WS-POL-LEDGER-ID)
            OR FUNCTION TRIM(WS-SIG-PURPOSE) NOT = "INBOX-BATCH"
            OR WS-SIG-EXPIRY IS NOT NUMERIC
            MOVE "E046" TO WS-REJ-CODE-W
            MOVE "PQ-DOMAIN" TO WS-REJ-REF-W
            MOVE 1 TO WS-REJ-REC-W
            MOVE "PQ v2 cross-ledger replay, purpose mismatch, or malformed expiry"
                TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        MOVE WS-SIG-EXPIRY TO WS-SIG-EXP-NUM
        IF WS-SIG-EXP-NUM < WS-BUS-DATE
            MOVE "E046" TO WS-REJ-CODE-W
            MOVE "PQ-EXPIRE" TO WS-REJ-REF-W
            MOVE 1 TO WS-REJ-REC-W
            MOVE "PQ v2 signature envelope expired before business date" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        *> Independently recompute FIPS 180-4 SHA-512 and FIPS 202 SHA3-512 of canonical inbox file
        MOVE "F" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        MOVE WS-INBOX-PATH TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-INBOX-PATH)) TO WS-SHA-LEN
        CALL "SHA512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ACT-SHA512 WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 OR WS-ACT-SHA512 NOT = WS-SIG-SHA512-FILE
            MOVE "E047" TO WS-REJ-CODE-W
            MOVE "PQ-SHA512" TO WS-REJ-REF-W
            MOVE 1 TO WS-REJ-REC-W
            MOVE "PQ v2 dual-family SHA-512 digest mismatch on inbox file" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        CALL "SHA3-512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ACT-SHA3 WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 OR WS-ACT-SHA3 NOT = WS-SIG-SHA3-FILE
            MOVE "E047" TO WS-REJ-CODE-W
            MOVE "PQ-SHA3" TO WS-REJ-REF-W
            MOVE 1 TO WS-REJ-REC-W
            MOVE "PQ v2 dual-family FIPS 202 SHA3-512 digest mismatch on inbox file" TO WS-REJ-DTL-W
            PERFORM RECORD-REJECT
            EXIT PARAGRAPH
        END-IF
        *> Reconstruct exact 379-byte domain-bound v2 signing digest (SHA-256 + SHA-512 + SHA3-512)
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        STRING "PQ-V2|" WS-SIG-LEDGER "|" WS-SIG-PURPOSE "|" WS-SIG-EXPIRY "|"
               WS-ACT-SHA256 "|" WS-ACT-SHA512 "|" WS-ACT-SHA3
            DELIMITED BY SIZE INTO WS-SHA-DATA
        END-STRING
        MOVE WS-SHA-DATA TO WS-PQ-TEXT
        MOVE 379 TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-PQ-MSG WS-SHA-ERR
    END-IF

    PERFORM NAME-SIGNATURE-SCHEME
    IF WS-PQ-SCHEME = 0
        MOVE "E040" TO WS-REJ-CODE-W
        MOVE "PQ-ALGO" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Unknown signature algorithm in SIG-META" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> Enforce monotonic leaf binding and complete signature length
    IF WS-PQ-H NOT = WPQ-HEIGHT(WS-PQ-REG-IDX)
        OR WS-PQ-LEAF NOT = (WS-FILE-SEQ - 1)
        OR (WS-PQ-SCHEME = 1 AND WS-SIG-IDX NOT = (133 + WS-PQ-H))
        MOVE "E040" TO WS-REJ-CODE-W
        MOVE "PQ-LEAF" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "PQ signature height, length, or one-time leaf index mismatch" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE WPQ-ROOT(WS-PQ-REG-IDX) TO WS-PQ-ROOT-CHK
    PERFORM CHECK-SIGNATURE
    IF WS-PQ-STAT = 0
        MOVE 1 TO WS-PQ-AUTH-OK
    ELSE
        MOVE "E040" TO WS-REJ-CODE-W
        MOVE "PQ-SIG" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Invalid post-quantum signature (file rejected)" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
    END-IF
    .

CLEAR-LMS-PARTS.
    MOVE SPACES TO WS-LMS-PUB-HEX WS-LMS-SIG-HEX
    MOVE 0 TO WS-LMS-SIG-LEN
    .

*> Too long for any signature stays a wrong length
ADD-LMS-LINE.
    IF WS-LMS-SIG-LEN <= 4992
        MOVE FD-SIG-REC(9:128) TO WS-LMS-SIG-HEX(WS-LMS-SIG-LEN + 1:128)
        ADD FUNCTION LENGTH(FUNCTION TRIM(FD-SIG-REC(9:128))) TO WS-LMS-SIG-LEN
    END-IF
    .

*> The envelope names the algorithm. The registered value fits only one of them,
*> so a wrong name makes the check fail and never weakens it.
NAME-SIGNATURE-SCHEME.
    EVALUATE TRUE
        WHEN WS-SIG-VER = 1
            MOVE 1 TO WS-PQ-SCHEME
        WHEN WS-SIG-ALGO = "L-LMS-SHA256-RESEARCH"
            MOVE 1 TO WS-PQ-SCHEME
        WHEN WS-SIG-ALGO = "LMS-SHA256-M32-H5-W4"
            MOVE 2 TO WS-PQ-SCHEME
        WHEN WS-SIG-ALGO = "LMS-SHA256-M32-H10-W4"
            MOVE 2 TO WS-PQ-SCHEME
        WHEN OTHER
            MOVE 0 TO WS-PQ-SCHEME
    END-EVALUATE
    .

*> The signature just read, against the registered value in WS-PQ-ROOT-CHK
CHECK-SIGNATURE.
    MOVE 1 TO WS-PQ-STAT
    IF WS-PQ-SCHEME = 2
        CALL "LMS-CHECK" USING WS-LMS-MODE WS-PQ-ROOT-CHK WS-PQ-H WS-PQ-LEAF WS-PQ-TEXT
                               WS-LMS-PUB-HEX WS-LMS-SIG-HEX WS-LMS-SIG-LEN WS-PQ-STAT
    ELSE
        MOVE "V" TO WS-PQ-OP
        CALL "PQ-LMS" USING WS-PQ-OP WS-PQ-SEED-DUMMY WS-PQ-H WS-PQ-LEAF
                            WS-PQ-MSG WS-PQ-ROOT-CHK WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
                            WS-PQ-STAT
    END-IF
    .

VERIFY-OPERATOR-QUORUM.
    MOVE 0 TO WS-PQ-AUTH-OK WS-QRM-VALID-CNT
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-QRM-CNT
        MOVE 0 TO WQM-USED(WS-J)
    END-PERFORM

    MOVE "inbox/OPERATOR.sig" TO WS-SIG-PATH
    OPEN INPUT SIG-FILE
    IF WS-SIG-STAT NOT = "00"
        MOVE "E041" TO WS-REJ-CODE-W
        MOVE "QUORUM" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Missing inbox/OPERATOR.sig for M-of-N PQ operator quorum" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-INBOX-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-INBOX-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ACT-SHA256 WS-SHA-ERR
    MOVE WS-ACT-SHA256 TO WS-PQ-MSG
    MOVE SPACES TO WS-ACT-SHA512 WS-ACT-SHA3

    MOVE 1 TO WS-SIG-VER
    MOVE SPACES TO WS-SIG-LEDGER WS-SIG-PURPOSE WS-SIG-ALGO WS-SIG-EXPIRY
                   WS-SIG-SHA512-FILE WS-SIG-SHA3-FILE
    MOVE 0 TO WS-SIG-EOF WS-SIG-IN-BLK WS-SIG-IDX WS-SIG-LINES
    PERFORM UNTIL WS-SIG-EOF = 1
        READ SIG-FILE
            AT END MOVE 1 TO WS-SIG-EOF
            NOT AT END
                ADD 1 TO WS-SIG-LINES
                *> At most 16 signers of about 150 lines each
                IF WS-SIG-LINES > 10000 EXIT PERFORM END-IF
                EVALUATE TRUE
                    WHEN FD-SIG-REC(1:9) = "SIG-VER|2"
                        MOVE 2 TO WS-SIG-VER
                    WHEN FD-SIG-REC(1:9) = "SIG-META|"
                        MOVE FD-SIG-REC(10:24) TO WS-SIG-LEDGER
                        MOVE FD-SIG-REC(35:16) TO WS-SIG-PURPOSE
                        MOVE FD-SIG-REC(52:21) TO WS-SIG-ALGO
                        MOVE FD-SIG-REC(74:8)  TO WS-SIG-EXPIRY
                    WHEN FD-SIG-REC(1:11) = "SIG-SHA512|"
                        MOVE FD-SIG-REC(12:128) TO WS-SIG-SHA512-FILE
                    WHEN FD-SIG-REC(1:9) = "SIG-SHA3|"
                        MOVE FD-SIG-REC(10:128) TO WS-SIG-SHA3-FILE
                    WHEN FD-SIG-REC(1:8) = "SIG-HDR|"
                        INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
                        PERFORM CLEAR-LMS-PARTS
                        MOVE FD-SIG-REC(9:12) TO WS-SIG-SIGNER
                        MOVE FUNCTION NUMVAL(FD-SIG-REC(22:2)) TO WS-PQ-H
                        MOVE FUNCTION NUMVAL(FD-SIG-REC(25:4)) TO WS-PQ-LEAF
                        MOVE 1 TO WS-SIG-IN-BLK
                        MOVE 0 TO WS-SIG-IDX
                    WHEN FD-SIG-REC(1:8) = "SIG-PUB|"
                        MOVE FD-SIG-REC(9:112) TO WS-LMS-PUB-HEX
                    WHEN FD-SIG-REC(1:8) = "SIG-LMS|"
                        PERFORM ADD-LMS-LINE
                    WHEN FD-SIG-REC(1:8) = "SIG-WOT|"
                        IF WS-SIG-IN-BLK = 1 AND WS-SIG-IDX < 133
                            ADD 1 TO WS-SIG-IDX
                            MOVE FD-SIG-REC(9:64) TO WS-PQ-SIG-ITEM(WS-SIG-IDX)
                        END-IF
                    WHEN FD-SIG-REC(1:8) = "SIG-AUT|"
                        IF WS-SIG-IN-BLK = 1 AND WS-SIG-IDX >= 133
                            ADD 1 TO WS-SIG-IDX
                            IF WS-SIG-IDX - 133 <= 10
                                MOVE FD-SIG-REC(9:64) TO WS-PQ-AUTH-ITEM(WS-SIG-IDX - 133)
                            END-IF
                        END-IF
                    WHEN FD-SIG-REC(1:8) = "SIG-END "
                        IF WS-SIG-IN-BLK = 1
                            PERFORM CHECK-ONE-QUORUM-SIGNER
                            MOVE 0 TO WS-SIG-IN-BLK
                            MOVE 1 TO WS-SIG-VER
                            MOVE SPACES TO WS-SIG-LEDGER WS-SIG-PURPOSE WS-SIG-ALGO
                                           WS-SIG-EXPIRY WS-SIG-SHA512-FILE WS-SIG-SHA3-FILE
                        END-IF
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE SIG-FILE

    IF WS-QRM-VALID-CNT >= WS-QUORUM-M
        MOVE 1 TO WS-PQ-AUTH-OK
    ELSE
        MOVE "E041" TO WS-REJ-CODE-W
        MOVE "QUORUM" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Insufficient distinct valid M-of-N PQ operator signatures" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
    END-IF
    .

CHECK-ONE-QUORUM-SIGNER.
    *> Enforce v2 policy when REQUIRE-V2|Y is active
    IF WS-POL-REQ-V2 = 1 AND WS-SIG-VER < 2
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-QRM-MATCH
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-QRM-CNT
        IF FUNCTION TRIM(WQM-SIGNER(WS-J)) = FUNCTION TRIM(WS-SIG-SIGNER)
            AND WQM-USED(WS-J) = 0
            AND WQM-HEIGHT(WS-J) = WS-PQ-H
            MOVE WS-J TO WS-QRM-MATCH
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM NAME-SIGNATURE-SCHEME
    IF WS-QRM-MATCH = 0 OR WS-PQ-SCHEME = 0
        OR (WS-PQ-SCHEME = 1 AND WS-SIG-IDX NOT = (133 + WS-PQ-H))
        EXIT PARAGRAPH
    END-IF
    *> Block explicitly revoked operator signer or revoked operator key root
    MOVE 0 TO WS-IS-REVOKED
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-AGENT-CNT
        IF FUNCTION TRIM(WRA-ID(WS-J)) = FUNCTION TRIM(WS-SIG-SIGNER)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-ROOT-CNT
        IF WRR-ROOT(WS-J) = WQM-ROOT(WS-QRM-MATCH)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-IS-REVOKED = 1
        EXIT PARAGRAPH
    END-IF

    MOVE WS-ACT-SHA256 TO WS-PQ-MSG
    IF WS-SIG-VER = 2
        IF FUNCTION TRIM(WS-SIG-LEDGER) NOT = FUNCTION TRIM(WS-POL-LEDGER-ID)
            OR FUNCTION TRIM(WS-SIG-PURPOSE) NOT = "INBOX-BATCH"
            OR WS-SIG-EXPIRY IS NOT NUMERIC
            EXIT PARAGRAPH
        END-IF
        MOVE WS-SIG-EXPIRY TO WS-SIG-EXP-NUM
        IF WS-SIG-EXP-NUM < WS-BUS-DATE
            EXIT PARAGRAPH
        END-IF
        IF WS-ACT-SHA512 = SPACES
            MOVE "F" TO WS-SHA-MODE
            MOVE SPACES TO WS-SHA-DATA
            MOVE WS-INBOX-PATH TO WS-SHA-DATA
            MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-INBOX-PATH)) TO WS-SHA-LEN
            CALL "SHA512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                WS-ACT-SHA512 WS-SHA-ERR
            IF WS-SHA-ERR NOT = 0
                MOVE SPACES TO WS-ACT-SHA512
                EXIT PARAGRAPH
            END-IF
        END-IF
        IF WS-ACT-SHA512 NOT = WS-SIG-SHA512-FILE
            EXIT PARAGRAPH
        END-IF
        IF WS-ACT-SHA3 = SPACES
            MOVE "F" TO WS-SHA-MODE
            MOVE SPACES TO WS-SHA-DATA
            MOVE WS-INBOX-PATH TO WS-SHA-DATA
            MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-INBOX-PATH)) TO WS-SHA-LEN
            CALL "SHA3-512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                  WS-ACT-SHA3 WS-SHA-ERR
            IF WS-SHA-ERR NOT = 0
                MOVE SPACES TO WS-ACT-SHA3
                EXIT PARAGRAPH
            END-IF
        END-IF
        IF WS-ACT-SHA3 NOT = WS-SIG-SHA3-FILE
            EXIT PARAGRAPH
        END-IF
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        STRING "PQ-V2|" WS-SIG-LEDGER "|" WS-SIG-PURPOSE "|" WS-SIG-EXPIRY "|"
               WS-ACT-SHA256 "|" WS-ACT-SHA512 "|" WS-ACT-SHA3
            DELIMITED BY SIZE INTO WS-SHA-DATA
        END-STRING
        MOVE WS-SHA-DATA TO WS-PQ-TEXT
        MOVE 379 TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-PQ-MSG WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            EXIT PARAGRAPH
        END-IF
    END-IF

    MOVE WQM-ROOT(WS-QRM-MATCH) TO WS-PQ-ROOT-CHK
    PERFORM CHECK-SIGNATURE
    IF WS-PQ-STAT = 0
        MOVE 1 TO WQM-USED(WS-QRM-MATCH)
        ADD 1 TO WS-QRM-VALID-CNT
    END-IF
    .

HANDLE-ROT.
    *> Post-quantum key rotation: commits a fresh 64-hex L-LMS-SHA256 root
    *> (DTL-MEMO(1:64)) and height (DTL-EXPIRY-DATE in 1..10), resetting seq to 0.
    MOVE 1 TO WSG-DONE(WS-I)
    MOVE WSG-EXPIRY-DATE(WS-I) TO WS-ROT-H
    MOVE WSG-MEMO(WS-I)(1:64)  TO WS-HEX-STR
    PERFORM CHECK-HEX-64
    IF WS-ROT-H < 1 OR WS-ROT-H > 10 OR WS-HEX-OK = 0
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E043" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Invalid PQ key rotation height (1..10) or 64-hex root" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE WSG-DR-ACCT(WS-I) TO WS-FIND-ACCT
    PERFORM FIND-ACCOUNT
    IF WS-FIND-IDX = 0
        PERFORM REJECT-CURR-E010
        EXIT PARAGRAPH
    END-IF
    IF WA-AGENT-ID(WS-FIND-IDX) = "SYSTEM"
        OR (WS-CUR-AGENT NOT = "OPERATOR"
            AND WA-AGENT-ID(WS-FIND-IDX) NOT = WS-CUR-AGENT)
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E013" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Unauthorized PQ key rotation target" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> Block rotating onto an explicitly revoked PQ root
    MOVE 0 TO WS-IS-REVOKED
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REV-ROOT-CNT
        IF WRR-ROOT(WS-J) = WSG-MEMO(WS-I)(1:64)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-IS-REVOKED = 1
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E045" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "Cannot rotate to a revoked PQ key root (schedules/revoked.dat)" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-PQ-REG-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PQ-KEY-CNT
        IF FUNCTION TRIM(WPQ-AGENT-ID(WS-J)) = FUNCTION TRIM(WA-AGENT-ID(WS-FIND-IDX))
            MOVE WS-J TO WS-PQ-REG-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-PQ-REG-IDX = 0 AND WS-PQ-KEY-CNT < 64
        ADD 1 TO WS-PQ-KEY-CNT
        MOVE WS-PQ-KEY-CNT TO WS-PQ-REG-IDX
        MOVE WA-AGENT-ID(WS-FIND-IDX) TO WPQ-AGENT-ID(WS-PQ-REG-IDX)
    END-IF
    IF WS-PQ-REG-IDX > 0
        MOVE WS-ROT-H             TO WPQ-HEIGHT(WS-PQ-REG-IDX)
        MOVE WSG-MEMO(WS-I)(1:64) TO WPQ-ROOT(WS-PQ-REG-IDX)
        MOVE 1                    TO WS-PQ-KEYS-MODIFIED
        *> Reset sequence to 0 on all accounts owned by agent so new Merkle tree starts at leaf 0
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-ACCT-CNT
            IF WA-AGENT-ID(WS-J) = WA-AGENT-ID(WS-FIND-IDX)
                MOVE 0 TO WA-NEW-SEQ(WS-J)
            END-IF
        END-PERFORM
        *> Clear prior-epoch replay entries for rotated agent to avoid stale FIFO clutter
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REPLAY-CNT
            IF FUNCTION TRIM(WRP-AGENT-ID(WS-J)) = FUNCTION TRIM(WA-AGENT-ID(WS-FIND-IDX))
                MOVE SPACES TO WRP-AGENT-ID(WS-J) WRP-HASH(WS-J)
                MOVE 0 TO WRP-SEQ(WS-J)
            END-IF
        END-PERFORM
        ADD 1 TO WS-RECS-POSTED
    ELSE
        ADD 1 TO WS-RECS-REJECTED
        MOVE "E043" TO WS-REJ-CODE-W
        MOVE WSG-TXN-REF(WS-I) TO WS-REJ-REF-W
        MOVE WSG-REC-NO(WS-I)  TO WS-REJ-REC-W
        MOVE "PQ key registry full" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
    END-IF
    .

CHECK-HEX-64.
    MOVE 1 TO WS-HEX-OK
    PERFORM VARYING WS-HEX-POS FROM 1 BY 1 UNTIL WS-HEX-POS > 64
        MOVE WS-HEX-STR(WS-HEX-POS:1) TO WS-HEX-CH
        IF NOT ((WS-HEX-CH >= "0" AND WS-HEX-CH <= "9")
             OR (WS-HEX-CH >= "a" AND WS-HEX-CH <= "f"))
            MOVE 0 TO WS-HEX-OK
            EXIT PERFORM
        END-IF
    END-PERFORM
    .

LOAD-REPLAY-TABLE.
    MOVE 0 TO WS-REPLAY-CNT
    MOVE 0 TO WS-CFG-LINES
    OPEN INPUT OLD-REPLAY-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ OLD-REPLAY-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    PERFORM COUNT-CONFIG-LINE
                    IF WS-ABORT-FLAG = 1 EXIT PERFORM END-IF
                    *> What follows is the list of the old generation itself
                    IF FD-OLD-REPLAY-REC(1:15) = "FILES-ACCEPTED|" EXIT PERFORM END-IF
                    IF FD-OLD-REPLAY-REC NOT = SPACES AND WS-REPLAY-CNT < 256
                        ADD 1 TO WS-REPLAY-CNT
                        MOVE FD-OLD-REPLAY-REC(1:12)  TO WRP-AGENT-ID(WS-REPLAY-CNT)
                        MOVE FUNCTION NUMVAL(FD-OLD-REPLAY-REC(14:6))
                            TO WRP-SEQ(WS-REPLAY-CNT)
                        MOVE FD-OLD-REPLAY-REC(21:64) TO WRP-HASH(WS-REPLAY-CNT)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE OLD-REPLAY-FILE
    END-IF
    .

CHECK-REPLAY-OR-CONFLICT.
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-INBOX-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-INBOX-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CUR-INB-HASH WS-SHA-ERR

    MOVE 0 TO WS-REPLAY-MATCH
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REPLAY-CNT
        IF FUNCTION TRIM(WRP-AGENT-ID(WS-J)) = FUNCTION TRIM(WS-CUR-AGENT)
            AND WRP-SEQ(WS-J) = WS-FILE-SEQ
            IF WRP-HASH(WS-J) = WS-CUR-INB-HASH
                MOVE 1 TO WS-REPLAY-MATCH
            ELSE
                MOVE 2 TO WS-REPLAY-MATCH
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM

    IF WS-REPLAY-MATCH = 2
        *> Same sequence submitted with DIFFERENT file content -> conflicting retry (E044)!
        MOVE 1 TO WS-FILE-BAD
        MOVE "E044" TO WS-REJ-CODE-W
        MOVE "CONFLICT" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Conflicting retry: batch seq reused with different inbox digest" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
    ELSE
        *> Identical replay (or legacy pre-replay generation) -> idempotent skip (E003)
        MOVE 2 TO WS-FILE-BAD
        MOVE "E003" TO WS-REJ-CODE-W
        MOVE "IDEMPOTENT" TO WS-REJ-REF-W
        MOVE 1 TO WS-REJ-REC-W
        MOVE "Batch sequence already posted (idempotent skip)" TO WS-REJ-DTL-W
        PERFORM RECORD-REJECT
    END-IF
    .

RECORD-REPLAY-ENTRY.
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-INBOX-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-INBOX-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CUR-INB-HASH WS-SHA-ERR

    *> At most 64 agents with one file each
    ADD 1 TO WS-ACC-CNT
    MOVE WS-CUR-AGENT    TO WAC-AGENT-ID(WS-ACC-CNT)
    MOVE WS-FILE-SEQ     TO WAC-SEQ(WS-ACC-CNT)
    MOVE WS-CUR-INB-HASH TO WAC-HASH(WS-ACC-CNT)

    *> Update existing (agent, seq) entry or append new one (bounded FIFO at 256)
    MOVE 0 TO WS-REPLAY-MATCH
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-REPLAY-CNT
        IF FUNCTION TRIM(WRP-AGENT-ID(WS-J)) = FUNCTION TRIM(WS-CUR-AGENT)
            AND WRP-SEQ(WS-J) = WS-FILE-SEQ
            MOVE WS-CUR-INB-HASH TO WRP-HASH(WS-J)
            MOVE 1 TO WS-REPLAY-MATCH
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-REPLAY-MATCH = 0
        IF WS-REPLAY-CNT >= 256
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J >= 256
                MOVE WS-REPLAY-ITEM(WS-J + 1) TO WS-REPLAY-ITEM(WS-J)
            END-PERFORM
            MOVE 255 TO WS-REPLAY-CNT
        END-IF
        ADD 1 TO WS-REPLAY-CNT
        MOVE WS-CUR-AGENT    TO WRP-AGENT-ID(WS-REPLAY-CNT)
        MOVE WS-FILE-SEQ     TO WRP-SEQ(WS-REPLAY-CNT)
        MOVE WS-CUR-INB-HASH TO WRP-HASH(WS-REPLAY-CNT)
    END-IF
    .

WRITE-SCHEDULE-SNAPSHOTS.
    MOVE WS-NEW-RATES-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT NEW-RATE-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-RATE-CNT
        INITIALIZE RATE-SCHED-REC
        MOVE WR-TIER(WS-I)        TO RATE-TIER
        MOVE WR-BAL-SIDE(WS-I)    TO RATE-BAL-SIDE
        MOVE WR-ANNUAL(WS-I)      TO RATE-ANNUAL
        MOVE WR-OFFSET-ACCT(WS-I) TO RATE-OFFSET-ACCT
        MOVE WR-DESC(WS-I)        TO RATE-DESC
        MOVE RATE-SCHED-REC TO FD-NEW-RATE-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-RATE-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-RATE-REC
        IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
    END-PERFORM
    CLOSE NEW-RATE-FILE
    IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF

    MOVE WS-NEW-FEES-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT NEW-FEE-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-FSCHED-CNT
        INITIALIZE FEE-SCHED-REC
        MOVE WF-TXN-CODE(WS-I)      TO FEE-TXN-CODE
        MOVE WF-MNY-FLAT-FEE(WS-I)  TO FEE-FLAT-AMT
        MOVE WF-BPS-RATE(WS-I)      TO FEE-BPS-RATE
        MOVE WF-MNY-MIN-FEE(WS-I)   TO FEE-MIN-AMT
        MOVE WF-MNY-MAX-FEE(WS-I)   TO FEE-MAX-AMT
        MOVE WF-SPLIT-CNT(WS-I)     TO FEE-SPLIT-CNT
        PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WF-SPLIT-CNT(WS-I)
            MOVE WF-SPLIT-ACCT(WS-I, WS-K) TO FEE-SPLIT-ACCT(WS-K)
            MOVE WF-SPLIT-WT(WS-I, WS-K)   TO FEE-SPLIT-WT(WS-K)
        END-PERFORM
        MOVE FEE-SCHED-REC TO FD-NEW-FEE-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-FEE-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-FEE-REC
        IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
    END-PERFORM
    CLOSE NEW-FEE-FILE
    IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF

    MOVE WS-NEW-STND-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT NEW-STND-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STND-CNT
        INITIALIZE STND-SCHED-REC
        MOVE WST-ID(WS-I)      TO STND-ID
        MOVE WST-RULE(WS-I)    TO STND-RULE
        MOVE WST-DR-ACCT(WS-I) TO STND-DR-ACCT
        MOVE WST-CR-ACCT(WS-I) TO STND-CR-ACCT
        MOVE WST-MNY-AMT(WS-I) TO STND-AMOUNT
        MOVE WST-MEMO(WS-I)    TO STND-MEMO
        MOVE STND-SCHED-REC TO FD-NEW-STND-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-STND-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-NEW-STND-REC
        IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
    END-PERFORM
    CLOSE NEW-STND-FILE
    IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF

    IF WS-USE-MF-V3 = 1
        MOVE WS-NEW-RPT-PATH TO WS-OUT-NAME
        PERFORM BEGIN-OUTPUT
        OPEN OUTPUT NEW-RPT-FILE
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PARAGRAPH
        END-IF
        IF WS-RPT-FILE-PRESENT = 1
            MOVE WS-RPT-K TO WS-RPT-K-DISP
            MOVE SPACES TO FD-NEW-RPT-REC
            STRING "REPEAT-HOLD|" WS-RPT-K-DISP DELIMITED BY SIZE INTO FD-NEW-RPT-REC
            MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-RPT-REC TRAILING)) TO WS-OUT-LEN
            PERFORM NOTE-RECORD
            WRITE FD-NEW-RPT-REC
            IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
        END-IF
        CLOSE NEW-RPT-FILE
        IF WS-ABORT-FLAG = 1 EXIT PARAGRAPH END-IF

        MOVE WS-NEW-GRP-PATH TO WS-OUT-NAME
        PERFORM BEGIN-OUTPUT
        OPEN OUTPUT NEW-GRP-FILE
        IF WS-FSTAT NOT = "00"
            MOVE 1 TO WS-ABORT-FLAG
            EXIT PARAGRAPH
        END-IF
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-GRP-CNT
            MOVE 0 TO WS-GRP-KEEP
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-PEND-CNT
                IF WP-ID(WS-J) = WGH-ID(WS-I)
                    MOVE 1 TO WS-GRP-KEEP
                    EXIT PERFORM
                END-IF
            END-PERFORM
            IF WS-GRP-KEEP = 1
                COMPUTE WS-GRP-CENTS-15 ROUNDED MODE IS NEAREST-EVEN =
                    WGH-MNY-EA(WS-I) * 100
                    ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                END-COMPUTE
                MOVE WGH-CNT(WS-I) TO WS-RPT-CNT-4
                MOVE WGH-K(WS-I)   TO WS-RPT-K-DISP
                MOVE SPACES TO FD-NEW-GRP-REC
                STRING "GRP-HDR|" WGH-ID(WS-I) "|" WGH-AGENT(WS-I) "|"
                       WGH-DR(WS-I) "|" WGH-CR(WS-I) "|" WS-GRP-CENTS-15 "|"
                       WS-RPT-CNT-4 "|" WS-RPT-K-DISP "|" WGH-DIGEST(WS-I)
                    DELIMITED BY SIZE INTO FD-NEW-GRP-REC
                END-STRING
                MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-GRP-REC TRAILING)) TO WS-OUT-LEN
                PERFORM NOTE-RECORD
                WRITE FD-NEW-GRP-REC
                IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
                PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > WS-GM-CNT
                    IF WGM-GRP-ID(WS-GRP-M) = WGH-ID(WS-I)
                        MOVE WGM-SEQ(WS-GRP-M) TO WS-RPT-SEQ-4
                        COMPUTE WS-GRP-CENTS-15 ROUNDED MODE IS NEAREST-EVEN =
                            WGM-MNY-AMT(WS-GRP-M) * 100
                            ON SIZE ERROR MOVE 1 TO WS-ABORT-FLAG
                        END-COMPUTE
                        MOVE SPACES TO FD-NEW-GRP-REC
                        STRING "GRP-MEM|" WGM-GRP-ID(WS-GRP-M) "|" WS-RPT-SEQ-4 "|"
                               WGM-REC-NO(WS-GRP-M) "|" WGM-TXN-REF(WS-GRP-M) "|"
                               WS-GRP-CENTS-15 "|" WGM-FEE-CODE(WS-GRP-M) "|"
                               FUNCTION TRIM(WGM-MEMO(WS-GRP-M) TRAILING)
                            DELIMITED BY SIZE INTO FD-NEW-GRP-REC
                        END-STRING
                        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-NEW-GRP-REC TRAILING)) TO WS-OUT-LEN
                        PERFORM NOTE-RECORD
                        WRITE FD-NEW-GRP-REC
                        IF WS-FSTAT NOT = "00" MOVE 1 TO WS-ABORT-FLAG END-IF
                    END-IF
                END-PERFORM
            END-IF
        END-PERFORM
        CLOSE NEW-GRP-FILE
    END-IF
    .

WRITE-GENERATION-MANIFEST.
    *> Hash all remaining authoritative artifacts for canonical manifest binding
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-HOLD-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-HOLD-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-HOLD WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-PEND-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-PEND-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-PEND WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-REJ-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-REJ-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-REJ WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-HTLC-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-HTLC-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-HTLC WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-MERK-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-MERK-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-MERK WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-PQSNAP-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-PQSNAP-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-PQ WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-REPLAY-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-REPLAY-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-RPL WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-SUM-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-SUM-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-SUM WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-RATES-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-RATES-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-RATES WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-FEES-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-FEES-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-FEES WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-NEW-STND-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-STND-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-STND WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    IF WS-USE-MF-V3 = 1
        MOVE SPACES TO WS-SHA-DATA
        MOVE WS-NEW-RPT-PATH TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-RPT-PATH)) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-RPT WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

        MOVE SPACES TO WS-SHA-DATA
        MOVE WS-NEW-GRP-PATH TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-GRP-PATH)) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-GRP WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF
    END-IF
    IF WS-USE-MF-V4 = 1
        MOVE SPACES TO WS-SHA-DATA
        MOVE WS-NEW-INBOX-PATH TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-NEW-INBOX-PATH)) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-H-INBOX WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF
    END-IF

    *> Compute canonical manifest seal (v2: 1017 B; v3: 1147 B; v4: 1212 B)
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    IF WS-USE-MF-V4 = 1
        STRING "MF-V4|LEDGERBOL-SYNTHETIC-V3|" WS-NEXT-GEN-STR "|" WS-BUS-DATE "|"
               WS-PREV-CHAIN-HASH "|" WS-NEW-MAST-HASH "|" WS-NEW-JRN-HASH "|"
               WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
               WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
               WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
               WS-MF-H-RPT "|" WS-MF-H-GRP "|" WS-MF-H-INBOX "|"
               WS-NEW-CHAIN-HASH
            DELIMITED BY SIZE INTO WS-SHA-DATA
        END-STRING
        MOVE 1212 TO WS-SHA-LEN
    ELSE
        IF WS-USE-MF-V3 = 1
            STRING "MF-V3|LEDGERBOL-SYNTHETIC-V3|" WS-NEXT-GEN-STR "|" WS-BUS-DATE "|"
                   WS-PREV-CHAIN-HASH "|" WS-NEW-MAST-HASH "|" WS-NEW-JRN-HASH "|"
                   WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                   WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                   WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                   WS-MF-H-RPT "|" WS-MF-H-GRP "|"
                   WS-NEW-CHAIN-HASH
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE 1147 TO WS-SHA-LEN
        ELSE
            STRING "MF-V2|LEDGERBOL-SYNTHETIC-V3|" WS-NEXT-GEN-STR "|" WS-BUS-DATE "|"
                   WS-PREV-CHAIN-HASH "|" WS-NEW-MAST-HASH "|" WS-NEW-JRN-HASH "|"
                   WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                   WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                   WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                   WS-NEW-CHAIN-HASH
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE 1017 TO WS-SHA-LEN
        END-IF
    END-IF
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-SEAL WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 MOVE 1 TO WS-ABORT-FLAG EXIT PARAGRAPH END-IF

    MOVE WS-NEW-MANIF-PATH TO WS-OUT-NAME
    PERFORM BEGIN-OUTPUT
    OPEN OUTPUT MANIFEST-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
        EXIT PARAGRAPH
    END-IF
    IF WS-USE-MF-V4 = 1
        MOVE "MF-VER|4" TO FD-MANIF-REC
    ELSE
        IF WS-USE-MF-V3 = 1
            MOVE "MF-VER|3" TO FD-MANIF-REC
        ELSE
            MOVE "MF-VER|2" TO FD-MANIF-REC
        END-IF
    END-IF
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" TO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-GEN|" WS-NEXT-GEN-STR DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-DATE|" WS-BUS-DATE DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-PARENT|" WS-PREV-CHAIN-HASH DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|MASTER|" WS-NEW-MAST-HASH DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|JOURNAL|" WS-NEW-JRN-HASH DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|HOLDS|" WS-MF-H-HOLD DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|PENDING|" WS-MF-H-PEND DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|REJECTS|" WS-MF-H-REJ DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|HTLC|" WS-MF-H-HTLC DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|MERKLE|" WS-MF-H-MERK DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|PQKEYS|" WS-MF-H-PQ DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|REPLAY|" WS-MF-H-RPL DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|SUMMARY|" WS-MF-H-SUM DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|RATES|" WS-MF-H-RATES DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|FEES|" WS-MF-H-FEES DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SHA|STANDING|" WS-MF-H-STND DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    IF WS-USE-MF-V3 = 1
        MOVE SPACES TO FD-MANIF-REC
        STRING "MF-SHA|REPEAT|" WS-MF-H-RPT DELIMITED BY SIZE INTO FD-MANIF-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-MANIF-REC
        MOVE SPACES TO FD-MANIF-REC
        STRING "MF-SHA|GROUPS|" WS-MF-H-GRP DELIMITED BY SIZE INTO FD-MANIF-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-MANIF-REC
    END-IF
    IF WS-USE-MF-V4 = 1
        MOVE SPACES TO FD-MANIF-REC
        STRING "MF-SHA|INBOX|" WS-MF-H-INBOX DELIMITED BY SIZE INTO FD-MANIF-REC
        MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
        PERFORM NOTE-RECORD
        WRITE FD-MANIF-REC
    END-IF
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-CHAIN|" WS-NEW-CHAIN-HASH DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    MOVE SPACES TO FD-MANIF-REC
    STRING "MF-SEAL|" WS-MF-SEAL DELIMITED BY SIZE INTO FD-MANIF-REC
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-OUT-LEN
    PERFORM NOTE-RECORD
    WRITE FD-MANIF-REC
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-ABORT-FLAG
    END-IF
    CLOSE MANIFEST-FILE
    .

TS-TO-CENTISEC.
    COMPUTE WS-T-CS-B = FUNCTION NUMVAL(WS-T-TMP(9:2)) * 360000
                      + FUNCTION NUMVAL(WS-T-TMP(11:2)) * 6000
                      + FUNCTION NUMVAL(WS-T-TMP(13:2)) * 100
                      + FUNCTION NUMVAL(WS-T-TMP(15:2))
    .

WRITE-PHASE-METRICS.
    MOVE WS-T-START TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    MOVE WS-T-CS-B TO WS-T-CS-A

    MOVE WS-T-LOAD TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    IF WS-T-CS-B < WS-T-CS-A ADD 8640000 TO WS-T-CS-B END-IF
    COMPUTE WS-MS-LOAD = (WS-T-CS-B - WS-T-CS-A) * 10
    MOVE WS-T-CS-B TO WS-T-CS-A

    MOVE WS-T-INGEST TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    IF WS-T-CS-B < WS-T-CS-A ADD 8640000 TO WS-T-CS-B END-IF
    COMPUTE WS-MS-INGEST = (WS-T-CS-B - WS-T-CS-A) * 10
    MOVE WS-T-CS-B TO WS-T-CS-A

    MOVE WS-T-POST TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    IF WS-T-CS-B < WS-T-CS-A ADD 8640000 TO WS-T-CS-B END-IF
    COMPUTE WS-MS-POST = (WS-T-CS-B - WS-T-CS-A) * 10
    MOVE WS-T-CS-B TO WS-T-CS-A

    MOVE WS-T-SORT TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    IF WS-T-CS-B < WS-T-CS-A ADD 8640000 TO WS-T-CS-B END-IF
    COMPUTE WS-MS-SORT = (WS-T-CS-B - WS-T-CS-A) * 10
    MOVE WS-T-CS-B TO WS-T-CS-A

    MOVE WS-T-INV TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    IF WS-T-CS-B < WS-T-CS-A ADD 8640000 TO WS-T-CS-B END-IF
    COMPUTE WS-MS-INV = (WS-T-CS-B - WS-T-CS-A) * 10
    MOVE WS-T-CS-B TO WS-T-CS-A

    MOVE WS-T-COMMIT TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    IF WS-T-CS-B < WS-T-CS-A ADD 8640000 TO WS-T-CS-B END-IF
    COMPUTE WS-MS-COMMIT = (WS-T-CS-B - WS-T-CS-A) * 10

    MOVE WS-T-START TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    MOVE WS-T-CS-B TO WS-T-CS-A
    MOVE WS-T-END TO WS-T-TMP
    PERFORM TS-TO-CENTISEC
    IF WS-T-CS-B < WS-T-CS-A ADD 8640000 TO WS-T-CS-B END-IF
    COMPUTE WS-MS-TOTAL = (WS-T-CS-B - WS-T-CS-A) * 10

    MOVE WS-ACCT-CNT  TO WS-MET-ACCTS-D
    MOVE WS-AGENT-CNT TO WS-MET-AGTS-D
    OPEN OUTPUT METRICS-FILE
    IF WS-FSTAT = "00"
        MOVE SPACES TO FD-METRIC-REC
        STRING "MET-V1|GEN=" WS-NEXT-GEN-STR "|DATE=" WS-BUS-DATE
               "|ACCTS=" WS-MET-ACCTS-D "|AGENTS=" WS-MET-AGTS-D
               "|READ=" WS-RECS-READ "|POST=" WS-RECS-POSTED
               "|HELD=" WS-RECS-HELD "|REJ=" WS-RECS-REJECTED
               "|SKIP=" WS-RECS-SKIPPED "|LEGS=" WS-JRN-SEQ
            DELIMITED BY SIZE INTO FD-METRIC-REC
        END-STRING
        WRITE FD-METRIC-REC
        MOVE SPACES TO FD-METRIC-REC
        STRING "MET-MS|LOAD=" WS-MS-LOAD "|INGEST=" WS-MS-INGEST
               "|POST=" WS-MS-POST "|SORT=" WS-MS-SORT
               "|INV=" WS-MS-INV "|COMMIT=" WS-MS-COMMIT
               "|TOTAL=" WS-MS-TOTAL
            DELIMITED BY SIZE INTO FD-METRIC-REC
        END-STRING
        WRITE FD-METRIC-REC
        MOVE SPACES TO FD-METRIC-REC
        STRING "MET-PEAK-KB|LOAD=" FUNCTION TRIM(WS-HWM-LOAD)
               "|INGEST=" FUNCTION TRIM(WS-HWM-INGEST)
               "|POST=" FUNCTION TRIM(WS-HWM-POST) "|SORT=" FUNCTION TRIM(WS-HWM-SORT)
               "|INV=" FUNCTION TRIM(WS-HWM-INV) "|COMMIT=" FUNCTION TRIM(WS-HWM-COMMIT)
            DELIMITED BY SIZE INTO FD-METRIC-REC
        END-STRING
        WRITE FD-METRIC-REC
        CLOSE METRICS-FILE
    END-IF
    .
