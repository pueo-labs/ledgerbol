>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-VERIFY.
*> Independent genesis-to-tip chain and invariant replay verifier.
*> Replays master.g0000 through master.gNNNN, verifying at every generation:
*>   1. Transaction balance (sum of journal.gNNNN legs = 0.00)
*>   2. Per-account roll-forward (master.g<k-1> + journal.g<k> = master.g<k>)
*>   3. Trial balance (sum of master.g<k> balances = 0.00)
*>   4. Escrow conservation (-GL(29000000) = sum of open holds in holds.g<k>)
*>   5. Pure-COBOL SHA-256 chain continuity from g0000 to master/control.dat
*> Options:
*>   --write-checkpoint <file>  write the newest generation and the history hash
*>   --checkpoint <file>        the ledger must contain such a checkpoint
*>   --write-history <file>     what a witness needs to check a new checkpoint
*>   --witness-policy <file> --witness-dir <dir>
*>                              k of n witnesses must have signed this history
*>   --verdict <file>           keep and resume from this verifier's own verdict

ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS WITNESS-NAME IS "A" THRU "Z" "a" THRU "z" "0" THRU "9" "-" "_".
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
    SELECT HOLD-FILE ASSIGN TO WS-HOLD-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO WS-SUM-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MERK-FILE ASSIGN TO WS-MERK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MANIF-FILE ASSIGN TO WS-MANIF-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT RATE-FILE ASSIGN TO WS-RATE-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT FEE-FILE ASSIGN TO WS-FEE-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT STND-FILE ASSIGN TO WS-STND-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT HTLC-FILE ASSIGN TO WS-HTLC-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT CHK-FILE ASSIGN TO WS-CHK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT HIST-FILE ASSIGN TO WS-HIST-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT WPOL-FILE ASSIGN TO WS-WPOL-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT VRD-FILE ASSIGN TO WS-VRD-PATH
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

FD  HOLD-FILE.
01  FD-HOLD-REC               PIC X(128).

FD  SUM-FILE.
COPY "summary-rec.cpy".

FD  MERK-FILE.
01  FD-MERK-REC               PIC X(160).

FD  MANIF-FILE.
01  FD-MANIF-REC              PIC X(160).

FD  RATE-FILE.
01  FD-RATE-REC               PIC X(64).

FD  FEE-FILE.
01  FD-FEE-REC                PIC X(96).

FD  STND-FILE.
01  FD-STND-REC               PIC X(128).

FD  HTLC-FILE.
01  FD-HTLC-REC               PIC X(80).

FD  CHK-FILE.
01  FD-CHK-REC                PIC X(200).

FD  HIST-FILE.
01  FD-HIST-REC               PIC X(200).

FD  WPOL-FILE.
01  FD-WPOL-REC               PIC X(200).

FD  VRD-FILE.
01  FD-VRD-REC                PIC X(320).

WORKING-STORAGE SECTION.
COPY "jrn-rec.cpy".
COPY "hold-rec.cpy".
COPY "sched-rec.cpy".

01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-FAILS                  PIC 9(4) VALUE 0.
01  WS-FAILED                 PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-TIP-GEN                PIC 9(4) VALUE 0.
01  WS-TIP-MAST-HASH          PIC X(64) VALUE SPACES.
01  WS-TIP-CHAIN-HASH         PIC X(64) VALUE SPACES.
01  WS-GEN                    PIC 9(4) VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-GENESIS-DATE           PIC 9(8) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.

01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-JRN-PATH               PIC X(64) VALUE SPACES.
01  WS-HOLD-PATH              PIC X(64) VALUE SPACES.
01  WS-SUM-PATH               PIC X(64) VALUE SPACES.
01  WS-MERK-PATH              PIC X(64) VALUE SPACES.
01  WS-MANIF-PATH             PIC X(64) VALUE SPACES.
01  WS-RATE-PATH              PIC X(64) VALUE SPACES.
01  WS-FEE-PATH               PIC X(64) VALUE SPACES.
01  WS-STND-PATH              PIC X(64) VALUE SPACES.
01  WS-HTLC-PATH              PIC X(64) VALUE SPACES.
01  WS-CHK-PATH               PIC X(256) VALUE SPACES.
01  WS-CHK-IN                 PIC X(256) VALUE SPACES.
01  WS-CHK-GEN                PIC 9(4) VALUE 0.
01  WS-CHK-HASH               PIC X(64) VALUE SPACES.
01  WS-CHK-MATCHED            PIC 9 VALUE 0.
01  WS-CHK-VER                PIC 9 VALUE 0.
01  WS-CHK-DATE               PIC 9(8) VALUE 0.
01  WS-CHK-HIST               PIC X(64) VALUE SPACES.
01  WS-CHK-OK                 PIC 9 VALUE 0.
01  WS-CHK-SAME               PIC 9 VALUE 0.
01  WS-CHK-QUIET              PIC 9 VALUE 0.
01  WS-CHK-LEN                PIC 9(4) COMP-5 VALUE 151.
01  WS-CHK-KEEP               PIC X(256) VALUE SPACES.
01  WS-CHK-OUT                PIC X(256) VALUE SPACES.

*> Issue #34: Incremental verifier verdict file (--verdict <file>)
01  WS-VERIFIER-VER           PIC X(8) VALUE "05.06.00".
01  WS-VRD-PATH               PIC X(256) VALUE SPACES.
01  WS-VRD-PRESENT            PIC 9 VALUE 0.
01  WS-VRD-OK                 PIC 9 VALUE 0.
01  WS-VRD-RESUMED            PIC 9 VALUE 0.
01  WS-VRD-VER-MISMATCH       PIC 9 VALUE 0.
01  WS-VRD-GEN                PIC 9(4) VALUE 0.
01  WS-VRD-DATE               PIC 9(8) VALUE 0.
01  WS-VRD-CHAIN              PIC X(64) VALUE SPACES.
01  WS-VRD-HIST               PIC X(64) VALUE SPACES.
01  WS-VRD-MAST               PIC X(64) VALUE SPACES.
01  WS-VRD-SEAL               PIC X(64) VALUE SPACES.
01  WS-VRD-FLAGS              PIC X(4) VALUE SPACES.
01  WS-VRD-NOMANIF            PIC 9(4) VALUE 0.
01  WS-VRD-VER                PIC X(8) VALUE SPACES.
01  WS-VRD-LINE1              PIC X(303) VALUE SPACES.
01  WS-VRD-LINE2              PIC X(73) VALUE SPACES.
01  WS-VRD-SEAL-FILE          PIC X(64) VALUE SPACES.
01  WS-VRD-SEAL-CALC          PIC X(64) VALUE SPACES.
01  WS-VRD-FILE-HASH          PIC X(64) VALUE SPACES.
01  WS-VRD-TXT-HASH           PIC X(64) VALUE SPACES.
01  WS-START-GEN              PIC 9(4) VALUE 1.
01  WS-MF-SEAL-OK             PIC 9 VALUE 0.

*> History hash after each generation, entry g + 1
01  WS-ZEROS                  PIC X(64) VALUE ALL "0".
01  WS-HIST                   PIC X(64) VALUE ALL "0".
01  WS-HIST-SEAL              PIC X(64) VALUE ALL "0".
01  WS-HIST-ERR               PIC 9 VALUE 0.
01  WS-HIST-PATH              PIC X(256) VALUE SPACES.
01  WS-HIST-OUT               PIC X(256) VALUE SPACES.
01  WS-H                      PIC 9(5) COMP-5 VALUE 0.
01  WS-HIST-TBL.
    05 WS-HIST-ITEM OCCURS 10000 TIMES.
       10 WHI-DATE            PIC 9(8).
       10 WHI-CHAIN           PIC X(64).
       10 WHI-SEAL            PIC X(64).
       10 WHI-HIST            PIC X(64).

01  WS-WPOL-PATH              PIC X(256) VALUE SPACES.
01  WS-WDIR                   PIC X(200) VALUE SPACES.
01  WS-WIT-K                  PIC 9(2) VALUE 0.
01  WS-WIT-N                  PIC 9(2) VALUE 0.
01  WS-WIT-LAG                PIC 9(4) VALUE 0.
01  WS-WIT-LEDGER             PIC X(24) VALUE SPACES.
01  WS-WIT-CNT                PIC 9(2) VALUE 0.
01  WS-WIT-GOOD               PIC 9(2) VALUE 0.
01  WS-WIT-TBL.
    05 WS-WIT-ITEM OCCURS 16 TIMES.
       10 WWT-ID              PIC X(12).
       10 WWT-HEIGHT          PIC 9(2).
       10 WWT-VALUE           PIC X(64).
01  WS-WIT-LINE               PIC 9(4) VALUE 0.
01  WS-WIT-PURPOSE            PIC X(16) VALUE "WITNESS-COSIGN".
01  WS-WIT-SIG                PIC X(256) VALUE SPACES.
01  WS-WIT-EXPIRY             PIC 9(8) VALUE 0.
01  WS-WIT-STAT               PIC 9 VALUE 0.
01  WS-WIT-BEHIND             PIC 9(4) VALUE 0.
01  WS-HEX-MODE               PIC X(1) VALUE "D".
01  WS-HEX-BYTES              PIC X(4096) VALUE SPACES.
01  WS-HEX-LEN                PIC 9(4) COMP-5 VALUE 32.
01  WS-HEX-TEXT               PIC X(8192) VALUE SPACES.
01  WS-HEX-ERR                PIC 9 VALUE 0.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-VAL                PIC X(256) VALUE SPACES.
01  WS-ARG-UP                 PIC X(256) VALUE SPACES.
01  WS-ARG-OLD                PIC X(256) VALUE SPACES.
01  WS-LONG-ARG               PIC X(4096) VALUE SPACES.
01  WS-EXPECT-CHK             PIC X(1) VALUE "N".
01  WS-MF-PATH                PIC X(64) VALUE SPACES.
01  WS-MF-ACT-HASH            PIC X(64) VALUE SPACES.
01  WS-MF-H-MAST              PIC X(64) VALUE SPACES.
01  WS-MF-H-JRN               PIC X(64) VALUE SPACES.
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
01  WS-MF-PARENT              PIC X(64) VALUE SPACES.
01  WS-DECISIONS-OPT          PIC 9 VALUE 0.
01  WS-DEC-OK                 PIC 9 VALUE 0.
01  WS-DEC-REASON             PIC X(96) VALUE SPACES.
01  WS-MF-CHAIN               PIC X(64) VALUE SPACES.
01  WS-MF-SEAL-FILE           PIC X(64) VALUE SPACES.
01  WS-MF-SEAL-CALC           PIC X(64) VALUE SPACES.
01  WS-MF-VER-OK              PIC 9 VALUE 0.
01  WS-MF-VER                 PIC 9 VALUE 0.
01  WS-MF-V2-SEEN             PIC 9 VALUE 0.
01  WS-MF-LEDGER-OK           PIC 9 VALUE 0.
01  WS-MF-GEN-FILE            PIC X(4) VALUE SPACES.
01  WS-MF-DATE-FILE           PIC X(8) VALUE SPACES.
01  WS-MF-LINES               PIC 9(3) COMP-5 VALUE 0.
01  WS-MF-BYTES               PIC 9(6) COMP-5 VALUE 0.
01  WS-CTRL-KEEP              PIC X(160) VALUE SPACES.
01  WS-CTRL-BAD               PIC 9 VALUE 0.
01  WS-SNAP-DIR               PIC X(192) VALUE ".".
01  WS-SNAP-STATE             PIC X(24) VALUE SPACES.
01  WS-SNAP-REASON            PIC X(32) VALUE SPACES.
01  WS-SNAP-SEAL              PIC X(64) VALUE SPACES.

01  WS-MST-OP                 PIC X(1) VALUE "B".
01  WS-MST-V2-SEEN            PIC 9 VALUE 0.
01  WS-MERK-SEEN              PIC 9 VALUE 0.
01  WS-MANIF-SEEN             PIC 9 VALUE 0.
01  WS-NO-MANIF-GEN           PIC 9(4) VALUE 0.
01  WS-MST-TGT                PIC 9(4) COMP-5 VALUE 1.
01  WS-MST-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-MST-LEAVES.
    05 WS-MST-LEAF OCCURS 256 TIMES.
       10 WML-ACCT-ID         PIC 9(8).
       10 WML-AGENT-ID        PIC X(12).
       10 WML-STATUS          PIC X(1).
       10 WML-MNY-BAL         PIC S9(13)V99 COMP-3.
01  WS-MST-DEPTH              PIC 9(2) COMP-5 VALUE 0.
01  WS-MST-ROOT               PIC X(64) VALUE SPACES.
01  WS-MST-MNY-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MST-PROOF-DUMMY.
    05 WS-MST-P-STEP OCCURS 8 TIMES.
       10 WMP-DIR             PIC X(1).
       10 WMP-HASH            PIC X(64).
       10 WMP-MNY-SUM         PIC S9(13)V99 COMP-3.
01  WS-MST-STAT               PIC 9 VALUE 0.

01  WS-SHA-MODE               PIC X(1) VALUE "F".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-MAST-HASH              PIC X(64) VALUE SPACES.
01  WS-JRN-HASH               PIC X(64) VALUE SPACES.
01  WS-CHAIN-HASH             PIC X(64) VALUE SPACES.
01  WS-PREV-CHAIN             PIC X(64) VALUE SPACES.
01  WS-SHA-ERR                PIC 9 VALUE 0.

01  WS-ACCT-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-ACCT-TBL.
    05 WS-ACCT-ITEM OCCURS 256 TIMES.
       10 VA-ACCT-ID          PIC 9(8).
       10 VA-MNY-EXP-BAL      PIC S9(13)V99 COMP-3.
       10 VA-MNY-OPEN-BAL     PIC S9(13)V99 COMP-3.
       10 VA-MNY-PRE-STND     PIC S9(13)V99 COMP-3.
       10 VA-MNY-PRE-INT      PIC S9(13)V99 COMP-3.
       10 VA-CLASS            PIC 9(1).
       10 VA-TIER             PIC X(4).
       10 VA-STATUS           PIC X(1).
       10 VA-MNY-CREDIT-LIMIT PIC S9(13)V99 COMP-3.

*> Issue #29: Sealed-schedule verification tables and working fields
01  WS-SCH-ACCT-BAD           PIC 9 VALUE 0.
01  WS-SCH-SYNTAX-BAD         PIC 9 VALUE 0.
01  WS-RATE-CNT               PIC 9(3) COMP-5 VALUE 0.
01  WS-RATE-TBL.
    05 WS-RATE-ITEM OCCURS 32 TIMES.
       10 WR-TIER             PIC X(4).
       10 WR-BAL-SIDE         PIC X(1).
       10 WR-ANNUAL           PIC 9V9(6) COMP-3.
       10 WR-OFFSET-ACCT      PIC 9(8).
01  WS-FSCHED-CNT             PIC 9(3) COMP-5 VALUE 0.
01  WS-FSCHED-TBL.
    05 WS-FSCHED-ITEM OCCURS 16 TIMES.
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
01  WS-HTLC-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-HTLC-TBL.
    05 WS-HTLC-ITEM OCCURS 256 TIMES.
       10 WHT-ID              PIC X(12).

01  WS-STND-EXP-CNT           PIC 9(4) COMP-5 VALUE 0.
01  WS-STND-ACT-CNT           PIC 9(4) COMP-5 VALUE 0.
01  WS-STND-BAD               PIC 9 VALUE 0.
01  WS-STND-EXP-TBL.
    05 WS-STND-EXP-ITEM OCCURS 128 TIMES.
       10 WSE-REF             PIC X(12).
       10 WSE-ACCT            PIC 9(8).
       10 WSE-COUNTER         PIC 9(8).
       10 WSE-SIGN            PIC X(1).
       10 WSE-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WSE-USED            PIC 9.
01  WS-STND-ACT-TBL.
    05 WS-STND-ACT-ITEM OCCURS 128 TIMES.
       10 WSA-REF             PIC X(12).
       10 WSA-ACCT            PIC 9(8).
       10 WSA-COUNTER         PIC 9(8).
       10 WSA-SIGN            PIC X(1).
       10 WSA-MNY-AMT         PIC S9(13)V99 COMP-3.

01  WS-INT-EXP-CNT            PIC 9(4) COMP-5 VALUE 0.
01  WS-INT-ACT-CNT            PIC 9(4) COMP-5 VALUE 0.
01  WS-INT-BAD                PIC 9 VALUE 0.
01  WS-INT-EXP-TBL.
    05 WS-INT-EXP-ITEM OCCURS 512 TIMES.
       10 WIE-ACCT            PIC 9(8).
       10 WIE-COUNTER         PIC 9(8).
       10 WIE-SIGN            PIC X(1).
       10 WIE-MNY-AMT         PIC S9(13)V99 COMP-3.
       10 WIE-USED            PIC 9.
01  WS-INT-ACT-TBL.
    05 WS-INT-ACT-ITEM OCCURS 512 TIMES.
       10 WIA-ACCT            PIC 9(8).
       10 WIA-COUNTER         PIC 9(8).
       10 WIA-SIGN            PIC X(1).
       10 WIA-MNY-AMT         PIC S9(13)V99 COMP-3.

01  WS-FCHK-BAD               PIC 9 VALUE 0.
01  WS-LAST-TXN-VALID         PIC 9 VALUE 0.
01  WS-LAST-TXN-ACCT          PIC 9(8) VALUE 0.
01  WS-LAST-TXN-SEQ           PIC 9(6) VALUE 0.
01  WS-LAST-TXN-CODE          PIC X(3) VALUE SPACES.
01  WS-LAST-TXN-REF           PIC X(12) VALUE SPACES.
01  WS-LAST-TXN-AGENT         PIC X(12) VALUE SPACES.
01  WS-LAST-TXN-MNY-AMT       PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-FCR-EXP-CNT            PIC 9(9) COMP-5 VALUE 0.
01  WS-FCR-ACT-CNT            PIC 9(9) COMP-5 VALUE 0.
01  WS-FACC-EXP-TBL.
    05 WS-FACC-EXP            PIC 9(18) COMP-5 OCCURS 16 TIMES VALUE 0.
01  WS-FACC-ACT-TBL.
    05 WS-FACC-ACT            PIC 9(18) COMP-5 OCCURS 16 TIMES VALUE 0.
01  WS-FLEG-STR               PIC X(80) VALUE SPACES.
01  WS-FLEG-HASH              PIC X(64) VALUE SPACES.
01  WS-FLEG-SEQ               PIC 9(6) VALUE 0.
01  WS-FLEG-ACCT              PIC 9(8) VALUE 0.
01  WS-FLEG-CNTR              PIC 9(8) VALUE 0.
01  WS-FLEG-REF               PIC X(12) VALUE SPACES.
01  WS-FLEG-AGENT             PIC X(12) VALUE SPACES.
01  WS-FLEG-VAL-D             PIC 9(13)V99 VALUE 0.
01  WS-FACC-LIMB              PIC 9(9) COMP-5 VALUE 0.
01  WS-FACC-POS               PIC 9(4) COMP-5 VALUE 0.
01  WS-HEX-CH                 PIC X(1) VALUE SPACE.
01  WS-HEX-DIG                PIC 9(4) COMP-5 VALUE 0.
01  WS-ACC-SIDE               PIC X(1) VALUE "E".
01  WS-MNY-TOP                PIC S9(13)V99 COMP-3 VALUE 9999999999999.99.
01  WS-MNY-PROJ-BAL           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-FEE-CALC           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-INT-OUT            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ABS-INT            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-INT-DAYS               PIC 9(3) COMP-3 VALUE 1.
01  WS-MATH-ERR               PIC 9 VALUE 0.
01  WS-FSCHED-IDX             PIC 9(3) COMP-5 VALUE 0.
01  WS-DR-IDX                 PIC 9(4) COMP-5 VALUE 0.
01  WS-CR-IDX                 PIC 9(4) COMP-5 VALUE 0.
01  WS-OFF-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-SPLIT-CNT              PIC 9(2) COMP-5 VALUE 0.
01  WS-SPLIT-TBL.
    05 WS-SPLIT-ITEM OCCURS 16 TIMES.
       10 WS-SP-ACCT          PIC 9(8).
       10 WS-SP-WT            PIC 9(9) COMP-3.
       10 WS-SP-MNY-SHARE     PIC S9(13)V99 COMP-3.
01  WS-CFG-OK                 PIC 9 VALUE 0.
01  WS-CFG-WEIGHT             PIC 9(6) COMP-5 VALUE 0.
01  WS-SCH-K                  PIC 9(4) COMP-5 VALUE 0.
01  WS-SCH-M                  PIC 9(4) COMP-5 VALUE 0.
01  WS-SCH-C                  PIC 9(4) COMP-5 VALUE 0.
01  WS-MATCHED                PIC 9 VALUE 0.
01  WS-IS-HTLC                PIC 9 VALUE 0.
01  WS-FIND-ACCT              PIC 9(8) VALUE 0.
01  WS-CLIM-NIB               PIC 9(4) COMP-5 VALUE 0.

01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-J                      PIC 9(4) COMP-5 VALUE 0.
01  WS-INS-POS                PIC 9(4) COMP-5 VALUE 0.
01  WS-SHFT                   PIC 9(4) COMP-5 VALUE 0.
01  WS-FIND-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-MNY-TRIAL-BAL          PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TXN-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-JRN-ROWS               PIC 9(9) COMP-5 VALUE 0.
01  WS-OPEN-HOLDS             PIC 9(9) COMP-5 VALUE 0.
01  WS-TIP-ACCTS              PIC 9(6) VALUE 0.
01  WS-TIP-HOLDS              PIC 9(6) VALUE 0.
01  WS-MNY-LEG                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESCR-GL            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESCR-REG           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-GEN-OK                 PIC 9 VALUE 1.
01  WS-PREV-DATE              PIC 9(8) VALUE 0.
01  WS-PREV-ACCT              PIC X(8) VALUE SPACES.
01  WS-PREV-KEY               PIC X(14) VALUE SPACES.
*> The bytes a file must have, and whether it has them
01  WS-TXT                    PIC X(4096) VALUE SPACES.
01  WS-TXT-PTR                PIC 9(6) COMP-5 VALUE 1.
01  WS-TXT-HASH               PIC X(64) VALUE SPACES.
01  WS-TXT-SAME               PIC 9 VALUE 0.
01  WS-BLK-OP                 PIC X(1) VALUE "O".
01  WS-BLK-PATH               PIC X(512) VALUE SPACES.
01  WS-BLK-BUF                PIC X(4096) VALUE SPACES.
01  WS-BLK-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-BLK-ERR                PIC 9 VALUE 0.
01  WS-FILE-BYTES             PIC 9(9) COMP-5 VALUE 0.
01  WS-MAST-RECS              PIC 9(9) COMP-5 VALUE 0.
01  WS-FILE-ODD               PIC 9(9) COMP-5 VALUE 0.
01  WS-FILE-LAST              PIC X(1) VALUE SPACE.
01  WS-NIBBLE                 PIC 9(4) COMP-5 VALUE 0.
01  WS-MERK-DEPTH-D           PIC 9(2) VALUE 0.
01  WS-MERK-COUNT-D           PIC 9(4) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    PERFORM PARSE-VERIFY-ARGS
    IF WS-CHK-IN NOT = SPACES
        MOVE WS-CHK-IN TO WS-CHK-PATH
        PERFORM LOAD-EXTERNAL-CHECKPOINT
        IF WS-CHK-OK = 0
            MOVE 1 TO RETURN-CODE
            STOP RUN
        END-IF
    END-IF
    IF WS-WPOL-PATH NOT = SPACES
        PERFORM LOAD-WITNESS-POLICY
    END-IF
    IF WS-VRD-PATH NOT = SPACES
        PERFORM LOAD-VERDICT
    END-IF

    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot open master/control.dat"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    *> 160 characters and a line feed. A line READ does not show a carriage return.
    MOVE "master/control.dat" TO WS-BLK-PATH
    PERFORM SCAN-FILE
    IF WS-BLK-ERR NOT = 0 OR WS-FILE-BYTES NOT = 161 OR WS-FILE-ODD > 0 OR WS-FILE-LAST NOT = X"0A"
        MOVE 1 TO WS-CTRL-BAD
    END-IF
    READ CTRL-FILE
        AT END
            DISPLAY "VERIFY FAIL: Empty master/control.dat"
            CLOSE CTRL-FILE
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-READ
    MOVE CTRL-REC TO WS-CTRL-KEEP
    IF WS-FSTAT NOT = "00"
        OR CTRL-GEN-NUM IS NOT NUMERIC OR CTRL-BUS-DATE IS NOT NUMERIC
        OR CTRL-ACCT-COUNT IS NOT NUMERIC OR CTRL-HOLD-COUNT IS NOT NUMERIC
        OR CTRL-PEND-COUNT IS NOT NUMERIC OR CTRL-STATUS NOT = "OK"
        MOVE 1 TO WS-CTRL-BAD
    ELSE
        READ CTRL-FILE
            AT END CONTINUE
            NOT AT END MOVE 1 TO WS-CTRL-BAD
        END-READ
    END-IF
    CLOSE CTRL-FILE
    IF WS-CTRL-BAD = 1
        DISPLAY "VERIFY FAIL: Malformed master/control.dat"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE WS-CTRL-KEEP TO CTRL-REC

    MOVE CTRL-GEN-NUM     TO WS-TIP-GEN
    MOVE CTRL-MASTER-HASH TO WS-TIP-MAST-HASH
    MOVE CTRL-ACCT-COUNT TO WS-TIP-ACCTS
    MOVE CTRL-HOLD-COUNT TO WS-TIP-HOLDS
    MOVE CTRL-CHAIN-HASH  TO WS-TIP-CHAIN-HASH

    IF WS-CHK-IN NOT = SPACES AND WS-TIP-GEN < WS-CHK-GEN
        DISPLAY "VERIFY FAIL: Rollback detected! Tip g" WS-TIP-GEN
                " is behind external checkpoint g" WS-CHK-GEN
        PERFORM COUNT-FAILURE
    END-IF
    IF WS-VRD-PRESENT = 1 AND WS-TIP-GEN < WS-VRD-GEN
        DISPLAY "VERIFY FAIL: Rollback detected! Tip g" WS-TIP-GEN
                " is behind verdict g" WS-VRD-GEN
        PERFORM COUNT-FAILURE
    END-IF

    MOVE 0 TO WS-VRD-RESUMED
    IF WS-VRD-PRESENT = 1 AND WS-VRD-OK = 1 AND WS-VRD-VER-MISMATCH = 0
        AND WS-FAILED = 0 AND WS-HIST-OUT = SPACES AND WS-WPOL-PATH = SPACES
        AND WS-DECISIONS-OPT = 0
        AND (WS-CHK-IN = SPACES OR WS-CHK-GEN >= WS-VRD-GEN)
        MOVE 1 TO WS-VRD-RESUMED
    END-IF

    IF WS-VRD-RESUMED = 1
        DISPLAY "LEDGERBOL-VERIFY: Resuming from verdict g" WS-VRD-GEN " -> g" WS-TIP-GEN
        PERFORM RESUME-FROM-VERDICT
        IF WS-FAILED = 0 AND WS-CHK-IN NOT = SPACES AND WS-CHK-GEN = WS-VRD-GEN
            PERFORM COMPARE-CHECKPOINT
            IF WS-CHK-SAME = 1
                MOVE 1 TO WS-CHK-MATCHED
            ELSE
                DISPLAY "VERIFY FAIL: Fork/rewrite detected at checkpoint g" WS-CHK-GEN
                PERFORM COUNT-FAILURE
            END-IF
        END-IF
        IF WS-FAILED = 0 AND WS-VRD-GEN < WS-TIP-GEN
            COMPUTE WS-START-GEN = WS-VRD-GEN + 1
            PERFORM VARYING WS-GEN FROM WS-START-GEN BY 1 UNTIL WS-GEN > WS-TIP-GEN
                MOVE WS-ZEROS TO WS-HIST-SEAL
                PERFORM VERIFY-GENERATION
                PERFORM EXTEND-HISTORY
                IF WS-CHK-IN NOT = SPACES AND WS-GEN = WS-CHK-GEN
                    PERFORM COMPARE-CHECKPOINT
                    IF WS-CHK-SAME = 1
                        MOVE 1 TO WS-CHK-MATCHED
                    ELSE
                        DISPLAY "VERIFY FAIL: Fork/rewrite detected at checkpoint g" WS-CHK-GEN
                        PERFORM COUNT-FAILURE
                    END-IF
                END-IF
                IF WS-GEN = 9999 EXIT PERFORM END-IF
            END-PERFORM
        END-IF
    ELSE
        IF WS-VRD-PRESENT = 1 AND WS-VRD-OK = 1 AND WS-VRD-VER-MISMATCH = 0
            AND WS-CHK-IN NOT = SPACES AND WS-CHK-GEN < WS-VRD-GEN
            DISPLAY "VERIFY NOTE: external checkpoint g" WS-CHK-GEN
                    " is earlier than verdict g" WS-VRD-GEN "; replaying from genesis"
        END-IF
        DISPLAY "LEDGERBOL-VERIFY: Replaying genesis g0000 -> g" WS-TIP-GEN
        PERFORM VERIFY-GENESIS
        MOVE 0 TO WS-GEN WS-GEN-STR
        MOVE WS-GENESIS-DATE TO WS-BUS-DATE
        MOVE WS-ZEROS TO WS-HIST-SEAL
        PERFORM EXTEND-HISTORY
        IF WS-VRD-PRESENT = 1 AND WS-VRD-GEN = 0
            PERFORM CHECK-VERDICT-ANCHOR
        END-IF
        IF WS-CHK-IN NOT = SPACES AND WS-CHK-GEN = 0
            PERFORM COMPARE-CHECKPOINT
            IF WS-CHK-SAME = 1
                MOVE 1 TO WS-CHK-MATCHED
            ELSE
                DISPLAY "VERIFY FAIL: Genesis chain seal mismatches external checkpoint"
                PERFORM COUNT-FAILURE
            END-IF
        END-IF

        PERFORM VARYING WS-GEN FROM 1 BY 1 UNTIL WS-GEN > WS-TIP-GEN
            MOVE WS-ZEROS TO WS-HIST-SEAL
            PERFORM VERIFY-GENERATION
            PERFORM EXTEND-HISTORY
            IF WS-VRD-PRESENT = 1 AND WS-GEN = WS-VRD-GEN
                PERFORM CHECK-VERDICT-ANCHOR
            END-IF
            IF WS-CHK-IN NOT = SPACES AND WS-GEN = WS-CHK-GEN
                PERFORM COMPARE-CHECKPOINT
                IF WS-CHK-SAME = 1
                    MOVE 1 TO WS-CHK-MATCHED
                ELSE
                    DISPLAY "VERIFY FAIL: Fork/rewrite detected at checkpoint g" WS-CHK-GEN
                    PERFORM COUNT-FAILURE
                END-IF
            END-IF
            *> The newest possible one, and the counter has four digits
            IF WS-GEN = 9999 EXIT PERFORM END-IF
        END-PERFORM
    END-IF

    *> The newest generation must also pass the evidence check used by status,
    *> which covers the counts and date in control.dat. Ledgers from before
    *> manifests have nothing to check here.
    CALL "SNAP-CHECK" USING WS-SNAP-DIR WS-SNAP-STATE WS-SNAP-REASON
                            WS-SNAP-SEAL WS-CTRL-KEEP
    IF WS-SNAP-STATE NOT = "VERIFIED-MANIFEST"
        AND (WS-SNAP-STATE NOT = "UNVERIFIED-NO-MANIFEST" OR WS-MANIF-SEEN = 1)
        DISPLAY "VERIFY FAIL [tip]: " FUNCTION TRIM(WS-SNAP-STATE)
                " (" FUNCTION TRIM(WS-SNAP-REASON) ")"
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-CHK-IN NOT = SPACES AND WS-CHK-MATCHED = 0
        DISPLAY "VERIFY FAIL: External checkpoint g" WS-CHK-GEN " was not anchored"
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-MAST-HASH NOT = WS-TIP-MAST-HASH
        DISPLAY "VERIFY FAIL: Tip master hash != control.dat"
        PERFORM COUNT-FAILURE
    END-IF
    IF WS-CHAIN-HASH NOT = WS-TIP-CHAIN-HASH
        DISPLAY "VERIFY FAIL: Tip chain seal != control.dat"
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-TIP-GEN > 0 AND (WS-TIP-ACCTS NOT = WS-ACCT-CNT OR WS-TIP-HOLDS NOT = WS-OPEN-HOLDS)
        DISPLAY "VERIFY FAIL: Number of accounts or open holds != control.dat"
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-WPOL-PATH NOT = SPACES
        PERFORM CHECK-WITNESSES
    END-IF

    IF WS-SIZE-ERR NOT = 0
        DISPLAY "VERIFY FAIL: Arithmetic size error during replay"
        PERFORM COUNT-FAILURE
    END-IF
    IF WS-FAILED = 1
        DISPLAY "VERIFY RESULT: FAIL (" WS-FAILS " errors)"
        MOVE 1 TO RETURN-CODE
    ELSE
        *> Both targets are checked before the first one is written
        IF WS-CHK-OUT NOT = SPACES AND WS-CHK-OUT = WS-HIST-OUT AND WS-CHK-OUT(1:5) NOT = "/dev/"
            DISPLAY "VERIFY FAIL: checkpoint and history have the same path, and one would be lost"
            MOVE 1 TO RETURN-CODE
            STOP RUN
        END-IF
        IF WS-VRD-PATH NOT = SPACES AND WS-VRD-PATH(1:5) NOT = "/dev/"
            AND (WS-VRD-PATH = WS-CHK-OUT OR WS-VRD-PATH = WS-HIST-OUT
                 OR WS-VRD-PATH = WS-CHK-IN OR WS-VRD-PATH = WS-WPOL-PATH)
            DISPLAY "VERIFY FAIL: verdict file shares a path with another option, and one would be lost"
            MOVE 1 TO RETURN-CODE
            STOP RUN
        END-IF
        IF WS-HIST-OUT NOT = SPACES
            MOVE WS-HIST-OUT TO WS-HIST-PATH
            PERFORM CHECK-HIST-TARGET
        END-IF
        IF WS-CHK-OUT NOT = SPACES
            MOVE WS-CHK-OUT TO WS-CHK-PATH
            PERFORM WRITE-EXTERNAL-CHECKPOINT
        END-IF
        IF WS-HIST-OUT NOT = SPACES
            PERFORM WRITE-HISTORY
        END-IF
        IF WS-VRD-PATH NOT = SPACES
            PERFORM WRITE-VERDICT
        END-IF
        IF WS-VRD-RESUMED = 1
            DISPLAY "VERIFY NOTE: resumed from verdict g" WS-VRD-GEN
                    "; earlier artifacts g0000..g" WS-VRD-GEN
                    " were not re-hashed (run without --verdict for a full replay)"
        END-IF
        IF WS-NO-MANIF-GEN > 0
            DISPLAY "VERIFY NOTE: no manifest in g0001..g" WS-NO-MANIF-GEN
                    ". Holds, approvals and rejects of these nights are not proved. "
                    "Ledgers from before v4.0.0 have none, but a removed one looks the same"
        END-IF
        IF WS-TIP-GEN < 9999
            COMPUTE WS-GEN-STR = WS-TIP-GEN + 1
            MOVE SPACES TO WS-SUM-PATH
            STRING "master/summary.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH
            OPEN INPUT SUM-FILE
            IF WS-FSTAT = "00"
                CLOSE SUM-FILE
                DISPLAY "VERIFY NOTE: there are files of g" WS-GEN-STR " after the newest generation. An "
                        "interrupted close leaves them (ledgerbol-recover), and so does a control file that "
                        "was set back"
            END-IF
        END-IF
        IF WS-VRD-RESUMED = 1
            IF WS-VRD-GEN = WS-TIP-GEN
                DISPLAY "VERIFY RESULT: PASS (tip g" WS-TIP-GEN " matches verdict g" WS-VRD-GEN ")"
            ELSE
                DISPLAY "VERIFY RESULT: PASS (generations g" WS-START-GEN "..g" WS-TIP-GEN
                        " proved from verdict g" WS-VRD-GEN ")"
            END-IF
        ELSE
            DISPLAY "VERIFY RESULT: PASS (all generations g0000..g" WS-TIP-GEN " proved)"
        END-IF
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

*> The result hangs on WS-FAILED. A counter alone would start again at 0 after 9999,
*> and whoever writes the files can choose how many errors there are.
COUNT-FAILURE.
    MOVE 1 TO WS-FAILED
    IF WS-FAILS < 9999 ADD 1 TO WS-FAILS END-IF
    .

PARSE-VERIFY-ARGS.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    MOVE "N" TO WS-EXPECT-CHK
    PERFORM VARYING WS-ARG-I FROM 1 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-LONG-ARG WS-ARG-UP
        ACCEPT WS-LONG-ARG FROM ARGUMENT-VALUE
        MOVE WS-LONG-ARG TO WS-ARG-VAL
        MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG-VAL)) TO WS-ARG-UP
        EVALUATE TRUE
            WHEN WS-EXPECT-CHK NOT = "N"
                *> An option without a value, given twice or cut off would leave out a
                *> check without a word
                EVALUATE WS-EXPECT-CHK
                    WHEN "H" MOVE WS-HIST-OUT TO WS-ARG-OLD MOVE WS-ARG-VAL TO WS-HIST-OUT
                    WHEN "P" MOVE WS-WPOL-PATH TO WS-ARG-OLD MOVE WS-ARG-VAL TO WS-WPOL-PATH
                    WHEN "D" MOVE WS-WDIR TO WS-ARG-OLD MOVE WS-ARG-VAL TO WS-WDIR
                    WHEN "W" MOVE WS-CHK-OUT TO WS-ARG-OLD MOVE WS-ARG-VAL TO WS-CHK-OUT
                    WHEN "R" MOVE WS-CHK-IN TO WS-ARG-OLD MOVE WS-ARG-VAL TO WS-CHK-IN
                    WHEN "V" MOVE WS-VRD-PATH TO WS-ARG-OLD MOVE WS-ARG-VAL TO WS-VRD-PATH
                END-EVALUATE
                *> The next option is not a value: an unset shell variable was in between
                IF WS-ARG-VAL = SPACES OR WS-ARG-OLD NOT = SPACES OR WS-LONG-ARG(201:) NOT = SPACES
                    OR WS-ARG-UP(1:2) = "--"
                    DISPLAY "VERIFY USAGE ERROR: an option was given twice, or its value is empty, longer "
                            "than 200 characters or begins with --" UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    STOP RUN
                END-IF
                MOVE "N" TO WS-EXPECT-CHK
            WHEN WS-ARG-UP = "--CHECKPOINT"
                MOVE "R" TO WS-EXPECT-CHK
            WHEN WS-ARG-UP = "--WRITE-CHECKPOINT"
                MOVE "W" TO WS-EXPECT-CHK
            WHEN WS-ARG-UP = "--WRITE-HISTORY"
                MOVE "H" TO WS-EXPECT-CHK
            WHEN WS-ARG-UP = "--WITNESS-POLICY"
                MOVE "P" TO WS-EXPECT-CHK
            WHEN WS-ARG-UP = "--WITNESS-DIR"
                MOVE "D" TO WS-EXPECT-CHK
            WHEN WS-ARG-UP = "--VERDICT"
                MOVE "V" TO WS-EXPECT-CHK
            WHEN WS-ARG-UP = "--DECISIONS"
                IF WS-DECISIONS-OPT = 1
                    DISPLAY "VERIFY USAGE ERROR: Duplicate --decisions option" UPON SYSERR
                    MOVE 2 TO RETURN-CODE
                    STOP RUN
                END-IF
                MOVE 1 TO WS-DECISIONS-OPT
            WHEN OTHER
                DISPLAY "VERIFY USAGE ERROR: Unknown argument: " FUNCTION TRIM(WS-ARG-VAL)
                    UPON SYSERR
                MOVE 2 TO RETURN-CODE
                STOP RUN
        END-EVALUATE
    END-PERFORM
    IF WS-EXPECT-CHK NOT = "N"
        OR (WS-WPOL-PATH = SPACES AND WS-WDIR NOT = SPACES)
        OR (WS-WPOL-PATH NOT = SPACES AND WS-WDIR = SPACES)
        DISPLAY "VERIFY USAGE ERROR: Missing path after an option, or only one of "
                "--witness-policy and --witness-dir" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    .

*> Reads WS-CHK-PATH. WS-CHK-OK is 1 for a well-formed checkpoint.
LOAD-EXTERNAL-CHECKPOINT.
    MOVE 0 TO WS-CHK-OK WS-CHK-VER
    MOVE SPACES TO WS-CHK-KEEP
    OPEN INPUT CHK-FILE
    IF WS-FSTAT NOT = "00"
        IF WS-CHK-QUIET = 0
            DISPLAY "VERIFY FAIL: Cannot open external checkpoint " FUNCTION TRIM(WS-CHK-PATH)
        END-IF
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO FD-CHK-REC
    READ CHK-FILE END-READ
    IF WS-FSTAT NOT = "00"
        IF WS-CHK-QUIET = 0
            DISPLAY "VERIFY FAIL: Empty or unreadable external checkpoint file"
        END-IF
        CLOSE CHK-FILE
        EXIT PARAGRAPH
    END-IF
    EVALUATE TRUE
        WHEN FD-CHK-REC(1:7) = "CHK-V1|" AND FD-CHK-REC(8:4) IS NUMERIC
             AND FD-CHK-REC(12:1) = "|" AND FD-CHK-REC(77:) = SPACES
             AND FUNCTION LENGTH(FUNCTION TRIM(FD-CHK-REC(13:64))) = 64
            MOVE 1 TO WS-CHK-VER
            MOVE FD-CHK-REC(8:4)   TO WS-CHK-GEN
            MOVE FD-CHK-REC(13:64) TO WS-CHK-HASH
        WHEN FD-CHK-REC(1:7) = "CHK-V2|" AND FD-CHK-REC(8:4) IS NUMERIC
             AND FD-CHK-REC(12:1) = "|" AND FD-CHK-REC(13:8) IS NUMERIC
             AND FD-CHK-REC(21:1) = "|" AND FD-CHK-REC(86:1) = "|"
             AND FD-CHK-REC(151:) = SPACES
             AND FUNCTION LENGTH(FUNCTION TRIM(FD-CHK-REC(22:64))) = 64
             AND FUNCTION LENGTH(FUNCTION TRIM(FD-CHK-REC(87:64))) = 64
            MOVE 2 TO WS-CHK-VER
            MOVE FD-CHK-REC(8:4)   TO WS-CHK-GEN
            MOVE FD-CHK-REC(13:8)  TO WS-CHK-DATE
            MOVE FD-CHK-REC(22:64) TO WS-CHK-HASH
            MOVE FD-CHK-REC(87:64) TO WS-CHK-HIST
            MOVE FD-CHK-REC TO WS-CHK-KEEP
            MOVE X"0A" TO WS-CHK-KEEP(151:1)
    END-EVALUATE
    IF WS-CHK-VER > 0
        MOVE 1 TO WS-CHK-OK
        READ CHK-FILE
            AT END CONTINUE
            NOT AT END MOVE 0 TO WS-CHK-OK
        END-READ
    END-IF
    CLOSE CHK-FILE
    IF WS-CHK-OK = 0 AND WS-CHK-QUIET = 0
        DISPLAY "VERIFY FAIL: Malformed external checkpoint format"
    END-IF
    IF WS-CHK-OK = 1 AND WS-CHK-VER = 1 AND WS-CHK-QUIET = 0
        DISPLAY "VERIFY NOTE: this checkpoint is from before v5.4.0. It covers accounts and journals, "
                "but not holds, approvals or rejects"
    END-IF
    .

*> The checkpoint against the generation WS-CHK-GEN, which has been replayed
COMPARE-CHECKPOINT.
    COMPUTE WS-H = WS-CHK-GEN + 1
    MOVE 0 TO WS-CHK-SAME
    IF WHI-CHAIN(WS-H) = WS-CHK-HASH
        AND (WS-CHK-VER = 1
             OR (WHI-HIST(WS-H) = WS-CHK-HIST AND WHI-DATE(WS-H) = WS-CHK-DATE))
        MOVE 1 TO WS-CHK-SAME
    END-IF
    .

*> A wrong path must not cost a journal or a key. The output is new, empty or was a
*> file of the same kind.
CHECK-CHK-TARGET.
    *> A device or pipe holds nothing to lose, and reading it could wait forever
    IF WS-CHK-PATH(1:5) = "/dev/" EXIT PARAGRAPH END-IF
    OPEN INPUT CHK-FILE
    IF WS-FSTAT = "00"
        MOVE SPACES TO FD-CHK-REC
        READ CHK-FILE END-READ
        IF WS-FSTAT NOT = "10" AND FD-CHK-REC(1:5) NOT = "CHK-V"
            DISPLAY "VERIFY FAIL: " FUNCTION TRIM(WS-CHK-PATH) " is not a checkpoint and would be lost"
            MOVE 1 TO RETURN-CODE
            STOP RUN
        END-IF
        CLOSE CHK-FILE
    END-IF
    .

CHECK-HIST-TARGET.
    *> A device or pipe holds nothing to lose, and reading it could wait forever
    IF WS-HIST-PATH(1:5) = "/dev/" EXIT PARAGRAPH END-IF
    OPEN INPUT HIST-FILE
    IF WS-FSTAT = "00"
        MOVE SPACES TO FD-HIST-REC
        READ HIST-FILE END-READ
        IF WS-FSTAT NOT = "10" AND FD-HIST-REC NOT = "HIST-V1"
            DISPLAY "VERIFY FAIL: " FUNCTION TRIM(WS-HIST-PATH) " is not a history file and would be lost"
            MOVE 1 TO RETURN-CODE
            STOP RUN
        END-IF
        CLOSE HIST-FILE
    END-IF
    .

WRITE-EXTERNAL-CHECKPOINT.
    MOVE SPACES TO FD-CHK-REC
    STRING "CHK-V2|" WS-TIP-GEN "|" WHI-DATE(WS-TIP-GEN + 1) "|" WS-CHAIN-HASH "|" WS-HIST
        DELIMITED BY SIZE INTO FD-CHK-REC
    END-STRING
    MOVE FD-CHK-REC TO WS-CHK-KEEP
    PERFORM CHECK-CHK-TARGET
    OPEN OUTPUT CHK-FILE
    IF WS-FSTAT = "00"
        MOVE WS-CHK-KEEP TO FD-CHK-REC
        WRITE FD-CHK-REC
    END-IF
    IF WS-FSTAT = "00" CLOSE CHK-FILE END-IF
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot write checkpoint " FUNCTION TRIM(WS-CHK-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    DISPLAY "CHECKPOINT WRITTEN: g" WS-TIP-GEN " -> " FUNCTION TRIM(WS-CHK-PATH)
    .

*> After generation WS-GEN: its row, and the hash over all rows so far
EXTEND-HISTORY.
    IF WS-HIST-SEAL = SPACES MOVE WS-ZEROS TO WS-HIST-SEAL END-IF
    CALL "HIST-LINK" USING WS-HIST WS-GEN WS-BUS-DATE WS-CHAIN-HASH WS-HIST-SEAL WS-HIST-ERR
    IF WS-HIST-ERR NOT = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN "]: History hash failed"
        PERFORM COUNT-FAILURE
    END-IF
    COMPUTE WS-H = WS-GEN + 1
    MOVE WS-BUS-DATE   TO WHI-DATE(WS-H)
    MOVE WS-CHAIN-HASH TO WHI-CHAIN(WS-H)
    MOVE WS-HIST-SEAL  TO WHI-SEAL(WS-H)
    MOVE WS-HIST       TO WHI-HIST(WS-H)
    .

WRITE-HISTORY.
    OPEN OUTPUT HIST-FILE
    MOVE "HIST-V1" TO FD-HIST-REC
    IF WS-FSTAT = "00" WRITE FD-HIST-REC END-IF
    PERFORM VARYING WS-GEN FROM 0 BY 1 UNTIL WS-GEN > WS-TIP-GEN OR WS-FSTAT NOT = "00"
        COMPUTE WS-H = WS-GEN + 1
        MOVE SPACES TO FD-HIST-REC
        STRING "HIST|" WS-GEN "|" WHI-DATE(WS-H) "|" WHI-CHAIN(WS-H) "|" WHI-SEAL(WS-H)
            DELIMITED BY SIZE INTO FD-HIST-REC
        WRITE FD-HIST-REC
        IF WS-GEN = 9999 EXIT PERFORM END-IF
    END-PERFORM
    MOVE SPACES TO FD-HIST-REC
    STRING "HIST-END|" WS-TIP-GEN DELIMITED BY SIZE INTO FD-HIST-REC
    IF WS-FSTAT = "00" WRITE FD-HIST-REC END-IF
    IF WS-FSTAT = "00" CLOSE HIST-FILE END-IF
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot write history " FUNCTION TRIM(WS-HIST-OUT)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    DISPLAY "HISTORY WRITTEN: g0000..g" WS-TIP-GEN " -> " FUNCTION TRIM(WS-HIST-OUT)
    .

*> W-HDR|k(2)|n(2)|lag(4)|ledger-id(24), then n rows W-KEY|witness(12)|hh|value(64).
*> The policy belongs to the person who verifies, not to the ledger.
LOAD-WITNESS-POLICY.
    MOVE 0 TO WS-WIT-CNT WS-WIT-K WS-WIT-LINE
    MOVE 1 TO WS-WIT-STAT
    OPEN INPUT WPOL-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-WIT-STAT
        PERFORM UNTIL WS-WIT-STAT = 1
            MOVE SPACES TO FD-WPOL-REC
            READ WPOL-FILE END-READ
            IF WS-FSTAT = "10" EXIT PERFORM END-IF
            ADD 1 TO WS-WIT-LINE
            IF WS-FSTAT NOT = "00" OR WS-WIT-LINE > 200 MOVE 1 TO WS-WIT-STAT END-IF
            IF FD-WPOL-REC NOT = SPACES AND FD-WPOL-REC(1:1) NOT = "#"
                PERFORM TAKE-WITNESS-ROW
            END-IF
        END-PERFORM
        CLOSE WPOL-FILE
    END-IF
    IF WS-WIT-STAT = 1 OR WS-WIT-K = 0 OR WS-WIT-CNT NOT = WS-WIT-N
        DISPLAY "VERIFY FAIL: witness policy " FUNCTION TRIM(WS-WPOL-PATH)
                " cannot be read or is not valid (line " WS-WIT-LINE ")"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    .

TAKE-WITNESS-ROW.
    IF WS-WIT-K = 0
        IF FD-WPOL-REC(1:6) = "W-HDR|" AND FD-WPOL-REC(7:2) IS NUMERIC AND FD-WPOL-REC(9:1) = "|"
            AND FD-WPOL-REC(10:2) IS NUMERIC AND FD-WPOL-REC(12:1) = "|"
            AND FD-WPOL-REC(13:4) IS NUMERIC AND FD-WPOL-REC(17:1) = "|"
            AND FD-WPOL-REC(18:24) NOT = SPACES AND FD-WPOL-REC(42:) = SPACES
            AND FD-WPOL-REC(7:2) <= FD-WPOL-REC(10:2) AND FD-WPOL-REC(10:2) <= "16"
            MOVE FD-WPOL-REC(7:2)   TO WS-WIT-K
            MOVE FD-WPOL-REC(10:2)  TO WS-WIT-N
            MOVE FD-WPOL-REC(13:4)  TO WS-WIT-LAG
            MOVE FD-WPOL-REC(18:24) TO WS-WIT-LEDGER
        END-IF
        IF WS-WIT-K = 0 MOVE 1 TO WS-WIT-STAT END-IF
        EXIT PARAGRAPH
    END-IF
    MOVE FD-WPOL-REC(23:64) TO WS-HEX-TEXT
    CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
    IF WS-HEX-ERR NOT = 0 OR WS-WIT-CNT = WS-WIT-N OR FD-WPOL-REC(1:6) NOT = "W-KEY|"
        OR FD-WPOL-REC(7:12) = SPACES OR FD-WPOL-REC(19:1) NOT = "|"
        OR FD-WPOL-REC(22:1) NOT = "|" OR FD-WPOL-REC(87:) NOT = SPACES
        OR (FD-WPOL-REC(20:2) NOT = "05" AND FD-WPOL-REC(20:2) NOT = "10")
        MOVE 1 TO WS-WIT-STAT
        EXIT PARAGRAPH
    END-IF
    *> A path outside the directory, or one witness counted twice
    IF FUNCTION TRIM(FD-WPOL-REC(7:12)) IS NOT WITNESS-NAME MOVE 1 TO WS-WIT-STAT END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-WIT-CNT
        IF FUNCTION UPPER-CASE(WWT-ID(WS-I)) = FUNCTION UPPER-CASE(FD-WPOL-REC(7:12)) OR WWT-VALUE(WS-I) = FD-WPOL-REC(23:64)
            MOVE 1 TO WS-WIT-STAT
        END-IF
    END-PERFORM
    ADD 1 TO WS-WIT-CNT
    MOVE FD-WPOL-REC(7:12)  TO WWT-ID(WS-WIT-CNT)
    MOVE FD-WPOL-REC(20:2)  TO WWT-HEIGHT(WS-WIT-CNT)
    MOVE FD-WPOL-REC(23:64) TO WWT-VALUE(WS-WIT-CNT)
    .

*> For each witness <dir>/<witness>.chk and .sig. A valid signature on another
*> history is a failure, however many witnesses agree with this one.
CHECK-WITNESSES.
    MOVE 0 TO WS-WIT-GOOD
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-WIT-CNT
        PERFORM CHECK-ONE-WITNESS
    END-PERFORM
    IF WS-WIT-GOOD < WS-WIT-K
        DISPLAY "VERIFY FAIL: " WS-WIT-GOOD " of " WS-WIT-CNT " witnesses stand behind this ledger, the policy needs "
                WS-WIT-K
        PERFORM COUNT-FAILURE
    ELSE
        DISPLAY "WITNESSES: " WS-WIT-GOOD " of " WS-WIT-CNT " stand behind this ledger, the policy needs " WS-WIT-K
    END-IF
    .

CHECK-ONE-WITNESS.
    MOVE SPACES TO WS-CHK-PATH WS-WIT-SIG
    STRING FUNCTION TRIM(WS-WDIR) "/" FUNCTION TRIM(WWT-ID(WS-J)) ".chk" DELIMITED BY SIZE INTO WS-CHK-PATH
    STRING FUNCTION TRIM(WS-WDIR) "/" FUNCTION TRIM(WWT-ID(WS-J)) ".sig" DELIMITED BY SIZE INTO WS-WIT-SIG
    *> The checkpoint is read once, and the signature is checked on what was read.
    *> Anyone can put a wrong file there, so it proves nothing against the ledger.
    MOVE 1 TO WS-CHK-QUIET WS-WIT-STAT
    PERFORM LOAD-EXTERNAL-CHECKPOINT
    IF WS-CHK-OK = 1 AND WS-CHK-VER = 2
        CALL "ENVELOPE-CHECK" USING WS-WIT-SIG WS-CHK-KEEP WS-CHK-LEN WS-WIT-LEDGER WS-WIT-PURPOSE
            WWT-ID(WS-J) WWT-HEIGHT(WS-J) WWT-VALUE(WS-J) WS-WIT-EXPIRY WS-WIT-STAT
    END-IF
    IF WS-WIT-STAT NOT = 0
        DISPLAY "  witness " WWT-ID(WS-J) " no valid signature"
        EXIT PARAGRAPH
    END-IF
    IF WS-CHK-GEN > WS-TIP-GEN
        DISPLAY "VERIFY FAIL: Rollback detected! witness " WWT-ID(WS-J) " signed g" WS-CHK-GEN
                ", this ledger ends at g" WS-TIP-GEN
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    PERFORM COMPARE-CHECKPOINT
    IF WS-CHK-SAME = 0
        DISPLAY "VERIFY FAIL: Fork/rewrite detected! witness " WWT-ID(WS-J)
                " signed another history at g" WS-CHK-GEN
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-WIT-BEHIND = WS-TIP-GEN - WS-CHK-GEN
    EVALUATE TRUE
        WHEN WS-WIT-BEHIND > WS-WIT-LAG
            DISPLAY "  witness " WWT-ID(WS-J) " g" WS-CHK-GEN " agrees, but is " WS-WIT-BEHIND
                    " generations behind (at most " WS-WIT-LAG ")"
        WHEN WS-WIT-EXPIRY < WHI-DATE(WS-TIP-GEN + 1)
            DISPLAY "  witness " WWT-ID(WS-J) " g" WS-CHK-GEN " agrees, but its signature ended on " WS-WIT-EXPIRY
        WHEN OTHER
            DISPLAY "  witness " WWT-ID(WS-J) " g" WS-CHK-GEN " agrees"
            ADD 1 TO WS-WIT-GOOD
    END-EVALUATE
    .

VERIFY-GENESIS.
    MOVE "master/master.g0000" TO WS-MAST-PATH
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot open master/master.g0000"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-ACCT-CNT WS-MNY-TRIAL-BAL WS-GENESIS-DATE
    MOVE SPACES TO WS-PREV-ACCT
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-ACCT-CNT >= 256
                    DISPLAY "VERIFY FAIL [g0000]: Genesis exceeds 256-account cap"
                    PERFORM COUNT-FAILURE
                    MOVE 1 TO WS-EOF
                ELSE
                    ADD 1 TO WS-ACCT-CNT
                    PERFORM CHECK-MASTER-REC
                    MOVE MAST-ACCT-ID TO VA-ACCT-ID(WS-ACCT-CNT)
                    MOVE MAST-BALANCE TO VA-MNY-EXP-BAL(WS-ACCT-CNT)
                    IF WS-GENESIS-DATE = 0
                        MOVE MAST-OPEN-DATE TO WS-GENESIS-DATE
                    END-IF
                    ADD MAST-BALANCE TO WS-MNY-TRIAL-BAL
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                END-IF
        END-READ
        IF WS-FSTAT(1:1) > "1"
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Read error (status=" WS-FSTAT ")"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE MAST-FILE

    MOVE WS-ACCT-CNT TO WS-MAST-RECS
    PERFORM CHECK-MASTER-SIZE
    IF WS-MNY-TRIAL-BAL NOT = 0
        DISPLAY "VERIFY FAIL [g0000]: Genesis trial balance nonzero"
        PERFORM COUNT-FAILURE
    END-IF

    MOVE "F" TO WS-SHA-MODE
    MOVE WS-MAST-PATH TO WS-SHA-DATA
    MOVE 19 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MAST-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        DISPLAY "VERIFY FAIL [g0000]: Genesis master SHA-256 failed"
        PERFORM COUNT-FAILURE
    END-IF

    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING "GENESIS|0000|" WS-GENESIS-DATE "|" WS-MAST-HASH
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE 86 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CHAIN-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        DISPLAY "VERIFY FAIL [g0000]: Genesis chain seal SHA-256 failed"
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-FAILED = 0 DISPLAY "  [g0000] PASS  accts=" WS-ACCT-CNT "  seal=" WS-CHAIN-HASH(1:16) "..." END-IF
    .

*> Digits, a value with one valid sign, strictly ascending accounts. Zero has one form.
CHECK-MASTER-REC.
    *> GnuCOBOL accepts more half bytes as a sign than C, D and F
    COMPUTE WS-NIBBLE = FUNCTION MOD(FUNCTION ORD(MAST-REC(58:1)) - 1, 16)
    IF MAST-ACCT-ID IS NOT NUMERIC OR MAST-ACCT-ID <= WS-PREV-ACCT
        OR MAST-BALANCE IS NOT NUMERIC OR (WS-NIBBLE NOT = 12 AND WS-NIBBLE NOT = 13 AND WS-NIBBLE NOT = 15)
        OR (MAST-BALANCE = 0 AND MAST-REC(58:1) = X"0D")
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Master record that is damaged or not in order"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    MOVE MAST-ACCT-ID TO WS-PREV-ACCT
    .

*> Bytes, carriage returns and zero bytes, and the last byte of WS-BLK-PATH. A record
*> READ does not tell that the file ended in the middle, and a line READ hides bytes.
SCAN-FILE.
    MOVE 0 TO WS-FILE-BYTES WS-FILE-ODD
    MOVE X"0A" TO WS-FILE-LAST
    MOVE "O" TO WS-BLK-OP
    CALL "FILE-BLOCK" USING WS-BLK-OP WS-BLK-PATH WS-BLK-BUF WS-BLK-LEN WS-BLK-ERR
    MOVE "N" TO WS-BLK-OP
    PERFORM UNTIL WS-BLK-ERR NOT = 0
        CALL "FILE-BLOCK" USING WS-BLK-OP WS-BLK-PATH WS-BLK-BUF WS-BLK-LEN WS-BLK-ERR
        IF WS-BLK-LEN = 0 OR WS-BLK-ERR NOT = 0 EXIT PERFORM END-IF
        ADD WS-BLK-LEN TO WS-FILE-BYTES
        INSPECT WS-BLK-BUF(1:WS-BLK-LEN) TALLYING WS-FILE-ODD FOR ALL X"0D" ALL X"00"
        MOVE WS-BLK-BUF(WS-BLK-LEN:1) TO WS-FILE-LAST
    END-PERFORM
    .

*> WS-MAST-RECS records were read from the master WS-MAST-PATH
CHECK-MASTER-SIZE.
    MOVE WS-MAST-PATH TO WS-BLK-PATH
    PERFORM SCAN-FILE
    IF WS-BLK-ERR NOT = 0 OR WS-FILE-BYTES = 0 OR WS-FILE-BYTES NOT = WS-MAST-RECS * 115
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Master is not whole records of 115 bytes"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    .

CHECK-LINES.
    PERFORM SCAN-FILE
    IF WS-BLK-ERR NOT = 0 OR WS-FILE-ODD > 0 OR WS-FILE-LAST NOT = X"0A"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: " FUNCTION TRIM(WS-BLK-PATH)
                " is not lines that end with a line feed"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    .

*> Is the file WS-MF-PATH exactly the text in WS-TXT, WS-TXT-PTR - 1 bytes?
COMPARE-TEXT.
    PERFORM CHECK-MF-FILE-HASH
    MOVE "M" TO WS-SHA-MODE
    MOVE WS-TXT TO WS-SHA-DATA
    COMPUTE WS-SHA-LEN = WS-TXT-PTR - 1
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-TXT-HASH WS-SHA-ERR
    MOVE 0 TO WS-TXT-SAME
    IF WS-SHA-ERR = 0 AND WS-TXT-HASH = WS-MF-ACT-HASH MOVE 1 TO WS-TXT-SAME END-IF
    .

VERIFY-GENERATION.
    MOVE 1 TO WS-GEN-OK
    MOVE WS-BUS-DATE TO WS-PREV-DATE
    MOVE WS-CHAIN-HASH TO WS-PREV-CHAIN
    MOVE WS-GEN TO WS-GEN-STR
    MOVE SPACES TO WS-MAST-PATH WS-JRN-PATH WS-HOLD-PATH WS-SUM-PATH
    STRING "master/master.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/journal.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-JRN-PATH
    STRING "master/holds.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-HOLD-PATH
    STRING "master/summary.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH

    *> Read summary for business date and expected chain hash
    OPEN INPUT SUM-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open summary"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    READ SUM-FILE
        AT END
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Empty summary"
            CLOSE SUM-FILE
            PERFORM COUNT-FAILURE
            EXIT PARAGRAPH
    END-READ
    CLOSE SUM-FILE
    MOVE SUM-BUS-DATE TO WS-BUS-DATE
    *> One line, nothing before, after or hidden in it, and dates that never go down
    MOVE SPACES TO WS-TXT WS-MF-PATH
    MOVE 1 TO WS-TXT-PTR
    STRING SUMMARY-REC X"0A" DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
    MOVE WS-SUM-PATH TO WS-MF-PATH
    PERFORM COMPARE-TEXT
    IF WS-TXT-SAME = 0 OR WS-BUS-DATE IS NOT NUMERIC OR SUMMARY-REC(14:60) IS NOT NUMERIC
        OR SUM-MNY-TRIAL-BAL IS NOT NUMERIC OR SUM-MNY-ESCROW-GL IS NOT NUMERIC
        OR SUM-MNY-ESCROW-REG IS NOT NUMERIC OR SUM-MNY-ROUND-BAL IS NOT NUMERIC
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Summary is not one complete line"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    ELSE
        IF WS-BUS-DATE < WS-PREV-DATE
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Business date " WS-BUS-DATE " is before " WS-PREV-DATE
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF
        IF SUM-GEN-NUM NOT = WS-GEN-STR OR SUM-DRY-RUN NOT = "N" OR SUMMARY-REC(74:7) NOT = ALL "Y"
            OR SUM-MNY-TRIAL-BAL NOT = 0
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Summary of another generation, of a dry run, "
                    "or with a failed invariant"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF
    END-IF

    *> Save opening balances of g-1 before applying journal.g
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        MOVE VA-MNY-EXP-BAL(WS-I) TO VA-MNY-OPEN-BAL(WS-I)
    END-PERFORM
    MOVE 0 TO WS-SCH-ACCT-BAD

    *> Replay journal.gNNNN onto expected balances from g<N-1>
    OPEN INPUT JRN-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open journal"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-MNY-TXN-SUM WS-JRN-ROWS
    MOVE SPACES TO WS-PREV-KEY
    PERFORM UNTIL WS-EOF = 1
        READ JRN-FILE INTO JRN-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                *> A stray carriage return at the end reads as endless blank lines
                IF JRN-REC = SPACES
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Blank journal record"
                    PERFORM COUNT-FAILURE
                    EXIT PERFORM
                END-IF
                IF JRN-GEN NOT = WS-GEN-STR OR JRN-BUS-DATE NOT = WS-BUS-DATE
                    OR JRN-ACCT-ID IS NOT NUMERIC OR JRN-AMOUNT IS NOT NUMERIC
                    OR JRN-REC(13:6) IS NOT NUMERIC
                    OR (JRN-SIGN NOT = "+" AND JRN-SIGN NOT = "-")
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Journal row that is damaged or from another generation"
                    MOVE 0 TO WS-GEN-OK
                    PERFORM COUNT-FAILURE
                    EXIT PERFORM
                END-IF
                *> Ascending by account and entry number, so no row is there twice
                IF WS-PREV-KEY NOT = SPACES
                    AND (JRN-ACCT-ID < WS-PREV-KEY(1:8)
                         OR (JRN-ACCT-ID = WS-PREV-KEY(1:8) AND JRN-REC(13:6) <= WS-PREV-KEY(9:6)))
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Journal rows not in order, or one twice"
                    MOVE 0 TO WS-GEN-OK
                    PERFORM COUNT-FAILURE
                    EXIT PERFORM
                END-IF
                ADD 1 TO WS-JRN-ROWS
                MOVE JRN-ACCT-ID   TO WS-PREV-KEY(1:8)
                MOVE JRN-REC(13:6) TO WS-PREV-KEY(9:6)
                MOVE JRN-AMOUNT TO WS-MNY-LEG
                IF JRN-SIGN = "-"
                    SUBTRACT WS-MNY-LEG FROM 0 GIVING WS-MNY-LEG
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-SUBTRACT
                END-IF
                ADD WS-MNY-LEG TO WS-MNY-TXN-SUM
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                MOVE 0 TO WS-FIND-IDX
                PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
                    IF VA-ACCT-ID(WS-I) = JRN-ACCT-ID
                        MOVE WS-I TO WS-FIND-IDX
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-FIND-IDX = 0
                    *> Dynamically opened account in this generation starts at 0.00
                    IF WS-ACCT-CNT < 256
                        PERFORM INSERT-VER-ACCT-FROM-JRN
                        ADD WS-MNY-LEG TO VA-MNY-EXP-BAL(WS-INS-POS)
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-ADD
                    ELSE
                        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Account table overflow"
                        MOVE 0 TO WS-GEN-OK
                        PERFORM COUNT-FAILURE
                    END-IF
                ELSE
                    ADD WS-MNY-LEG TO VA-MNY-EXP-BAL(WS-FIND-IDX)
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                END-IF
        END-READ
        IF WS-FSTAT(1:1) > "1"
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Read error (status=" WS-FSTAT ")"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE JRN-FILE
    MOVE WS-JRN-PATH TO WS-BLK-PATH
    PERFORM CHECK-LINES

    IF WS-MNY-TXN-SUM NOT = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Journal legs do not sum to 0.00"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    *> Compare master.gNNNN against replayed balances and check Trial Balance
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open master"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-I WS-MNY-TRIAL-BAL WS-MNY-ESCR-GL
    MOVE SPACES TO WS-PREV-ACCT
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-I >= 256
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Master exceeds 256-account cap"
                    MOVE 0 TO WS-GEN-OK
                    PERFORM COUNT-FAILURE
                    EXIT PERFORM
                END-IF
                ADD 1 TO WS-I
                PERFORM CHECK-MASTER-REC
                IF WS-I <= 256
                    MOVE MAST-ACCT-ID  TO WML-ACCT-ID(WS-I)
                    MOVE MAST-AGENT-ID TO WML-AGENT-ID(WS-I)
                    MOVE MAST-STATUS   TO WML-STATUS(WS-I)
                    MOVE MAST-BALANCE  TO WML-MNY-BAL(WS-I)
                END-IF
                *> If master.gNNNN has a newly opened account with 0 journal legs,
                *> register it at 0.00 opening balance and assert MAST-BALANCE = 0.00!
                IF WS-I > WS-ACCT-CNT OR MAST-ACCT-ID < VA-ACCT-ID(WS-I)
                    IF WS-ACCT-CNT < 256
                        COMPUTE WS-INS-POS = WS-I
                        PERFORM VARYING WS-SHFT FROM WS-ACCT-CNT BY -1
                                UNTIL WS-SHFT < WS-INS-POS
                            MOVE WS-ACCT-ITEM(WS-SHFT) TO WS-ACCT-ITEM(WS-SHFT + 1)
                        END-PERFORM
                        ADD 1 TO WS-ACCT-CNT
                        MOVE MAST-ACCT-ID TO VA-ACCT-ID(WS-INS-POS)
                        MOVE 0            TO VA-MNY-EXP-BAL(WS-INS-POS)
                        MOVE 0            TO VA-MNY-OPEN-BAL(WS-INS-POS)
                    END-IF
                END-IF
                IF WS-I <= WS-ACCT-CNT
                    COMPUTE WS-CLIM-NIB = FUNCTION MOD(FUNCTION ORD(MAST-REC(66:1)) - 1, 16)
                    IF MAST-CLASS IS NOT NUMERIC OR MAST-CREDIT-LIMIT IS NOT NUMERIC
                        OR (WS-CLIM-NIB NOT = 12 AND WS-CLIM-NIB NOT = 13 AND WS-CLIM-NIB NOT = 15)
                        MOVE 1 TO WS-SCH-ACCT-BAD
                    ELSE
                        MOVE MAST-CLASS        TO VA-CLASS(WS-I)
                        MOVE MAST-TIER         TO VA-TIER(WS-I)
                        MOVE MAST-STATUS       TO VA-STATUS(WS-I)
                        MOVE MAST-CREDIT-LIMIT TO VA-MNY-CREDIT-LIMIT(WS-I)
                    END-IF
                END-IF
                IF WS-I > WS-ACCT-CNT OR MAST-ACCT-ID NOT = VA-ACCT-ID(WS-I)
                    OR MAST-BALANCE NOT = VA-MNY-EXP-BAL(WS-I)
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Roll-forward mismatch acct " MAST-ACCT-ID
                    MOVE 0 TO WS-GEN-OK
                    PERFORM COUNT-FAILURE
                END-IF
                ADD MAST-BALANCE TO WS-MNY-TRIAL-BAL
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                IF MAST-ACCT-ID = 29000000
                    SUBTRACT MAST-BALANCE FROM 0 GIVING WS-MNY-ESCR-GL
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-SUBTRACT
                END-IF
        END-READ
        IF WS-FSTAT(1:1) > "1"
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Read error (status=" WS-FSTAT ")"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE MAST-FILE

    MOVE WS-I TO WS-MAST-RECS
    PERFORM CHECK-MASTER-SIZE
    IF WS-I NOT = WS-ACCT-CNT
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Master account count mismatch (read=" WS-I " expected=" WS-ACCT-CNT ")"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-MNY-TRIAL-BAL NOT = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Trial balance nonzero"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    *> Verify Escrow Conservation against holds.gNNNN
    MOVE 0 TO WS-MNY-ESCR-REG WS-OPEN-HOLDS
    OPEN INPUT HOLD-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ HOLD-FILE INTO HOLD-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF HOLD-REC = SPACES OR (HOLD-STATUS = "O" AND HOLD-AMOUNT IS NOT NUMERIC)
                        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Hold record that is blank or damaged"
                        MOVE 0 TO WS-GEN-OK
                        PERFORM COUNT-FAILURE
                        EXIT PERFORM
                    END-IF
                    IF HOLD-STATUS = "O"
                        ADD 1 TO WS-OPEN-HOLDS
                        ADD HOLD-AMOUNT TO WS-MNY-ESCR-REG
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-ADD
                    END-IF
            END-READ
            IF WS-FSTAT(1:1) > "1"
                DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Read error (status=" WS-FSTAT ")"
                MOVE 0 TO WS-GEN-OK
                PERFORM COUNT-FAILURE
                MOVE 1 TO WS-EOF
            END-IF
        END-PERFORM
        CLOSE HOLD-FILE
        MOVE WS-HOLD-PATH TO WS-BLK-PATH
        PERFORM CHECK-LINES
    ELSE
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open holds"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    IF WS-MNY-ESCR-GL NOT = WS-MNY-ESCR-REG
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Escrow conservation mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    *> Recompute SHA-256 seals
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-MAST-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-MAST-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MAST-HASH WS-SHA-ERR

    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-JRN-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-JRN-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-JRN-HASH WS-SHA-ERR

    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING WS-PREV-CHAIN "|" WS-GEN-STR "|" WS-BUS-DATE "|"
           WS-MAST-HASH "|" WS-JRN-HASH
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE 208 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CHAIN-HASH WS-SHA-ERR

    IF SUM-PREV-CHAIN-HASH NOT = WS-PREV-CHAIN OR SUM-MAST-HASH NOT = WS-MAST-HASH
        OR SUM-JRN-HASH NOT = WS-JRN-HASH
        OR SUM-MNY-ESCROW-GL NOT = WS-MNY-ESCR-GL OR SUM-MNY-ESCROW-REG NOT = WS-MNY-ESCR-REG
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Summary has other digests or another escrow total"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    *> A close counts the rows of old journals against this number
    MOVE 0 TO WS-MNY-LEG
    PERFORM VARYING WS-FIND-IDX FROM 1 BY 1 UNTIL WS-FIND-IDX > WS-ACCT-CNT
        IF VA-ACCT-ID(WS-FIND-IDX) = 39990000 MOVE VA-MNY-EXP-BAL(WS-FIND-IDX) TO WS-MNY-LEG END-IF
    END-PERFORM
    IF SUM-JRN-LEGS NOT = WS-JRN-ROWS OR SUM-MNY-ROUND-BAL NOT = WS-MNY-LEG
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Summary has another number of journal rows or rounding balance"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    IF WS-CHAIN-HASH NOT = SUM-CHAIN-HASH
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Chain seal mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    *> Independently verify Maxwell Merkle Sum Root if master/merkle.gNNNN exists
    MOVE SPACES TO WS-MERK-PATH
    STRING "master/merkle.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MERK-PATH
    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "00"
        READ MERK-FILE
            AT END
                DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Empty merkle file"
                MOVE 0 TO WS-GEN-OK
                PERFORM COUNT-FAILURE
            NOT AT END
                MOVE WS-I TO WS-MST-CNT
                *> Format 1 roots are valid history, but never after format 2
                IF FD-MERK-REC(1:9) = "MST-ROOT|" AND WS-MST-V2-SEEN = 0
                    MOVE "L" TO WS-MST-OP
                ELSE
                    MOVE "B" TO WS-MST-OP
                    MOVE 1   TO WS-MST-V2-SEEN
                END-IF
                MOVE 1    TO WS-MST-TGT
                CALL "MERKLE-SUM" USING WS-MST-OP WS-MST-CNT WS-MST-TGT
                                        WS-MST-LEAVES WS-MST-DEPTH WS-MST-ROOT
                                        WS-MST-MNY-SUM WS-MST-PROOF-DUMMY
                                        WS-MST-STAT
                IF WS-MST-STAT NOT = 0 OR WS-MST-MNY-SUM NOT = 0
                    OR (WS-MST-OP = "B" AND FD-MERK-REC(1:9) NOT = "MST-RTV2|")
                    OR FD-MERK-REC(40:64) NOT = WS-MST-ROOT
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Merkle Sum Root mismatch"
                    MOVE 0 TO WS-GEN-OK
                    PERFORM COUNT-FAILURE
                ELSE
                    *> The whole record, with its depth, number of accounts and sum
                    MOVE WS-MST-DEPTH TO WS-MERK-DEPTH-D
                    MOVE WS-MST-CNT   TO WS-MERK-COUNT-D
                    MOVE SPACES TO WS-TXT WS-MF-PATH
                    MOVE 1 TO WS-TXT-PTR
                    STRING FD-MERK-REC(1:9) WS-GEN-STR "|" WS-MERK-DEPTH-D "|" WS-MERK-COUNT-D
                           "|+000000000000000|" WS-MST-ROOT X"0A"
                        DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
                    MOVE WS-MERK-PATH TO WS-MF-PATH
                    PERFORM COMPARE-TEXT
                    IF WS-TXT-SAME = 0
                        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Merkle record is not in the fixed form"
                        MOVE 0 TO WS-GEN-OK
                        PERFORM COUNT-FAILURE
                    END-IF
                END-IF
        END-READ
        CLOSE MERK-FILE
        MOVE 1 TO WS-MERK-SEEN
    ELSE
        IF WS-MERK-SEEN = 1
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Merkle root missing after an earlier one"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF
    END-IF

    *> Independently verify canonical generation manifest if master/manifest.gNNNN exists
    PERFORM VERIFY-GEN-MANIFEST

    IF WS-GEN-OK = 1
        DISPLAY "  [g" WS-GEN-STR "] PASS  date=" WS-BUS-DATE
                "  seal=" WS-CHAIN-HASH(1:16) "..."
    END-IF
    .

VERIFY-GEN-MANIFEST.
    MOVE SPACES TO WS-MANIF-PATH
    STRING "master/manifest.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MANIF-PATH
    OPEN INPUT MANIF-FILE
    IF WS-FSTAT NOT = "00"
        *> Ledgers from before manifests stay valid; a later gap does not
        IF WS-MANIF-SEEN = 1
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest missing after an earlier one"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        ELSE
            IF WS-DECISIONS-OPT = 1
                DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: --decisions requires MF-VER|4 sealed inputs (manifest missing)"
                MOVE 0 TO WS-GEN-OK
                PERFORM COUNT-FAILURE
            ELSE
                MOVE WS-GEN TO WS-NO-MANIF-GEN
            END-IF
        END-IF
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-MANIF-SEEN

    MOVE SPACES TO WS-MF-H-MAST WS-MF-H-JRN WS-MF-H-HOLD WS-MF-H-PEND
                   WS-MF-H-REJ WS-MF-H-HTLC WS-MF-H-MERK WS-MF-H-PQ
                   WS-MF-H-RPL WS-MF-H-SUM WS-MF-H-RATES WS-MF-H-FEES
                   WS-MF-H-STND WS-MF-H-RPT WS-MF-H-GRP WS-MF-H-INBOX
                   WS-MF-PARENT WS-MF-CHAIN
                   WS-MF-SEAL-FILE WS-MF-GEN-FILE WS-MF-DATE-FILE
    MOVE 0 TO WS-EOF WS-MF-LINES WS-MF-BYTES WS-MF-VER-OK WS-MF-VER WS-MF-LEDGER-OK
    PERFORM UNTIL WS-EOF = 1
        READ MANIF-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-MF-LINES
                IF WS-MF-LINES > 23 EXIT PERFORM END-IF
                ADD FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-MF-BYTES
                EVALUATE TRUE
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|1"
                        MOVE 1 TO WS-MF-VER-OK WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|2"
                        MOVE 1 TO WS-MF-VER-OK
                        MOVE 2 TO WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|3"
                        MOVE 1 TO WS-MF-VER-OK
                        MOVE 3 TO WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|4"
                        MOVE 1 TO WS-MF-VER-OK
                        MOVE 4 TO WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3"
                        MOVE 1 TO WS-MF-LEDGER-OK
                    WHEN FD-MANIF-REC(1:7) = "MF-GEN|"
                        MOVE FD-MANIF-REC(8:4) TO WS-MF-GEN-FILE
                    WHEN FD-MANIF-REC(1:8) = "MF-DATE|"
                        MOVE FD-MANIF-REC(9:8) TO WS-MF-DATE-FILE
                    WHEN FD-MANIF-REC(1:10) = "MF-PARENT|"
                        MOVE FD-MANIF-REC(11:64) TO WS-MF-PARENT
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|MASTER|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-MAST
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|JOURNAL|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-JRN
                    WHEN FD-MANIF-REC(1:13) = "MF-SHA|HOLDS|"
                        MOVE FD-MANIF-REC(14:64) TO WS-MF-H-HOLD
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|PENDING|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-PEND
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|REJECTS|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-REJ
                    WHEN FD-MANIF-REC(1:12) = "MF-SHA|HTLC|"
                        MOVE FD-MANIF-REC(13:64) TO WS-MF-H-HTLC
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|MERKLE|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-MERK
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|PQKEYS|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-PQ
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|REPLAY|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-RPL
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|SUMMARY|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-SUM
                    WHEN FD-MANIF-REC(1:13) = "MF-SHA|RATES|"
                        MOVE FD-MANIF-REC(14:64) TO WS-MF-H-RATES
                    WHEN FD-MANIF-REC(1:12) = "MF-SHA|FEES|"
                        MOVE FD-MANIF-REC(13:64) TO WS-MF-H-FEES
                    WHEN FD-MANIF-REC(1:16) = "MF-SHA|STANDING|"
                        MOVE FD-MANIF-REC(17:64) TO WS-MF-H-STND
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|REPEAT|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-RPT
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|GROUPS|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-GRP
                    WHEN FD-MANIF-REC(1:13) = "MF-SHA|INBOX|"
                        MOVE FD-MANIF-REC(14:64) TO WS-MF-H-INBOX
                    WHEN FD-MANIF-REC(1:9) = "MF-CHAIN|"
                        MOVE FD-MANIF-REC(10:64) TO WS-MF-CHAIN
                    WHEN FD-MANIF-REC(1:8) = "MF-SEAL|"
                        MOVE FD-MANIF-REC(9:64) TO WS-MF-SEAL-FILE WS-HIST-SEAL
                END-EVALUATE
        END-READ
        IF WS-FSTAT(1:1) > "1"
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Read error (status=" WS-FSTAT ")"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE MANIF-FILE

    *> Once a generation uses manifest version 2, 3, or 4, a later generation may not step back
    IF WS-MF-VER = 1 AND WS-MF-V2-SEEN = 1
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest version downgrade from 2 to 1"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    IF WS-MF-VER < 3 AND WS-MF-V2-SEEN = 2
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest version downgrade from 3 to " WS-MF-VER
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    IF WS-MF-VER < 4 AND WS-MF-V2-SEEN >= 3
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest version downgrade from 4 to " WS-MF-VER
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    IF WS-MF-VER = 2 AND WS-MF-V2-SEEN < 1
        MOVE 1 TO WS-MF-V2-SEEN
    END-IF
    IF WS-MF-VER = 3 AND WS-MF-V2-SEEN < 2
        MOVE 2 TO WS-MF-V2-SEEN
    END-IF
    IF WS-MF-VER = 4
        MOVE 3 TO WS-MF-V2-SEEN
    END-IF

    *> Every value has a fixed width, so one stray byte anywhere changes the total
    IF WS-MF-VER-OK = 0
        OR (WS-MF-VER = 1 AND (WS-MF-LINES NOT = 17 OR WS-MF-BYTES NOT = 1067))
        OR (WS-MF-VER = 2 AND (WS-MF-LINES NOT = 20 OR WS-MF-BYTES NOT = 1300))
        OR (WS-MF-VER = 3 AND (WS-MF-LINES NOT = 22 OR WS-MF-BYTES NOT = 1456))
        OR (WS-MF-VER = 4 AND (WS-MF-LINES NOT = 23 OR WS-MF-BYTES NOT = 1533))
        OR WS-MF-LEDGER-OK = 0
        OR WS-MF-GEN-FILE NOT = WS-GEN-STR
        OR WS-MF-DATE-FILE NOT = WS-BUS-DATE
        OR WS-MF-PARENT NOT = WS-PREV-CHAIN
        OR WS-MF-H-MAST NOT = WS-MAST-HASH
        OR WS-MF-H-JRN  NOT = WS-JRN-HASH
        OR WS-MF-CHAIN  NOT = WS-CHAIN-HASH
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest header/chain/master mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF

    *> Verify every bound sidecar artifact digest on disk
    MOVE SPACES TO WS-MF-PATH
    STRING "master/holds.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-HOLD
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest HOLDS digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    MOVE SPACES TO WS-MF-PATH
    STRING "master/pending.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-PEND
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest PENDING digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    MOVE SPACES TO WS-MF-PATH
    STRING "master/rejects.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-REJ
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest REJECTS digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    MOVE SPACES TO WS-MF-PATH
    STRING "master/htlc.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-HTLC
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest HTLC digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    MOVE SPACES TO WS-MF-PATH
    STRING "master/merkle.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-MERK
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest MERKLE digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    MOVE SPACES TO WS-MF-PATH
    STRING "master/pq-keys.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-PQ
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest PQKEYS digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    MOVE SPACES TO WS-MF-PATH
    STRING "master/replay.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-RPL
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest REPLAY digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    MOVE SPACES TO WS-MF-PATH
    STRING "master/summary.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
    PERFORM CHECK-MF-FILE-HASH
    IF WS-MF-ACT-HASH NOT = WS-MF-H-SUM
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest SUMMARY digest mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-MF-VER >= 2
        MOVE SPACES TO WS-MF-PATH
        STRING "master/rates.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
        PERFORM CHECK-MF-FILE-HASH
        IF WS-MF-ACT-HASH NOT = WS-MF-H-RATES
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest RATES digest mismatch"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF

        MOVE SPACES TO WS-MF-PATH
        STRING "master/fees.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
        PERFORM CHECK-MF-FILE-HASH
        IF WS-MF-ACT-HASH NOT = WS-MF-H-FEES
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest FEES digest mismatch"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF

        MOVE SPACES TO WS-MF-PATH
        STRING "master/standing.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
        PERFORM CHECK-MF-FILE-HASH
        IF WS-MF-ACT-HASH NOT = WS-MF-H-STND
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest STANDING digest mismatch"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF
    END-IF

    IF WS-MF-VER >= 3
        MOVE SPACES TO WS-MF-PATH
        STRING "master/repeat.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
        PERFORM CHECK-MF-FILE-HASH
        IF WS-MF-ACT-HASH NOT = WS-MF-H-RPT
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest REPEAT digest mismatch"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF

        MOVE SPACES TO WS-MF-PATH
        STRING "master/groups.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
        PERFORM CHECK-MF-FILE-HASH
        IF WS-MF-ACT-HASH NOT = WS-MF-H-GRP
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest GROUPS digest mismatch"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF
    END-IF

    IF WS-MF-VER = 4
        MOVE SPACES TO WS-MF-PATH
        STRING "master/inbox.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MF-PATH
        PERFORM CHECK-MF-FILE-HASH
        IF WS-MF-ACT-HASH NOT = WS-MF-H-INBOX
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest INBOX digest mismatch"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        END-IF
    END-IF

    *> Verify canonical self-seal
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    IF WS-MF-VER = 1
        STRING "MF-V1|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-BUS-DATE "|"
               WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
               WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
               WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
               WS-MF-CHAIN
            DELIMITED BY SIZE INTO WS-SHA-DATA
        END-STRING
        MOVE 822 TO WS-SHA-LEN
    ELSE
        IF WS-MF-VER = 2
            STRING "MF-V2|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-BUS-DATE "|"
                   WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
                   WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                   WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                   WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                   WS-MF-CHAIN
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE 1017 TO WS-SHA-LEN
        ELSE
            IF WS-MF-VER = 3
                STRING "MF-V3|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-BUS-DATE "|"
                       WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
                       WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                       WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                       WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                       WS-MF-H-RPT "|" WS-MF-H-GRP "|"
                       WS-MF-CHAIN
                    DELIMITED BY SIZE INTO WS-SHA-DATA
                END-STRING
                MOVE 1147 TO WS-SHA-LEN
            ELSE
                STRING "MF-V4|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-BUS-DATE "|"
                       WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
                       WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                       WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                       WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                       WS-MF-H-RPT "|" WS-MF-H-GRP "|" WS-MF-H-INBOX "|"
                       WS-MF-CHAIN
                    DELIMITED BY SIZE INTO WS-SHA-DATA
                END-STRING
                MOVE 1212 TO WS-SHA-LEN
            END-IF
        END-IF
    END-IF
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-SEAL-CALC WS-SHA-ERR
    IF WS-MF-SEAL-CALC NOT = WS-MF-SEAL-FILE
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest self-seal mismatch"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    *> The values are right. The file must also be these exact lines, in this order.
    MOVE SPACES TO WS-TXT WS-MF-PATH
    MOVE 1 TO WS-TXT-PTR
    IF WS-MF-VER = 1
        STRING "MF-VER|1" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
               "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-BUS-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
               "MF-SHA|MASTER|"  WS-MF-H-MAST X"0A" "MF-SHA|JOURNAL|" WS-MF-H-JRN  X"0A"
               "MF-SHA|HOLDS|"   WS-MF-H-HOLD X"0A" "MF-SHA|PENDING|" WS-MF-H-PEND X"0A"
               "MF-SHA|REJECTS|" WS-MF-H-REJ  X"0A" "MF-SHA|HTLC|"    WS-MF-H-HTLC X"0A"
               "MF-SHA|MERKLE|"  WS-MF-H-MERK X"0A" "MF-SHA|PQKEYS|"  WS-MF-H-PQ   X"0A"
               "MF-SHA|REPLAY|"  WS-MF-H-RPL  X"0A" "MF-SHA|SUMMARY|" WS-MF-H-SUM  X"0A"
               "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
            DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
    ELSE
        IF WS-MF-VER = 2
            STRING "MF-VER|2" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
                   "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-BUS-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
                   "MF-SHA|MASTER|"   WS-MF-H-MAST  X"0A" "MF-SHA|JOURNAL|"  WS-MF-H-JRN   X"0A"
                   "MF-SHA|HOLDS|"    WS-MF-H-HOLD  X"0A" "MF-SHA|PENDING|"  WS-MF-H-PEND  X"0A"
                   "MF-SHA|REJECTS|"  WS-MF-H-REJ   X"0A" "MF-SHA|HTLC|"     WS-MF-H-HTLC  X"0A"
                   "MF-SHA|MERKLE|"   WS-MF-H-MERK  X"0A" "MF-SHA|PQKEYS|"   WS-MF-H-PQ    X"0A"
                   "MF-SHA|REPLAY|"   WS-MF-H-RPL   X"0A" "MF-SHA|SUMMARY|"  WS-MF-H-SUM   X"0A"
                   "MF-SHA|RATES|"    WS-MF-H-RATES X"0A" "MF-SHA|FEES|"     WS-MF-H-FEES  X"0A"
                   "MF-SHA|STANDING|" WS-MF-H-STND  X"0A"
                   "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
                DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
        ELSE
            IF WS-MF-VER = 3
                STRING "MF-VER|3" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
                       "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-BUS-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
                       "MF-SHA|MASTER|"   WS-MF-H-MAST  X"0A" "MF-SHA|JOURNAL|"  WS-MF-H-JRN   X"0A"
                       "MF-SHA|HOLDS|"    WS-MF-H-HOLD  X"0A" "MF-SHA|PENDING|"  WS-MF-H-PEND  X"0A"
                       "MF-SHA|REJECTS|"  WS-MF-H-REJ   X"0A" "MF-SHA|HTLC|"     WS-MF-H-HTLC  X"0A"
                       "MF-SHA|MERKLE|"   WS-MF-H-MERK  X"0A" "MF-SHA|PQKEYS|"   WS-MF-H-PQ    X"0A"
                       "MF-SHA|REPLAY|"   WS-MF-H-RPL   X"0A" "MF-SHA|SUMMARY|"  WS-MF-H-SUM   X"0A"
                       "MF-SHA|RATES|"    WS-MF-H-RATES X"0A" "MF-SHA|FEES|"     WS-MF-H-FEES  X"0A"
                       "MF-SHA|STANDING|" WS-MF-H-STND  X"0A"
                       "MF-SHA|REPEAT|"   WS-MF-H-RPT   X"0A" "MF-SHA|GROUPS|"   WS-MF-H-GRP   X"0A"
                       "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
                    DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
            ELSE
                STRING "MF-VER|4" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
                       "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-BUS-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
                       "MF-SHA|MASTER|"   WS-MF-H-MAST  X"0A" "MF-SHA|JOURNAL|"  WS-MF-H-JRN   X"0A"
                       "MF-SHA|HOLDS|"    WS-MF-H-HOLD  X"0A" "MF-SHA|PENDING|"  WS-MF-H-PEND  X"0A"
                       "MF-SHA|REJECTS|"  WS-MF-H-REJ   X"0A" "MF-SHA|HTLC|"     WS-MF-H-HTLC  X"0A"
                       "MF-SHA|MERKLE|"   WS-MF-H-MERK  X"0A" "MF-SHA|PQKEYS|"   WS-MF-H-PQ    X"0A"
                       "MF-SHA|REPLAY|"   WS-MF-H-RPL   X"0A" "MF-SHA|SUMMARY|"  WS-MF-H-SUM   X"0A"
                       "MF-SHA|RATES|"    WS-MF-H-RATES X"0A" "MF-SHA|FEES|"     WS-MF-H-FEES  X"0A"
                       "MF-SHA|STANDING|" WS-MF-H-STND  X"0A"
                       "MF-SHA|REPEAT|"   WS-MF-H-RPT   X"0A" "MF-SHA|GROUPS|"   WS-MF-H-GRP   X"0A"
                       "MF-SHA|INBOX|"    WS-MF-H-INBOX X"0A"
                       "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
                    DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
            END-IF
        END-IF
    END-IF
    MOVE WS-MANIF-PATH TO WS-MF-PATH
    PERFORM COMPARE-TEXT
    IF WS-TXT-SAME = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Manifest is not in the fixed form"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF

    IF WS-MF-VER >= 2 AND WS-GEN-OK = 1
        PERFORM VERIFY-GEN-SCHEDULES
    END-IF

    IF WS-DECISIONS-OPT = 1 AND WS-GEN-OK = 1
        IF WS-MF-VER < 4
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: --decisions requires MF-VER|4 sealed inputs (found MF-VER|"
                    WS-MF-VER ")"
            MOVE 0 TO WS-GEN-OK
            PERFORM COUNT-FAILURE
        ELSE
            CALL "DECIDE-GEN" USING WS-GEN WS-BUS-DATE WS-DEC-OK WS-DEC-REASON
            IF WS-DEC-OK = 0
                DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Decision replay disagreed ("
                        FUNCTION TRIM(WS-DEC-REASON) ")"
                MOVE 0 TO WS-GEN-OK
                PERFORM COUNT-FAILURE
            END-IF
        END-IF
    END-IF
    .

*> Issue #29: Independently recompute standing orders, fees, and interest from sealed schedules
VERIFY-GEN-SCHEDULES.
    IF WS-SCH-ACCT-BAD = 1
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Master class or credit limit damaged"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-SCH-SYNTAX-BAD WS-RATE-CNT WS-FSCHED-CNT WS-STND-CNT WS-HTLC-CNT
    PERFORM LOAD-VER-RATES
    PERFORM LOAD-VER-FEES
    PERFORM LOAD-VER-STND
    PERFORM LOAD-VER-HTLC
    IF WS-SCH-SYNTAX-BAD = 1
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Schedule file rates/fees/standing is damaged"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF

    PERFORM SCAN-JRN-FOR-SCHEDULES
    PERFORM VERIFY-FEE-TOTALS
    PERFORM VERIFY-STANDING-ORDERS
    PERFORM VERIFY-NIGHTLY-INTEREST
    .

FIND-VER-ACCT.
    MOVE 0 TO WS-FIND-IDX
    PERFORM VARYING WS-SCH-K FROM 1 BY 1 UNTIL WS-SCH-K > WS-ACCT-CNT
        IF VA-ACCT-ID(WS-SCH-K) = WS-FIND-ACCT
            MOVE WS-SCH-K TO WS-FIND-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    .

LOAD-VER-RATES.
    MOVE SPACES TO WS-RATE-PATH
    STRING "master/rates.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-RATE-PATH
    MOVE WS-RATE-PATH TO WS-BLK-PATH
    PERFORM CHECK-LINES
    OPEN INPUT RATE-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-SCH-SYNTAX-BAD
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO RATE-SCHED-REC
        READ RATE-FILE INTO RATE-SCHED-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-FSTAT NOT = "00" OR RATE-SCHED-REC = SPACES OR WS-RATE-CNT >= 32
                    MOVE 1 TO WS-SCH-SYNTAX-BAD
                    EXIT PERFORM
                END-IF
                MOVE 0 TO WS-FIND-IDX
                IF RATE-OFFSET-ACCT IS NUMERIC
                    MOVE RATE-OFFSET-ACCT TO WS-FIND-ACCT
                    PERFORM FIND-VER-ACCT
                END-IF
                IF (RATE-TIER NOT = "OPER" AND RATE-TIER NOT = "RSRV" AND RATE-TIER NOT = "SYST")
                    OR (RATE-BAL-SIDE NOT = "C" AND RATE-BAL-SIDE NOT = "D")
                    OR RATE-ANNUAL IS NOT NUMERIC OR RATE-OFFSET-ACCT IS NOT NUMERIC
                    OR WS-FIND-IDX = 0 OR RATE-OFFSET-ACCT = 29000000
                    MOVE 1 TO WS-SCH-SYNTAX-BAD
                    EXIT PERFORM
                END-IF
                ADD 1 TO WS-RATE-CNT
                MOVE RATE-TIER        TO WR-TIER(WS-RATE-CNT)
                MOVE RATE-BAL-SIDE    TO WR-BAL-SIDE(WS-RATE-CNT)
                MOVE RATE-ANNUAL      TO WR-ANNUAL(WS-RATE-CNT)
                MOVE RATE-OFFSET-ACCT TO WR-OFFSET-ACCT(WS-RATE-CNT)
        END-READ
        IF WS-FSTAT(1:1) > "1"
            MOVE 1 TO WS-SCH-SYNTAX-BAD
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE RATE-FILE
    .

LOAD-VER-FEES.
    MOVE SPACES TO WS-FEE-PATH
    STRING "master/fees.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-FEE-PATH
    MOVE WS-FEE-PATH TO WS-BLK-PATH
    PERFORM CHECK-LINES
    OPEN INPUT FEE-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-SCH-SYNTAX-BAD
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO FEE-SCHED-REC
        READ FEE-FILE INTO FEE-SCHED-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-FSTAT NOT = "00" OR FEE-SCHED-REC = SPACES OR WS-FSCHED-CNT >= 16
                    MOVE 1 TO WS-SCH-SYNTAX-BAD
                    EXIT PERFORM
                END-IF
                MOVE 0 TO WS-CFG-OK WS-CFG-WEIGHT
                IF FEE-FLAT-AMT IS NUMERIC AND FEE-BPS-RATE IS NUMERIC
                    AND FEE-MIN-AMT IS NUMERIC AND FEE-MAX-AMT IS NUMERIC
                    AND FEE-SPLIT-CNT IS NUMERIC AND FEE-SPLIT-CNT >= 1
                    AND FEE-SPLIT-CNT <= 3
                    AND (FEE-TXN-CODE = "XFR" OR FEE-TXN-CODE = "HLD")
                    MOVE 1 TO WS-CFG-OK
                    PERFORM VARYING WS-SCH-M FROM 1 BY 1 UNTIL WS-SCH-M > FEE-SPLIT-CNT
                        IF FEE-SPLIT-ACCT(WS-SCH-M) IS NOT NUMERIC
                            OR FEE-SPLIT-WT(WS-SCH-M) IS NOT NUMERIC
                            MOVE 0 TO WS-CFG-OK
                        ELSE
                            MOVE FEE-SPLIT-ACCT(WS-SCH-M) TO WS-FIND-ACCT
                            PERFORM FIND-VER-ACCT
                            IF WS-FIND-IDX = 0 OR FEE-SPLIT-ACCT(WS-SCH-M) = 29000000
                                MOVE 0 TO WS-CFG-OK
                            END-IF
                            ADD FEE-SPLIT-WT(WS-SCH-M) TO WS-CFG-WEIGHT
                        END-IF
                    END-PERFORM
                    IF WS-CFG-WEIGHT = 0 MOVE 0 TO WS-CFG-OK END-IF
                END-IF
                IF WS-CFG-OK = 0
                    MOVE 1 TO WS-SCH-SYNTAX-BAD
                    EXIT PERFORM
                END-IF
                ADD 1 TO WS-FSCHED-CNT
                MOVE FEE-TXN-CODE  TO WF-TXN-CODE(WS-FSCHED-CNT)
                MOVE FEE-FLAT-AMT  TO WF-MNY-FLAT-FEE(WS-FSCHED-CNT)
                MOVE FEE-BPS-RATE  TO WF-BPS-RATE(WS-FSCHED-CNT)
                MOVE FEE-MIN-AMT   TO WF-MNY-MIN-FEE(WS-FSCHED-CNT)
                MOVE FEE-MAX-AMT   TO WF-MNY-MAX-FEE(WS-FSCHED-CNT)
                MOVE FEE-SPLIT-CNT TO WF-SPLIT-CNT(WS-FSCHED-CNT)
                PERFORM VARYING WS-SCH-M FROM 1 BY 1 UNTIL WS-SCH-M > FEE-SPLIT-CNT
                    MOVE FEE-SPLIT-ACCT(WS-SCH-M) TO WF-SPLIT-ACCT(WS-FSCHED-CNT, WS-SCH-M)
                    MOVE FEE-SPLIT-WT(WS-SCH-M)   TO WF-SPLIT-WT(WS-FSCHED-CNT, WS-SCH-M)
                END-PERFORM
        END-READ
        IF WS-FSTAT(1:1) > "1"
            MOVE 1 TO WS-SCH-SYNTAX-BAD
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE FEE-FILE
    .

LOAD-VER-STND.
    MOVE SPACES TO WS-STND-PATH
    STRING "master/standing.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-STND-PATH
    MOVE WS-STND-PATH TO WS-BLK-PATH
    PERFORM CHECK-LINES
    OPEN INPUT STND-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-SCH-SYNTAX-BAD
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO STND-SCHED-REC
        READ STND-FILE INTO STND-SCHED-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-FSTAT NOT = "00" OR STND-SCHED-REC = SPACES OR WS-STND-CNT >= 64
                    MOVE 1 TO WS-SCH-SYNTAX-BAD
                    EXIT PERFORM
                END-IF
                MOVE 0 TO WS-CFG-OK
                IF STND-RULE = "DAILY" AND STND-DR-ACCT IS NUMERIC
                    AND STND-CR-ACCT IS NUMERIC AND STND-AMOUNT IS NUMERIC
                    AND STND-DR-ACCT NOT = 29000000 AND STND-CR-ACCT NOT = 29000000
                    MOVE STND-DR-ACCT TO WS-FIND-ACCT
                    PERFORM FIND-VER-ACCT
                    IF WS-FIND-IDX > 0
                        MOVE STND-CR-ACCT TO WS-FIND-ACCT
                        PERFORM FIND-VER-ACCT
                    END-IF
                    IF WS-FIND-IDX > 0 MOVE 1 TO WS-CFG-OK END-IF
                END-IF
                IF WS-CFG-OK = 0
                    MOVE 1 TO WS-SCH-SYNTAX-BAD
                    EXIT PERFORM
                END-IF
                ADD 1 TO WS-STND-CNT
                MOVE STND-ID      TO WST-ID(WS-STND-CNT)
                MOVE STND-RULE    TO WST-RULE(WS-STND-CNT)
                MOVE STND-DR-ACCT TO WST-DR-ACCT(WS-STND-CNT)
                MOVE STND-CR-ACCT TO WST-CR-ACCT(WS-STND-CNT)
                MOVE STND-AMOUNT  TO WST-MNY-AMT(WS-STND-CNT)
        END-READ
        IF WS-FSTAT(1:1) > "1"
            MOVE 1 TO WS-SCH-SYNTAX-BAD
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE STND-FILE
    .

LOAD-VER-HTLC.
    MOVE SPACES TO WS-HTLC-PATH
    STRING "master/htlc.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-HTLC-PATH
    MOVE WS-HTLC-PATH TO WS-BLK-PATH
    PERFORM CHECK-LINES
    OPEN INPUT HTLC-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-SCH-SYNTAX-BAD
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO FD-HTLC-REC
        READ HTLC-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-HTLC-REC NOT = SPACES AND WS-HTLC-CNT < 256
                    ADD 1 TO WS-HTLC-CNT
                    MOVE FD-HTLC-REC(1:12) TO WHT-ID(WS-HTLC-CNT)
                END-IF
        END-READ
    END-PERFORM
    CLOSE HTLC-FILE
    .

SCAN-JRN-FOR-SCHEDULES.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        MOVE VA-MNY-OPEN-BAL(WS-I) TO VA-MNY-PRE-STND(WS-I) VA-MNY-PRE-INT(WS-I)
    END-PERFORM
    MOVE 0 TO WS-STND-ACT-CNT WS-STND-BAD WS-INT-ACT-CNT WS-INT-BAD
              WS-FCHK-BAD WS-LAST-TXN-VALID WS-LAST-TXN-ACCT
              WS-FCR-EXP-CNT WS-FCR-ACT-CNT
    PERFORM VARYING WS-SCH-M FROM 1 BY 1 UNTIL WS-SCH-M > 16
        MOVE 0 TO WS-FACC-EXP(WS-SCH-M) WS-FACC-ACT(WS-SCH-M)
    END-PERFORM

    OPEN INPUT JRN-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-FCHK-BAD WS-STND-BAD WS-INT-BAD
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ JRN-FILE INTO JRN-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF JRN-ACCT-ID NOT = WS-LAST-TXN-ACCT
                    MOVE 0 TO WS-LAST-TXN-VALID
                    MOVE JRN-ACCT-ID TO WS-LAST-TXN-ACCT
                END-IF

                MOVE JRN-AMOUNT TO WS-MNY-LEG
                IF JRN-SIGN = "-"
                    SUBTRACT WS-MNY-LEG FROM 0 GIVING WS-MNY-LEG
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-SUBTRACT
                END-IF
                MOVE JRN-ACCT-ID TO WS-FIND-ACCT
                PERFORM FIND-VER-ACCT
                IF WS-FIND-IDX > 0
                    IF JRN-SOURCE NOT = "INTR"
                        ADD WS-MNY-LEG TO VA-MNY-PRE-INT(WS-FIND-IDX)
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-ADD
                    END-IF
                    IF JRN-SOURCE NOT = "INTR" AND JRN-SOURCE NOT = "STND"
                        AND NOT (JRN-SOURCE = "ESCR" AND JRN-TXN-CODE = "EXP")
                        ADD WS-MNY-LEG TO VA-MNY-PRE-STND(WS-FIND-IDX)
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-ADD
                    END-IF
                END-IF

                *> Track adjacent fee-eligible debit legs (XFR / HLD) on this account
                IF (JRN-SOURCE = "INBX" AND JRN-TXN-CODE = "XFR" AND JRN-SIGN = "+")
                    OR (JRN-SOURCE = "ESCR" AND JRN-TXN-CODE = "HLD" AND JRN-SIGN = "+")
                    MOVE 1             TO WS-LAST-TXN-VALID
                    MOVE JRN-ENTRY-SEQ TO WS-LAST-TXN-SEQ
                    MOVE JRN-TXN-CODE  TO WS-LAST-TXN-CODE
                    MOVE JRN-TXN-REF   TO WS-LAST-TXN-REF
                    MOVE JRN-AGENT-ID  TO WS-LAST-TXN-AGENT
                    MOVE JRN-AMOUNT    TO WS-LAST-TXN-MNY-AMT
                END-IF

                *> Check FEE rows
                IF JRN-SOURCE = "FEE " OR JRN-TXN-CODE = "FEE"
                    PERFORM CHECK-JRN-FEE-ROW
                END-IF

                *> Collect STND rows
                IF JRN-SOURCE = "STND" OR JRN-TXN-CODE = "STD"
                    IF JRN-SOURCE NOT = "STND" OR JRN-TXN-CODE NOT = "STD"
                        OR JRN-AGENT-ID NOT = "SYSTEM"
                        OR JRN-COUNTER-ACCT IS NOT NUMERIC
                        OR WS-STND-ACT-CNT >= 128
                        MOVE 1 TO WS-STND-BAD
                    ELSE
                        ADD 1 TO WS-STND-ACT-CNT
                        MOVE JRN-TXN-REF      TO WSA-REF(WS-STND-ACT-CNT)
                        MOVE JRN-ACCT-ID      TO WSA-ACCT(WS-STND-ACT-CNT)
                        MOVE JRN-COUNTER-ACCT TO WSA-COUNTER(WS-STND-ACT-CNT)
                        MOVE JRN-SIGN         TO WSA-SIGN(WS-STND-ACT-CNT)
                        MOVE JRN-AMOUNT       TO WSA-MNY-AMT(WS-STND-ACT-CNT)
                    END-IF
                END-IF

                *> Collect INTR rows
                IF JRN-SOURCE = "INTR" OR JRN-TXN-CODE = "INT"
                    IF JRN-SOURCE NOT = "INTR" OR JRN-TXN-CODE NOT = "INT"
                        OR JRN-TXN-REF NOT = "INT-ACCRUAL"
                        OR JRN-AGENT-ID NOT = "SYSTEM"
                        OR JRN-COUNTER-ACCT IS NOT NUMERIC
                        OR WS-INT-ACT-CNT >= 512
                        MOVE 1 TO WS-INT-BAD
                    ELSE
                        ADD 1 TO WS-INT-ACT-CNT
                        MOVE JRN-ACCT-ID      TO WIA-ACCT(WS-INT-ACT-CNT)
                        MOVE JRN-COUNTER-ACCT TO WIA-COUNTER(WS-INT-ACT-CNT)
                        MOVE JRN-SIGN         TO WIA-SIGN(WS-INT-ACT-CNT)
                        MOVE JRN-AMOUNT       TO WIA-MNY-AMT(WS-INT-ACT-CNT)
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE JRN-FILE
    .

CHECK-JRN-FEE-ROW.
    IF JRN-SOURCE NOT = "FEE " OR JRN-TXN-CODE NOT = "FEE"
        OR JRN-COUNTER-ACCT IS NOT NUMERIC
        MOVE 1 TO WS-FCHK-BAD
        EXIT PARAGRAPH
    END-IF
    IF JRN-SIGN = "-"
        MOVE JRN-ENTRY-SEQ    TO WS-FLEG-SEQ
        MOVE JRN-ACCT-ID      TO WS-FLEG-ACCT
        MOVE JRN-COUNTER-ACCT TO WS-FLEG-CNTR
        MOVE JRN-TXN-REF      TO WS-FLEG-REF
        MOVE JRN-AGENT-ID     TO WS-FLEG-AGENT
        MOVE JRN-AMOUNT       TO WS-FLEG-VAL-D
        MOVE "A"              TO WS-ACC-SIDE
        PERFORM ACCUM-FEE-CREDIT-LEG
        ADD 1 TO WS-FCR-ACT-CNT
        EXIT PARAGRAPH
    END-IF

    *> Fee debit leg (+): must match immediately preceding XFR/HLD debit leg on this account
    IF WS-LAST-TXN-VALID = 0
        OR JRN-ENTRY-SEQ NOT = WS-LAST-TXN-SEQ + 2
        OR JRN-TXN-REF NOT = WS-LAST-TXN-REF
        OR JRN-AGENT-ID NOT = WS-LAST-TXN-AGENT
        OR JRN-AGENT-ID = "OPERATOR"
        MOVE 1 TO WS-FCHK-BAD
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-LAST-TXN-VALID

    IF WS-LAST-TXN-CODE = "HLD"
        MOVE 0 TO WS-IS-HTLC
        PERFORM VARYING WS-SCH-K FROM 1 BY 1 UNTIL WS-SCH-K > WS-HTLC-CNT
            IF WHT-ID(WS-SCH-K) = WS-LAST-TXN-REF
                MOVE 1 TO WS-IS-HTLC
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF WS-IS-HTLC = 1
            MOVE 1 TO WS-FCHK-BAD
            EXIT PARAGRAPH
        END-IF
    END-IF

    MOVE 0 TO WS-FSCHED-IDX
    PERFORM VARYING WS-SCH-K FROM 1 BY 1 UNTIL WS-SCH-K > WS-FSCHED-CNT
        IF WF-TXN-CODE(WS-SCH-K) = WS-LAST-TXN-CODE
            MOVE WS-SCH-K TO WS-FSCHED-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-FSCHED-IDX = 0
        MOVE 1 TO WS-FCHK-BAD
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-MNY-FEE-CALC WS-MATH-ERR
    CALL "MATH-FEE" USING WS-LAST-TXN-MNY-AMT
                          WF-MNY-FLAT-FEE(WS-FSCHED-IDX)
                          WF-BPS-RATE(WS-FSCHED-IDX)
                          WF-MNY-MIN-FEE(WS-FSCHED-IDX)
                          WF-MNY-MAX-FEE(WS-FSCHED-IDX)
                          WS-MNY-FEE-CALC
                          WS-MATH-ERR
    IF WS-MATH-ERR NOT = 0 OR WS-MNY-FEE-CALC <= 0
        OR JRN-AMOUNT NOT = WS-MNY-FEE-CALC
        OR JRN-COUNTER-ACCT NOT = WF-SPLIT-ACCT(WS-FSCHED-IDX, 1)
        MOVE 1 TO WS-FCHK-BAD
        EXIT PARAGRAPH
    END-IF

    MOVE WF-SPLIT-CNT(WS-FSCHED-IDX) TO WS-SPLIT-CNT
    PERFORM VARYING WS-SCH-K FROM 1 BY 1 UNTIL WS-SCH-K > WS-SPLIT-CNT
        MOVE WF-SPLIT-ACCT(WS-FSCHED-IDX, WS-SCH-K) TO WS-SP-ACCT(WS-SCH-K)
        MOVE WF-SPLIT-WT(WS-FSCHED-IDX, WS-SCH-K)   TO WS-SP-WT(WS-SCH-K)
        MOVE 0                                      TO WS-SP-MNY-SHARE(WS-SCH-K)
    END-PERFORM
    MOVE 0 TO WS-MATH-ERR
    CALL "MATH-SPLIT" USING WS-MNY-FEE-CALC WS-SPLIT-CNT WS-SPLIT-TBL WS-MATH-ERR
    IF WS-MATH-ERR NOT = 0
        MOVE 1 TO WS-FCHK-BAD
        EXIT PARAGRAPH
    END-IF

    MOVE JRN-ENTRY-SEQ TO WS-FLEG-SEQ
    PERFORM VARYING WS-SCH-K FROM 1 BY 1 UNTIL WS-SCH-K > WS-SPLIT-CNT
        IF WS-SP-MNY-SHARE(WS-SCH-K) > 0
            ADD 1 TO WS-FLEG-SEQ
            MOVE WS-SP-ACCT(WS-SCH-K)      TO WS-FLEG-ACCT
            MOVE JRN-ACCT-ID               TO WS-FLEG-CNTR
            MOVE JRN-TXN-REF               TO WS-FLEG-REF
            MOVE JRN-AGENT-ID              TO WS-FLEG-AGENT
            MOVE WS-SP-MNY-SHARE(WS-SCH-K) TO WS-FLEG-VAL-D
            MOVE "E"                       TO WS-ACC-SIDE
            PERFORM ACCUM-FEE-CREDIT-LEG
            ADD 1 TO WS-FCR-EXP-CNT
        END-IF
    END-PERFORM
    .

ACCUM-FEE-CREDIT-LEG.
    MOVE SPACES TO WS-FLEG-STR
    STRING "FEE-LEG|" WS-FLEG-SEQ "|" WS-FLEG-ACCT "|" WS-FLEG-CNTR "|"
           WS-FLEG-REF "|" WS-FLEG-AGENT "|" WS-FLEG-VAL-D
        DELIMITED BY SIZE INTO WS-FLEG-STR
    END-STRING
    MOVE "M" TO WS-SHA-MODE
    MOVE WS-FLEG-STR TO WS-SHA-DATA
    MOVE 74 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-FLEG-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE 1 TO WS-FCHK-BAD
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-SCH-M FROM 1 BY 1 UNTIL WS-SCH-M > 16
        MOVE 0 TO WS-FACC-LIMB
        COMPUTE WS-FACC-POS = (WS-SCH-M - 1) * 4 + 1
        PERFORM VARYING WS-SCH-C FROM 0 BY 1 UNTIL WS-SCH-C > 3
            MOVE WS-FLEG-HASH(WS-FACC-POS + WS-SCH-C:1) TO WS-HEX-CH
            IF WS-HEX-CH >= "0" AND WS-HEX-CH <= "9"
                COMPUTE WS-HEX-DIG = FUNCTION ORD(WS-HEX-CH) - FUNCTION ORD("0")
            ELSE
                COMPUTE WS-HEX-DIG = FUNCTION ORD(WS-HEX-CH) - FUNCTION ORD("a") + 10
            END-IF
            COMPUTE WS-FACC-LIMB = WS-FACC-LIMB * 16 + WS-HEX-DIG
        END-PERFORM
        IF WS-ACC-SIDE = "E"
            ADD WS-FACC-LIMB TO WS-FACC-EXP(WS-SCH-M)
        ELSE
            ADD WS-FACC-LIMB TO WS-FACC-ACT(WS-SCH-M)
        END-IF
    END-PERFORM
    .

VERIFY-FEE-TOTALS.
    IF WS-FCR-EXP-CNT NOT = WS-FCR-ACT-CNT
        MOVE 1 TO WS-FCHK-BAD
    END-IF
    PERFORM VARYING WS-SCH-M FROM 1 BY 1 UNTIL WS-SCH-M > 16
        IF WS-FACC-EXP(WS-SCH-M) NOT = WS-FACC-ACT(WS-SCH-M)
            MOVE 1 TO WS-FCHK-BAD
        END-IF
    END-PERFORM
    IF WS-FCHK-BAD = 1
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Fee mismatch against sealed fee schedule"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    .

VERIFY-STANDING-ORDERS.
    MOVE 0 TO WS-STND-EXP-CNT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STND-CNT
        IF FUNCTION TRIM(WST-RULE(WS-I)) = "DAILY" AND WST-MNY-AMT(WS-I) > 0
            MOVE WST-DR-ACCT(WS-I) TO WS-FIND-ACCT
            PERFORM FIND-VER-ACCT
            MOVE WS-FIND-IDX TO WS-DR-IDX
            MOVE WST-CR-ACCT(WS-I) TO WS-FIND-ACCT
            PERFORM FIND-VER-ACCT
            MOVE WS-FIND-IDX TO WS-CR-IDX
            IF WS-DR-IDX > 0 AND WS-CR-IDX > 0
                AND VA-STATUS(WS-DR-IDX) = "A"
                AND VA-STATUS(WS-CR-IDX) = "A"
                ADD VA-MNY-PRE-STND(WS-DR-IDX) WST-MNY-AMT(WS-I) GIVING WS-MNY-PROJ-BAL
                    ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-PROJ-BAL
                END-ADD
                IF VA-CLASS(WS-DR-IDX) = 2 AND WS-MNY-PROJ-BAL > VA-MNY-CREDIT-LIMIT(WS-DR-IDX)
                    EXIT PERFORM CYCLE
                END-IF
                ADD 1 TO WS-STND-EXP-CNT
                MOVE WST-ID(WS-I)      TO WSE-REF(WS-STND-EXP-CNT)
                MOVE WST-DR-ACCT(WS-I) TO WSE-ACCT(WS-STND-EXP-CNT)
                MOVE WST-CR-ACCT(WS-I) TO WSE-COUNTER(WS-STND-EXP-CNT)
                MOVE "+"               TO WSE-SIGN(WS-STND-EXP-CNT)
                MOVE WST-MNY-AMT(WS-I) TO WSE-MNY-AMT(WS-STND-EXP-CNT)
                MOVE 0                 TO WSE-USED(WS-STND-EXP-CNT)

                ADD 1 TO WS-STND-EXP-CNT
                MOVE WST-ID(WS-I)      TO WSE-REF(WS-STND-EXP-CNT)
                MOVE WST-CR-ACCT(WS-I) TO WSE-ACCT(WS-STND-EXP-CNT)
                MOVE WST-DR-ACCT(WS-I) TO WSE-COUNTER(WS-STND-EXP-CNT)
                MOVE "-"               TO WSE-SIGN(WS-STND-EXP-CNT)
                MOVE WST-MNY-AMT(WS-I) TO WSE-MNY-AMT(WS-STND-EXP-CNT)
                MOVE 0                 TO WSE-USED(WS-STND-EXP-CNT)

                ADD WST-MNY-AMT(WS-I) TO VA-MNY-PRE-STND(WS-DR-IDX)
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                SUBTRACT WST-MNY-AMT(WS-I) FROM VA-MNY-PRE-STND(WS-CR-IDX)
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-SUBTRACT
            END-IF
        END-IF
    END-PERFORM

    IF WS-STND-ACT-CNT NOT = WS-STND-EXP-CNT
        MOVE 1 TO WS-STND-BAD
    END-IF
    IF WS-STND-BAD = 0
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-STND-ACT-CNT OR WS-STND-BAD = 1
            MOVE 0 TO WS-MATCHED
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-STND-EXP-CNT
                IF WSE-USED(WS-J) = 0
                    AND WSE-REF(WS-J)     = WSA-REF(WS-I)
                    AND WSE-ACCT(WS-J)    = WSA-ACCT(WS-I)
                    AND WSE-COUNTER(WS-J) = WSA-COUNTER(WS-I)
                    AND WSE-SIGN(WS-J)    = WSA-SIGN(WS-I)
                    AND WSE-MNY-AMT(WS-J) = WSA-MNY-AMT(WS-I)
                    MOVE 1 TO WSE-USED(WS-J) WS-MATCHED
                    EXIT PERFORM
                END-IF
            END-PERFORM
            IF WS-MATCHED = 0 MOVE 1 TO WS-STND-BAD END-IF
        END-PERFORM
    END-IF
    IF WS-STND-BAD = 1
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Standing order mismatch against sealed standing schedule"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    .

VERIFY-NIGHTLY-INTEREST.
    MOVE 0 TO WS-INT-EXP-CNT
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
        IF (VA-STATUS(WS-I) = "A" OR VA-STATUS(WS-I) = "F")
            AND VA-MNY-PRE-INT(WS-I) NOT = 0
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-RATE-CNT
                IF WR-TIER(WS-J) = VA-TIER(WS-I)
                    AND ((WR-BAL-SIDE(WS-J) = "C" AND VA-MNY-PRE-INT(WS-I) < 0)
                      OR (WR-BAL-SIDE(WS-J) = "D" AND VA-MNY-PRE-INT(WS-I) > 0))
                    MOVE 0 TO WS-MNY-INT-OUT WS-MATH-ERR
                    MOVE 1 TO WS-INT-DAYS
                    CALL "MATH-INTEREST" USING VA-MNY-PRE-INT(WS-I)
                                               WR-ANNUAL(WS-J)
                                               WS-INT-DAYS
                                               WS-MNY-INT-OUT
                                               WS-MATH-ERR
                    IF WS-MATH-ERR NOT = 0
                        MOVE 1 TO WS-INT-BAD
                        EXIT PERFORM
                    END-IF
                    IF WS-MNY-INT-OUT NOT = 0
                        MOVE WR-OFFSET-ACCT(WS-J) TO WS-FIND-ACCT
                        PERFORM FIND-VER-ACCT
                        MOVE WS-FIND-IDX TO WS-OFF-IDX
                        IF WS-MNY-INT-OUT < 0
                            SUBTRACT WS-MNY-INT-OUT FROM 0 GIVING WS-MNY-ABS-INT
                                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                            END-SUBTRACT
                            ADD 1 TO WS-INT-EXP-CNT
                            MOVE WR-OFFSET-ACCT(WS-J) TO WIE-ACCT(WS-INT-EXP-CNT)
                            MOVE VA-ACCT-ID(WS-I)     TO WIE-COUNTER(WS-INT-EXP-CNT)
                            MOVE "+"                  TO WIE-SIGN(WS-INT-EXP-CNT)
                            MOVE WS-MNY-ABS-INT       TO WIE-MNY-AMT(WS-INT-EXP-CNT)
                            MOVE 0                    TO WIE-USED(WS-INT-EXP-CNT)

                            ADD 1 TO WS-INT-EXP-CNT
                            MOVE VA-ACCT-ID(WS-I)     TO WIE-ACCT(WS-INT-EXP-CNT)
                            MOVE WR-OFFSET-ACCT(WS-J) TO WIE-COUNTER(WS-INT-EXP-CNT)
                            MOVE "-"                  TO WIE-SIGN(WS-INT-EXP-CNT)
                            MOVE WS-MNY-ABS-INT       TO WIE-MNY-AMT(WS-INT-EXP-CNT)
                            MOVE 0                    TO WIE-USED(WS-INT-EXP-CNT)

                            IF WS-OFF-IDX > 0
                                ADD WS-MNY-ABS-INT TO VA-MNY-PRE-INT(WS-OFF-IDX)
                                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                                END-ADD
                            END-IF
                            SUBTRACT WS-MNY-ABS-INT FROM VA-MNY-PRE-INT(WS-I)
                                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                            END-SUBTRACT
                        ELSE
                            ADD 1 TO WS-INT-EXP-CNT
                            MOVE VA-ACCT-ID(WS-I)     TO WIE-ACCT(WS-INT-EXP-CNT)
                            MOVE WR-OFFSET-ACCT(WS-J) TO WIE-COUNTER(WS-INT-EXP-CNT)
                            MOVE "+"                  TO WIE-SIGN(WS-INT-EXP-CNT)
                            MOVE WS-MNY-INT-OUT       TO WIE-MNY-AMT(WS-INT-EXP-CNT)
                            MOVE 0                    TO WIE-USED(WS-INT-EXP-CNT)

                            ADD 1 TO WS-INT-EXP-CNT
                            MOVE WR-OFFSET-ACCT(WS-J) TO WIE-ACCT(WS-INT-EXP-CNT)
                            MOVE VA-ACCT-ID(WS-I)     TO WIE-COUNTER(WS-INT-EXP-CNT)
                            MOVE "-"                  TO WIE-SIGN(WS-INT-EXP-CNT)
                            MOVE WS-MNY-INT-OUT       TO WIE-MNY-AMT(WS-INT-EXP-CNT)
                            MOVE 0                    TO WIE-USED(WS-INT-EXP-CNT)

                            ADD WS-MNY-INT-OUT TO VA-MNY-PRE-INT(WS-I)
                                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                            END-ADD
                            IF WS-OFF-IDX > 0
                                SUBTRACT WS-MNY-INT-OUT FROM VA-MNY-PRE-INT(WS-OFF-IDX)
                                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                                END-SUBTRACT
                            END-IF
                        END-IF
                    END-IF
                    EXIT PERFORM
                END-IF
            END-PERFORM
        END-IF
    END-PERFORM

    IF WS-INT-ACT-CNT NOT = WS-INT-EXP-CNT
        MOVE 1 TO WS-INT-BAD
    END-IF
    IF WS-INT-BAD = 0
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-INT-ACT-CNT OR WS-INT-BAD = 1
            MOVE 0 TO WS-MATCHED
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-INT-EXP-CNT
                IF WIE-USED(WS-J) = 0
                    AND WIE-ACCT(WS-J)    = WIA-ACCT(WS-I)
                    AND WIE-COUNTER(WS-J) = WIA-COUNTER(WS-I)
                    AND WIE-SIGN(WS-J)    = WIA-SIGN(WS-I)
                    AND WIE-MNY-AMT(WS-J) = WIA-MNY-AMT(WS-I)
                    MOVE 1 TO WIE-USED(WS-J) WS-MATCHED
                    EXIT PERFORM
                END-IF
            END-PERFORM
            IF WS-MATCHED = 0 MOVE 1 TO WS-INT-BAD END-IF
        END-PERFORM
    END-IF
    IF WS-INT-BAD = 1
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Interest mismatch against sealed rate schedule"
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    .

CHECK-MF-FILE-HASH.
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA WS-MF-ACT-HASH
    MOVE WS-MF-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-MF-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-ACT-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        *> A manifest could name any stand-in value, so a missing file always fails
        MOVE ALL "X" TO WS-MF-ACT-HASH
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot read " FUNCTION TRIM(WS-MF-PATH)
        MOVE 0 TO WS-GEN-OK
        PERFORM COUNT-FAILURE
    END-IF
    .

INSERT-VER-ACCT-FROM-JRN.
    COMPUTE WS-INS-POS = WS-ACCT-CNT + 1
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-ACCT-CNT
        IF VA-ACCT-ID(WS-J) > JRN-ACCT-ID
            MOVE WS-J TO WS-INS-POS
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM VARYING WS-SHFT FROM WS-ACCT-CNT BY -1 UNTIL WS-SHFT < WS-INS-POS
        MOVE WS-ACCT-ITEM(WS-SHFT) TO WS-ACCT-ITEM(WS-SHFT + 1)
    END-PERFORM
    ADD 1 TO WS-ACCT-CNT
    MOVE JRN-ACCT-ID TO VA-ACCT-ID(WS-INS-POS)
    MOVE 0           TO VA-MNY-EXP-BAL(WS-INS-POS)
    MOVE 0           TO VA-MNY-OPEN-BAL(WS-INS-POS)
    .

*> Issue #34: Read and authenticate this verifier's own verdict file.
LOAD-VERDICT.
    MOVE 0 TO WS-VRD-PRESENT WS-VRD-OK WS-VRD-VER-MISMATCH
    MOVE SPACES TO WS-VRD-LINE1 WS-VRD-LINE2 WS-VRD-SEAL-FILE WS-VRD-SEAL-CALC
    OPEN INPUT VRD-FILE
    IF WS-FSTAT = "35"
        EXIT PARAGRAPH
    END-IF
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot open verdict file " FUNCTION TRIM(WS-VRD-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE 1 TO WS-VRD-PRESENT
    MOVE SPACES TO FD-VRD-REC
    READ VRD-FILE
        AT END
            CLOSE VRD-FILE
            DISPLAY "VERIFY FAIL: Malformed or tampered verdict file " FUNCTION TRIM(WS-VRD-PATH)
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-READ
    IF WS-FSTAT = "00" AND FD-VRD-REC(304:) = SPACES
        MOVE FD-VRD-REC(1:303) TO WS-VRD-LINE1
        MOVE SPACES TO FD-VRD-REC
        READ VRD-FILE
            AT END MOVE "10" TO WS-FSTAT
        END-READ
        IF WS-FSTAT = "00" AND FD-VRD-REC(74:) = SPACES
            MOVE FD-VRD-REC(1:73) TO WS-VRD-LINE2
            READ VRD-FILE
                AT END MOVE 1 TO WS-VRD-OK
                NOT AT END MOVE 0 TO WS-VRD-OK
            END-READ
        END-IF
    END-IF
    CLOSE VRD-FILE

    IF WS-VRD-OK = 1
        IF WS-VRD-LINE1(1:11) NOT = "VERDICT-V1|"
            OR WS-VRD-LINE1(12:4) IS NOT NUMERIC
            OR WS-VRD-LINE1(16:1) NOT = "|"
            OR WS-VRD-LINE1(17:8) IS NOT NUMERIC
            OR WS-VRD-LINE1(25:1) NOT = "|"
            OR WS-VRD-LINE1(90:1) NOT = "|"
            OR WS-VRD-LINE1(155:1) NOT = "|"
            OR WS-VRD-LINE1(220:1) NOT = "|"
            OR WS-VRD-LINE1(285:1) NOT = "|"
            OR (WS-VRD-LINE1(286:1) NOT = "0" AND WS-VRD-LINE1(286:1) NOT = "1")
            OR (WS-VRD-LINE1(287:1) NOT = "0" AND WS-VRD-LINE1(287:1) NOT = "1")
            OR (WS-VRD-LINE1(288:1) NOT = "0" AND WS-VRD-LINE1(288:1) NOT = "1")
            OR (WS-VRD-LINE1(289:1) NOT = "0" AND WS-VRD-LINE1(289:1) NOT = "1"
                AND WS-VRD-LINE1(289:1) NOT = "2" AND WS-VRD-LINE1(289:1) NOT = "3")
            OR WS-VRD-LINE1(290:1) NOT = "|"
            OR WS-VRD-LINE1(291:4) IS NOT NUMERIC
            OR WS-VRD-LINE1(295:1) NOT = "|"
            OR FUNCTION LENGTH(FUNCTION TRIM(WS-VRD-LINE1(296:8))) NOT = 8
            OR WS-VRD-LINE2(1:9) NOT = "VRD-SEAL|"
            MOVE 0 TO WS-VRD-OK
        END-IF
    END-IF

    IF WS-VRD-OK = 1
        MOVE WS-VRD-LINE1(12:4)  TO WS-VRD-GEN
        MOVE WS-VRD-LINE1(17:8)  TO WS-VRD-DATE
        MOVE WS-VRD-LINE1(26:64) TO WS-VRD-CHAIN
        MOVE WS-VRD-LINE1(91:64) TO WS-VRD-HIST
        MOVE WS-VRD-LINE1(156:64) TO WS-VRD-MAST
        MOVE WS-VRD-LINE1(221:64) TO WS-VRD-SEAL
        MOVE WS-VRD-LINE1(286:4) TO WS-VRD-FLAGS
        MOVE WS-VRD-LINE1(291:4) TO WS-VRD-NOMANIF
        MOVE WS-VRD-LINE1(296:8) TO WS-VRD-VER
        MOVE WS-VRD-LINE2(10:64) TO WS-VRD-SEAL-FILE

        MOVE "D" TO WS-HEX-MODE
        MOVE 32 TO WS-HEX-LEN
        MOVE WS-VRD-CHAIN TO WS-HEX-TEXT
        CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
        IF WS-HEX-ERR NOT = 0 MOVE 0 TO WS-VRD-OK END-IF
        MOVE WS-VRD-HIST TO WS-HEX-TEXT
        CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
        IF WS-HEX-ERR NOT = 0 MOVE 0 TO WS-VRD-OK END-IF
        MOVE WS-VRD-MAST TO WS-HEX-TEXT
        CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
        IF WS-HEX-ERR NOT = 0 MOVE 0 TO WS-VRD-OK END-IF
        MOVE WS-VRD-SEAL TO WS-HEX-TEXT
        CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
        IF WS-HEX-ERR NOT = 0 MOVE 0 TO WS-VRD-OK END-IF
    END-IF

    IF WS-VRD-OK = 1
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        STRING "VRD-SEAL|" WS-VRD-LINE1 DELIMITED BY SIZE INTO WS-SHA-DATA
        MOVE 312 TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-VRD-SEAL-CALC WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 OR WS-VRD-SEAL-CALC NOT = WS-VRD-SEAL-FILE
            MOVE 0 TO WS-VRD-OK
        END-IF
    END-IF

    IF WS-VRD-OK = 1
        MOVE "F" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        MOVE WS-VRD-PATH TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-VRD-PATH)) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-VRD-FILE-HASH WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            MOVE 0 TO WS-VRD-OK
        ELSE
            MOVE SPACES TO WS-SHA-DATA
            STRING WS-VRD-LINE1 X"0A" WS-VRD-LINE2 X"0A"
                DELIMITED BY SIZE INTO WS-SHA-DATA
            MOVE "M" TO WS-SHA-MODE
            MOVE 378 TO WS-SHA-LEN
            CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-VRD-TXT-HASH WS-SHA-ERR
            IF WS-SHA-ERR NOT = 0 OR WS-VRD-TXT-HASH NOT = WS-VRD-FILE-HASH
                MOVE 0 TO WS-VRD-OK
            END-IF
        END-IF
    END-IF

    IF WS-VRD-OK = 0
        DISPLAY "VERIFY FAIL: Malformed or tampered verdict file " FUNCTION TRIM(WS-VRD-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF

    IF WS-VRD-VER NOT = WS-VERIFIER-VER
        MOVE 1 TO WS-VRD-VER-MISMATCH
        DISPLAY "VERIFY NOTE: verdict version " WS-VRD-VER
                " differs from verifier " WS-VERIFIER-VER "; replaying from genesis"
    END-IF
    .

CHECK-VERDICT-ANCHOR.
    COMPUTE WS-H = WS-VRD-GEN + 1
    IF WHI-DATE(WS-H) NOT = WS-VRD-DATE
        OR WHI-CHAIN(WS-H) NOT = WS-VRD-CHAIN
        OR WHI-SEAL(WS-H) NOT = WS-VRD-SEAL
        OR WHI-HIST(WS-H) NOT = WS-VRD-HIST
        OR WS-MAST-HASH NOT = WS-VRD-MAST
        DISPLAY "VERIFY FAIL: Fork/rewrite detected at verdict g" WS-VRD-GEN
        PERFORM COUNT-FAILURE
    END-IF
    .

RESUME-FROM-VERDICT.
    IF WS-VRD-GEN = 0
        PERFORM VERIFY-GENESIS
        MOVE 0 TO WS-GEN WS-GEN-STR
        MOVE WS-GENESIS-DATE TO WS-BUS-DATE
        MOVE WS-ZEROS TO WS-HIST-SEAL
        PERFORM EXTEND-HISTORY
        IF WS-MAST-HASH NOT = WS-VRD-MAST
            OR WS-GENESIS-DATE NOT = WS-VRD-DATE
            OR WS-CHAIN-HASH NOT = WS-VRD-CHAIN
            OR WS-HIST NOT = WS-VRD-HIST
            OR WS-VRD-SEAL NOT = WS-ZEROS
            OR WS-VRD-FLAGS NOT = "0000"
            OR WS-VRD-NOMANIF NOT = 0
            DISPLAY "VERIFY FAIL: Fork/rewrite detected at verdict g0000"
            PERFORM COUNT-FAILURE
        END-IF
        EXIT PARAGRAPH
    END-IF

    MOVE WS-VRD-GEN TO WS-GEN WS-GEN-STR
    MOVE 1 TO WS-GEN-OK
    MOVE SPACES TO WS-MAST-PATH WS-SUM-PATH WS-MANIF-PATH WS-HOLD-PATH
    STRING "master/master.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/summary.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH
    STRING "master/manifest.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MANIF-PATH
    STRING "master/holds.g"    WS-GEN-STR DELIMITED BY SIZE INTO WS-HOLD-PATH

    *> 1. Verify master.g<k> digest against verdict before trusting its account balances
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-MAST-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-MAST-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MAST-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 OR WS-MAST-HASH NOT = WS-VRD-MAST
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Fork/rewrite detected! master digest mismatches verdict"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF

    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open verdict master"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-ACCT-CNT WS-MNY-TRIAL-BAL WS-MNY-ESCR-GL
    MOVE SPACES TO WS-PREV-ACCT
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-ACCT-CNT >= 256
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Verdict master exceeds 256-account cap"
                    PERFORM COUNT-FAILURE
                    MOVE 1 TO WS-EOF
                ELSE
                    ADD 1 TO WS-ACCT-CNT
                    PERFORM CHECK-MASTER-REC
                    MOVE MAST-ACCT-ID TO VA-ACCT-ID(WS-ACCT-CNT)
                    MOVE MAST-BALANCE TO VA-MNY-EXP-BAL(WS-ACCT-CNT)
                    ADD MAST-BALANCE TO WS-MNY-TRIAL-BAL
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                    IF MAST-ACCT-ID = 29000000
                        SUBTRACT MAST-BALANCE FROM 0 GIVING WS-MNY-ESCR-GL
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-SUBTRACT
                    END-IF
                END-IF
        END-READ
        IF WS-FSTAT(1:1) > "1"
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Read error on verdict master (status=" WS-FSTAT ")"
            PERFORM COUNT-FAILURE
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE MAST-FILE
    MOVE WS-ACCT-CNT TO WS-MAST-RECS
    PERFORM CHECK-MASTER-SIZE
    IF WS-MNY-TRIAL-BAL NOT = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Verdict master trial balance nonzero"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF

    *> 2. Verify summary.g<k> matches the verdict's date, master digest and chain seal
    OPEN INPUT SUM-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open verdict summary"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    READ SUM-FILE
        AT END
            CLOSE SUM-FILE
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Empty verdict summary"
            PERFORM COUNT-FAILURE
            EXIT PARAGRAPH
    END-READ
    CLOSE SUM-FILE
    MOVE SPACES TO WS-TXT WS-MF-PATH
    MOVE 1 TO WS-TXT-PTR
    STRING SUMMARY-REC X"0A" DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
    MOVE WS-SUM-PATH TO WS-MF-PATH
    PERFORM COMPARE-TEXT
    IF WS-TXT-SAME = 0
        OR SUM-GEN-NUM NOT = WS-GEN-STR
        OR SUM-BUS-DATE NOT = WS-VRD-DATE
        OR SUM-DRY-RUN NOT = "N"
        OR SUMMARY-REC(74:7) NOT = ALL "Y"
        OR SUM-MNY-TRIAL-BAL NOT = 0
        OR SUM-MAST-HASH NOT = WS-VRD-MAST
        OR SUM-CHAIN-HASH NOT = WS-VRD-CHAIN
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Fork/rewrite detected! summary mismatches verdict"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF

    *> 3. Verify manifest.g<k> agrees with the verdict's manifest seal and version flag
    PERFORM VERIFY-VERDICT-MANIFEST
    IF WS-FAILED = 1
        EXIT PARAGRAPH
    END-IF

    *> 4. When resuming right at the tip, count open holds so control.dat count is checked
    IF WS-VRD-GEN = WS-TIP-GEN
        PERFORM COUNT-VERDICT-HOLDS
    END-IF

    *> 5. Restore carried state for generations k+1..tip
    MOVE WS-VRD-DATE    TO WS-BUS-DATE
    MOVE WS-VRD-CHAIN   TO WS-CHAIN-HASH
    MOVE WS-VRD-MAST    TO WS-MAST-HASH
    MOVE WS-VRD-HIST    TO WS-HIST
    MOVE WS-VRD-SEAL    TO WS-HIST-SEAL
    MOVE WS-VRD-FLAGS(1:1) TO WS-MANIF-SEEN
    MOVE WS-VRD-FLAGS(2:1) TO WS-MERK-SEEN
    MOVE WS-VRD-FLAGS(3:1) TO WS-MST-V2-SEEN
    MOVE WS-VRD-FLAGS(4:1) TO WS-MF-V2-SEEN
    MOVE WS-VRD-NOMANIF TO WS-NO-MANIF-GEN

    COMPUTE WS-H = WS-VRD-GEN + 1
    MOVE WS-VRD-DATE  TO WHI-DATE(WS-H)
    MOVE WS-VRD-CHAIN TO WHI-CHAIN(WS-H)
    MOVE WS-VRD-SEAL  TO WHI-SEAL(WS-H)
    MOVE WS-VRD-HIST  TO WHI-HIST(WS-H)
    .

VERIFY-VERDICT-MANIFEST.
    IF WS-VRD-FLAGS(1:1) = "0"
        IF WS-VRD-SEAL NOT = WS-ZEROS
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Verdict manifest seal inconsistent with flags"
            PERFORM COUNT-FAILURE
            EXIT PARAGRAPH
        END-IF
        OPEN INPUT MANIF-FILE
        IF WS-FSTAT = "00"
            CLOSE MANIF-FILE
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Fork/rewrite detected! manifest appeared at verdict generation"
            PERFORM COUNT-FAILURE
        END-IF
        EXIT PARAGRAPH
    END-IF

    OPEN INPUT MANIF-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Fork/rewrite detected! verdict manifest missing"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-MF-H-MAST WS-MF-H-JRN WS-MF-H-HOLD WS-MF-H-PEND
                   WS-MF-H-REJ WS-MF-H-HTLC WS-MF-H-MERK WS-MF-H-PQ
                   WS-MF-H-RPL WS-MF-H-SUM WS-MF-H-RATES WS-MF-H-FEES
                   WS-MF-H-STND WS-MF-H-RPT WS-MF-H-GRP WS-MF-H-INBOX
                   WS-MF-PARENT WS-MF-CHAIN
                   WS-MF-SEAL-FILE WS-MF-GEN-FILE WS-MF-DATE-FILE
    MOVE 0 TO WS-EOF WS-MF-LINES WS-MF-BYTES WS-MF-VER-OK WS-MF-VER WS-MF-LEDGER-OK
    PERFORM UNTIL WS-EOF = 1
        READ MANIF-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-MF-LINES
                IF WS-MF-LINES > 23 EXIT PERFORM END-IF
                ADD FUNCTION LENGTH(FUNCTION TRIM(FD-MANIF-REC TRAILING)) TO WS-MF-BYTES
                EVALUATE TRUE
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|1"
                        MOVE 1 TO WS-MF-VER-OK WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|2"
                        MOVE 1 TO WS-MF-VER-OK
                        MOVE 2 TO WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|3"
                        MOVE 1 TO WS-MF-VER-OK
                        MOVE 3 TO WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|4"
                        MOVE 1 TO WS-MF-VER-OK
                        MOVE 4 TO WS-MF-VER
                    WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3"
                        MOVE 1 TO WS-MF-LEDGER-OK
                    WHEN FD-MANIF-REC(1:7) = "MF-GEN|"
                        MOVE FD-MANIF-REC(8:4) TO WS-MF-GEN-FILE
                    WHEN FD-MANIF-REC(1:8) = "MF-DATE|"
                        MOVE FD-MANIF-REC(9:8) TO WS-MF-DATE-FILE
                    WHEN FD-MANIF-REC(1:10) = "MF-PARENT|"
                        MOVE FD-MANIF-REC(11:64) TO WS-MF-PARENT
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|MASTER|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-MAST
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|JOURNAL|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-JRN
                    WHEN FD-MANIF-REC(1:13) = "MF-SHA|HOLDS|"
                        MOVE FD-MANIF-REC(14:64) TO WS-MF-H-HOLD
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|PENDING|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-PEND
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|REJECTS|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-REJ
                    WHEN FD-MANIF-REC(1:12) = "MF-SHA|HTLC|"
                        MOVE FD-MANIF-REC(13:64) TO WS-MF-H-HTLC
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|MERKLE|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-MERK
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|PQKEYS|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-PQ
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|REPLAY|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-RPL
                    WHEN FD-MANIF-REC(1:15) = "MF-SHA|SUMMARY|"
                        MOVE FD-MANIF-REC(16:64) TO WS-MF-H-SUM
                    WHEN FD-MANIF-REC(1:13) = "MF-SHA|RATES|"
                        MOVE FD-MANIF-REC(14:64) TO WS-MF-H-RATES
                    WHEN FD-MANIF-REC(1:12) = "MF-SHA|FEES|"
                        MOVE FD-MANIF-REC(13:64) TO WS-MF-H-FEES
                    WHEN FD-MANIF-REC(1:16) = "MF-SHA|STANDING|"
                        MOVE FD-MANIF-REC(17:64) TO WS-MF-H-STND
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|REPEAT|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-RPT
                    WHEN FD-MANIF-REC(1:14) = "MF-SHA|GROUPS|"
                        MOVE FD-MANIF-REC(15:64) TO WS-MF-H-GRP
                    WHEN FD-MANIF-REC(1:13) = "MF-SHA|INBOX|"
                        MOVE FD-MANIF-REC(14:64) TO WS-MF-H-INBOX
                    WHEN FD-MANIF-REC(1:9) = "MF-CHAIN|"
                        MOVE FD-MANIF-REC(10:64) TO WS-MF-CHAIN
                    WHEN FD-MANIF-REC(1:8) = "MF-SEAL|"
                        MOVE FD-MANIF-REC(9:64) TO WS-MF-SEAL-FILE
                END-EVALUATE
        END-READ
        IF WS-FSTAT(1:1) > "1"
            MOVE 0 TO WS-MF-VER-OK
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE MANIF-FILE

    MOVE 0 TO WS-MF-SEAL-OK
    IF WS-MF-VER-OK = 1
        AND ((WS-MF-VER = 1 AND WS-MF-LINES = 17 AND WS-MF-BYTES = 1067)
             OR (WS-MF-VER = 2 AND WS-MF-LINES = 20 AND WS-MF-BYTES = 1300)
             OR (WS-MF-VER = 3 AND WS-MF-LINES = 22 AND WS-MF-BYTES = 1456)
             OR (WS-MF-VER = 4 AND WS-MF-LINES = 23 AND WS-MF-BYTES = 1533))
        AND (WS-VRD-FLAGS(4:1) = "0"
             OR (WS-VRD-FLAGS(4:1) = "1" AND WS-MF-VER >= 2)
             OR (WS-VRD-FLAGS(4:1) = "2" AND WS-MF-VER >= 3)
             OR (WS-VRD-FLAGS(4:1) = "3" AND WS-MF-VER = 4))
        AND WS-MF-LEDGER-OK = 1
        AND WS-MF-GEN-FILE = WS-GEN-STR
        AND WS-MF-DATE-FILE = WS-VRD-DATE
        AND WS-MF-H-MAST = WS-VRD-MAST
        AND WS-MF-CHAIN = WS-VRD-CHAIN
        AND WS-MF-SEAL-FILE = WS-VRD-SEAL
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        IF WS-MF-VER = 1
            STRING "MF-V1|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-VRD-DATE "|"
                   WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
                   WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                   WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                   WS-MF-CHAIN
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE 822 TO WS-SHA-LEN
        ELSE
            IF WS-MF-VER = 2
                STRING "MF-V2|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-VRD-DATE "|"
                       WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
                       WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                       WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                       WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                       WS-MF-CHAIN
                    DELIMITED BY SIZE INTO WS-SHA-DATA
                END-STRING
                MOVE 1017 TO WS-SHA-LEN
            ELSE
                IF WS-MF-VER = 3
                    STRING "MF-V3|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-VRD-DATE "|"
                           WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
                           WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                           WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                           WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                           WS-MF-H-RPT "|" WS-MF-H-GRP "|"
                           WS-MF-CHAIN
                        DELIMITED BY SIZE INTO WS-SHA-DATA
                    END-STRING
                    MOVE 1147 TO WS-SHA-LEN
                ELSE
                    STRING "MF-V4|LEDGERBOL-SYNTHETIC-V3|" WS-GEN-STR "|" WS-VRD-DATE "|"
                           WS-MF-PARENT "|" WS-MF-H-MAST "|" WS-MF-H-JRN "|"
                           WS-MF-H-HOLD "|" WS-MF-H-PEND "|" WS-MF-H-REJ "|" WS-MF-H-HTLC "|"
                           WS-MF-H-MERK "|" WS-MF-H-PQ "|" WS-MF-H-RPL "|" WS-MF-H-SUM "|"
                           WS-MF-H-RATES "|" WS-MF-H-FEES "|" WS-MF-H-STND "|"
                           WS-MF-H-RPT "|" WS-MF-H-GRP "|" WS-MF-H-INBOX "|"
                           WS-MF-CHAIN
                        DELIMITED BY SIZE INTO WS-SHA-DATA
                    END-STRING
                    MOVE 1212 TO WS-SHA-LEN
                END-IF
            END-IF
        END-IF
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MF-SEAL-CALC WS-SHA-ERR
        IF WS-SHA-ERR = 0 AND WS-MF-SEAL-CALC = WS-MF-SEAL-FILE
            MOVE SPACES TO WS-TXT WS-MF-PATH
            MOVE 1 TO WS-TXT-PTR
            IF WS-MF-VER = 1
                STRING "MF-VER|1" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
                       "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-VRD-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
                       "MF-SHA|MASTER|"  WS-MF-H-MAST X"0A" "MF-SHA|JOURNAL|" WS-MF-H-JRN  X"0A"
                       "MF-SHA|HOLDS|"   WS-MF-H-HOLD X"0A" "MF-SHA|PENDING|" WS-MF-H-PEND X"0A"
                       "MF-SHA|REJECTS|" WS-MF-H-REJ  X"0A" "MF-SHA|HTLC|"    WS-MF-H-HTLC X"0A"
                       "MF-SHA|MERKLE|"  WS-MF-H-MERK X"0A" "MF-SHA|PQKEYS|"  WS-MF-H-PQ   X"0A"
                       "MF-SHA|REPLAY|"  WS-MF-H-RPL  X"0A" "MF-SHA|SUMMARY|" WS-MF-H-SUM  X"0A"
                       "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
                    DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
            ELSE
                IF WS-MF-VER = 2
                    STRING "MF-VER|2" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
                           "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-VRD-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
                           "MF-SHA|MASTER|"   WS-MF-H-MAST  X"0A" "MF-SHA|JOURNAL|"  WS-MF-H-JRN   X"0A"
                           "MF-SHA|HOLDS|"    WS-MF-H-HOLD  X"0A" "MF-SHA|PENDING|"  WS-MF-H-PEND  X"0A"
                           "MF-SHA|REJECTS|"  WS-MF-H-REJ   X"0A" "MF-SHA|HTLC|"     WS-MF-H-HTLC  X"0A"
                           "MF-SHA|MERKLE|"   WS-MF-H-MERK  X"0A" "MF-SHA|PQKEYS|"   WS-MF-H-PQ    X"0A"
                           "MF-SHA|REPLAY|"   WS-MF-H-RPL   X"0A" "MF-SHA|SUMMARY|"  WS-MF-H-SUM   X"0A"
                           "MF-SHA|RATES|"    WS-MF-H-RATES X"0A" "MF-SHA|FEES|"     WS-MF-H-FEES  X"0A"
                           "MF-SHA|STANDING|" WS-MF-H-STND  X"0A"
                           "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
                        DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
                ELSE
                    IF WS-MF-VER = 3
                        STRING "MF-VER|3" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
                               "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-VRD-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
                               "MF-SHA|MASTER|"   WS-MF-H-MAST  X"0A" "MF-SHA|JOURNAL|"  WS-MF-H-JRN   X"0A"
                               "MF-SHA|HOLDS|"    WS-MF-H-HOLD  X"0A" "MF-SHA|PENDING|"  WS-MF-H-PEND  X"0A"
                               "MF-SHA|REJECTS|"  WS-MF-H-REJ   X"0A" "MF-SHA|HTLC|"     WS-MF-H-HTLC  X"0A"
                               "MF-SHA|MERKLE|"   WS-MF-H-MERK  X"0A" "MF-SHA|PQKEYS|"   WS-MF-H-PQ    X"0A"
                               "MF-SHA|REPLAY|"   WS-MF-H-RPL   X"0A" "MF-SHA|SUMMARY|"  WS-MF-H-SUM   X"0A"
                               "MF-SHA|RATES|"    WS-MF-H-RATES X"0A" "MF-SHA|FEES|"     WS-MF-H-FEES  X"0A"
                               "MF-SHA|STANDING|" WS-MF-H-STND  X"0A"
                               "MF-SHA|REPEAT|"   WS-MF-H-RPT   X"0A" "MF-SHA|GROUPS|"   WS-MF-H-GRP   X"0A"
                               "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
                            DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
                    ELSE
                        STRING "MF-VER|4" X"0A" "MF-LEDGER|LEDGERBOL-SYNTHETIC-V3" X"0A"
                               "MF-GEN|" WS-GEN-STR X"0A" "MF-DATE|" WS-VRD-DATE X"0A" "MF-PARENT|" WS-MF-PARENT X"0A"
                               "MF-SHA|MASTER|"   WS-MF-H-MAST  X"0A" "MF-SHA|JOURNAL|"  WS-MF-H-JRN   X"0A"
                               "MF-SHA|HOLDS|"    WS-MF-H-HOLD  X"0A" "MF-SHA|PENDING|"  WS-MF-H-PEND  X"0A"
                               "MF-SHA|REJECTS|"  WS-MF-H-REJ   X"0A" "MF-SHA|HTLC|"     WS-MF-H-HTLC  X"0A"
                               "MF-SHA|MERKLE|"   WS-MF-H-MERK  X"0A" "MF-SHA|PQKEYS|"   WS-MF-H-PQ    X"0A"
                               "MF-SHA|REPLAY|"   WS-MF-H-RPL   X"0A" "MF-SHA|SUMMARY|"  WS-MF-H-SUM   X"0A"
                               "MF-SHA|RATES|"    WS-MF-H-RATES X"0A" "MF-SHA|FEES|"     WS-MF-H-FEES  X"0A"
                               "MF-SHA|STANDING|" WS-MF-H-STND  X"0A"
                               "MF-SHA|REPEAT|"   WS-MF-H-RPT   X"0A" "MF-SHA|GROUPS|"   WS-MF-H-GRP   X"0A"
                               "MF-SHA|INBOX|"    WS-MF-H-INBOX X"0A"
                               "MF-CHAIN|" WS-MF-CHAIN X"0A" "MF-SEAL|" WS-MF-SEAL-FILE X"0A"
                            DELIMITED BY SIZE INTO WS-TXT WITH POINTER WS-TXT-PTR
                    END-IF
                END-IF
            END-IF
            MOVE WS-MANIF-PATH TO WS-MF-PATH
            PERFORM COMPARE-TEXT
            IF WS-TXT-SAME = 1 MOVE 1 TO WS-MF-SEAL-OK END-IF
        END-IF
    END-IF
    IF WS-MF-SEAL-OK = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Fork/rewrite detected! manifest mismatches verdict"
        PERFORM COUNT-FAILURE
    END-IF
    .

COUNT-VERDICT-HOLDS.
    MOVE 0 TO WS-MNY-ESCR-REG WS-OPEN-HOLDS
    OPEN INPUT HOLD-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open verdict holds"
        PERFORM COUNT-FAILURE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ HOLD-FILE INTO HOLD-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF HOLD-REC = SPACES OR (HOLD-STATUS = "O" AND HOLD-AMOUNT IS NOT NUMERIC)
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Hold record that is blank or damaged"
                    PERFORM COUNT-FAILURE
                    EXIT PERFORM
                END-IF
                IF HOLD-STATUS = "O"
                    ADD 1 TO WS-OPEN-HOLDS
                    ADD HOLD-AMOUNT TO WS-MNY-ESCR-REG
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                END-IF
        END-READ
        IF WS-FSTAT(1:1) > "1"
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Read error on verdict holds (status=" WS-FSTAT ")"
            PERFORM COUNT-FAILURE
            MOVE 1 TO WS-EOF
        END-IF
    END-PERFORM
    CLOSE HOLD-FILE
    MOVE WS-HOLD-PATH TO WS-BLK-PATH
    PERFORM CHECK-LINES
    IF WS-MNY-ESCR-GL NOT = WS-MNY-ESCR-REG
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Escrow conservation mismatch"
        PERFORM COUNT-FAILURE
    END-IF
    .

WRITE-VERDICT.
    COMPUTE WS-H = WS-TIP-GEN + 1
    MOVE SPACES TO WS-VRD-FLAGS WS-VRD-LINE1 WS-VRD-LINE2
    STRING WS-MANIF-SEEN WS-MERK-SEEN WS-MST-V2-SEEN WS-MF-V2-SEEN
        DELIMITED BY SIZE INTO WS-VRD-FLAGS
    STRING "VERDICT-V1|" WS-TIP-GEN "|" WHI-DATE(WS-H) "|"
           WS-CHAIN-HASH "|" WS-HIST "|" WS-MAST-HASH "|"
           WHI-SEAL(WS-H) "|" WS-VRD-FLAGS "|" WS-NO-MANIF-GEN "|"
           WS-VERIFIER-VER
        DELIMITED BY SIZE INTO WS-VRD-LINE1
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING "VRD-SEAL|" WS-VRD-LINE1 DELIMITED BY SIZE INTO WS-SHA-DATA
    MOVE 312 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-VRD-SEAL-CALC WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        DISPLAY "VERIFY FAIL: Cannot seal verdict file"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    STRING "VRD-SEAL|" WS-VRD-SEAL-CALC DELIMITED BY SIZE INTO WS-VRD-LINE2
    OPEN OUTPUT VRD-FILE
    IF WS-FSTAT = "00"
        MOVE WS-VRD-LINE1 TO FD-VRD-REC
        WRITE FD-VRD-REC
    END-IF
    IF WS-FSTAT = "00"
        MOVE WS-VRD-LINE2 TO FD-VRD-REC
        WRITE FD-VRD-REC
    END-IF
    IF WS-FSTAT = "00" CLOSE VRD-FILE END-IF
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot write verdict file " FUNCTION TRIM(WS-VRD-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    DISPLAY "VERDICT WRITTEN: g" WS-TIP-GEN " -> " FUNCTION TRIM(WS-VRD-PATH)
    .
