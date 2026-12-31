>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. DECIDE-GEN.
*> Issue #36: Independent pure-COBOL decision replay subprogram.
*> Re-decides one MF-VER|4 generation purely from sealed prior state
*> (master/*.g<g-1>, past journals for E035/same-day velocity/repeat counts),
*> sealed schedules (master/{rates,fees,standing,repeat}.g<g>), and sealed
*> agent inputs plus optional opening PQ configs (master/inbox.g<g>), without
*> ever reading live inbox/ or schedules/.
*> Verifies exact agreement with master/master.g<g>, holds.g<g>, pending.g<g>,
*> rejects.g<g>, journal.g<g>, groups.g<g>, pq-keys.g<g>, and summary.g<g>.

ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS TEXT-ONLY IS X"20" THRU X"FF"
    CLASS PLAIN-ASCII IS X"20" THRU X"7E".
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT MASTER-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT TEXT-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT BUNDLE-FILE ASSIGN TO WS-BUNDLE-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-BSTAT.

DATA DIVISION.
FILE SECTION.
FD  MASTER-FILE.
COPY "mast-rec.cpy".
01  FD-MAST-RAW REDEFINES MAST-REC.
    05 FILLER                 PIC X(50).
    05 FD-RAW-BALANCE         PIC X(8).
    05 FILLER                 PIC X(57).

FD  TEXT-FILE.
01  FD-TEXT-REC               PIC X(256).

FD  BUNDLE-FILE.
01  FD-BUNDLE-REC             PIC X(256).

WORKING-STORAGE SECTION.
COPY "inbox-rec.cpy".
COPY "jrn-rec.cpy".
COPY "hold-rec.cpy".
COPY "pend-rec.cpy".
COPY "rej-rec.cpy".
COPY "sched-rec.cpy".
COPY "summary-rec.cpy".

01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-BSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-BEOF                   PIC 9 VALUE 0.
01  WS-PATH                   PIC X(128) VALUE SPACES.
01  WS-BUNDLE-PATH            PIC X(128) VALUE SPACES.
01  WS-PREV-GEN               PIC 9(4) VALUE 0.
01  WS-PREV-STR               PIC 9(4) VALUE 0.
01  WS-CUR-STR                PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-FAIL                   PIC 9 VALUE 0.
01  WS-IS-CLOSE               PIC 9 VALUE 0.

*> Packed-decimal cents box for exact byte-level balance comparisons
01  WS-BOX-RAW                PIC X(8).
01  BX-MNY-V99 REDEFINES WS-BOX-RAW PIC S9(13)V99 COMP-3.
01  BX-MNY REDEFINES WS-BOX-RAW PIC S9(15) COMP-3.

*> Account state (sorted ascending by AC-ID)
01  AC-N                      PIC 9(4) COMP-5 VALUE 0.
01  AC-TBL.
    05 AC OCCURS 257 TIMES ASCENDING KEY IS AC-ID.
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
       10 AC-OPEN-SEQ         PIC 9(6).
       10 AC-OPEN             PIC 9(8).
       10 AC-LAST             PIC 9(8).
       10 AC-POSTS            PIC 9(9).
       10 AC-MNY-USED         PIC S9(15) COMP-3.
       10 AC-MNY-GRP          PIC S9(15) COMP-3.

*> Canonical registered agent list (OPERATOR first, then first-account order)
01  AG-N                      PIC 9(3) COMP-5 VALUE 0.
01  AG-TBL.
    05 AG OCCURS 64 TIMES.
       10 AG-NAME             PIC X(12).
       10 AG-PRIM-IX          PIC 9(4) COMP-5.

*> Holds, HTLC hashlocks, pending approvals (with raw row for PEND-DIGEST)
01  HL-N                      PIC 9(4) COMP-5 VALUE 0.
01  HL-TBL.
    05 HL OCCURS 256 TIMES.
       10 HL-ID               PIC X(12).
       10 HL-PAYER            PIC 9(8).
       10 HL-PAYEE            PIC 9(8).
       10 HL-MNY              PIC S9(15) COMP-3.
       10 HL-CREATE           PIC 9(8).
       10 HL-EXPIRY           PIC 9(8).
       10 HL-ST               PIC X(1).
       10 HL-AGENT            PIC X(12).
       10 HL-LOCK             PIC X(64).

01  PD-N                      PIC 9(4) COMP-5 VALUE 0.
01  PD-TBL.
    05 PD OCCURS 256 TIMES.
       10 PD-ID               PIC X(12).
       10 PD-AGENT            PIC X(12).
       10 PD-DR               PIC 9(8).
       10 PD-CR               PIC 9(8).
       10 PD-MNY              PIC S9(15) COMP-3.
       10 PD-CREATE           PIC 9(8).
       10 PD-EXPIRY           PIC 9(8).
       10 PD-ST               PIC X(1).
       10 PD-MEMO             PIC X(56).
       10 PD-RAW              PIC X(128).

*> Replay table loaded from master/replay.g<g-1>
01  RP-N                      PIC 9(4) COMP-5 VALUE 0.
01  RP-TBL.
    05 RP OCCURS 256 TIMES.
       10 RP-AGENT            PIC X(12).
       10 RP-SEQ              PIC 9(6).
       10 RP-HASH             PIC X(64).

*> Used payment references across last 30 generations (for E035)
01  UR-N                      PIC 9(6) COMP-5 VALUE 0.
01  UR-TBL.
    05 UR OCCURS 32768 TIMES.
       10 UR-AGENT            PIC X(12).
       10 UR-REF              PIC X(12).

*> Previous generation journal legs (for REV)
01  JP-N                      PIC 9(6) COMP-5 VALUE 0.
01  JP-TBL.
    05 JP OCCURS 16384 TIMES.
       10 JP-ACCT             PIC 9(8).
       10 JP-REF              PIC X(12).
       10 JP-AGENT            PIC X(12).
       10 JP-CTR              PIC 9(8).
       10 JP-SIGN             PIC X(1).
       10 JP-MNY              PIC S9(15) COMP-3.
       10 JP-SRC              PIC X(4).

*> Reversed references within this generation
01  RV-N                      PIC 9(4) COMP-5 VALUE 0.
01  RV-TBL.
    05 RV OCCURS 256 TIMES.
       10 RV-REF              PIC X(12).
       10 RV-AGENT            PIC X(12).

*> Sealed schedules for generation g
01  RT-N                      PIC 9(3) COMP-5 VALUE 0.
01  RT-TBL.
    05 RT-REC                 PIC X(64) OCCURS 32 TIMES.
01  FT-N                      PIC 9(3) COMP-5 VALUE 0.
01  FT-TBL.
    05 FT-REC                 PIC X(96) OCCURS 16 TIMES.
01  SD-N                      PIC 9(3) COMP-5 VALUE 0.
01  SD-TBL.
    05 SD-REC                 PIC X(128) OCCURS 64 TIMES.

*> Generated journal legs and rejects for generation g
01  JN-N                      PIC 9(6) COMP-5 VALUE 0.
01  JN-TBL.
    05 JN OCCURS 16384 TIMES.
       10 JN-ACCT             PIC 9(8).
       10 JN-SEQ              PIC 9(6).
       10 JN-REF              PIC X(12).
       10 JN-CODE             PIC X(3).
       10 JN-AGENT            PIC X(12).
       10 JN-CTR              PIC 9(8).
       10 JN-SIGN             PIC X(1).
       10 JN-MNY              PIC S9(15) COMP-3.
       10 JN-SRC              PIC X(4).

01  RN-N                      PIC 9(6) COMP-5 VALUE 0.
01  RN-TBL.
    05 RN OCCURS 16384 TIMES.
       10 RN-AGENT            PIC X(12).
       10 RN-REC              PIC 9(6).
       10 RN-REF              PIC X(12).
       10 RN-CODE             PIC X(4).

*> Reconstructed lines for one agent inbox file
01  LN-N                      PIC 9(4) COMP-5 VALUE 0.
01  LN-TBL.
    05 LN OCCURS 1005 TIMES.
       10 LN-REC              PIC X(128).
       10 LN-DONE             PIC 9.
       10 LN-BAD-CTL          PIC 9.
       10 LN-LONG             PIC 9.
       10 LN-CAND             PIC 9.
01  WS-RAW-LINE               PIC X(256) VALUE SPACES.
01  WS-RAW-LLEN               PIC 9(4) COMP-5 VALUE 0.
01  WS-RAW-BAD-CTL            PIC 9 VALUE 0.
01  WS-RAW-LONG               PIC 9 VALUE 0.

*> Buffered signature lines for current agent (.sig from inbox.gNNNN)
01  SG-N                      PIC 9(5) COMP-5 VALUE 0.
01  SG-TBL.
    05 SG-LINE                PIC X(160) OCCURS 10005 TIMES.
01  WS-SIG-RAW-LINE           PIC X(256) VALUE SPACES.
01  WS-SIG-RAW-LLEN           PIC 9(4) COMP-5 VALUE 0.

*> Sealed PQ auth config state (PQ-KEYS, QUORUM, PQ-POLICY, REVOKED)
01  PQ-N                      PIC 9(3) COMP-5 VALUE 0.
01  PQ-TBL.
    05 PQ OCCURS 64 TIMES.
       10 PQ-AGENT            PIC X(12).
       10 PQ-HEIGHT           PIC 9(2).
       10 PQ-ROOT             PIC X(64).

01  QM-M                      PIC 9(2) COMP-5 VALUE 0.
01  QM-N                      PIC 9(2) COMP-5 VALUE 0.
01  QM-CNT                    PIC 9(2) COMP-5 VALUE 0.
01  QM-TBL.
    05 QM OCCURS 16 TIMES.
       10 QM-SIGNER           PIC X(12).
       10 QM-HEIGHT           PIC 9(2).
       10 QM-ROOT             PIC X(64).
       10 QM-USED             PIC 9.

01  POL-STRICT                PIC 9 VALUE 0.
01  POL-REQ-V2                PIC 9 VALUE 0.
01  POL-REQ-DUAL              PIC 9 VALUE 0.
01  POL-LEDGER-ID             PIC X(24) VALUE "LEDGERBOL-SYNTHETIC-V3".

01  RA-N                      PIC 9(2) COMP-5 VALUE 0.
01  RA-TBL.
    05 RA-ID                  PIC X(12) OCCURS 32 TIMES.

01  RR-N                      PIC 9(2) COMP-5 VALUE 0.
01  RR-TBL.
    05 RR-ROOT                PIC X(64) OCCURS 32 TIMES.

*> Config bundle framing helpers
01  WS-CFG-PREV-KIND          PIC 9 VALUE 0.
01  WS-CFG-CUR-KIND           PIC 9 VALUE 0.
01  WS-CFG-KIND-STR           PIC X(12) VALUE SPACES.
01  WS-CFG-HASH               PIC X(64) VALUE SPACES.
01  WS-CFG-RECS               PIC 9(6) VALUE 0.
01  WS-CFG-RAW-LINE           PIC X(256) VALUE SPACES.
01  WS-CFG-RAW-LLEN           PIC 9(4) COMP-5 VALUE 0.
01  WS-CFG-LINES              PIC 9(5) COMP-5 VALUE 0.
01  WS-CFG-NAME               PIC X(12) VALUE SPACES.
01  WS-CFG-KNOWN              PIC 9 VALUE 0.

*> PQ signature verification working fields
01  WS-PQ-AUTH-OK             PIC 9 VALUE 1.
01  WS-PQ-REG-IDX             PIC 9(3) COMP-5 VALUE 0.
01  WS-IS-REVOKED             PIC 9 VALUE 0.
01  WS-PQ-SCHEME              PIC 9 VALUE 0.
01  WS-PQ-OP                  PIC X(1) VALUE "V".
01  WS-PQ-SEED-DUMMY          PIC X(64) VALUE SPACES.
01  WS-PQ-H                   PIC 9(2) COMP-5 VALUE 0.
01  WS-PQ-LEAF                PIC 9(4) COMP-5 VALUE 0.
01  WS-PQ-MSG                 PIC X(64) VALUE SPACES.
01  WS-PQ-ROOT-CHK            PIC X(64) VALUE SPACES.
01  WS-PQ-STAT                PIC 9 VALUE 0.
01  WS-PQ-TEXT                PIC X(379) VALUE SPACES.
01  WS-PQ-SIG-TBL.
    05 WS-PQ-SIG-ITEM         PIC X(64) OCCURS 133 TIMES.
01  WS-PQ-AUTH-TBL.
    05 WS-PQ-AUTH-ITEM        PIC X(64) OCCURS 10 TIMES.
01  WS-LMS-MODE               PIC X(1) VALUE "V".
01  WS-LMS-PUB-HEX            PIC X(112) VALUE SPACES.
01  WS-LMS-SIG-HEX            PIC X(5120) VALUE SPACES.
01  WS-LMS-SIG-LEN            PIC 9(4) COMP-5 VALUE 0.
01  WS-SIG-VER                PIC 9 VALUE 1.
01  WS-SIG-LEDGER             PIC X(24) VALUE SPACES.
01  WS-SIG-PURPOSE            PIC X(16) VALUE SPACES.
01  WS-SIG-ALGO               PIC X(21) VALUE SPACES.
01  WS-SIG-EXPIRY             PIC X(8) VALUE SPACES.
01  WS-SIG-EXP-NUM            PIC 9(8) VALUE 0.
01  WS-SIG-SHA512-FILE        PIC X(128) VALUE SPACES.
01  WS-SIG-SHA3-FILE          PIC X(128) VALUE SPACES.
01  WS-SIG-SIGNER             PIC X(12) VALUE SPACES.
01  WS-SIG-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-SIG-LINES              PIC 9(5) COMP-5 VALUE 0.
01  WS-SIG-ENDED              PIC 9 VALUE 0.
01  WS-SIG-IN-BLK             PIC 9 VALUE 0.
01  WS-QRM-VALID-CNT          PIC 9(2) COMP-5 VALUE 0.
01  WS-QRM-MATCH              PIC 9(2) COMP-5 VALUE 0.
01  WS-ROT-H                  PIC 9(8) VALUE 0.
01  WS-HEX-STR                PIC X(64) VALUE SPACES.
01  WS-HEX-OK                 PIC 9 VALUE 0.
01  WS-HEX-POS                PIC 9(3) COMP-5 VALUE 0.
01  WS-HEX-CH                 PIC X(1) VALUE SPACE.

*> H002 repeating-payment-group hold state
01  WS-GEN-GRP-SEQ            PIC 9(3) VALUE 0.
01  DRP-N                     PIC 9(4) COMP-5 VALUE 0.
01  DRP-TBL.
    05 DRP OCCURS 512 TIMES.
       10 DRP-AGENT           PIC X(12).
       10 DRP-DR              PIC 9(8).
       10 DRP-CR              PIC 9(8).
       10 DRP-MNY             PIC S9(15) COMP-3.
       10 DRP-CNT             PIC 9(4) COMP-5.

01  FG-N                      PIC 9(4) COMP-5 VALUE 0.
01  FG-TBL.
    05 FG OCCURS 256 TIMES.
       10 FG-DR               PIC 9(8).
       10 FG-CR               PIC 9(8).
       10 FG-MNY              PIC S9(15) COMP-3.
       10 FG-CNT              PIC 9(4) COMP-5.

01  GH-N                      PIC 9(3) COMP-5 VALUE 0.
01  GH-TBL.
    05 GH OCCURS 64 TIMES.
       10 GH-ID               PIC X(12).
       10 GH-AGENT            PIC X(12).
       10 GH-DR               PIC 9(8).
       10 GH-CR               PIC 9(8).
       10 GH-MNY-EA           PIC S9(15) COMP-3.
       10 GH-CNT              PIC 9(4) COMP-5.
       10 GH-K                PIC 9(4) COMP-5.
       10 GH-DIGEST           PIC X(64).

01  GM-N                      PIC 9(4) COMP-5 VALUE 0.
01  GM-TBL.
    05 GM OCCURS 2048 TIMES.
       10 GM-GRP-ID           PIC X(12).
       10 GM-SEQ              PIC 9(4) COMP-5.
       10 GM-REC-NO           PIC 9(6).
       10 GM-TXN-REF          PIC X(12).
       10 GM-MNY              PIC S9(15) COMP-3.
       10 GM-FEE-CODE         PIC X(4).
       10 GM-MEMO             PIC X(68).

01  WS-GRP-CAND-OK            PIC 9 VALUE 0.
01  WS-GRP-DUP-REF            PIC 9 VALUE 0.
01  WS-GRP-FOUND              PIC 9 VALUE 0.
01  WS-GRP-PRIOR              PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-TOTAL-CNT          PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-MNY-TOT            PIC S9(15) COMP-3 VALUE 0.
01  WS-GRP-OVER               PIC 9 VALUE 0.
01  WS-GRP-ID-W               PIC X(12) VALUE SPACES.
01  WS-GRP-CENTS-15           PIC 9(15) VALUE 0.
01  WS-RPT-CNT-4              PIC 9(4) VALUE 0.
01  WS-RPT-K-DISP             PIC 9(4) VALUE 0.
01  WS-RPT-K-3                PIC 9(3) VALUE 0.
01  WS-RPT-SEQ-4              PIC 9(4) VALUE 0.
01  WS-GRP-HASH               PIC X(64) VALUE SPACES.
01  WS-GRP-MEM-CNT            PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-IDX                PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-G                  PIC 9(4) COMP-5 VALUE 0.
01  WS-GRP-M                  PIC 9(5) COMP-5 VALUE 0.
01  WS-GRP-KEEP               PIC 9 VALUE 0.
01  WS-GRP-EXP-LINE           PIC X(256) VALUE SPACES.
01  WS-GRP-SAVED-REC          PIC X(128) VALUE SPACES.

*> Streaming SHA-256, SHA-512, SHA3-512 and hex decoding helpers
01  WS-SHA-MODE               PIC X(1) VALUE "M".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-OUT                PIC X(64) VALUE SPACES.
01  WS-SHA-ERR                PIC 9 VALUE 0.
01  WS-ST-BUF                 PIC X(4096) VALUE SPACES.
01  WS-ST-LEN                 PIC 9(5) COMP-5 VALUE 0.
01  WS-ST-STARTED             PIC 9 VALUE 0.
01  WS-ST-HASH                PIC X(64) VALUE SPACES.
01  WS-DUAL-STREAM            PIC 9 VALUE 0.
01  WS-ACT-SHA512             PIC X(128) VALUE SPACES.
01  WS-ACT-SHA3               PIC X(128) VALUE SPACES.
01  WS-SHA512-OUT             PIC X(128) VALUE SPACES.
01  WS-SHA3-OUT               PIC X(128) VALUE SPACES.
01  WS-SHA512-ERR             PIC 9 VALUE 0.
01  WS-SHA3-ERR               PIC 9 VALUE 0.
01  WS-HEX-MODE               PIC X(1) VALUE "E".
01  WS-HEX-BYTES              PIC X(4096) VALUE SPACES.
01  WS-HEX-LEN                PIC 9(4) COMP-5 VALUE 0.
01  WS-HEX-TEXT               PIC X(8192) VALUE SPACES.
01  WS-HEX-ERR                PIC 9 VALUE 0.
01  WS-SBUF-STR               PIC X(256) VALUE SPACES.
01  WS-SBUF-LEN               PIC 9(4) COMP-5 VALUE 0.
01  WS-SBUF-I                 PIC 9(4) COMP-5 VALUE 0.
01  WS-SBUF-CH                PIC X(1) VALUE SPACE.

*> Bundle framing state
01  WS-EXP-FILES              PIC 9(4) VALUE 0.
01  WS-SEEN-FILES             PIC 9(4) VALUE 0.
01  WS-PREV-AG-IX             PIC 9(3) COMP-5 VALUE 0.
01  WS-CUR-AG-IX              PIC 9(3) COMP-5 VALUE 0.
01  WS-CUR-TXN-HASH           PIC X(64) VALUE SPACES.
01  WS-CUR-SIG-HASH           PIC X(64) VALUE SPACES.
01  WS-CUR-HAS-SIG            PIC X(1) VALUE "0".
01  WS-CUR-TXN-RECS           PIC 9(6) VALUE 0.
01  WS-CUR-SIG-RECS           PIC 9(6) VALUE 0.
01  WS-IN-SIG-SEC             PIC 9 VALUE 0.
01  WS-END-SEEN               PIC 9 VALUE 0.
01  WS-B-TRIM-LEN             PIC 9(4) COMP-5 VALUE 0.
01  WS-B-PAY-LEN              PIC 9(4) COMP-5 VALUE 0.
01  WS-B-X-LEN                PIC 9(4) COMP-5 VALUE 0.
01  WS-B-X-CHARS              PIC 9(4) COMP-5 VALUE 0.
01  WS-B-I                    PIC 9(4) COMP-5 VALUE 0.
01  WS-B-CH                   PIC X(1) VALUE SPACE.
01  WS-RPT-K-STR              PIC X(16) VALUE SPACES.
01  WS-RPT-K-LEN              PIC 9(4) COMP-5 VALUE 0.
01  WS-RPT-K                  PIC 9(4) COMP-5 VALUE 0.

*> Tally counters (compared against master/summary.g<g>)
01  TY-FOUND                  PIC 9(6) VALUE 0.
01  TY-MISS                   PIC 9(6) VALUE 0.
01  TY-SKIP                   PIC 9(6) VALUE 0.
01  TY-FREJ                   PIC 9(6) VALUE 0.
01  TY-READ                   PIC 9(6) VALUE 0.
01  TY-POST                   PIC 9(6) VALUE 0.
01  TY-HELD                   PIC 9(6) VALUE 0.
01  TY-REJ                    PIC 9(6) VALUE 0.
01  TY-RSKIP                  PIC 9(6) VALUE 0.

*> Decision engine working fields
01  WS-AGENT                  PIC X(12) VALUE SPACES.
01  WS-IS-OPER                PIC 9 VALUE 0.
01  WS-SEQ-IX                 PIC 9(4) COMP-5 VALUE 0.
01  WS-HDR-SEQ                PIC 9(6) VALUE 0.
01  WS-FILE-CODE              PIC X(4) VALUE SPACES.
01  WS-FILE-REF               PIC X(12) VALUE SPACES.
01  WS-FILE-REC               PIC 9(6) VALUE 0.
01  WS-FILE-MNY               PIC S9(15) COMP-3 VALUE 0.
01  WS-FILE-HASH              PIC 9(16) VALUE 0.
01  WS-DTL-N                  PIC 9(6) VALUE 0.
01  WS-SEEN-T                 PIC 9 VALUE 0.
01  WS-HDR-SEEN               PIC 9 VALUE 0.
01  WS-CALC-CNT               PIC 9(6) VALUE 0.
01  WS-TOO-BIG                PIC 9 VALUE 0.
01  WS-REPLAY-DUE             PIC 9 VALUE 0.
01  WS-REPLAY-MATCH           PIC 9 VALUE 0.
01  WS-T                      PIC 9(6) COMP-5 VALUE 0.
01  WS-TXN                    PIC X(3) VALUE SPACES.
01  WS-REF                    PIC X(12) VALUE SPACES.
01  WS-CODE                   PIC X(4) VALUE SPACES.
01  WS-MNY                    PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-TRY                PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-AVAIL              PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-NEED               PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-ABS                PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-TOP                PIC S9(15) COMP-3 VALUE 999999999999999.
01  WS-FEE-MNY                PIC S9(15) COMP-3 VALUE 0.
01  WS-FEE-IX                 PIC 9(3) COMP-5 VALUE 0.
01  WS-DR-IX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-CR-IX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-FA-ID                  PIC 9(8) VALUE 0.
01  WS-FA-IX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-HX                     PIC 9(4) COMP-5 VALUE 0.
01  WS-OWN-OPEN               PIC 9(4) COMP-5 VALUE 0.
01  WS-LOCK                   PIC X(64) VALUE SPACES.
01  WS-PEND-HEX               PIC X(64) VALUE SPACES.
01  WS-LIM-UNITS              PIC X(8) VALUE SPACES.
01  WS-GRP-DR-MNY             PIC S9(15) COMP-3 VALUE 0.
01  WS-GRP-CR-MNY             PIC S9(15) COMP-3 VALUE 0.
01  WS-D-LINE                 PIC 9(4) COMP-5 VALUE 0.
01  WS-LEGS                   PIC 9(4) COMP-5 VALUE 0.
01  WS-REV-WHO                PIC X(12) VALUE SPACES.
01  WS-REV-EXPLICIT           PIC 9 VALUE 0.
01  WS-REV-REFUSE             PIC 9 VALUE 0.
01  WS-REV-BAD                PIC 9 VALUE 0.
01  WS-REV-TAG                PIC 9(3) VALUE 0.
01  WS-REV-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-REV-TBL.
    05 WS-REV-ITEM OCCURS 64 TIMES.
       10 WRV-ACCT            PIC 9(8).
       10 WRV-CTR             PIC 9(8).
       10 WRV-SIGN            PIC X(1).
       10 WRV-MNY             PIC S9(15) COMP-3.
01  WS-SIDE                   PIC X(1) VALUE SPACE.
01  WS-RATE-U                 PIC 9(7) COMP-3 VALUE 0.
01  WS-MNY-N                  PIC S9(24) COMP-3 VALUE 0.
01  WS-MNY-Q                  PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-R                  PIC S9(15) COMP-3 VALUE 0.
01  WS-MNY-R2                 PIC S9(15) COMP-3 VALUE 0.
01  WS-DIVISOR                PIC 9(12) COMP-3 VALUE 1.
01  WS-ODD                    PIC 9 VALUE 0.

*> Largest-remainder split table
01  SH-N                      PIC 9(4) COMP-5 VALUE 0.
01  SH-WT-SUM                 PIC 9(12) COMP-3 VALUE 0.
01  SH-MNY-TOTAL              PIC S9(15) COMP-3 VALUE 0.
01  SH-MNY-LEFT               PIC S9(15) COMP-3 VALUE 0.
01  SH-BEST                   PIC 9(4) COMP-5 VALUE 0.
01  SH-TBL.
    05 SH OCCURS 256 TIMES.
       10 SH-ACCT             PIC 9(8).
       10 SH-WT               PIC 9(8).
       10 SH-MNY              PIC S9(15) COMP-3.
       10 SH-REM-MNY          PIC S9(15) COMP-3.

*> Posting parameters
01  PL-DR                     PIC 9(8) VALUE 0.
01  PL-CR                     PIC 9(8) VALUE 0.
01  PL-ACCT                   PIC 9(8) VALUE 0.
01  PL-CTR                    PIC 9(8) VALUE 0.
01  PL-SIGN                   PIC X(1) VALUE "+".
01  PL-MNY                    PIC S9(15) COMP-3 VALUE 0.
01  PL-REF                    PIC X(12) VALUE SPACES.
01  PL-CODE                   PIC X(3) VALUE SPACES.
01  PL-AGENT                  PIC X(12) VALUE SPACES.
01  PL-SRC                    PIC X(4) VALUE SPACES.

*> Past journal loading & comparison helpers
01  WS-PAST-GEN               PIC 9(4) VALUE 0.
01  WS-PAST-BACK              PIC 9(4) COMP-5 VALUE 0.
01  WS-PAST-SAME-DAY          PIC 9 VALUE 1.
01  WS-I                      PIC 9(6) COMP-5 VALUE 0.
01  WS-J                      PIC 9(6) COMP-5 VALUE 0.
01  WS-K                      PIC 9(6) COMP-5 VALUE 0.
01  WS-L                      PIC 9(9) COMP-5 VALUE 0.
01  WS-U                      PIC 9(6) COMP-5 VALUE 0.
01  WS-OPN-AGTS               PIC 9(4) COMP-5 VALUE 0.
01  WS-OPN-DUP                PIC 9 VALUE 0.
01  WS-EXP-STR                PIC X(128) VALUE SPACES.
01  WS-ACT-STR                PIC X(128) VALUE SPACES.
01  WS-MNY-FMT                PIC -(13)9.99.
01  WS-SEQ-FMT                PIC 9(6) VALUE 0.
01  WS-POST-FMT               PIC 9(9) VALUE 0.
01  WS-JN-TMP-ACCT            PIC 9(8) VALUE 0.
01  WS-JN-TMP-SEQ             PIC 9(6) VALUE 0.

LINKAGE SECTION.
01  LK-GEN                    PIC 9(4).
01  LK-BUS-DATE               PIC 9(8).
01  LK-OK                     PIC 9.
01  LK-REASON                 PIC X(96).

PROCEDURE DIVISION USING LK-GEN LK-BUS-DATE LK-OK LK-REASON.
MAIN-PARA.
    MOVE 1 TO LK-OK
    MOVE SPACES TO LK-REASON
    MOVE 0 TO WS-FAIL WS-SIZE-ERR WS-IS-CLOSE
    MOVE 0 TO AC-N AG-N HL-N PD-N RP-N UR-N JP-N RV-N
    MOVE 0 TO RT-N FT-N SD-N JN-N RN-N LN-N SG-N
    MOVE 0 TO PQ-N QM-M QM-N QM-CNT POL-STRICT POL-REQ-V2 POL-REQ-DUAL
    MOVE "LEDGERBOL-SYNTHETIC-V3" TO POL-LEDGER-ID
    MOVE 0 TO RA-N RR-N WS-CFG-PREV-KIND WS-RPT-K
    MOVE 0 TO WS-GEN-GRP-SEQ DRP-N FG-N GH-N GM-N
    MOVE 0 TO TY-FOUND TY-MISS TY-SKIP TY-FREJ TY-READ
              TY-POST TY-HELD TY-REJ TY-RSKIP

    IF LK-GEN = 0
        GOBACK
    END-IF
    COMPUTE WS-PREV-GEN = LK-GEN - 1
    MOVE WS-PREV-GEN TO WS-PREV-STR
    MOVE LK-GEN      TO WS-CUR-STR
    MOVE LK-BUS-DATE TO WS-BUS-DATE

    PERFORM LOAD-PRIOR-STATE
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM LOAD-SEALED-REPEAT-CFG
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM LOAD-SEALED-SCHEDULES
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM REPLAY-SEALED-INBOX
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF

    IF WS-IS-CLOSE = 1
        PERFORM LOAD-PRIOR-PQ-KEYS
        IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
        PERFORM RUN-PERIOD-CLOSE
    ELSE
        PERFORM RUN-STANDING
        PERFORM RUN-EXPIRIES
        PERFORM RUN-INTEREST
    END-IF

    IF WS-SIZE-ERR NOT = 0
        MOVE "ARITHMETIC_SIZE_ERROR" TO LK-REASON
        MOVE 1 TO WS-FAIL
    END-IF
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF

    PERFORM COMPARE-MASTER
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM COMPARE-HOLDS
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM COMPARE-PENDING
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM COMPARE-GROUPS
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM COMPARE-PQ-KEYS
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM COMPARE-REJECTS
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM COMPARE-JOURNAL
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF
    PERFORM COMPARE-SUMMARY
    IF WS-FAIL = 1 PERFORM FINISH-FAIL GOBACK END-IF

    GOBACK.

FINISH-FAIL.
    MOVE 0 TO LK-OK
    IF LK-REASON = SPACES
        MOVE "DECISION_REPLAY_MISMATCH" TO LK-REASON
    END-IF
    .

FAIL-WITH.
    MOVE 1 TO WS-FAIL
    .

*> -------------------------------------------------------- load sealed prior state

LOAD-PRIOR-STATE.
    *> 1. Prior master
    MOVE SPACES TO WS-PATH
    STRING "master/master.g" WS-PREV-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT MASTER-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_PRIOR_MASTER" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ MASTER-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF AC-N >= 256
                    MOVE "PRIOR_MASTER_CAP" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                ADD 1 TO AC-N
                MOVE MAST-ACCT-ID        TO AC-ID(AC-N)
                MOVE MAST-AGENT-ID       TO AC-AGENT(AC-N)
                MOVE MAST-ACCT-NAME      TO AC-NAME(AC-N)
                MOVE MAST-CLASS          TO AC-CLASS(AC-N)
                MOVE MAST-TIER           TO AC-TIER(AC-N)
                MOVE MAST-STATUS         TO AC-ST(AC-N)
                MOVE MAST-BALANCE        TO BX-MNY-V99
                MOVE BX-MNY              TO AC-MNY(AC-N)
                MOVE MAST-CREDIT-LIMIT   TO BX-MNY-V99
                MOVE BX-MNY              TO AC-MNY-CRDT(AC-N)
                MOVE MAST-DAILY-LIMIT    TO BX-MNY-V99
                MOVE BX-MNY              TO AC-MNY-DAYCAP(AC-N)
                MOVE MAST-TXN-LIMIT      TO BX-MNY-V99
                MOVE BX-MNY              TO AC-MNY-TXNCAP(AC-N)
                MOVE MAST-HITL-LIMIT     TO BX-MNY-V99
                MOVE BX-MNY              TO AC-MNY-HITL(AC-N)
                MOVE MAST-LAST-SEQ       TO AC-SEQ(AC-N) AC-OPEN-SEQ(AC-N)
                MOVE MAST-OPEN-DATE      TO AC-OPEN(AC-N)
                MOVE MAST-LAST-POST-DATE TO AC-LAST(AC-N)
                MOVE MAST-POST-COUNT     TO AC-POSTS(AC-N)
                MOVE 0 TO AC-MNY-USED(AC-N) AC-MNY-GRP(AC-N)
        END-READ
    END-PERFORM
    CLOSE MASTER-FILE
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF

    PERFORM BUILD-AGENT-LIST

    *> 2. Prior holds
    MOVE SPACES TO WS-PATH
    STRING "master/holds.g" WS-PREV-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES AND HL-N < 256
                        MOVE FD-TEXT-REC(1:128) TO HOLD-REC
                        ADD 1 TO HL-N
                        MOVE HOLD-ID          TO HL-ID(HL-N)
                        MOVE HOLD-PAYER-ACCT  TO HL-PAYER(HL-N)
                        MOVE HOLD-PAYEE-ACCT  TO HL-PAYEE(HL-N)
                        MOVE HOLD-AMOUNT      TO BX-MNY-V99
                        MOVE BX-MNY           TO HL-MNY(HL-N)
                        MOVE HOLD-CREATE-DATE TO HL-CREATE(HL-N)
                        MOVE HOLD-EXPIRY-DATE TO HL-EXPIRY(HL-N)
                        MOVE HOLD-STATUS      TO HL-ST(HL-N)
                        MOVE HOLD-AGENT-ID    TO HL-AGENT(HL-N)
                        MOVE SPACES           TO HL-LOCK(HL-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF

    *> 3. Prior HTLC hashlocks
    MOVE SPACES TO WS-PATH
    STRING "master/htlc.g" WS-PREV-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES
                        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > HL-N
                            IF HL-ID(WS-I) = FD-TEXT-REC(1:12)
                                MOVE FD-TEXT-REC(13:64) TO HL-LOCK(WS-I)
                                EXIT PERFORM
                            END-IF
                        END-PERFORM
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF

    *> 4. Prior pending items (keep exact raw row for PEND-DIGEST)
    MOVE SPACES TO WS-PATH
    STRING "master/pending.g" WS-PREV-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES AND PD-N < 256
                        MOVE FD-TEXT-REC(1:128) TO PEND-REC
                        ADD 1 TO PD-N
                        MOVE PEND-ID          TO PD-ID(PD-N)
                        MOVE PEND-AGENT-ID    TO PD-AGENT(PD-N)
                        MOVE PEND-DR-ACCT     TO PD-DR(PD-N)
                        MOVE PEND-CR-ACCT     TO PD-CR(PD-N)
                        MOVE PEND-AMOUNT      TO BX-MNY-V99
                        MOVE BX-MNY           TO PD-MNY(PD-N)
                        MOVE PEND-CREATE-DATE TO PD-CREATE(PD-N)
                        MOVE PEND-EXPIRY-DATE TO PD-EXPIRY(PD-N)
                        MOVE PEND-STATUS      TO PD-ST(PD-N)
                        MOVE PEND-MEMO        TO PD-MEMO(PD-N)
                        MOVE PEND-REC         TO PD-RAW(PD-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF

    *> 4b. Prior sealed repeating-group headers and members (master/groups.g<g-1>)
    MOVE SPACES TO WS-PATH
    STRING "master/groups.g" WS-PREV-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC(1:8) = "GRP-HDR|" AND GH-N < 64
                        ADD 1 TO GH-N
                        MOVE FD-TEXT-REC(9:12)  TO GH-ID(GH-N)
                        MOVE FD-TEXT-REC(22:12) TO GH-AGENT(GH-N)
                        MOVE FD-TEXT-REC(35:8)  TO GH-DR(GH-N)
                        MOVE FD-TEXT-REC(44:8)  TO GH-CR(GH-N)
                        MOVE FUNCTION NUMVAL(FD-TEXT-REC(53:15)) TO GH-MNY-EA(GH-N)
                        MOVE FUNCTION NUMVAL(FD-TEXT-REC(69:4))  TO GH-CNT(GH-N)
                        MOVE FUNCTION NUMVAL(FD-TEXT-REC(74:4))  TO GH-K(GH-N)
                        MOVE FD-TEXT-REC(79:64) TO GH-DIGEST(GH-N)
                    END-IF
                    IF FD-TEXT-REC(1:8) = "GRP-MEM|" AND GM-N < 2048
                        ADD 1 TO GM-N
                        MOVE FD-TEXT-REC(9:12)  TO GM-GRP-ID(GM-N)
                        MOVE FUNCTION NUMVAL(FD-TEXT-REC(22:4)) TO GM-SEQ(GM-N)
                        MOVE FD-TEXT-REC(27:6)  TO GM-REC-NO(GM-N)
                        MOVE FD-TEXT-REC(34:12) TO GM-TXN-REF(GM-N)
                        MOVE FUNCTION NUMVAL(FD-TEXT-REC(47:15)) TO GM-MNY(GM-N)
                        MOVE FD-TEXT-REC(63:4)  TO GM-FEE-CODE(GM-N)
                        MOVE FD-TEXT-REC(68:68) TO GM-MEMO(GM-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF

    *> 5. Prior replay table
    MOVE SPACES TO WS-PATH
    STRING "master/replay.g" WS-PREV-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC(1:15) = "FILES-ACCEPTED|" EXIT PERFORM END-IF
                    IF FD-TEXT-REC NOT = SPACES AND RP-N < 256
                        ADD 1 TO RP-N
                        MOVE FD-TEXT-REC(1:12)  TO RP-AGENT(RP-N)
                        MOVE FUNCTION NUMVAL(FD-TEXT-REC(14:6)) TO RP-SEQ(RP-N)
                        MOVE FD-TEXT-REC(21:64) TO RP-HASH(RP-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF

    *> 6. Past journals (last 30 gens for E035, g-1 for REV, same-day for daily cap & H002)
    MOVE WS-PREV-GEN TO WS-PAST-GEN
    MOVE 1 TO WS-PAST-SAME-DAY
    PERFORM VARYING WS-PAST-BACK FROM 1 BY 1
        UNTIL WS-PAST-GEN = 0 OR WS-FAIL = 1
            OR (WS-PAST-BACK > 30 AND WS-PAST-SAME-DAY = 0)
        PERFORM LOAD-ONE-PAST-JOURNAL
        SUBTRACT 1 FROM WS-PAST-GEN
    END-PERFORM
    .

BUILD-AGENT-LIST.
    MOVE 12000000 TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE 1 TO AG-N
    MOVE "OPERATOR" TO AG-NAME(1)
    MOVE WS-FA-IX   TO AG-PRIM-IX(1)
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
        IF AC-AGENT(WS-I) NOT = "SYSTEM"
            MOVE 0 TO WS-K
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > AG-N
                IF AG-NAME(WS-J) = AC-AGENT(WS-I)
                    MOVE WS-J TO WS-K
                    EXIT PERFORM
                END-IF
            END-PERFORM
            IF WS-K = 0 AND AG-N < 64
                ADD 1 TO AG-N
                MOVE AC-AGENT(WS-I) TO AG-NAME(AG-N)
                MOVE WS-I           TO AG-PRIM-IX(AG-N)
            END-IF
            IF WS-K > 0
                IF AC-SEQ(WS-I) > AC-SEQ(AG-PRIM-IX(WS-K))
                    MOVE AC-SEQ(WS-I) TO AC-SEQ(AG-PRIM-IX(WS-K))
                    MOVE AC-SEQ(WS-I) TO AC-OPEN-SEQ(AG-PRIM-IX(WS-K))
                END-IF
            END-IF
        END-IF
    END-PERFORM
    .

LOAD-ONE-PAST-JOURNAL.
    MOVE SPACES TO WS-PATH
    STRING "master/journal.g" WS-PAST-GEN DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                MOVE FD-TEXT-REC(1:160) TO JRN-REC
                IF JRN-BUS-DATE NOT = WS-BUS-DATE
                    MOVE 0 TO WS-PAST-SAME-DAY
                END-IF
                IF WS-PAST-BACK = 1
                    IF JP-N >= 16384
                        MOVE "PREV_JOURNAL_CAP" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                    END-IF
                    ADD 1 TO JP-N
                    MOVE JRN-ACCT-ID      TO JP-ACCT(JP-N)
                    MOVE JRN-TXN-REF      TO JP-REF(JP-N)
                    MOVE JRN-AGENT-ID     TO JP-AGENT(JP-N)
                    MOVE JRN-COUNTER-ACCT TO JP-CTR(JP-N)
                    MOVE JRN-SIGN         TO JP-SIGN(JP-N)
                    MOVE JRN-AMOUNT       TO BX-MNY-V99
                    MOVE BX-MNY           TO JP-MNY(JP-N)
                    MOVE JRN-SOURCE       TO JP-SRC(JP-N)
                END-IF
                IF JRN-TXN-CODE = "XFR" OR JRN-TXN-CODE = "CMP" OR JRN-TXN-CODE = "SPL"
                    OR JRN-TXN-CODE = "HLD" OR JRN-TXN-CODE = "APR"
                    IF WS-PAST-BACK <= 30
                        MOVE JRN-AGENT-ID TO PL-AGENT
                        MOVE JRN-TXN-REF  TO PL-REF
                        PERFORM NOTE-USED-REF
                    END-IF
                    IF JRN-BUS-DATE = WS-BUS-DATE AND JRN-SIGN = "+"
                        AND JRN-TXN-CODE NOT = "APR"
                        MOVE JRN-ACCT-ID TO WS-FA-ID
                        PERFORM FIND-ACCT
                        IF WS-FA-IX > 0
                            MOVE JRN-AMOUNT TO BX-MNY-V99
                            ADD BX-MNY TO AC-MNY-USED(WS-FA-IX)
                                ON SIZE ERROR MOVE WS-MNY-TOP TO AC-MNY-USED(WS-FA-IX)
                            END-ADD
                        END-IF
                        IF JRN-TXN-CODE = "XFR" AND JRN-AGENT-ID NOT = "OPERATOR"
                            PERFORM NOTE-DAY-REPEAT-COUNT
                        END-IF
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    .

NOTE-DAY-REPEAT-COUNT.
    MOVE JRN-AMOUNT TO BX-MNY-V99
    MOVE 0 TO WS-GRP-FOUND
    PERFORM VARYING WS-GRP-G FROM 1 BY 1 UNTIL WS-GRP-G > DRP-N
        IF DRP-AGENT(WS-GRP-G) = JRN-AGENT-ID
            AND DRP-DR(WS-GRP-G) = JRN-ACCT-ID
            AND DRP-CR(WS-GRP-G) = JRN-COUNTER-ACCT
            AND DRP-MNY(WS-GRP-G) = BX-MNY
            ADD 1 TO DRP-CNT(WS-GRP-G)
            MOVE 1 TO WS-GRP-FOUND
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-GRP-FOUND = 0 AND DRP-N < 512
        ADD 1 TO DRP-N
        MOVE JRN-AGENT-ID     TO DRP-AGENT(DRP-N)
        MOVE JRN-ACCT-ID      TO DRP-DR(DRP-N)
        MOVE JRN-COUNTER-ACCT TO DRP-CR(DRP-N)
        MOVE BX-MNY           TO DRP-MNY(DRP-N)
        MOVE 1                TO DRP-CNT(DRP-N)
    END-IF
    .

LOAD-SEALED-REPEAT-CFG.
    MOVE 0 TO WS-RPT-K
    MOVE SPACES TO WS-PATH
    STRING "master/repeat.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF WS-CFG-LINES
        PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC = SPACES EXIT PERFORM CYCLE END-IF
                    ADD 1 TO WS-CFG-LINES
                    IF WS-CFG-LINES > 1 OR FD-TEXT-REC(1:12) NOT = "REPEAT-HOLD|"
                        MOVE "MALFORMED_REPEAT_SCHEDULE" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                    END-IF
                    MOVE FUNCTION TRIM(FD-TEXT-REC(13:)) TO WS-RPT-K-STR
                    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-RPT-K-STR)) TO WS-RPT-K-LEN
                    IF WS-RPT-K-LEN < 1 OR WS-RPT-K-LEN > 4
                        OR WS-RPT-K-STR(1:WS-RPT-K-LEN) IS NOT NUMERIC
                        MOVE "MALFORMED_REPEAT_SCHEDULE" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                    END-IF
                    MOVE FUNCTION NUMVAL(WS-RPT-K-STR(1:WS-RPT-K-LEN)) TO WS-RPT-K
                    IF WS-RPT-K > 255
                        MOVE "MALFORMED_REPEAT_SCHEDULE" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF
    .

LOAD-PRIOR-PQ-KEYS.
    MOVE 0 TO PQ-N
    MOVE SPACES TO WS-PATH
    STRING "master/pq-keys.g" WS-PREV-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES AND PQ-N < 64
                        ADD 1 TO PQ-N
                        MOVE FD-TEXT-REC(1:12)  TO PQ-AGENT(PQ-N)
                        MOVE FD-TEXT-REC(14:2)  TO PQ-HEIGHT(PQ-N)
                        MOVE FD-TEXT-REC(17:64) TO PQ-ROOT(PQ-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF
    .

LOAD-SEALED-SCHEDULES.
    MOVE SPACES TO WS-PATH
    STRING "master/rates.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES AND RT-N < 32
                        ADD 1 TO RT-N
                        MOVE FD-TEXT-REC(1:64) TO RT-REC(RT-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF

    MOVE SPACES TO WS-PATH
    STRING "master/fees.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES AND FT-N < 16
                        ADD 1 TO FT-N
                        MOVE FD-TEXT-REC(1:96) TO FT-REC(FT-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF

    MOVE SPACES TO WS-PATH
    STRING "master/standing.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES AND SD-N < 64
                        ADD 1 TO SD-N
                        MOVE FD-TEXT-REC(1:128) TO SD-REC(SD-N)
                    END-IF
            END-READ
        END-PERFORM
        CLOSE TEXT-FILE
    END-IF
    .

*> -------------------------------------------------------- read & verify inbox.gNNNN

REPLAY-SEALED-INBOX.
    MOVE SPACES TO WS-BUNDLE-PATH
    STRING "master/inbox.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-BUNDLE-PATH
    OPEN INPUT BUNDLE-FILE
    IF WS-BSTAT NOT = "00"
        MOVE "CANNOT_OPEN_INBOX_BUNDLE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    *> Read header line
    MOVE SPACES TO FD-BUNDLE-REC
    READ BUNDLE-FILE
        AT END
            CLOSE BUNDLE-FILE
            MOVE "EMPTY_INBOX_BUNDLE" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
    END-READ
    IF WS-BSTAT NOT = "00"
        CLOSE BUNDLE-FILE
        MOVE "MALFORMED_INBOX_HEADER" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN = 53
        AND FD-BUNDLE-REC(1:13) = "INBOX-V1|GEN="
        AND FD-BUNDLE-REC(14:4) = WS-CUR-STR
        AND FD-BUNDLE-REC(18:6) = "|DATE="
        AND FD-BUNDLE-REC(24:8) = WS-BUS-DATE
        AND FD-BUNDLE-REC(32:22) = "|FILES=0000|MODE=CLOSE"
        MOVE 1 TO WS-IS-CLOSE
        MOVE 0 TO WS-EXP-FILES
    ELSE
        IF WS-B-TRIM-LEN = 42
            AND FD-BUNDLE-REC(1:13) = "INBOX-V1|GEN="
            AND FD-BUNDLE-REC(14:4) = WS-CUR-STR
            AND FD-BUNDLE-REC(18:6) = "|DATE="
            AND FD-BUNDLE-REC(24:8) = WS-BUS-DATE
            AND FD-BUNDLE-REC(32:7) = "|FILES="
            AND FD-BUNDLE-REC(39:4) IS NUMERIC
            MOVE 0 TO WS-IS-CLOSE
            MOVE FD-BUNDLE-REC(39:4) TO WS-EXP-FILES
        ELSE
            CLOSE BUNDLE-FILE
            MOVE "MALFORMED_INBOX_HEADER" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
        END-IF
    END-IF

    MOVE 0 TO WS-SEEN-FILES WS-PREV-AG-IX WS-END-SEEN WS-BEOF
    PERFORM UNTIL WS-BEOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-BUNDLE-REC
        READ BUNDLE-FILE
            AT END MOVE 1 TO WS-BEOF
            NOT AT END
                IF WS-END-SEEN = 1
                    MOVE "TRAILING_DATA_AFTER_INBOX_END" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                IF FD-BUNDLE-REC(1:10) = "INBOX-END|"
                    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
                    IF WS-B-TRIM-LEN NOT = 14
                        OR FD-BUNDLE-REC(11:4) IS NOT NUMERIC
                        OR FUNCTION NUMVAL(FD-BUNDLE-REC(11:4)) NOT = WS-EXP-FILES
                        OR WS-SEEN-FILES NOT = WS-EXP-FILES
                        MOVE "INBOX_END_COUNT_MISMATCH" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                    END-IF
                    MOVE 1 TO WS-END-SEEN
                ELSE
                    IF WS-IS-CLOSE = 1
                        MOVE "UNEXPECTED_FILE_IN_CLOSE_INBOX" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                    END-IF
                    IF FD-BUNDLE-REC(1:10) = "INBOX-CFG|"
                        IF WS-SEEN-FILES > 0
                            MOVE "INBOX_CFG_AFTER_FILE" TO LK-REASON
                            PERFORM FAIL-WITH
                            EXIT PERFORM
                        END-IF
                        PERFORM READ-ONE-BUNDLED-CFG
                    ELSE
                        IF FD-BUNDLE-REC(1:11) = "INBOX-FILE|"
                            PERFORM READ-ONE-BUNDLED-AGENT
                        ELSE
                            MOVE "MALFORMED_INBOX_RECORD" TO LK-REASON
                            PERFORM FAIL-WITH
                            EXIT PERFORM
                        END-IF
                    END-IF
                END-IF
        END-READ
    END-PERFORM
    CLOSE BUNDLE-FILE
    IF WS-FAIL = 0 AND WS-END-SEEN = 0
        MOVE "TRUNCATED_INBOX_BUNDLE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF WS-FAIL = 0 AND WS-IS-CLOSE = 0
        COMPUTE TY-MISS = AG-N - TY-FOUND
    END-IF
    .

READ-ONE-BUNDLED-CFG.
    *> Format: INBOX-CFG|<KIND-12>|<SHA256-64> (87 chars)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN NOT = 87 OR FD-BUNDLE-REC(23:1) NOT = "|"
        MOVE "MALFORMED_INBOX_CFG_HEADER" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE FD-BUNDLE-REC(11:12) TO WS-CFG-KIND-STR
    MOVE FD-BUNDLE-REC(24:64) TO WS-CFG-HASH
    MOVE 0 TO WS-CFG-CUR-KIND
    EVALUATE FUNCTION TRIM(WS-CFG-KIND-STR)
        WHEN "PQ-KEYS"   MOVE 1 TO WS-CFG-CUR-KIND
        WHEN "QUORUM"    MOVE 2 TO WS-CFG-CUR-KIND
        WHEN "PQ-POLICY" MOVE 3 TO WS-CFG-CUR-KIND
        WHEN "REVOKED"   MOVE 4 TO WS-CFG-CUR-KIND
        WHEN OTHER
            MOVE "INBOX_CFG_UNKNOWN_KIND" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
    END-EVALUATE
    IF WS-CFG-CUR-KIND <= WS-CFG-PREV-KIND
        MOVE "INBOX_CFG_ORDER_OR_DUPLICATE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE WS-CFG-CUR-KIND TO WS-CFG-PREV-KIND

    MOVE 0 TO WS-CFG-RECS WS-CFG-RAW-LLEN WS-CFG-LINES WS-DUAL-STREAM
    MOVE SPACES TO WS-CFG-RAW-LINE
    PERFORM STREAM-SHA-INIT

    PERFORM UNTIL WS-BEOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-BUNDLE-REC
        READ BUNDLE-FILE
            AT END
                MOVE "TRUNCATED_INBOX_CFG_SECTION" TO LK-REASON
                PERFORM FAIL-WITH
                MOVE 1 TO WS-BEOF
            NOT AT END
                IF FD-BUNDLE-REC(1:14) = "INBOX-CFG-END|"
                    PERFORM FINISH-BUNDLED-CFG
                    EXIT PERFORM
                END-IF
                EVALUATE FD-BUNDLE-REC(1:2)
                    WHEN "C|"
                        PERFORM HANDLE-TEXT-LINE-CFG
                    WHEN "Z|"
                        PERFORM HANDLE-HEX-LINE-CFG
                    WHEN OTHER
                        MOVE "MALFORMED_INBOX_CFG_TAG" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                END-EVALUATE
        END-READ
    END-PERFORM
    .

HANDLE-TEXT-LINE-CFG.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN < 3 OR FD-BUNDLE-REC(WS-B-TRIM-LEN:1) NOT = "|"
        MOVE "MALFORMED_INBOX_C_LINE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-B-PAY-LEN = WS-B-TRIM-LEN - 3
    IF WS-B-PAY-LEN > 0
        MOVE FD-BUNDLE-REC(3:WS-B-PAY-LEN) TO WS-SBUF-STR(1:WS-B-PAY-LEN)
        MOVE X"0A" TO WS-SBUF-STR(WS-B-PAY-LEN + 1:1)
        COMPUTE WS-SBUF-LEN = WS-B-PAY-LEN + 1
    ELSE
        MOVE X"0A" TO WS-SBUF-STR(1:1)
        MOVE 1 TO WS-SBUF-LEN
    END-IF
    PERFORM STREAM-SHA-FEED
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    ADD 1 TO WS-CFG-RECS

    IF WS-CFG-RAW-LLEN = 0
        MOVE SPACES TO WS-CFG-RAW-LINE
        IF WS-B-PAY-LEN > 0
            MOVE FD-BUNDLE-REC(3:WS-B-PAY-LEN) TO WS-CFG-RAW-LINE(1:WS-B-PAY-LEN)
        END-IF
        PERFORM PARSE-ONE-CFG-LINE
        MOVE SPACES TO WS-CFG-RAW-LINE
    ELSE
        PERFORM PUSH-CFG-FEED-TO-LINES
    END-IF
    .

HANDLE-HEX-LINE-CFG.
    PERFORM DECODE-HEX-BUNDLE-LINE
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    MOVE WS-HEX-BYTES(1:WS-B-X-LEN) TO WS-SBUF-STR(1:WS-B-X-LEN)
    MOVE WS-B-X-LEN TO WS-SBUF-LEN
    PERFORM STREAM-SHA-FEED
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    ADD 1 TO WS-CFG-RECS
    PERFORM PUSH-CFG-FEED-TO-LINES
    .

PUSH-CFG-FEED-TO-LINES.
    PERFORM VARYING WS-B-I FROM 1 BY 1 UNTIL WS-B-I > WS-SBUF-LEN OR WS-FAIL = 1
        MOVE WS-SBUF-STR(WS-B-I:1) TO WS-B-CH
        IF WS-B-CH = X"0A"
            IF WS-CFG-RAW-LLEN > 0 AND WS-CFG-RAW-LINE(WS-CFG-RAW-LLEN:1) = X"0D"
                MOVE SPACE TO WS-CFG-RAW-LINE(WS-CFG-RAW-LLEN:1)
                SUBTRACT 1 FROM WS-CFG-RAW-LLEN
            END-IF
            PERFORM PARSE-ONE-CFG-LINE
            MOVE 0 TO WS-CFG-RAW-LLEN
            MOVE SPACES TO WS-CFG-RAW-LINE
        ELSE
            IF WS-CFG-RAW-LLEN < 256
                ADD 1 TO WS-CFG-RAW-LLEN
                MOVE WS-B-CH TO WS-CFG-RAW-LINE(WS-CFG-RAW-LLEN:1)
            END-IF
        END-IF
    END-PERFORM
    .

FINISH-BUNDLED-CFG.
    *> Format: INBOX-CFG-END|<KIND-12>|<RECS-6> (33 chars)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN NOT = 33
        OR FD-BUNDLE-REC(15:12) NOT = WS-CFG-KIND-STR
        OR FD-BUNDLE-REC(27:1) NOT = "|"
        OR FD-BUNDLE-REC(28:6) IS NOT NUMERIC
        MOVE "MALFORMED_INBOX_CFG_END" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF FUNCTION NUMVAL(FD-BUNDLE-REC(28:6)) NOT = WS-CFG-RECS
        MOVE "INBOX_CFG_END_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF WS-CFG-RAW-LLEN > 0
        PERFORM PARSE-ONE-CFG-LINE
        IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
        MOVE 0 TO WS-CFG-RAW-LLEN
        MOVE SPACES TO WS-CFG-RAW-LINE
    END-IF
    PERFORM STREAM-SHA-FINAL
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    IF WS-ST-HASH NOT = WS-CFG-HASH
        MOVE "INBOX_CFG_SHA256_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF WS-CFG-CUR-KIND = 2 AND (QM-M = 0 OR QM-CNT NOT = QM-N)
        MOVE "MALFORMED_QUORUM_CFG" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

PARSE-ONE-CFG-LINE.
    ADD 1 TO WS-CFG-LINES
    IF WS-CFG-LINES > 5000
        MOVE "INBOX_CFG_TOO_LONG" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF WS-CFG-RAW-LINE = SPACES OR WS-CFG-RAW-LINE(1:1) = "#"
        EXIT PARAGRAPH
    END-IF
    EVALUATE WS-CFG-CUR-KIND
        WHEN 1
            *> PQ-KEYS: AGENT(12)|HH(2)|ROOT(64)
            IF PQ-N >= 64
                MOVE "PQ_KEYS_CFG_CAP" TO LK-REASON
                PERFORM FAIL-WITH
                EXIT PARAGRAPH
            END-IF
            MOVE WS-CFG-RAW-LINE(17:64) TO WS-HEX-STR
            PERFORM CHECK-HEX-64
            IF WS-HEX-OK = 0 OR WS-CFG-RAW-LINE(1:12) = SPACES
                OR WS-CFG-RAW-LINE(81:) NOT = SPACES
                OR WS-CFG-RAW-LINE(13:1) NOT = "|"
                OR WS-CFG-RAW-LINE(16:1) NOT = "|"
                OR WS-CFG-RAW-LINE(14:2) IS NOT NUMERIC
                OR WS-CFG-RAW-LINE(14:2) < "01" OR WS-CFG-RAW-LINE(14:2) > "10"
                MOVE "MALFORMED_PQ_KEYS_CFG" TO LK-REASON
                PERFORM FAIL-WITH
                EXIT PARAGRAPH
            END-IF
            MOVE WS-CFG-RAW-LINE(1:12) TO WS-CFG-NAME
            PERFORM CHECK-CFG-AGENT-KNOWN
            IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > PQ-N
                IF FUNCTION TRIM(PQ-AGENT(WS-J)) = FUNCTION TRIM(WS-CFG-NAME)
                    MOVE "DUPLICATE_PQ_KEY_CFG" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PARAGRAPH
                END-IF
            END-PERFORM
            ADD 1 TO PQ-N
            MOVE WS-CFG-RAW-LINE(1:12)  TO PQ-AGENT(PQ-N)
            MOVE WS-CFG-RAW-LINE(14:2)  TO PQ-HEIGHT(PQ-N)
            MOVE WS-CFG-RAW-LINE(17:64) TO PQ-ROOT(PQ-N)
        WHEN 2
            *> QUORUM: Q-HDR|MM|NN and Q-KEY|SIGNER(12)|HH(2)|ROOT(64)
            EVALUATE WS-CFG-RAW-LINE(1:6)
                WHEN "Q-HDR|"
                    IF WS-CFG-RAW-LINE(7:2) IS NOT NUMERIC
                        OR WS-CFG-RAW-LINE(9:1) NOT = "|"
                        OR WS-CFG-RAW-LINE(10:2) IS NOT NUMERIC
                        OR WS-CFG-RAW-LINE(12:) NOT = SPACES
                        OR WS-CFG-RAW-LINE(7:2) = "00"
                        OR WS-CFG-RAW-LINE(7:2) > WS-CFG-RAW-LINE(10:2)
                        OR QM-M > 0
                        MOVE "MALFORMED_QUORUM_HDR" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PARAGRAPH
                    END-IF
                    MOVE FUNCTION NUMVAL(WS-CFG-RAW-LINE(7:2))  TO QM-M
                    MOVE FUNCTION NUMVAL(WS-CFG-RAW-LINE(10:2)) TO QM-N
                WHEN "Q-KEY|"
                    IF QM-CNT >= 16
                        MOVE "QUORUM_CFG_CAP" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PARAGRAPH
                    END-IF
                    MOVE WS-CFG-RAW-LINE(23:64) TO WS-HEX-STR
                    PERFORM CHECK-HEX-64
                    IF WS-HEX-OK = 0 OR WS-CFG-RAW-LINE(7:12) = SPACES
                        OR WS-CFG-RAW-LINE(87:) NOT = SPACES
                        OR WS-CFG-RAW-LINE(19:1) NOT = "|"
                        OR WS-CFG-RAW-LINE(22:1) NOT = "|"
                        OR WS-CFG-RAW-LINE(20:2) IS NOT NUMERIC
                        OR WS-CFG-RAW-LINE(20:2) < "01" OR WS-CFG-RAW-LINE(20:2) > "10"
                        OR WS-CFG-RAW-LINE(7:12) IS NOT PLAIN-ASCII
                        MOVE "MALFORMED_QUORUM_KEY" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PARAGRAPH
                    END-IF
                    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > QM-CNT
                        IF FUNCTION TRIM(QM-SIGNER(WS-J)) = FUNCTION TRIM(WS-CFG-RAW-LINE(7:12))
                            OR QM-ROOT(WS-J) = WS-CFG-RAW-LINE(23:64)
                            MOVE "DUPLICATE_QUORUM_KEY" TO LK-REASON
                            PERFORM FAIL-WITH
                            EXIT PARAGRAPH
                        END-IF
                    END-PERFORM
                    ADD 1 TO QM-CNT
                    MOVE WS-CFG-RAW-LINE(7:12)  TO QM-SIGNER(QM-CNT)
                    MOVE WS-CFG-RAW-LINE(20:2)  TO QM-HEIGHT(QM-CNT)
                    MOVE WS-CFG-RAW-LINE(23:64) TO QM-ROOT(QM-CNT)
                    MOVE 0                      TO QM-USED(QM-CNT)
                WHEN OTHER
                    MOVE "MALFORMED_QUORUM_CFG" TO LK-REASON
                    PERFORM FAIL-WITH
            END-EVALUATE
        WHEN 3
            *> PQ-POLICY
            EVALUATE TRUE
                WHEN WS-CFG-RAW-LINE = "POLICY|STRICT"
                    MOVE 1 TO POL-STRICT
                WHEN WS-CFG-RAW-LINE(1:10) = "LEDGER-ID|"
                     AND WS-CFG-RAW-LINE(11:24) NOT = SPACES
                     AND WS-CFG-RAW-LINE(35:) = SPACES
                    MOVE FUNCTION TRIM(WS-CFG-RAW-LINE(11:24)) TO POL-LEDGER-ID
                WHEN WS-CFG-RAW-LINE = "REQUIRE-V2|Y"
                    MOVE 1 TO POL-REQ-V2
                WHEN WS-CFG-RAW-LINE = "REQUIRE-DUAL-HASH|Y"
                     OR WS-CFG-RAW-LINE = "REQUIRE-TRIPLE-HASH|Y"
                    MOVE 1 TO POL-REQ-DUAL
                WHEN WS-CFG-RAW-LINE = "REQUIRE-V2|N"
                     OR WS-CFG-RAW-LINE = "REQUIRE-DUAL-HASH|N"
                     OR WS-CFG-RAW-LINE = "REQUIRE-TRIPLE-HASH|N"
                    CONTINUE
                WHEN OTHER
                    MOVE "MALFORMED_PQ_POLICY_CFG" TO LK-REASON
                    PERFORM FAIL-WITH
            END-EVALUATE
        WHEN 4
            *> REVOKED: REV-AGENT| or REV-ROOT|
            EVALUATE TRUE
                WHEN WS-CFG-RAW-LINE(1:10) = "REV-AGENT|"
                    IF RA-N >= 32
                        MOVE "REVOKED_CFG_CAP" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PARAGRAPH
                    END-IF
                    IF WS-CFG-RAW-LINE(11:12) = SPACES OR WS-CFG-RAW-LINE(23:) NOT = SPACES
                        MOVE "MALFORMED_REVOKED_CFG" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PARAGRAPH
                    END-IF
                    MOVE WS-CFG-RAW-LINE(11:12) TO WS-CFG-NAME
                    PERFORM CHECK-CFG-AGENT-KNOWN
                    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
                    ADD 1 TO RA-N
                    MOVE WS-CFG-RAW-LINE(11:12) TO RA-ID(RA-N)
                WHEN WS-CFG-RAW-LINE(1:9) = "REV-ROOT|"
                    IF RR-N >= 32
                        MOVE "REVOKED_CFG_CAP" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PARAGRAPH
                    END-IF
                    MOVE WS-CFG-RAW-LINE(10:64) TO WS-HEX-STR
                    PERFORM CHECK-HEX-64
                    IF WS-HEX-OK = 0 OR WS-CFG-RAW-LINE(74:) NOT = SPACES
                        MOVE "MALFORMED_REVOKED_CFG" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PARAGRAPH
                    END-IF
                    ADD 1 TO RR-N
                    MOVE WS-CFG-RAW-LINE(10:64) TO RR-ROOT(RR-N)
                WHEN OTHER
                    MOVE "MALFORMED_REVOKED_CFG" TO LK-REASON
                    PERFORM FAIL-WITH
            END-EVALUATE
    END-EVALUATE
    .

CHECK-CFG-AGENT-KNOWN.
    IF WS-CFG-NAME IS NOT PLAIN-ASCII
        MOVE "MALFORMED_CFG_AGENT" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-CFG-KNOWN
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > AG-N
        IF FUNCTION TRIM(AG-NAME(WS-J)) = FUNCTION TRIM(WS-CFG-NAME)
            MOVE 1 TO WS-CFG-KNOWN
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > QM-CNT
        IF FUNCTION TRIM(QM-SIGNER(WS-J)) = FUNCTION TRIM(WS-CFG-NAME)
            MOVE 1 TO WS-CFG-KNOWN
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-CFG-KNOWN = 0
        MOVE "UNKNOWN_CFG_AGENT" TO LK-REASON
        PERFORM FAIL-WITH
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

READ-ONE-BUNDLED-AGENT.
    *> Format: INBOX-FILE|<AGENT-12>|<TXN-SHA256-64>|<HAS-SIG-1>|<SIG-SHA256-64> (155 chars)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN NOT = 155
        OR FD-BUNDLE-REC(24:1) NOT = "|"
        OR FD-BUNDLE-REC(89:1) NOT = "|"
        OR (FD-BUNDLE-REC(90:1) NOT = "0" AND FD-BUNDLE-REC(90:1) NOT = "1")
        OR FD-BUNDLE-REC(91:1) NOT = "|"
        MOVE "MALFORMED_INBOX_FILE_HEADER" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    MOVE FD-BUNDLE-REC(12:12) TO WS-AGENT
    MOVE FD-BUNDLE-REC(25:64) TO WS-CUR-TXN-HASH
    MOVE FD-BUNDLE-REC(90:1)  TO WS-CUR-HAS-SIG
    MOVE FD-BUNDLE-REC(92:64) TO WS-CUR-SIG-HASH

    *> Enforce known registered agent in strict canonical AG-TBL order
    MOVE 0 TO WS-CUR-AG-IX
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AG-N
        IF AG-NAME(WS-I) = WS-AGENT
            MOVE WS-I TO WS-CUR-AG-IX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-CUR-AG-IX = 0
        MOVE "INBOX_UNKNOWN_AGENT" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF WS-CUR-AG-IX <= WS-PREV-AG-IX
        MOVE "INBOX_AGENT_ORDER_OR_DUPLICATE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE WS-CUR-AG-IX TO WS-PREV-AG-IX
    ADD 1 TO WS-SEEN-FILES

    MOVE 0 TO LN-N SG-N WS-CUR-TXN-RECS WS-CUR-SIG-RECS WS-IN-SIG-SEC
    MOVE 0 TO WS-RAW-LLEN WS-RAW-BAD-CTL WS-RAW-LONG WS-SIG-RAW-LLEN
    MOVE SPACES TO WS-RAW-LINE WS-SIG-RAW-LINE WS-ACT-SHA512 WS-ACT-SHA3
    IF WS-CUR-HAS-SIG = "1"
        MOVE 1 TO WS-DUAL-STREAM
    ELSE
        MOVE 0 TO WS-DUAL-STREAM
    END-IF
    PERFORM STREAM-SHA-INIT

    PERFORM UNTIL WS-BEOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-BUNDLE-REC
        READ BUNDLE-FILE
            AT END
                MOVE "TRUNCATED_INBOX_AGENT_SECTION" TO LK-REASON
                PERFORM FAIL-WITH
                MOVE 1 TO WS-BEOF
            NOT AT END
                IF FD-BUNDLE-REC(1:15) = "INBOX-FILE-END|"
                    PERFORM FINISH-BUNDLED-AGENT
                    EXIT PERFORM
                END-IF
                EVALUATE FD-BUNDLE-REC(1:2)
                    WHEN "T|"
                        IF WS-IN-SIG-SEC = 1
                            MOVE "INBOX_TXN_AFTER_SIG" TO LK-REASON
                            PERFORM FAIL-WITH
                            EXIT PERFORM
                        END-IF
                        PERFORM HANDLE-TEXT-LINE-TXN
                    WHEN "X|"
                        IF WS-IN-SIG-SEC = 1
                            MOVE "INBOX_TXN_AFTER_SIG" TO LK-REASON
                            PERFORM FAIL-WITH
                            EXIT PERFORM
                        END-IF
                        PERFORM HANDLE-HEX-LINE-TXN
                    WHEN "S|"
                        IF WS-CUR-HAS-SIG NOT = "1"
                            MOVE "INBOX_UNEXPECTED_SIG" TO LK-REASON
                            PERFORM FAIL-WITH
                            EXIT PERFORM
                        END-IF
                        IF WS-IN-SIG-SEC = 0
                            PERFORM FINALIZE-TXN-HASH
                            IF WS-FAIL = 1 EXIT PERFORM END-IF
                            MOVE 1 TO WS-IN-SIG-SEC
                            MOVE 0 TO WS-DUAL-STREAM
                            PERFORM STREAM-SHA-INIT
                        END-IF
                        PERFORM HANDLE-TEXT-LINE-SIG
                    WHEN "Y|"
                        IF WS-CUR-HAS-SIG NOT = "1"
                            MOVE "INBOX_UNEXPECTED_SIG" TO LK-REASON
                            PERFORM FAIL-WITH
                            EXIT PERFORM
                        END-IF
                        IF WS-IN-SIG-SEC = 0
                            PERFORM FINALIZE-TXN-HASH
                            IF WS-FAIL = 1 EXIT PERFORM END-IF
                            MOVE 1 TO WS-IN-SIG-SEC
                            MOVE 0 TO WS-DUAL-STREAM
                            PERFORM STREAM-SHA-INIT
                        END-IF
                        PERFORM HANDLE-HEX-LINE-SIG
                    WHEN OTHER
                        MOVE "MALFORMED_INBOX_PAYLOAD_TAG" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                END-EVALUATE
        END-READ
    END-PERFORM
    .

HANDLE-TEXT-LINE-TXN.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN < 3 OR FD-BUNDLE-REC(WS-B-TRIM-LEN:1) NOT = "|"
        MOVE "MALFORMED_INBOX_T_LINE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-B-PAY-LEN = WS-B-TRIM-LEN - 3
    IF WS-B-PAY-LEN > 0
        MOVE FD-BUNDLE-REC(3:WS-B-PAY-LEN) TO WS-SBUF-STR(1:WS-B-PAY-LEN)
        MOVE X"0A" TO WS-SBUF-STR(WS-B-PAY-LEN + 1:1)
        COMPUTE WS-SBUF-LEN = WS-B-PAY-LEN + 1
    ELSE
        MOVE X"0A" TO WS-SBUF-STR(1:1)
        MOVE 1 TO WS-SBUF-LEN
    END-IF
    PERFORM STREAM-SHA-FEED
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    ADD 1 TO WS-CUR-TXN-RECS

    IF WS-RAW-LLEN = 0
        IF LN-N < 1005
            ADD 1 TO LN-N
            MOVE SPACES TO LN-REC(LN-N)
            MOVE 0 TO LN-DONE(LN-N) LN-BAD-CTL(LN-N) LN-LONG(LN-N) LN-CAND(LN-N)
            IF WS-B-PAY-LEN > 0
                IF WS-B-PAY-LEN > 128
                    MOVE FD-BUNDLE-REC(3:128) TO LN-REC(LN-N)
                    MOVE 1 TO LN-LONG(LN-N)
                ELSE
                    MOVE FD-BUNDLE-REC(3:WS-B-PAY-LEN) TO LN-REC(LN-N)(1:WS-B-PAY-LEN)
                END-IF
            END-IF
        END-IF
    ELSE
        PERFORM PUSH-FEED-TO-LINES
    END-IF
    .

HANDLE-HEX-LINE-TXN.
    PERFORM DECODE-HEX-BUNDLE-LINE
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    MOVE WS-HEX-BYTES(1:WS-B-X-LEN) TO WS-SBUF-STR(1:WS-B-X-LEN)
    MOVE WS-B-X-LEN TO WS-SBUF-LEN
    PERFORM STREAM-SHA-FEED
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    ADD 1 TO WS-CUR-TXN-RECS
    PERFORM PUSH-FEED-TO-LINES
    .

HANDLE-TEXT-LINE-SIG.
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN < 3 OR FD-BUNDLE-REC(WS-B-TRIM-LEN:1) NOT = "|"
        MOVE "MALFORMED_INBOX_S_LINE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-B-PAY-LEN = WS-B-TRIM-LEN - 3
    IF WS-B-PAY-LEN > 0
        MOVE FD-BUNDLE-REC(3:WS-B-PAY-LEN) TO WS-SBUF-STR(1:WS-B-PAY-LEN)
        MOVE X"0A" TO WS-SBUF-STR(WS-B-PAY-LEN + 1:1)
        COMPUTE WS-SBUF-LEN = WS-B-PAY-LEN + 1
    ELSE
        MOVE X"0A" TO WS-SBUF-STR(1:1)
        MOVE 1 TO WS-SBUF-LEN
    END-IF
    PERFORM STREAM-SHA-FEED
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    ADD 1 TO WS-CUR-SIG-RECS

    IF WS-SIG-RAW-LLEN = 0
        IF SG-N < 10005
            ADD 1 TO SG-N
            MOVE SPACES TO SG-LINE(SG-N)
            IF WS-B-PAY-LEN > 0
                IF WS-B-PAY-LEN > 160
                    MOVE FD-BUNDLE-REC(3:160) TO SG-LINE(SG-N)
                ELSE
                    MOVE FD-BUNDLE-REC(3:WS-B-PAY-LEN) TO SG-LINE(SG-N)(1:WS-B-PAY-LEN)
                END-IF
            END-IF
        END-IF
    ELSE
        PERFORM PUSH-SIG-FEED-TO-LINES
    END-IF
    .

HANDLE-HEX-LINE-SIG.
    PERFORM DECODE-HEX-BUNDLE-LINE
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    MOVE WS-HEX-BYTES(1:WS-B-X-LEN) TO WS-SBUF-STR(1:WS-B-X-LEN)
    MOVE WS-B-X-LEN TO WS-SBUF-LEN
    PERFORM STREAM-SHA-FEED
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    ADD 1 TO WS-CUR-SIG-RECS
    PERFORM PUSH-SIG-FEED-TO-LINES
    .

PUSH-SIG-FEED-TO-LINES.
    PERFORM VARYING WS-B-I FROM 1 BY 1 UNTIL WS-B-I > WS-SBUF-LEN
        MOVE WS-SBUF-STR(WS-B-I:1) TO WS-B-CH
        IF WS-B-CH = X"0A"
            IF WS-SIG-RAW-LLEN > 0 AND WS-SIG-RAW-LINE(WS-SIG-RAW-LLEN:1) = X"0D"
                SUBTRACT 1 FROM WS-SIG-RAW-LLEN
            END-IF
            PERFORM EMIT-SIG-LINE
        ELSE
            IF WS-SIG-RAW-LLEN < 160
                ADD 1 TO WS-SIG-RAW-LLEN
                MOVE WS-B-CH TO WS-SIG-RAW-LINE(WS-SIG-RAW-LLEN:1)
            END-IF
        END-IF
    END-PERFORM
    .

EMIT-SIG-LINE.
    IF SG-N < 10005
        ADD 1 TO SG-N
        MOVE SPACES TO SG-LINE(SG-N)
        IF WS-SIG-RAW-LLEN > 0
            MOVE WS-SIG-RAW-LINE(1:WS-SIG-RAW-LLEN) TO SG-LINE(SG-N)(1:WS-SIG-RAW-LLEN)
        END-IF
    END-IF
    MOVE 0 TO WS-SIG-RAW-LLEN
    MOVE SPACES TO WS-SIG-RAW-LINE
    .

DECODE-HEX-BUNDLE-LINE.
    *> Format: X|<LEN-4>|<HEX>, Y|<LEN-4>|<HEX>, or Z|<LEN-4>|<HEX>
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN < 9
        OR FD-BUNDLE-REC(7:1) NOT = "|"
        OR FD-BUNDLE-REC(3:4) IS NOT NUMERIC
        MOVE "MALFORMED_INBOX_HEX_LINE" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE FUNCTION NUMVAL(FD-BUNDLE-REC(3:4)) TO WS-B-X-LEN
    COMPUTE WS-B-X-CHARS = WS-B-X-LEN * 2
    IF WS-B-X-LEN < 1 OR WS-B-X-LEN > 64 OR WS-B-TRIM-LEN NOT = 7 + WS-B-X-CHARS
        MOVE "MALFORMED_INBOX_HEX_LEN" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE "D" TO WS-HEX-MODE
    MOVE WS-B-X-LEN TO WS-HEX-LEN
    MOVE SPACES TO WS-HEX-TEXT WS-HEX-BYTES
    MOVE FD-BUNDLE-REC(8:WS-B-X-CHARS) TO WS-HEX-TEXT(1:WS-B-X-CHARS)
    CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
    IF WS-HEX-ERR NOT = 0
        MOVE "MALFORMED_INBOX_HEX_DATA" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

PUSH-FEED-TO-LINES.
    PERFORM VARYING WS-B-I FROM 1 BY 1 UNTIL WS-B-I > WS-SBUF-LEN
        MOVE WS-SBUF-STR(WS-B-I:1) TO WS-B-CH
        IF WS-B-CH = X"0A"
            *> Strip CR before LF if CRLF (matching LINE SEQUENTIAL)
            IF WS-RAW-LLEN > 0 AND WS-RAW-LINE(WS-RAW-LLEN:1) = X"0D"
                SUBTRACT 1 FROM WS-RAW-LLEN
                PERFORM RECHECK-RAW-CTL
            END-IF
            PERFORM EMIT-RAW-LINE
        ELSE
            IF WS-RAW-LLEN < 128
                ADD 1 TO WS-RAW-LLEN
                MOVE WS-B-CH TO WS-RAW-LINE(WS-RAW-LLEN:1)
            ELSE
                MOVE 1 TO WS-RAW-LONG
            END-IF
            IF WS-B-CH < SPACE
                MOVE 1 TO WS-RAW-BAD-CTL
            END-IF
        END-IF
    END-PERFORM
    .

RECHECK-RAW-CTL.
    MOVE 0 TO WS-RAW-BAD-CTL
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-RAW-LLEN
        IF WS-RAW-LINE(WS-J:1) < SPACE
            MOVE 1 TO WS-RAW-BAD-CTL
            EXIT PERFORM
        END-IF
    END-PERFORM
    .

EMIT-RAW-LINE.
    IF LN-N < 1005
        ADD 1 TO LN-N
        MOVE SPACES TO LN-REC(LN-N)
        IF WS-RAW-LLEN > 0
            MOVE WS-RAW-LINE(1:WS-RAW-LLEN) TO LN-REC(LN-N)(1:WS-RAW-LLEN)
        END-IF
        MOVE 0 TO LN-DONE(LN-N) LN-CAND(LN-N)
        MOVE WS-RAW-BAD-CTL TO LN-BAD-CTL(LN-N)
        MOVE WS-RAW-LONG    TO LN-LONG(LN-N)
    END-IF
    MOVE 0 TO WS-RAW-LLEN WS-RAW-BAD-CTL WS-RAW-LONG
    MOVE SPACES TO WS-RAW-LINE
    .

FINALIZE-TXN-HASH.
    IF WS-RAW-LLEN > 0
        PERFORM EMIT-RAW-LINE
    END-IF
    PERFORM STREAM-SHA-FINAL
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    IF WS-ST-HASH NOT = WS-CUR-TXN-HASH
        MOVE "INBOX_TXN_SHA256_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

FINISH-BUNDLED-AGENT.
    *> Format: INBOX-FILE-END|<AGENT-12>|<TXN-RECS-6>|<SIG-RECS-6> (41 chars)
    MOVE FUNCTION LENGTH(FUNCTION TRIM(FD-BUNDLE-REC TRAILING)) TO WS-B-TRIM-LEN
    IF WS-B-TRIM-LEN NOT = 41
        OR FD-BUNDLE-REC(16:12) NOT = WS-AGENT
        OR FD-BUNDLE-REC(28:1) NOT = "|"
        OR FD-BUNDLE-REC(29:6) IS NOT NUMERIC
        OR FD-BUNDLE-REC(35:1) NOT = "|"
        OR FD-BUNDLE-REC(36:6) IS NOT NUMERIC
        MOVE "MALFORMED_INBOX_FILE_END" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF FUNCTION NUMVAL(FD-BUNDLE-REC(29:6)) NOT = WS-CUR-TXN-RECS
        OR FUNCTION NUMVAL(FD-BUNDLE-REC(36:6)) NOT = WS-CUR-SIG-RECS
        MOVE "INBOX_FILE_END_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    IF WS-IN-SIG-SEC = 0
        PERFORM FINALIZE-TXN-HASH
        IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
        IF WS-CUR-HAS-SIG = "1"
            *> Empty .sig file: check SHA-256 of empty byte string
            MOVE 0 TO WS-DUAL-STREAM
            PERFORM STREAM-SHA-INIT
            PERFORM STREAM-SHA-FINAL
            IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
            IF WS-ST-HASH NOT = WS-CUR-SIG-HASH
                MOVE "INBOX_SIG_SHA256_MISMATCH" TO LK-REASON
                PERFORM FAIL-WITH
                EXIT PARAGRAPH
            END-IF
        ELSE
            IF WS-CUR-SIG-HASH NOT = ALL "0" OR WS-CUR-SIG-RECS NOT = 0
                MOVE "INBOX_SIG_HEADER_MISMATCH" TO LK-REASON
                PERFORM FAIL-WITH
                EXIT PARAGRAPH
            END-IF
        END-IF
    ELSE
        IF WS-SIG-RAW-LLEN > 0
            PERFORM EMIT-SIG-LINE
        END-IF
        MOVE 0 TO WS-DUAL-STREAM
        PERFORM STREAM-SHA-FINAL
        IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
        IF WS-ST-HASH NOT = WS-CUR-SIG-HASH
            MOVE "INBOX_SIG_SHA256_MISMATCH" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
        END-IF
    END-IF

    PERFORM DECIDE-ONE-INBOX
    .

STREAM-SHA-INIT.
    MOVE 0 TO WS-ST-LEN WS-ST-STARTED
    MOVE SPACES TO WS-ST-BUF WS-ST-HASH
    .

STREAM-SHA-FEED.
    PERFORM VARYING WS-SBUF-I FROM 1 BY 1 UNTIL WS-SBUF-I > WS-SBUF-LEN OR WS-FAIL = 1
        MOVE WS-SBUF-STR(WS-SBUF-I:1) TO WS-SBUF-CH
        ADD 1 TO WS-ST-LEN
        MOVE WS-SBUF-CH TO WS-ST-BUF(WS-ST-LEN:1)
        IF WS-ST-LEN = 4096
            IF WS-ST-STARTED = 0
                MOVE "I" TO WS-SHA-MODE
                MOVE 1 TO WS-ST-STARTED
            ELSE
                MOVE "U" TO WS-SHA-MODE
            END-IF
            MOVE WS-ST-BUF TO WS-SHA-DATA
            MOVE 4096 TO WS-SHA-LEN
            CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-SHA-ERR
            IF WS-SHA-ERR NOT = 0
                MOVE "INBOX_SHA256_STREAM_ERR" TO LK-REASON
                PERFORM FAIL-WITH
            END-IF
            IF WS-DUAL-STREAM = 1 AND WS-FAIL = 0
                CALL "SHA512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                    WS-SHA512-OUT WS-SHA512-ERR
                CALL "SHA3-512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                      WS-SHA3-OUT WS-SHA3-ERR
                IF WS-SHA512-ERR NOT = 0 OR WS-SHA3-ERR NOT = 0
                    MOVE "INBOX_DUAL_HASH_STREAM_ERR" TO LK-REASON
                    PERFORM FAIL-WITH
                END-IF
            END-IF
            MOVE 0 TO WS-ST-LEN
        END-IF
    END-PERFORM
    .

STREAM-SHA-FINAL.
    IF WS-ST-STARTED = 0
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        IF WS-ST-LEN > 0
            MOVE WS-ST-BUF(1:WS-ST-LEN) TO WS-SHA-DATA(1:WS-ST-LEN)
        END-IF
        MOVE WS-ST-LEN TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ST-HASH WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            MOVE "INBOX_SHA256_FINAL_ERR" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
        END-IF
        IF WS-DUAL-STREAM = 1
            CALL "SHA512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                WS-ACT-SHA512 WS-SHA512-ERR
            CALL "SHA3-512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                  WS-ACT-SHA3 WS-SHA3-ERR
            IF WS-SHA512-ERR NOT = 0 OR WS-SHA3-ERR NOT = 0
                MOVE "INBOX_DUAL_HASH_FINAL_ERR" TO LK-REASON
                PERFORM FAIL-WITH
            END-IF
        END-IF
    ELSE
        MOVE "E" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        IF WS-ST-LEN > 0
            MOVE WS-ST-BUF(1:WS-ST-LEN) TO WS-SHA-DATA(1:WS-ST-LEN)
        END-IF
        MOVE WS-ST-LEN TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            MOVE "INBOX_SHA256_FINAL_ERR" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
        END-IF
        IF WS-DUAL-STREAM = 1
            CALL "SHA512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                WS-ACT-SHA512 WS-SHA512-ERR
            CALL "SHA3-512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                  WS-ACT-SHA3 WS-SHA3-ERR
            IF WS-SHA512-ERR NOT = 0 OR WS-SHA3-ERR NOT = 0
                MOVE "INBOX_DUAL_HASH_FINAL_ERR" TO LK-REASON
                PERFORM FAIL-WITH
                EXIT PARAGRAPH
            END-IF
        END-IF
        MOVE "E" TO WS-HEX-MODE
        MOVE SPACES TO WS-HEX-BYTES WS-HEX-TEXT
        MOVE WS-SHA-OUT(1:32) TO WS-HEX-BYTES(1:32)
        MOVE 32 TO WS-HEX-LEN
        CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
        IF WS-HEX-ERR NOT = 0
            MOVE "INBOX_SHA256_HEX_ERR" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
        END-IF
        MOVE WS-HEX-TEXT(1:64) TO WS-ST-HASH
    END-IF
    .

*> -------------------------------------------------------- decide one agent inbox

DECIDE-ONE-INBOX.
    ADD 1 TO TY-FOUND
    MOVE 0 TO WS-IS-OPER
    IF WS-AGENT = "OPERATOR"
        MOVE 1 TO WS-IS-OPER
    END-IF
    MOVE AG-PRIM-IX(WS-CUR-AG-IX) TO WS-SEQ-IX

    PERFORM CHECK-FILE
    IF WS-FILE-CODE = "E003"
        ADD 1 TO TY-SKIP
        ADD WS-DTL-N TO TY-RSKIP
        MOVE WS-FILE-CODE TO WS-CODE
        MOVE WS-FILE-REF  TO WS-REF
        MOVE WS-FILE-REC  TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF
    IF WS-FILE-CODE NOT = SPACES
        ADD 1 TO TY-FREJ
        ADD WS-DTL-N TO TY-REJ
        MOVE WS-FILE-CODE TO WS-CODE
        MOVE WS-FILE-REF  TO WS-REF
        MOVE WS-FILE-REC  TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    PERFORM VERIFY-INBOX-PQ-AUTH
    IF WS-PQ-AUTH-OK = 0
        ADD 1 TO TY-FREJ
        ADD WS-DTL-N TO TY-REJ
        EXIT PARAGRAPH
    END-IF

    IF WS-SEQ-IX > 0
        MOVE WS-HDR-SEQ TO AC-SEQ(WS-SEQ-IX)
    END-IF
    PERFORM RECORD-REPLAY-ENTRY

    IF WS-RPT-K > 0 AND WS-IS-OPER = 0 AND WS-DTL-N > 0
        PERFORM DETECT-REPEAT-GROUPS
        IF WS-FAIL = 1 EXIT PARAGRAPH END-IF
    END-IF

    PERFORM VARYING WS-T FROM 2 BY 1 UNTIL WS-T >= LN-N
        IF LN-DONE(WS-T) = 0
            MOVE LN-REC(WS-T) TO INBOX-REC
            IF INB-REC-TYPE = "D"
                PERFORM RUN-ONE-DETAIL
            END-IF
        END-IF
    END-PERFORM
    .

VERIFY-INBOX-PQ-AUTH.
    MOVE 1 TO WS-PQ-AUTH-OK

    *> 0. Explicit principal revocation (REV-AGENT|)
    MOVE 0 TO WS-IS-REVOKED
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RA-N
        IF FUNCTION TRIM(RA-ID(WS-J)) = FUNCTION TRIM(WS-AGENT)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-IS-REVOKED = 1
        MOVE 0 TO WS-PQ-AUTH-OK
        MOVE "E045"    TO WS-CODE
        MOVE "REVOKED" TO WS-REF
        MOVE 1         TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    *> 1. Operator M-of-N PQ quorum enforcement
    IF WS-AGENT = "OPERATOR" AND QM-M > 0
        PERFORM VERIFY-OPERATOR-QUORUM
        EXIT PARAGRAPH
    END-IF

    *> 2. Registered agent PQ key OR POLICY|STRICT fail-closed
    MOVE 0 TO WS-PQ-REG-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > PQ-N
        IF FUNCTION TRIM(PQ-AGENT(WS-J)) = FUNCTION TRIM(WS-AGENT)
            MOVE WS-J TO WS-PQ-REG-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-PQ-REG-IDX > 0
        MOVE 0 TO WS-IS-REVOKED
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RR-N
            IF RR-ROOT(WS-J) = PQ-ROOT(WS-PQ-REG-IDX)
                MOVE 1 TO WS-IS-REVOKED
                EXIT PERFORM
            END-IF
        END-PERFORM
        IF WS-IS-REVOKED = 1
            MOVE 0 TO WS-PQ-AUTH-OK
            MOVE "E045"    TO WS-CODE
            MOVE "REVOKED" TO WS-REF
            MOVE 1         TO WS-T
            PERFORM ADD-REJECT
            EXIT PARAGRAPH
        END-IF
        PERFORM VERIFY-AGENT-PQ-SIG
    ELSE
        IF POL-STRICT = 1
            MOVE 0 TO WS-PQ-AUTH-OK
            MOVE "E047"   TO WS-CODE
            MOVE "STRICT" TO WS-REF
            MOVE 1        TO WS-T
            PERFORM ADD-REJECT
        END-IF
    END-IF
    .

VERIFY-AGENT-PQ-SIG.
    MOVE 0 TO WS-PQ-AUTH-OK
    IF WS-CUR-HAS-SIG NOT = "1"
        IF POL-STRICT = 1
            MOVE "E047" TO WS-CODE
        ELSE
            MOVE "E040" TO WS-CODE
        END-IF
        MOVE "PQ-SIG" TO WS-REF
        MOVE 1        TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE WS-CUR-TXN-HASH TO WS-PQ-MSG
    INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
    PERFORM CLEAR-LMS-PARTS
    MOVE 1 TO WS-SIG-VER
    MOVE SPACES TO WS-SIG-LEDGER WS-SIG-PURPOSE WS-SIG-ALGO WS-SIG-EXPIRY
                   WS-SIG-SHA512-FILE WS-SIG-SHA3-FILE
    MOVE 0 TO WS-SIG-IDX WS-PQ-H WS-PQ-LEAF WS-SIG-LINES WS-SIG-ENDED

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > SG-N OR WS-SIG-ENDED = 1
        ADD 1 TO WS-SIG-LINES
        IF WS-SIG-LINES > 1000 EXIT PERFORM END-IF
        EVALUATE TRUE
            WHEN SG-LINE(WS-I)(1:9) = "SIG-VER|2"
                MOVE 2 TO WS-SIG-VER
            WHEN SG-LINE(WS-I)(1:9) = "SIG-META|"
                MOVE SG-LINE(WS-I)(10:24) TO WS-SIG-LEDGER
                MOVE SG-LINE(WS-I)(35:16) TO WS-SIG-PURPOSE
                MOVE SG-LINE(WS-I)(52:21) TO WS-SIG-ALGO
                MOVE SG-LINE(WS-I)(74:8)  TO WS-SIG-EXPIRY
            WHEN SG-LINE(WS-I)(1:11) = "SIG-SHA512|"
                MOVE SG-LINE(WS-I)(12:128) TO WS-SIG-SHA512-FILE
            WHEN SG-LINE(WS-I)(1:9) = "SIG-SHA3|"
                MOVE SG-LINE(WS-I)(10:128) TO WS-SIG-SHA3-FILE
            WHEN SG-LINE(WS-I)(1:8) = "SIG-HDR|"
                INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
                PERFORM CLEAR-LMS-PARTS
                MOVE FUNCTION NUMVAL(SG-LINE(WS-I)(22:2)) TO WS-PQ-H
                MOVE FUNCTION NUMVAL(SG-LINE(WS-I)(25:4)) TO WS-PQ-LEAF
                MOVE 0 TO WS-SIG-IDX
            WHEN SG-LINE(WS-I)(1:8) = "SIG-PUB|"
                MOVE SG-LINE(WS-I)(9:112) TO WS-LMS-PUB-HEX
            WHEN SG-LINE(WS-I)(1:8) = "SIG-LMS|"
                PERFORM ADD-LMS-LINE
            WHEN SG-LINE(WS-I)(1:8) = "SIG-WOT|"
                IF WS-SIG-IDX < 133
                    ADD 1 TO WS-SIG-IDX
                    MOVE SG-LINE(WS-I)(9:64) TO WS-PQ-SIG-ITEM(WS-SIG-IDX)
                END-IF
            WHEN SG-LINE(WS-I)(1:8) = "SIG-AUT|"
                IF WS-SIG-IDX >= 133
                    ADD 1 TO WS-SIG-IDX
                    IF WS-SIG-IDX - 133 <= 10
                        MOVE SG-LINE(WS-I)(9:64) TO WS-PQ-AUTH-ITEM(WS-SIG-IDX - 133)
                    END-IF
                END-IF
            WHEN SG-LINE(WS-I)(1:8) = "SIG-END "
                MOVE 1 TO WS-SIG-ENDED
        END-EVALUATE
    END-PERFORM
    IF WS-SIG-ENDED = 0
        INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
        PERFORM CLEAR-LMS-PARTS
    END-IF

    IF POL-REQ-V2 = 1 AND WS-SIG-VER < 2
        MOVE "E047"       TO WS-CODE
        MOVE "PQ-DOWNGRD" TO WS-REF
        MOVE 1            TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    IF WS-SIG-VER = 2
        IF FUNCTION TRIM(WS-SIG-LEDGER) NOT = FUNCTION TRIM(POL-LEDGER-ID)
            OR FUNCTION TRIM(WS-SIG-PURPOSE) NOT = "INBOX-BATCH"
            OR WS-SIG-EXPIRY IS NOT NUMERIC
            MOVE "E046"      TO WS-CODE
            MOVE "PQ-DOMAIN" TO WS-REF
            MOVE 1           TO WS-T
            PERFORM ADD-REJECT
            EXIT PARAGRAPH
        END-IF
        MOVE WS-SIG-EXPIRY TO WS-SIG-EXP-NUM
        IF WS-SIG-EXP-NUM < WS-BUS-DATE
            MOVE "E046"      TO WS-CODE
            MOVE "PQ-EXPIRE" TO WS-REF
            MOVE 1           TO WS-T
            PERFORM ADD-REJECT
            EXIT PARAGRAPH
        END-IF
        IF WS-ACT-SHA512 NOT = WS-SIG-SHA512-FILE
            MOVE "E047"      TO WS-CODE
            MOVE "PQ-SHA512" TO WS-REF
            MOVE 1           TO WS-T
            PERFORM ADD-REJECT
            EXIT PARAGRAPH
        END-IF
        IF WS-ACT-SHA3 NOT = WS-SIG-SHA3-FILE
            MOVE "E047"    TO WS-CODE
            MOVE "PQ-SHA3" TO WS-REF
            MOVE 1         TO WS-T
            PERFORM ADD-REJECT
            EXIT PARAGRAPH
        END-IF
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        STRING "PQ-V2|" WS-SIG-LEDGER "|" WS-SIG-PURPOSE "|" WS-SIG-EXPIRY "|"
               WS-CUR-TXN-HASH "|" WS-ACT-SHA512 "|" WS-ACT-SHA3
            DELIMITED BY SIZE INTO WS-SHA-DATA
        END-STRING
        MOVE WS-SHA-DATA TO WS-PQ-TEXT
        MOVE 379 TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-PQ-MSG WS-SHA-ERR
    END-IF

    PERFORM NAME-SIGNATURE-SCHEME
    IF WS-PQ-SCHEME = 0
        MOVE "E040"    TO WS-CODE
        MOVE "PQ-ALGO" TO WS-REF
        MOVE 1         TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    IF WS-PQ-H NOT = PQ-HEIGHT(WS-PQ-REG-IDX)
        OR WS-PQ-LEAF NOT = (WS-HDR-SEQ - 1)
        OR (WS-PQ-SCHEME = 1 AND WS-SIG-IDX NOT = (133 + WS-PQ-H))
        MOVE "E040"    TO WS-CODE
        MOVE "PQ-LEAF" TO WS-REF
        MOVE 1         TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE PQ-ROOT(WS-PQ-REG-IDX) TO WS-PQ-ROOT-CHK
    PERFORM CHECK-SIGNATURE
    IF WS-PQ-STAT = 0
        MOVE 1 TO WS-PQ-AUTH-OK
    ELSE
        MOVE "E040"   TO WS-CODE
        MOVE "PQ-SIG" TO WS-REF
        MOVE 1        TO WS-T
        PERFORM ADD-REJECT
    END-IF
    .

CLEAR-LMS-PARTS.
    MOVE SPACES TO WS-LMS-PUB-HEX WS-LMS-SIG-HEX
    MOVE 0 TO WS-LMS-SIG-LEN
    .

ADD-LMS-LINE.
    IF WS-LMS-SIG-LEN <= 4992
        MOVE SG-LINE(WS-I)(9:128) TO WS-LMS-SIG-HEX(WS-LMS-SIG-LEN + 1:128)
        ADD FUNCTION LENGTH(FUNCTION TRIM(SG-LINE(WS-I)(9:128))) TO WS-LMS-SIG-LEN
    END-IF
    .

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
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > QM-CNT
        MOVE 0 TO QM-USED(WS-J)
    END-PERFORM
    IF WS-CUR-HAS-SIG NOT = "1"
        MOVE "E041"   TO WS-CODE
        MOVE "QUORUM" TO WS-REF
        MOVE 1        TO WS-T
        PERFORM ADD-REJECT
        EXIT PARAGRAPH
    END-IF

    MOVE WS-CUR-TXN-HASH TO WS-PQ-MSG
    MOVE 1 TO WS-SIG-VER
    MOVE SPACES TO WS-SIG-LEDGER WS-SIG-PURPOSE WS-SIG-ALGO WS-SIG-EXPIRY
                   WS-SIG-SHA512-FILE WS-SIG-SHA3-FILE
    MOVE 0 TO WS-SIG-IN-BLK WS-SIG-IDX WS-SIG-LINES

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > SG-N
        ADD 1 TO WS-SIG-LINES
        IF WS-SIG-LINES > 10000 EXIT PERFORM END-IF
        EVALUATE TRUE
            WHEN SG-LINE(WS-I)(1:9) = "SIG-VER|2"
                MOVE 2 TO WS-SIG-VER
            WHEN SG-LINE(WS-I)(1:9) = "SIG-META|"
                MOVE SG-LINE(WS-I)(10:24) TO WS-SIG-LEDGER
                MOVE SG-LINE(WS-I)(35:16) TO WS-SIG-PURPOSE
                MOVE SG-LINE(WS-I)(52:21) TO WS-SIG-ALGO
                MOVE SG-LINE(WS-I)(74:8)  TO WS-SIG-EXPIRY
            WHEN SG-LINE(WS-I)(1:11) = "SIG-SHA512|"
                MOVE SG-LINE(WS-I)(12:128) TO WS-SIG-SHA512-FILE
            WHEN SG-LINE(WS-I)(1:9) = "SIG-SHA3|"
                MOVE SG-LINE(WS-I)(10:128) TO WS-SIG-SHA3-FILE
            WHEN SG-LINE(WS-I)(1:8) = "SIG-HDR|"
                INITIALIZE WS-PQ-SIG-TBL WS-PQ-AUTH-TBL
                PERFORM CLEAR-LMS-PARTS
                MOVE SG-LINE(WS-I)(9:12) TO WS-SIG-SIGNER
                MOVE FUNCTION NUMVAL(SG-LINE(WS-I)(22:2)) TO WS-PQ-H
                MOVE FUNCTION NUMVAL(SG-LINE(WS-I)(25:4)) TO WS-PQ-LEAF
                MOVE 1 TO WS-SIG-IN-BLK
                MOVE 0 TO WS-SIG-IDX
            WHEN SG-LINE(WS-I)(1:8) = "SIG-PUB|"
                MOVE SG-LINE(WS-I)(9:112) TO WS-LMS-PUB-HEX
            WHEN SG-LINE(WS-I)(1:8) = "SIG-LMS|"
                PERFORM ADD-LMS-LINE
            WHEN SG-LINE(WS-I)(1:8) = "SIG-WOT|"
                IF WS-SIG-IN-BLK = 1 AND WS-SIG-IDX < 133
                    ADD 1 TO WS-SIG-IDX
                    MOVE SG-LINE(WS-I)(9:64) TO WS-PQ-SIG-ITEM(WS-SIG-IDX)
                END-IF
            WHEN SG-LINE(WS-I)(1:8) = "SIG-AUT|"
                IF WS-SIG-IN-BLK = 1 AND WS-SIG-IDX >= 133
                    ADD 1 TO WS-SIG-IDX
                    IF WS-SIG-IDX - 133 <= 10
                        MOVE SG-LINE(WS-I)(9:64) TO WS-PQ-AUTH-ITEM(WS-SIG-IDX - 133)
                    END-IF
                END-IF
            WHEN SG-LINE(WS-I)(1:8) = "SIG-END "
                IF WS-SIG-IN-BLK = 1
                    PERFORM CHECK-ONE-QUORUM-SIGNER
                    MOVE 0 TO WS-SIG-IN-BLK
                    MOVE 1 TO WS-SIG-VER
                    MOVE SPACES TO WS-SIG-LEDGER WS-SIG-PURPOSE WS-SIG-ALGO
                                   WS-SIG-EXPIRY WS-SIG-SHA512-FILE WS-SIG-SHA3-FILE
                END-IF
        END-EVALUATE
    END-PERFORM

    IF WS-QRM-VALID-CNT >= QM-M
        MOVE 1 TO WS-PQ-AUTH-OK
    ELSE
        MOVE "E041"   TO WS-CODE
        MOVE "QUORUM" TO WS-REF
        MOVE 1        TO WS-T
        PERFORM ADD-REJECT
    END-IF
    .

CHECK-ONE-QUORUM-SIGNER.
    IF POL-REQ-V2 = 1 AND WS-SIG-VER < 2
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-QRM-MATCH
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > QM-CNT
        IF FUNCTION TRIM(QM-SIGNER(WS-J)) = FUNCTION TRIM(WS-SIG-SIGNER)
            AND QM-USED(WS-J) = 0
            AND QM-HEIGHT(WS-J) = WS-PQ-H
            MOVE WS-J TO WS-QRM-MATCH
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM NAME-SIGNATURE-SCHEME
    IF WS-QRM-MATCH = 0 OR WS-PQ-SCHEME = 0
        OR (WS-PQ-SCHEME = 1 AND WS-SIG-IDX NOT = (133 + WS-PQ-H))
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-IS-REVOKED
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RA-N
        IF FUNCTION TRIM(RA-ID(WS-J)) = FUNCTION TRIM(WS-SIG-SIGNER)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RR-N
        IF RR-ROOT(WS-J) = QM-ROOT(WS-QRM-MATCH)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-IS-REVOKED = 1
        EXIT PARAGRAPH
    END-IF

    MOVE WS-CUR-TXN-HASH TO WS-PQ-MSG
    IF WS-SIG-VER = 2
        IF FUNCTION TRIM(WS-SIG-LEDGER) NOT = FUNCTION TRIM(POL-LEDGER-ID)
            OR FUNCTION TRIM(WS-SIG-PURPOSE) NOT = "INBOX-BATCH"
            OR WS-SIG-EXPIRY IS NOT NUMERIC
            EXIT PARAGRAPH
        END-IF
        MOVE WS-SIG-EXPIRY TO WS-SIG-EXP-NUM
        IF WS-SIG-EXP-NUM < WS-BUS-DATE
            EXIT PARAGRAPH
        END-IF
        IF WS-ACT-SHA512 NOT = WS-SIG-SHA512-FILE
            EXIT PARAGRAPH
        END-IF
        IF WS-ACT-SHA3 NOT = WS-SIG-SHA3-FILE
            EXIT PARAGRAPH
        END-IF
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        STRING "PQ-V2|" WS-SIG-LEDGER "|" WS-SIG-PURPOSE "|" WS-SIG-EXPIRY "|"
               WS-CUR-TXN-HASH "|" WS-ACT-SHA512 "|" WS-ACT-SHA3
            DELIMITED BY SIZE INTO WS-SHA-DATA
        END-STRING
        MOVE WS-SHA-DATA TO WS-PQ-TEXT
        MOVE 379 TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-PQ-MSG WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            EXIT PARAGRAPH
        END-IF
    END-IF

    MOVE QM-ROOT(WS-QRM-MATCH) TO WS-PQ-ROOT-CHK
    PERFORM CHECK-SIGNATURE
    IF WS-PQ-STAT = 0
        MOVE 1 TO QM-USED(WS-QRM-MATCH)
        ADD 1 TO WS-QRM-VALID-CNT
    END-IF
    .

DETECT-REPEAT-GROUPS.
    MOVE 0 TO FG-N
    PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I >= LN-N
        MOVE 0 TO LN-CAND(WS-I)
        MOVE LN-REC(WS-I) TO INBOX-REC
        IF LN-DONE(WS-I) = 0 AND INB-REC-TYPE = "D" AND DTL-TXN-CODE = "XFR"
            MOVE DTL-AMOUNT TO BX-MNY-V99
            IF BX-MNY > 0
                AND DTL-DR-ACCT NOT = 29000000
                AND DTL-CR-ACCT NOT = 29000000
                MOVE 1 TO WS-GRP-CAND-OK
                *> Do not count references E035 will refuse
                PERFORM VARYING WS-U FROM 1 BY 1 UNTIL WS-U > UR-N
                    IF UR-REF(WS-U) = DTL-TXN-REF AND UR-AGENT(WS-U) = WS-AGENT
                        MOVE 0 TO WS-GRP-CAND-OK
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-GRP-CAND-OK = 1
                    PERFORM VARYING WS-U FROM 1 BY 1 UNTIL WS-U > PD-N
                        IF PD-ST(WS-U) = "P"
                            AND PD-EXPIRY(WS-U) >= WS-BUS-DATE
                            AND PD-AGENT(WS-U) = WS-AGENT
                            IF PD-ID(WS-U) = DTL-TXN-REF
                                MOVE 0 TO WS-GRP-CAND-OK
                                EXIT PERFORM
                            END-IF
                            IF PD-MEMO(WS-U)(1:7) = "RPTGRP|"
                                PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > GM-N
                                    IF GM-GRP-ID(WS-GRP-M) = PD-ID(WS-U)
                                        AND GM-TXN-REF(WS-GRP-M) = DTL-TXN-REF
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
                    MOVE DTL-TXN-REF TO WS-REF
                    PERFORM VARYING WS-J FROM 2 BY 1 UNTIL WS-J >= WS-I
                        MOVE LN-REC(WS-J) TO WS-GRP-SAVED-REC
                        IF LN-DONE(WS-J) = 0
                            AND WS-GRP-SAVED-REC(1:1) = "D"
                            AND WS-GRP-SAVED-REC(2:12) = WS-REF
                            AND (WS-GRP-SAVED-REC(14:3) = "XFR"
                                 OR WS-GRP-SAVED-REC(14:3) = "CMP"
                                 OR WS-GRP-SAVED-REC(14:3) = "SPL"
                                 OR WS-GRP-SAVED-REC(14:3) = "HLD")
                            MOVE 1 TO WS-GRP-DUP-REF
                            EXIT PERFORM
                        END-IF
                    END-PERFORM
                    IF WS-GRP-DUP-REF = 1 MOVE 0 TO WS-GRP-CAND-OK END-IF
                END-IF
                IF WS-GRP-CAND-OK = 1
                    MOVE DTL-DR-ACCT TO WS-FA-ID
                    PERFORM FIND-ACCT
                    MOVE WS-FA-IX TO WS-DR-IX
                    MOVE DTL-CR-ACCT TO WS-FA-ID
                    PERFORM FIND-ACCT
                    MOVE WS-FA-IX TO WS-CR-IX
                    IF WS-DR-IX = 0 OR WS-CR-IX = 0
                        OR AC-ST(WS-DR-IX) NOT = "A"
                        OR (AC-ST(WS-CR-IX) NOT = "A" AND AC-ST(WS-CR-IX) NOT = "F")
                        OR AC-AGENT(WS-DR-IX) NOT = WS-AGENT
                        MOVE 0 TO WS-GRP-CAND-OK
                    ELSE
                        IF AC-MNY-TXNCAP(WS-DR-IX) > 0
                            AND BX-MNY > AC-MNY-TXNCAP(WS-DR-IX)
                            MOVE 0 TO WS-GRP-CAND-OK
                        END-IF
                    END-IF
                END-IF
                IF WS-GRP-CAND-OK = 1
                    MOVE 1 TO LN-CAND(WS-I)
                    MOVE 0 TO WS-GRP-FOUND
                    PERFORM VARYING WS-GRP-G FROM 1 BY 1 UNTIL WS-GRP-G > FG-N
                        IF FG-DR(WS-GRP-G) = DTL-DR-ACCT
                            AND FG-CR(WS-GRP-G) = DTL-CR-ACCT
                            AND FG-MNY(WS-GRP-G) = BX-MNY
                            ADD 1 TO FG-CNT(WS-GRP-G)
                            MOVE 1 TO WS-GRP-FOUND
                            EXIT PERFORM
                        END-IF
                    END-PERFORM
                    IF WS-GRP-FOUND = 0 AND FG-N < 256
                        ADD 1 TO FG-N
                        MOVE DTL-DR-ACCT TO FG-DR(FG-N)
                        MOVE DTL-CR-ACCT TO FG-CR(FG-N)
                        MOVE BX-MNY      TO FG-MNY(FG-N)
                        MOVE 1           TO FG-CNT(FG-N)
                    END-IF
                END-IF
            END-IF
        END-IF
    END-PERFORM

    PERFORM VARYING WS-GRP-G FROM 1 BY 1 UNTIL WS-GRP-G > FG-N OR WS-FAIL = 1
        MOVE 0 TO WS-GRP-PRIOR
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > DRP-N
            IF DRP-AGENT(WS-J) = WS-AGENT
                AND DRP-DR(WS-J) = FG-DR(WS-GRP-G)
                AND DRP-CR(WS-J) = FG-CR(WS-GRP-G)
                AND DRP-MNY(WS-J) = FG-MNY(WS-GRP-G)
                MOVE DRP-CNT(WS-J) TO WS-GRP-PRIOR
                EXIT PERFORM
            END-IF
        END-PERFORM
        COMPUTE WS-GRP-TOTAL-CNT = WS-GRP-PRIOR + FG-CNT(WS-GRP-G)
        IF WS-GRP-TOTAL-CNT > WS-RPT-K
            PERFORM HOLD-ONE-REPEAT-GROUP
        END-IF
    END-PERFORM
    .

HOLD-ONE-REPEAT-GROUP.
    MOVE 0 TO WS-OWN-OPEN
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > PD-N
        IF PD-ST(WS-J) = "P" AND PD-AGENT(WS-J) = WS-AGENT
            ADD 1 TO WS-OWN-OPEN
        END-IF
    END-PERFORM
    IF PD-N >= 256
        PERFORM DROP-OLDEST-PENDING
    END-IF
    IF WS-OWN-OPEN >= 64 OR PD-N >= 256 OR GH-N >= 64
        OR (GM-N + FG-CNT(WS-GRP-G)) > 2048
        PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I >= LN-N
            IF LN-CAND(WS-I) = 1 AND LN-DONE(WS-I) = 0
                MOVE LN-REC(WS-I) TO INBOX-REC
                MOVE DTL-AMOUNT TO BX-MNY-V99
                IF DTL-DR-ACCT = FG-DR(WS-GRP-G)
                    AND DTL-CR-ACCT = FG-CR(WS-GRP-G)
                    AND BX-MNY = FG-MNY(WS-GRP-G)
                    MOVE 1 TO LN-DONE(WS-I)
                    ADD 1 TO TY-REJ
                    MOVE "E021"      TO WS-CODE
                    MOVE DTL-TXN-REF TO WS-REF
                    MOVE WS-I        TO WS-T
                    PERFORM ADD-REJECT
                END-IF
            END-IF
        END-PERFORM
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-GRP-MNY-TOT WS-GRP-OVER
    PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I >= LN-N
        IF LN-CAND(WS-I) = 1 AND LN-DONE(WS-I) = 0
            MOVE LN-REC(WS-I) TO INBOX-REC
            MOVE DTL-AMOUNT TO BX-MNY-V99
            IF DTL-DR-ACCT = FG-DR(WS-GRP-G)
                AND DTL-CR-ACCT = FG-CR(WS-GRP-G)
                AND BX-MNY = FG-MNY(WS-GRP-G)
                ADD BX-MNY TO WS-GRP-MNY-TOT
                    ON SIZE ERROR MOVE 1 TO WS-GRP-OVER
                END-ADD
            END-IF
        END-IF
    END-PERFORM
    IF WS-GRP-OVER = 1
        MOVE "RPTGRP_TOTAL_OVERFLOW" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    ADD 1 TO WS-GEN-GRP-SEQ
    MOVE SPACES TO WS-GRP-ID-W
    STRING "GRP-" WS-CUR-STR "-" WS-GEN-GRP-SEQ
        DELIMITED BY SIZE INTO WS-GRP-ID-W
    END-STRING

    MOVE FG-MNY(WS-GRP-G) TO WS-GRP-CENTS-15
    MOVE FG-CNT(WS-GRP-G) TO WS-RPT-CNT-4
    MOVE WS-RPT-K         TO WS-RPT-K-DISP WS-RPT-K-3

    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING "RPTGRP-V1|" WS-GRP-ID-W "|" WS-AGENT "|"
           FG-DR(WS-GRP-G) "|" FG-CR(WS-GRP-G) "|"
           WS-GRP-CENTS-15 "|" WS-RPT-CNT-4 "|" WS-RPT-K-DISP
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE "RPTGRP_HASH_ERR" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-GRP-MEM-CNT
    PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I >= LN-N OR WS-FAIL = 1
        IF LN-CAND(WS-I) = 1 AND LN-DONE(WS-I) = 0
            MOVE LN-REC(WS-I) TO INBOX-REC
            MOVE DTL-AMOUNT TO BX-MNY-V99
            IF DTL-DR-ACCT = FG-DR(WS-GRP-G)
                AND DTL-CR-ACCT = FG-CR(WS-GRP-G)
                AND BX-MNY = FG-MNY(WS-GRP-G)
                ADD 1 TO WS-GRP-MEM-CNT GM-N
                MOVE WS-GRP-ID-W    TO GM-GRP-ID(GM-N)
                MOVE WS-GRP-MEM-CNT TO GM-SEQ(GM-N) WS-RPT-SEQ-4
                MOVE WS-I           TO GM-REC-NO(GM-N)
                MOVE DTL-TXN-REF    TO GM-TXN-REF(GM-N)
                MOVE BX-MNY         TO GM-MNY(GM-N)
                MOVE DTL-FEE-CODE   TO GM-FEE-CODE(GM-N)
                MOVE DTL-MEMO       TO GM-MEMO(GM-N)

                MOVE SPACES TO WS-SHA-DATA
                STRING "RPTGRP-MEM|" WS-GRP-HASH "|" WS-RPT-SEQ-4 "|"
                       DTL-TXN-REF "|" WS-GRP-CENTS-15 "|"
                       DTL-FEE-CODE "|" FUNCTION TRIM(DTL-MEMO TRAILING)
                    DELIMITED BY SIZE INTO WS-SHA-DATA
                END-STRING
                MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
                CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
                IF WS-SHA-ERR NOT = 0
                    MOVE "RPTGRP_MEM_HASH_ERR" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF

                MOVE 1 TO LN-DONE(WS-I)
                ADD 1 TO TY-HELD
                MOVE "H002"      TO WS-CODE
                MOVE DTL-TXN-REF TO WS-REF
                MOVE WS-I        TO WS-T
                PERFORM ADD-REJECT
            END-IF
        END-IF
    END-PERFORM
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF

    ADD 1 TO GH-N
    MOVE WS-GRP-ID-W       TO GH-ID(GH-N)
    MOVE WS-AGENT          TO GH-AGENT(GH-N)
    MOVE FG-DR(WS-GRP-G)   TO GH-DR(GH-N)
    MOVE FG-CR(WS-GRP-G)   TO GH-CR(GH-N)
    MOVE FG-MNY(WS-GRP-G)  TO GH-MNY-EA(GH-N)
    MOVE WS-GRP-MEM-CNT    TO GH-CNT(GH-N)
    MOVE WS-RPT-K          TO GH-K(GH-N)
    MOVE WS-GRP-HASH       TO GH-DIGEST(GH-N)

    ADD 1 TO PD-N
    MOVE WS-GRP-ID-W       TO PD-ID(PD-N)
    MOVE WS-AGENT          TO PD-AGENT(PD-N)
    MOVE FG-DR(WS-GRP-G)   TO PD-DR(PD-N)
    MOVE FG-CR(WS-GRP-G)   TO PD-CR(PD-N)
    MOVE WS-GRP-MNY-TOT    TO PD-MNY(PD-N)
    MOVE WS-BUS-DATE       TO PD-CREATE(PD-N)
    COMPUTE WS-L = FUNCTION INTEGER-OF-DATE(WS-BUS-DATE) + 3
    MOVE FUNCTION DATE-OF-INTEGER(WS-L) TO PD-EXPIRY(PD-N)
    MOVE "P"               TO PD-ST(PD-N)
    MOVE SPACES            TO PD-MEMO(PD-N)
    STRING "RPTGRP|CNT=" WS-RPT-CNT-4 "|K=" WS-RPT-K-3 "|DIG=" WS-GRP-HASH(1:30)
        DELIMITED BY SIZE INTO PD-MEMO(PD-N)
    END-STRING
    INITIALIZE PEND-REC
    MOVE PD-ID(PD-N)       TO PEND-ID
    MOVE PD-AGENT(PD-N)    TO PEND-AGENT-ID
    MOVE PD-DR(PD-N)       TO PEND-DR-ACCT
    MOVE PD-CR(PD-N)       TO PEND-CR-ACCT
    MOVE PD-MNY(PD-N)      TO BX-MNY
    MOVE BX-MNY-V99        TO PEND-AMOUNT
    MOVE PD-CREATE(PD-N)   TO PEND-CREATE-DATE
    MOVE PD-EXPIRY(PD-N)   TO PEND-EXPIRY-DATE
    MOVE PD-ST(PD-N)       TO PEND-STATUS
    MOVE PD-MEMO(PD-N)     TO PEND-MEMO
    MOVE PEND-REC          TO PD-RAW(PD-N)
    .

CHECK-FILE.
    MOVE SPACES TO WS-FILE-CODE WS-FILE-REF
    MOVE 1 TO WS-FILE-REC
    MOVE 0 TO WS-DTL-N WS-CALC-CNT WS-FILE-MNY WS-FILE-HASH
              WS-SEEN-T WS-HDR-SEEN WS-TOO-BIG WS-REPLAY-DUE

    IF LN-N = 0
        MOVE "E001" TO WS-FILE-CODE
        MOVE "HEADER" TO WS-FILE-REF
        EXIT PARAGRAPH
    END-IF

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > LN-N
        MOVE LN-REC(WS-I) TO INBOX-REC
        IF WS-REPLAY-DUE = 1
            IF INB-REC-TYPE = "D"
                ADD 1 TO WS-DTL-N TY-READ
            END-IF
            EXIT PERFORM CYCLE
        END-IF

        IF WS-I >= 1000
            IF WS-FILE-CODE = SPACES
                MOVE "E008" TO WS-FILE-CODE
                MOVE "FILE" TO WS-FILE-REF
                MOVE WS-I   TO WS-FILE-REC
            END-IF
            EXIT PERFORM
        END-IF

        IF LN-BAD-CTL(WS-I) = 1 OR INBOX-REC IS NOT TEXT-ONLY
            IF INB-REC-TYPE = "D"
                ADD 1 TO TY-READ
                ADD 1 TO TY-REJ
            END-IF
            IF WS-FILE-CODE = SPACES
                MOVE "E008"   TO WS-FILE-CODE
                MOVE "RECORD" TO WS-FILE-REF
                MOVE WS-I     TO WS-FILE-REC
            END-IF
            EXIT PERFORM CYCLE
        END-IF

        EVALUATE INB-REC-TYPE
            WHEN "H"
                IF WS-I NOT = 1 OR WS-HDR-SEEN = 1
                    IF WS-FILE-CODE = SPACES
                        MOVE "E001"   TO WS-FILE-CODE
                        MOVE "HEADER" TO WS-FILE-REF
                        MOVE WS-I     TO WS-FILE-REC
                    END-IF
                    EXIT PERFORM CYCLE
                END-IF
                MOVE 1 TO WS-HDR-SEEN
                IF FUNCTION TRIM(HDR-AGENT-ID) NOT = FUNCTION TRIM(WS-AGENT)
                    IF WS-FILE-CODE = SPACES
                        MOVE "E002"   TO WS-FILE-CODE
                        MOVE "HEADER" TO WS-FILE-REF
                        MOVE 1        TO WS-FILE-REC
                    END-IF
                    EXIT PERFORM CYCLE
                END-IF
                IF HDR-BATCH-SEQ IS NOT NUMERIC
                    OR HDR-BUS-DATE IS NOT NUMERIC
                    OR HDR-PRIMARY-ACCT IS NOT NUMERIC
                    IF WS-FILE-CODE = SPACES
                        MOVE "E001"   TO WS-FILE-CODE
                        MOVE "HEADER" TO WS-FILE-REF
                        MOVE 1        TO WS-FILE-REC
                    END-IF
                    EXIT PERFORM CYCLE
                END-IF
                MOVE HDR-BATCH-SEQ TO WS-HDR-SEQ
                IF WS-SEQ-IX > 0 AND WS-HDR-SEQ <= AC-OPEN-SEQ(WS-SEQ-IX)
                    MOVE 1 TO WS-REPLAY-DUE
                END-IF
            WHEN "D"
                ADD 1 TO TY-READ
                IF WS-SEEN-T = 1
                    ADD 1 TO TY-REJ
                    IF WS-FILE-CODE = SPACES
                        MOVE "E004"      TO WS-FILE-CODE
                        MOVE DTL-TXN-REF TO WS-FILE-REF
                        MOVE WS-I        TO WS-FILE-REC
                    END-IF
                    EXIT PERFORM CYCLE
                END-IF
                IF DTL-TXN-REF = SPACES OR DTL-DR-ACCT IS NOT NUMERIC
                    OR DTL-CR-ACCT IS NOT NUMERIC OR DTL-AMOUNT IS NOT NUMERIC
                    OR DTL-EXPIRY-DATE IS NOT NUMERIC
                    ADD 1 TO TY-REJ
                    IF WS-FILE-CODE = SPACES
                        MOVE "E008"      TO WS-FILE-CODE
                        MOVE DTL-TXN-REF TO WS-FILE-REF
                        MOVE WS-I        TO WS-FILE-REC
                    END-IF
                    EXIT PERFORM CYCLE
                END-IF
                ADD 1 TO WS-CALC-CNT
                MOVE DTL-AMOUNT TO BX-MNY-V99
                ADD BX-MNY TO WS-FILE-MNY
                    ON SIZE ERROR MOVE 1 TO WS-TOO-BIG
                END-ADD
                ADD DTL-DR-ACCT DTL-CR-ACCT TO WS-FILE-HASH
                IF WS-DTL-N < 256
                    ADD 1 TO WS-DTL-N
                ELSE
                    ADD 1 TO TY-REJ
                    IF WS-FILE-CODE = SPACES
                        MOVE "E008"      TO WS-FILE-CODE
                        MOVE DTL-TXN-REF TO WS-FILE-REF
                        MOVE WS-I        TO WS-FILE-REC
                    END-IF
                END-IF
            WHEN "T"
                MOVE 1 TO WS-SEEN-T
                IF WS-FILE-CODE = SPACES
                    MOVE WS-I TO WS-FILE-REC
                    PERFORM CHECK-TRAILER
                END-IF
            WHEN OTHER
                IF WS-FILE-CODE = SPACES
                    MOVE "E008"   TO WS-FILE-CODE
                    MOVE "RECORD" TO WS-FILE-REF
                    MOVE WS-I     TO WS-FILE-REC
                END-IF
        END-EVALUATE
    END-PERFORM

    IF WS-REPLAY-DUE = 1
        PERFORM CHECK-REPLAY-OR-CONFLICT
        EXIT PARAGRAPH
    END-IF
    IF WS-HDR-SEEN = 0 AND WS-FILE-CODE = SPACES
        MOVE "E001"   TO WS-FILE-CODE
        MOVE "HEADER" TO WS-FILE-REF
        MOVE 1        TO WS-FILE-REC
        EXIT PARAGRAPH
    END-IF
    IF WS-FILE-CODE = SPACES AND WS-SEEN-T = 0
        MOVE "E004"    TO WS-FILE-CODE
        MOVE "TRAILER" TO WS-FILE-REF
        MOVE LN-N      TO WS-FILE-REC
    END-IF
    .

CHECK-TRAILER.
    MOVE "TRAILER" TO WS-FILE-REF
    IF TRL-DETAIL-COUNT IS NOT NUMERIC OR TRL-AMOUNT-SUM IS NOT NUMERIC
        OR TRL-ACCT-HASH IS NOT NUMERIC
        MOVE "E004" TO WS-FILE-CODE
        EXIT PARAGRAPH
    END-IF
    IF TRL-DETAIL-COUNT NOT = WS-CALC-CNT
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

CHECK-REPLAY-OR-CONFLICT.
    MOVE 0 TO WS-REPLAY-MATCH
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RP-N
        IF FUNCTION TRIM(RP-AGENT(WS-J)) = FUNCTION TRIM(WS-AGENT)
            AND RP-SEQ(WS-J) = WS-HDR-SEQ
            IF RP-HASH(WS-J) = WS-CUR-TXN-HASH
                MOVE 1 TO WS-REPLAY-MATCH
            ELSE
                MOVE 2 TO WS-REPLAY-MATCH
            END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM
    MOVE 1 TO WS-FILE-REC
    IF WS-REPLAY-MATCH = 2
        MOVE "E044"     TO WS-FILE-CODE
        MOVE "CONFLICT" TO WS-FILE-REF
    ELSE
        MOVE "E003"       TO WS-FILE-CODE
        MOVE "IDEMPOTENT" TO WS-FILE-REF
    END-IF
    .

RECORD-REPLAY-ENTRY.
    MOVE 0 TO WS-REPLAY-MATCH
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RP-N
        IF FUNCTION TRIM(RP-AGENT(WS-J)) = FUNCTION TRIM(WS-AGENT)
            AND RP-SEQ(WS-J) = WS-HDR-SEQ
            MOVE WS-CUR-TXN-HASH TO RP-HASH(WS-J)
            MOVE 1 TO WS-REPLAY-MATCH
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-REPLAY-MATCH = 0
        IF RP-N >= 256
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J >= 256
                MOVE RP(WS-J + 1) TO RP(WS-J)
            END-PERFORM
            MOVE 255 TO RP-N
        END-IF
        ADD 1 TO RP-N
        MOVE WS-AGENT        TO RP-AGENT(RP-N)
        MOVE WS-HDR-SEQ      TO RP-SEQ(RP-N)
        MOVE WS-CUR-TXN-HASH TO RP-HASH(RP-N)
    END-IF
    .

*> -------------------------------------------------------- transaction decisions

RUN-ONE-DETAIL.
    MOVE LN-REC(WS-T) TO INBOX-REC
    MOVE DTL-TXN-REF  TO WS-REF
    MOVE DTL-TXN-CODE TO WS-TXN
    MOVE SPACES       TO WS-CODE
    MOVE DTL-AMOUNT   TO BX-MNY-V99
    MOVE BX-MNY       TO WS-MNY
    MOVE DTL-DR-ACCT  TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX     TO WS-DR-IX
    MOVE DTL-CR-ACCT  TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX     TO WS-CR-IX

    PERFORM CHECK-USED-REF
    EVALUATE WS-TXN
        WHEN "XFR"  IF WS-CODE = SPACES PERFORM DO-XFR END-IF
        WHEN "HLD"  IF WS-CODE = SPACES PERFORM DO-HLD END-IF
        WHEN "CAP"  PERFORM DO-CAP
        WHEN "REL"  PERFORM DO-REL
        WHEN "CMP"  PERFORM DO-GROUP
        WHEN "SPL"  PERFORM DO-GROUP
        WHEN "ROT"  PERFORM DO-ROT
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

    IF WS-TXN NOT = "CMP" AND WS-TXN NOT = "SPL"
        IF WS-CODE NOT = SPACES
            PERFORM ADD-REJECT
            IF WS-CODE = "H001"
                ADD 1 TO TY-HELD
            ELSE
                ADD 1 TO TY-REJ
            END-IF
        ELSE
            ADD 1 TO TY-POST
        END-IF
    END-IF
    .

DO-ROT.
    MOVE DTL-EXPIRY-DATE TO WS-ROT-H
    MOVE DTL-MEMO(1:64)  TO WS-HEX-STR
    PERFORM CHECK-HEX-64
    IF WS-ROT-H < 1 OR WS-ROT-H > 10 OR WS-HEX-OK = 0
        MOVE "E043" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-DR-IX = 0
        MOVE "E010" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-AGENT(WS-DR-IX) = "SYSTEM"
        OR (WS-IS-OPER = 0 AND AC-AGENT(WS-DR-IX) NOT = WS-AGENT)
        MOVE "E013" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-IS-REVOKED
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RR-N
        IF RR-ROOT(WS-J) = DTL-MEMO(1:64)
            MOVE 1 TO WS-IS-REVOKED
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-IS-REVOKED = 1
        MOVE "E045" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-PQ-REG-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > PQ-N
        IF FUNCTION TRIM(PQ-AGENT(WS-J)) = FUNCTION TRIM(AC-AGENT(WS-DR-IX))
            MOVE WS-J TO WS-PQ-REG-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-PQ-REG-IDX = 0 AND PQ-N < 64
        ADD 1 TO PQ-N
        MOVE PQ-N TO WS-PQ-REG-IDX
        MOVE AC-AGENT(WS-DR-IX) TO PQ-AGENT(WS-PQ-REG-IDX)
    END-IF
    IF WS-PQ-REG-IDX = 0
        MOVE "E043" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ROT-H       TO PQ-HEIGHT(WS-PQ-REG-IDX)
    MOVE DTL-MEMO(1:64) TO PQ-ROOT(WS-PQ-REG-IDX)
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > AC-N
        IF AC-AGENT(WS-J) = AC-AGENT(WS-DR-IX)
            MOVE 0 TO AC-SEQ(WS-J)
        END-IF
    END-PERFORM
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > RP-N
        IF FUNCTION TRIM(RP-AGENT(WS-J)) = FUNCTION TRIM(AC-AGENT(WS-DR-IX))
            MOVE SPACES TO RP-AGENT(WS-J) RP-HASH(WS-J)
            MOVE 0 TO RP-SEQ(WS-J)
        END-IF
    END-PERFORM
    .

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
        IF PD-AGENT(WS-U) = WS-AGENT AND PD-ST(WS-U) = "P"
            AND PD-EXPIRY(WS-U) >= WS-BUS-DATE
            IF PD-ID(WS-U) = WS-REF
                MOVE "E035" TO WS-CODE
                EXIT PARAGRAPH
            END-IF
            IF PD-MEMO(WS-U)(1:7) = "RPTGRP|"
                PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > GM-N
                    IF GM-GRP-ID(WS-GRP-M) = PD-ID(WS-U)
                        AND GM-TXN-REF(WS-GRP-M) = WS-REF
                        MOVE "E035" TO WS-CODE
                        EXIT PARAGRAPH
                    END-IF
                END-PERFORM
            END-IF
        END-IF
    END-PERFORM
    .

NOTE-USED-REF.
    PERFORM VARYING WS-U FROM 1 BY 1 UNTIL WS-U > UR-N
        IF UR-REF(WS-U) = PL-REF AND UR-AGENT(WS-U) = PL-AGENT
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    IF UR-N >= 32768
        MOVE "REF_TABLE_CAP" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO UR-N
    MOVE PL-AGENT TO UR-AGENT(UR-N)
    MOVE PL-REF   TO UR-REF(UR-N)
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
    IF WS-TXN = "HLD" AND AC-MNY-HITL(WS-DR-IX) > 0
        AND WS-MNY > AC-MNY-HITL(WS-DR-IX)
        MOVE "E014" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-USED(WS-DR-IX) TO WS-MNY-TRY
    ADD WS-MNY TO WS-MNY-TRY
        ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-TRY
    END-ADD
    IF AC-MNY-DAYCAP(WS-DR-IX) > 0 AND WS-MNY-TRY > AC-MNY-DAYCAP(WS-DR-IX)
        MOVE "E015" TO WS-CODE
    END-IF
    .

CHECK-FUNDS.
    IF AC-CLASS(WS-DR-IX) NOT = 2
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-CRDT(WS-DR-IX) TO WS-MNY-AVAIL
    SUBTRACT AC-MNY(WS-DR-IX) FROM WS-MNY-AVAIL
        ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-AVAIL
    END-SUBTRACT
    MOVE WS-MNY TO WS-MNY-NEED
    ADD WS-FEE-MNY TO WS-MNY-NEED
        ON SIZE ERROR MOVE WS-MNY-TOP TO WS-MNY-NEED
    END-ADD
    IF WS-MNY-NEED > WS-MNY-AVAIL
        MOVE "E016" TO WS-CODE
    END-IF
    .

ADD-PENDING.
    MOVE "H001" TO WS-CODE
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > PD-N
        IF PD-ID(WS-I) = WS-REF
            MOVE "E021" TO WS-CODE
        END-IF
    END-PERFORM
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
    MOVE WS-REF       TO PD-ID(PD-N)
    MOVE WS-AGENT     TO PD-AGENT(PD-N)
    MOVE DTL-DR-ACCT  TO PD-DR(PD-N)
    MOVE DTL-CR-ACCT  TO PD-CR(PD-N)
    MOVE WS-MNY       TO PD-MNY(PD-N)
    MOVE WS-BUS-DATE  TO PD-CREATE(PD-N)
    COMPUTE WS-L = FUNCTION INTEGER-OF-DATE(WS-BUS-DATE) + 3
    MOVE FUNCTION DATE-OF-INTEGER(WS-L) TO PD-EXPIRY(PD-N)
    MOVE "P"          TO PD-ST(PD-N)
    INITIALIZE PEND-REC
    MOVE PD-ID(PD-N)     TO PEND-ID
    MOVE PD-AGENT(PD-N)  TO PEND-AGENT-ID
    MOVE PD-DR(PD-N)     TO PEND-DR-ACCT
    MOVE PD-CR(PD-N)     TO PEND-CR-ACCT
    MOVE PD-MNY(PD-N)    TO BX-MNY
    MOVE BX-MNY-V99      TO PEND-AMOUNT
    MOVE PD-CREATE(PD-N) TO PEND-CREATE-DATE
    MOVE PD-EXPIRY(PD-N) TO PEND-EXPIRY-DATE
    MOVE PD-ST(PD-N)     TO PEND-STATUS
    MOVE DTL-MEMO(1:56)  TO PEND-MEMO PD-MEMO(PD-N)
    MOVE PEND-REC        TO PD-RAW(PD-N)
    .

DROP-OLDEST-PENDING.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > PD-N
        IF PD-ST(WS-I) NOT = "P"
            PERFORM VARYING WS-J FROM WS-I BY 1 UNTIL WS-J >= PD-N
                MOVE PD(WS-J + 1) TO PD(WS-J)
            END-PERFORM
            SUBTRACT 1 FROM PD-N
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
    MOVE WS-REF          TO HL-ID(HL-N)
    MOVE DTL-DR-ACCT     TO HL-PAYER(HL-N)
    MOVE DTL-CR-ACCT     TO HL-PAYEE(HL-N)
    MOVE WS-MNY          TO HL-MNY(HL-N)
    MOVE WS-BUS-DATE     TO HL-CREATE(HL-N)
    MOVE DTL-EXPIRY-DATE TO HL-EXPIRY(HL-N)
    MOVE "O"             TO HL-ST(HL-N)
    MOVE WS-AGENT        TO HL-AGENT(HL-N)
    MOVE WS-LOCK         TO HL-LOCK(HL-N)
    MOVE "ESCR"          TO PL-SRC
    MOVE 29000000        TO PL-CR
    PERFORM POST-DETAIL-PAIR
    PERFORM POST-FEE
    .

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

DO-CAP.
    PERFORM FIND-HOLD
    IF WS-HX = 0 OR HL-ST(WS-HX) NOT = "O"
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF HL-EXPIRY(WS-HX) > 0 AND HL-EXPIRY(WS-HX) < WS-BUS-DATE
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE HL-PAYER(WS-HX) TO WS-FA-ID
    PERFORM FIND-ACCT
    IF HL-LOCK(WS-HX) NOT = SPACES
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        MOVE FUNCTION TRIM(DTL-MEMO) TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(DTL-MEMO)) TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 OR WS-SHA-OUT NOT = HL-LOCK(WS-HX)
            MOVE "E042" TO WS-CODE
        END-IF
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

DO-REL.
    PERFORM FIND-HOLD
    IF WS-HX = 0 OR HL-ST(WS-HX) NOT = "O"
        MOVE "E020" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-IS-OPER = 0
        MOVE "E022" TO WS-CODE
        MOVE HL-PAYEE(WS-HX) TO WS-FA-ID
        PERFORM FIND-ACCT
        IF WS-FA-IX > 0 AND AC-AGENT(WS-FA-IX) = WS-AGENT
            MOVE SPACES TO WS-CODE
        END-IF
        MOVE HL-PAYER(WS-HX) TO WS-FA-ID
        PERFORM FIND-ACCT
        IF WS-FA-IX > 0 AND AC-AGENT(WS-FA-IX) = WS-AGENT AND HL-LOCK(WS-HX) = SPACES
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
    MOVE 29000000      TO PL-DR
    MOVE HL-MNY(WS-HX) TO PL-MNY
    MOVE WS-REF        TO PL-REF
    MOVE WS-TXN        TO PL-CODE
    MOVE WS-AGENT      TO PL-AGENT
    MOVE "ESCR"        TO PL-SRC
    PERFORM POST-PAIR
    .

DO-APR.
    PERFORM FIND-PENDING
    IF WS-HX = 0 OR PD-EXPIRY(WS-HX) < WS-BUS-DATE
        MOVE "E030" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    CALL "PEND-DIGEST" USING PD-RAW(WS-HX) WS-PEND-HEX WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 OR FUNCTION LOWER-CASE(DTL-MEMO) NOT = WS-PEND-HEX
        MOVE "E034" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE PD-DR(WS-HX) TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX TO WS-DR-IX
    MOVE PD-CR(WS-HX) TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX TO WS-CR-IX
    IF WS-DR-IX = 0 OR WS-CR-IX = 0
        MOVE "E010" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF PD-DR(WS-HX) = 29000000 OR PD-CR(WS-HX) = 29000000
        MOVE "E013" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-ST(WS-DR-IX) NOT = "A"
        MOVE "E011" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF AC-ST(WS-CR-IX) NOT = "A" AND AC-ST(WS-CR-IX) NOT = "F"
        MOVE "E012" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE PD-MNY(WS-HX) TO WS-MNY
    MOVE 0 TO WS-FEE-MNY
    PERFORM CHECK-FUNDS
    IF WS-CODE NOT = SPACES
        EXIT PARAGRAPH
    END-IF
    IF PD-MEMO(WS-HX)(1:7) = "RPTGRP|"
        PERFORM APPROVE-REPEAT-GROUP
        EXIT PARAGRAPH
    END-IF
    MOVE "A"            TO PD-ST(WS-HX)
    MOVE PD-DR(WS-HX)   TO PL-DR
    MOVE PD-CR(WS-HX)   TO PL-CR
    MOVE PD-MNY(WS-HX)  TO PL-MNY
    MOVE WS-REF         TO PL-REF
    MOVE "APR"          TO PL-CODE
    MOVE PD-AGENT(WS-HX) TO PL-AGENT
    MOVE "HITL"         TO PL-SRC
    PERFORM POST-PAIR
    .

APPROVE-REPEAT-GROUP.
    MOVE 0 TO WS-GRP-IDX
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > GH-N
        IF GH-ID(WS-J) = PD-ID(WS-HX)
            MOVE WS-J TO WS-GRP-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-GRP-IDX = 0
        MOVE "E034" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE GH-MNY-EA(WS-GRP-IDX) TO WS-GRP-CENTS-15
    MOVE GH-CNT(WS-GRP-IDX)    TO WS-RPT-CNT-4
    MOVE GH-K(WS-GRP-IDX)      TO WS-RPT-K-DISP
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING "RPTGRP-V1|" GH-ID(WS-GRP-IDX) "|" GH-AGENT(WS-GRP-IDX) "|"
           GH-DR(WS-GRP-IDX) "|" GH-CR(WS-GRP-IDX) "|"
           WS-GRP-CENTS-15 "|" WS-RPT-CNT-4 "|" WS-RPT-K-DISP
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        MOVE "RPTGRP_APR_HASH_ERR" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-GRP-MEM-CNT WS-GRP-MNY-TOT WS-GRP-OVER
    PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > GM-N
        IF GM-GRP-ID(WS-GRP-M) = PD-ID(WS-HX)
            ADD 1 TO WS-GRP-MEM-CNT
            MOVE GM-SEQ(WS-GRP-M) TO WS-RPT-SEQ-4
            MOVE GM-MNY(WS-GRP-M) TO WS-GRP-CENTS-15
            ADD GM-MNY(WS-GRP-M) TO WS-GRP-MNY-TOT
                ON SIZE ERROR MOVE 1 TO WS-GRP-OVER
            END-ADD
            MOVE SPACES TO WS-SHA-DATA
            STRING "RPTGRP-MEM|" WS-GRP-HASH "|" WS-RPT-SEQ-4 "|"
                   GM-TXN-REF(WS-GRP-M) "|" WS-GRP-CENTS-15 "|"
                   GM-FEE-CODE(WS-GRP-M) "|" FUNCTION TRIM(GM-MEMO(WS-GRP-M) TRAILING)
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA TRAILING)) TO WS-SHA-LEN
            CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-GRP-HASH WS-SHA-ERR
            IF WS-SHA-ERR NOT = 0
                MOVE "RPTGRP_APR_MEM_ERR" TO LK-REASON
                PERFORM FAIL-WITH
                EXIT PERFORM
            END-IF
        END-IF
    END-PERFORM
    IF WS-FAIL = 1 EXIT PARAGRAPH END-IF

    IF WS-GRP-OVER = 1
        OR WS-GRP-MEM-CNT NOT = GH-CNT(WS-GRP-IDX)
        OR WS-GRP-MNY-TOT NOT = PD-MNY(WS-HX)
        OR WS-GRP-HASH NOT = GH-DIGEST(WS-GRP-IDX)
        OR WS-GRP-HASH(1:30) NOT = PD-MEMO(WS-HX)(27:30)
        MOVE "E034" TO WS-CODE
        EXIT PARAGRAPH
    END-IF

    MOVE "A" TO PD-ST(WS-HX)
    PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > GM-N
        IF GM-GRP-ID(WS-GRP-M) = PD-ID(WS-HX)
            MOVE PD-DR(WS-HX)         TO PL-DR
            MOVE PD-CR(WS-HX)         TO PL-CR
            MOVE GM-MNY(WS-GRP-M)     TO PL-MNY
            MOVE GM-TXN-REF(WS-GRP-M) TO PL-REF
            MOVE "APR"                TO PL-CODE
            MOVE PD-AGENT(WS-HX)      TO PL-AGENT
            MOVE "HITL"               TO PL-SRC
            PERFORM POST-PAIR
        END-IF
    END-PERFORM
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
            EXIT PERFORM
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

DO-OPN.
    IF DTL-DR-ACCT < 20000001 OR DTL-DR-ACCT > 21999999
        MOVE "E008" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-DR-IX > 0 OR AC-N >= 256
        MOVE "E021" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-L
    INSPECT FUNCTION TRIM(DTL-MEMO(1:12) TRAILING) TALLYING WS-L FOR ALL SPACE ALL "/"
    IF WS-L > 0 OR DTL-MEMO(1:12) = SPACES OR DTL-MEMO(1:12) = "SYSTEM"
        OR DTL-MEMO(1:12) = "OPERATOR"
        OR (DTL-MEMO(41:8) NOT = SPACES AND DTL-MEMO(41:8) IS NOT NUMERIC)
        OR (DTL-MEMO(49:8) NOT = SPACES AND DTL-MEMO(49:8) IS NOT NUMERIC)
        OR (DTL-MEMO(57:8) NOT = SPACES AND DTL-MEMO(57:8) IS NOT NUMERIC)
        MOVE "E008" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    *> Check 64-agent ceiling if opening a brand-new agent
    MOVE 0 TO WS-OPN-DUP WS-OPN-AGTS
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
        IF AC-AGENT(WS-I) = DTL-MEMO(1:12)
            MOVE 1 TO WS-OPN-DUP
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-OPN-DUP = 0
        MOVE 1 TO WS-OPN-AGTS
        PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
            IF AC-AGENT(WS-I) NOT = "SYSTEM"
                MOVE 0 TO WS-K
                PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J >= WS-I
                    IF AC-AGENT(WS-J) = AC-AGENT(WS-I)
                        MOVE 1 TO WS-K
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-K = 0 ADD 1 TO WS-OPN-AGTS END-IF
            END-IF
        END-PERFORM
        IF WS-OPN-AGTS >= 64
            MOVE "E021" TO WS-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF

    ADD 1 TO AC-N
    MOVE DTL-DR-ACCT    TO AC-ID(AC-N)
    MOVE DTL-MEMO(1:12) TO AC-AGENT(AC-N)
    MOVE DTL-MEMO(13:24) TO AC-NAME(AC-N)
    MOVE 2              TO AC-CLASS(AC-N)
    MOVE "OPER"         TO AC-TIER(AC-N)
    IF DTL-MEMO(37:4) = "RSRV"
        MOVE "RSRV" TO AC-TIER(AC-N)
    END-IF
    MOVE "A" TO AC-ST(AC-N)
    MOVE 0 TO AC-MNY(AC-N) AC-SEQ(AC-N) AC-OPEN-SEQ(AC-N) AC-POSTS(AC-N)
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
    *> Bubble newly added account into ascending AC-ID order within 1..AC-N
    PERFORM VARYING WS-I FROM AC-N BY -1 UNTIL WS-I <= 1
        COMPUTE WS-J = WS-I - 1
        IF AC-ID(WS-J) > AC-ID(WS-I)
            MOVE AC(WS-J) TO AC(257)
            MOVE AC(WS-I) TO AC(WS-J)
            MOVE AC(257)  TO AC(WS-I)
        ELSE
            EXIT PERFORM
        END-IF
    END-PERFORM
    *> Refresh AG-PRIM-IX pointers because AC table shifted on insert
    PERFORM REFRESH-AGENT-INDICES
    .

REFRESH-AGENT-INDICES.
    MOVE 12000000 TO WS-FA-ID
    PERFORM FIND-ACCT
    MOVE WS-FA-IX TO AG-PRIM-IX(1)
    PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I > AG-N
        PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > AC-N
            IF AC-AGENT(WS-J) = AG-NAME(WS-I)
                MOVE WS-J TO AG-PRIM-IX(WS-I)
                EXIT PERFORM
            END-IF
        END-PERFORM
    END-PERFORM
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

DO-REV.
    MOVE 0 TO WS-REV-CNT WS-REV-BAD WS-REV-REFUSE WS-REV-EXPLICIT
    MOVE SPACES TO WS-REV-WHO
    IF DTL-MEMO(1:6) = "AGENT="
        MOVE 1 TO WS-REV-EXPLICIT
        UNSTRING DTL-MEMO(7:) DELIMITED BY SPACE INTO WS-REV-WHO
        IF WS-REV-WHO = SPACES MOVE "?" TO WS-REV-WHO END-IF
    END-IF

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > JP-N
        IF JP-REF(WS-I) NOT = WS-REF EXIT PERFORM CYCLE END-IF
        IF WS-REV-WHO = SPACES MOVE JP-AGENT(WS-I) TO WS-REV-WHO END-IF
        IF JP-AGENT(WS-I) NOT = WS-REV-WHO
            IF WS-REV-EXPLICIT = 0 MOVE 2 TO WS-REV-REFUSE END-IF
            EXIT PERFORM CYCLE
        END-IF
        IF (JP-ACCT(WS-I) = 29000000 OR WS-REV-CNT = 64) AND WS-REV-REFUSE = 0
            MOVE 1 TO WS-REV-REFUSE
        END-IF
        IF WS-REV-CNT < 64
            IF JP-SRC(WS-I) = "CLSE"
                MOVE 1 TO WS-REV-BAD
            END-IF
            ADD 1 TO WS-REV-CNT
            MOVE JP-ACCT(WS-I) TO WRV-ACCT(WS-REV-CNT)
            MOVE JP-CTR(WS-I)  TO WRV-CTR(WS-REV-CNT)
            MOVE JP-SIGN(WS-I) TO WRV-SIGN(WS-REV-CNT)
            MOVE JP-MNY(WS-I)  TO WRV-MNY(WS-REV-CNT)
        END-IF
    END-PERFORM

    MOVE 0 TO WS-REV-TAG
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > RV-N
        IF RV-REF(WS-I) = WS-REF AND RV-AGENT(WS-I) = WS-REV-WHO
            MOVE "E021" TO WS-CODE
            EXIT PARAGRAPH
        END-IF
        IF RV-REF(WS-I)(1:8) = WS-REF(1:8)
            MOVE WS-I TO WS-REV-TAG
        END-IF
    END-PERFORM

    IF WS-REV-CNT = 0 OR WS-REV-REFUSE = 2 OR WS-REV-REFUSE = 1
        MOVE "E033" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-REV-CNT
        MOVE WRV-ACCT(WS-I) TO WS-FA-ID
        PERFORM FIND-ACCT
        IF WS-FA-IX = 0 OR AC-ST(WS-FA-IX) = "C" OR AC-ST(WS-FA-IX) = "S"
            MOVE 1 TO WS-REV-BAD
        END-IF
    END-PERFORM
    IF WS-REV-BAD = 1
        MOVE "E012" TO WS-CODE
        EXIT PARAGRAPH
    END-IF

    IF RV-N < 256
        ADD 1 TO RV-N
        MOVE WS-REF     TO RV-REF(RV-N)
        MOVE WS-REV-WHO TO RV-AGENT(RV-N)
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-REV-CNT
        MOVE SPACES TO PL-REF
        IF WS-REV-TAG = 0
            STRING "REV-" WS-REF(1:8) DELIMITED BY SIZE INTO PL-REF
        ELSE
            STRING "REV-" WS-REF(1:4) "#" WS-REV-TAG DELIMITED BY SIZE INTO PL-REF
        END-IF
        MOVE "REV"           TO PL-CODE
        MOVE "OPERATOR"      TO PL-AGENT
        MOVE "REVS"          TO PL-SRC
        MOVE WRV-ACCT(WS-I)  TO PL-ACCT
        MOVE WRV-CTR(WS-I)   TO PL-CTR
        MOVE WRV-MNY(WS-I)   TO PL-MNY
        IF WRV-SIGN(WS-I) = "+"
            MOVE "-" TO PL-SIGN
        ELSE
            MOVE "+" TO PL-SIGN
        END-IF
        PERFORM POST-LEG
    END-PERFORM
    .

DO-GROUP.
    MOVE 0 TO WS-GRP-DR-MNY WS-GRP-CR-MNY WS-D-LINE WS-LEGS SH-N SH-WT-SUM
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
    IF WS-TXN = "CMP" AND WS-GRP-DR-MNY NOT = WS-GRP-CR-MNY
        MOVE "E018" TO WS-CODE
    END-IF
    IF WS-TXN = "SPL" AND (SH-N = 0 OR WS-D-LINE = 0)
        MOVE "E018" TO WS-CODE
    END-IF
    IF WS-CODE = SPACES
        PERFORM CHECK-GROUP-TOTALS
    END-IF
    IF WS-CODE = SPACES AND WS-TXN = "SPL"
        MOVE WS-GRP-DR-MNY TO SH-MNY-TOTAL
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
    ADD 1 TO TY-POST
    IF WS-TXN = "CMP"
        PERFORM POST-GROUP-LEG
        EXIT PARAGRAPH
    END-IF
    IF DTL-DC-FLAG = "C"
        ADD 1 TO WS-L
        MOVE LN-REC(WS-D-LINE) TO INBOX-REC
        MOVE DTL-DR-ACCT TO PL-CTR
        MOVE SH-ACCT(WS-L) TO PL-ACCT
        MOVE SH-MNY(WS-L)  TO PL-MNY
        MOVE "-"           TO PL-SIGN
        MOVE WS-REF        TO PL-REF
        MOVE WS-TXN        TO PL-CODE
        MOVE WS-AGENT      TO PL-AGENT
        MOVE "INBX"        TO PL-SRC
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
    ADD WS-MNY TO WS-GRP-DR-MNY
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    .

CHECK-GROUP-CR-LEG.
    IF DTL-DC-FLAG NOT = "C"
        MOVE "E018" TO WS-CODE
    END-IF
    MOVE DTL-CR-ACCT TO WS-FA-ID
    PERFORM FIND-ACCT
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
        ADD WS-MNY TO WS-GRP-CR-MNY
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
        EXIT PARAGRAPH
    END-IF
    IF DTL-EXPIRY-DATE = 0 OR SH-N >= 256
        MOVE "E018" TO WS-CODE
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO SH-N
    MOVE DTL-CR-ACCT     TO SH-ACCT(SH-N)
    MOVE DTL-EXPIRY-DATE TO SH-WT(SH-N)
    .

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

POST-GROUP-LEG.
    IF DTL-DC-FLAG = "D"
        MOVE DTL-DR-ACCT TO PL-ACCT
        MOVE DTL-CR-ACCT TO PL-CTR
        MOVE "+"         TO PL-SIGN
    ELSE
        MOVE DTL-CR-ACCT TO PL-ACCT
        MOVE DTL-DR-ACCT TO PL-CTR
        MOVE "-"         TO PL-SIGN
    END-IF
    MOVE DTL-AMOUNT TO BX-MNY-V99
    MOVE BX-MNY     TO PL-MNY
    MOVE WS-REF     TO PL-REF
    MOVE WS-TXN     TO PL-CODE
    MOVE WS-AGENT   TO PL-AGENT
    MOVE "INBX"     TO PL-SRC
    PERFORM POST-LEG
    .

*> -------------------------------------------------------- post-inbox & close phases

RUN-PERIOD-CLOSE.
    IF RT-N NOT = 0 OR FT-N NOT = 0 OR SD-N NOT = 0
        MOVE "CLOSE_WITH_NONEMPTY_SCHEDULES" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > AC-N
        IF (AC-CLASS(WS-K) = 4 OR AC-CLASS(WS-K) = 5) AND AC-MNY(WS-K) NOT = 0
            MOVE "PERIOD-CLOSE" TO PL-REF
            MOVE "CLS"          TO PL-CODE
            MOVE "SYSTEM"       TO PL-AGENT
            MOVE "CLSE"         TO PL-SRC
            IF AC-MNY(WS-K) < 0
                SUBTRACT AC-MNY(WS-K) FROM 0 GIVING WS-MNY-ABS
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-SUBTRACT
                MOVE WS-MNY-ABS  TO PL-MNY
                MOVE AC-ID(WS-K) TO PL-ACCT
                MOVE 31000000    TO PL-CTR
                MOVE "+"         TO PL-SIGN
                PERFORM POST-LEG
                MOVE 31000000    TO PL-ACCT
                MOVE AC-ID(WS-K) TO PL-CTR
                MOVE "-"         TO PL-SIGN
                PERFORM POST-LEG
            ELSE
                MOVE AC-MNY(WS-K) TO WS-MNY-ABS
                MOVE WS-MNY-ABS   TO PL-MNY
                MOVE AC-ID(WS-K)  TO PL-ACCT
                MOVE 31000000     TO PL-CTR
                MOVE "-"          TO PL-SIGN
                PERFORM POST-LEG
                MOVE 31000000     TO PL-ACCT
                MOVE AC-ID(WS-K)  TO PL-CTR
                MOVE "+"          TO PL-SIGN
                PERFORM POST-LEG
            END-IF
        END-IF
    END-PERFORM
    .

RUN-STANDING.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > SD-N
        MOVE SD-REC(WS-K) TO STND-SCHED-REC
        IF FUNCTION TRIM(STND-RULE) = "DAILY" AND STND-AMOUNT > 0
            MOVE STND-DR-ACCT TO WS-FA-ID
            PERFORM FIND-ACCT
            MOVE WS-FA-IX TO WS-DR-IX
            MOVE STND-CR-ACCT TO WS-FA-ID
            PERFORM FIND-ACCT
            MOVE WS-FA-IX TO WS-CR-IX
            IF WS-DR-IX > 0 AND WS-CR-IX > 0
                AND AC-ST(WS-DR-IX) = "A" AND AC-ST(WS-CR-IX) = "A"
                MOVE STND-AMOUNT TO BX-MNY-V99
                MOVE BX-MNY TO WS-MNY
                MOVE 0 TO WS-FEE-MNY
                MOVE SPACES TO WS-CODE
                PERFORM CHECK-FUNDS
                IF WS-CODE = "E016"
                    MOVE "SYSTEM" TO WS-AGENT
                    MOVE STND-ID  TO WS-REF
                    MOVE 0        TO WS-T
                    PERFORM ADD-REJECT
                ELSE
                    MOVE STND-DR-ACCT TO PL-DR
                    MOVE STND-CR-ACCT TO PL-CR
                    MOVE WS-MNY       TO PL-MNY
                    MOVE STND-ID      TO PL-REF
                    MOVE "STD"        TO PL-CODE
                    MOVE "SYSTEM"     TO PL-AGENT
                    MOVE "STND"       TO PL-SRC
                    PERFORM POST-PAIR
                END-IF
            END-IF
        END-IF
    END-PERFORM
    .

RUN-EXPIRIES.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > HL-N
        IF HL-ST(WS-K) = "O" AND HL-EXPIRY(WS-K) > 0
            AND HL-EXPIRY(WS-K) <= WS-BUS-DATE
            MOVE "E"            TO HL-ST(WS-K)
            MOVE 29000000       TO PL-DR
            MOVE HL-PAYER(WS-K) TO PL-CR
            MOVE HL-MNY(WS-K)   TO PL-MNY
            MOVE HL-ID(WS-K)    TO PL-REF
            MOVE "EXP"          TO PL-CODE
            MOVE "SYSTEM"       TO PL-AGENT
            MOVE "ESCR"         TO PL-SRC
            PERFORM POST-PAIR
        END-IF
    END-PERFORM
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > PD-N
        IF PD-ST(WS-K) = "P" AND PD-EXPIRY(WS-K) <= WS-BUS-DATE
            MOVE "E" TO PD-ST(WS-K)
        END-IF
    END-PERFORM
    .

RUN-INTEREST.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > AC-N
        MOVE SPACE TO WS-SIDE
        IF AC-MNY(WS-K) < 0 MOVE "C" TO WS-SIDE END-IF
        IF AC-MNY(WS-K) > 0 MOVE "D" TO WS-SIDE END-IF
        IF WS-SIDE NOT = SPACE
            PERFORM VARYING WS-L FROM 1 BY 1 UNTIL WS-L > RT-N
                MOVE RT-REC(WS-L) TO RATE-SCHED-REC
                IF RATE-TIER = AC-TIER(WS-K) AND RATE-BAL-SIDE = WS-SIDE
                    PERFORM ACCRUE-ONE
                END-IF
            END-PERFORM
        END-IF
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
        MOVE AC-ID(WS-K)      TO PL-CR
    ELSE
        MOVE AC-ID(WS-K)      TO PL-DR
        MOVE RATE-OFFSET-ACCT TO PL-CR
    END-IF
    MOVE WS-MNY-Q      TO PL-MNY
    MOVE "INT-ACCRUAL" TO PL-REF
    MOVE "INT"         TO PL-CODE
    MOVE "SYSTEM"      TO PL-AGENT
    MOVE "INTR"        TO PL-SRC
    PERFORM POST-PAIR
    .

*> -------------------------------------------------------- fixed-point arithmetic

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

*> -------------------------------------------------------- posting helpers

POST-DETAIL-PAIR.
    MOVE DTL-DR-ACCT TO PL-DR
    MOVE WS-MNY      TO PL-MNY
    MOVE WS-REF      TO PL-REF
    MOVE WS-TXN      TO PL-CODE
    MOVE WS-AGENT    TO PL-AGENT
    PERFORM POST-PAIR
    ADD WS-MNY TO AC-MNY-USED(WS-DR-IX)
        ON SIZE ERROR MOVE WS-MNY-TOP TO AC-MNY-USED(WS-DR-IX)
    END-ADD
    .

POST-FEE.
    IF WS-FEE-MNY = 0
        EXIT PARAGRAPH
    END-IF
    MOVE FT-REC(WS-FEE-IX) TO FEE-SCHED-REC
    MOVE "FEE"             TO PL-CODE PL-SRC
    MOVE DTL-DR-ACCT       TO PL-ACCT
    MOVE FEE-SPLIT-ACCT(1) TO PL-CTR
    MOVE "+"               TO PL-SIGN
    MOVE WS-FEE-MNY        TO PL-MNY
    PERFORM POST-LEG
    MOVE FEE-SPLIT-CNT TO SH-N
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > SH-N
        MOVE FEE-SPLIT-ACCT(WS-I) TO SH-ACCT(WS-I)
        MOVE FEE-SPLIT-WT(WS-I)   TO SH-WT(WS-I)
    END-PERFORM
    MOVE WS-FEE-MNY  TO SH-MNY-TOTAL
    PERFORM SPLIT-SHARES
    MOVE DTL-DR-ACCT TO PL-CTR
    MOVE "-"         TO PL-SIGN
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > SH-N
        MOVE SH-ACCT(WS-K) TO PL-ACCT
        MOVE SH-MNY(WS-K)  TO PL-MNY
        PERFORM POST-LEG
    END-PERFORM
    .

POST-PAIR.
    MOVE PL-DR TO PL-ACCT
    MOVE PL-CR TO PL-CTR
    MOVE "+"   TO PL-SIGN
    PERFORM POST-LEG
    MOVE PL-CR TO PL-ACCT
    MOVE PL-DR TO PL-CTR
    MOVE "-"   TO PL-SIGN
    PERFORM POST-LEG
    .

POST-LEG.
    IF PL-MNY = 0
        EXIT PARAGRAPH
    END-IF
    MOVE PL-ACCT TO WS-FA-ID
    PERFORM FIND-ACCT
    IF WS-FA-IX = 0
        MOVE "POST_UNKNOWN_ACCT" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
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
    IF JN-N >= 16384
        MOVE "JOURNAL_TABLE_CAP" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO JN-N
    MOVE PL-ACCT  TO JN-ACCT(JN-N)
    MOVE JN-N     TO JN-SEQ(JN-N)
    MOVE PL-REF   TO JN-REF(JN-N)
    MOVE PL-CODE  TO JN-CODE(JN-N)
    MOVE PL-AGENT TO JN-AGENT(JN-N)
    MOVE PL-CTR   TO JN-CTR(JN-N)
    MOVE PL-SIGN  TO JN-SIGN(JN-N)
    MOVE PL-MNY   TO JN-MNY(JN-N)
    MOVE PL-SRC   TO JN-SRC(JN-N)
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
    IF RN-N >= 16384
        MOVE "REJECT_TABLE_CAP" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    ADD 1 TO RN-N
    MOVE WS-AGENT TO RN-AGENT(RN-N)
    MOVE WS-T     TO RN-REC(RN-N)
    MOVE WS-REF   TO RN-REF(RN-N)
    MOVE WS-CODE  TO RN-CODE(RN-N)
    .

*> -------------------------------------------------------- exact output comparisons

COMPARE-MASTER.
    MOVE SPACES TO WS-PATH
    STRING "master/master.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT MASTER-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_MASTER" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-K
    PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
        READ MASTER-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-K
                IF WS-K > AC-N
                    MOVE "MASTER_EXTRA_ACCOUNT" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                PERFORM COMPARE-ONE-ACCT
        END-READ
    END-PERFORM
    CLOSE MASTER-FILE
    IF WS-FAIL = 0 AND WS-K NOT = AC-N
        MOVE "MASTER_ACCOUNT_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

COMPARE-ONE-ACCT.
    IF MAST-ACCT-ID NOT = AC-ID(WS-K)
        STRING "MASTER_ACCT_ORDER_MISMATCH:" AC-ID(WS-K) DELIMITED BY SIZE INTO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    IF AC-MNY(WS-K) = 0 MOVE 0 TO AC-MNY(WS-K) END-IF
    MOVE AC-MNY(WS-K) TO BX-MNY
    IF FD-RAW-BALANCE NOT = WS-BOX-RAW
        STRING "MASTER_BALANCE_MISMATCH:" AC-ID(WS-K) DELIMITED BY SIZE INTO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-CRDT(WS-K) TO BX-MNY
    IF MAST-CREDIT-LIMIT NOT = BX-MNY-V99
        STRING "MASTER_CREDIT_LIMIT_MISMATCH:" AC-ID(WS-K) DELIMITED BY SIZE INTO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-DAYCAP(WS-K) TO BX-MNY
    IF MAST-DAILY-LIMIT NOT = BX-MNY-V99
        STRING "MASTER_DAILY_LIMIT_MISMATCH:" AC-ID(WS-K) DELIMITED BY SIZE INTO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-TXNCAP(WS-K) TO BX-MNY
    IF MAST-TXN-LIMIT NOT = BX-MNY-V99
        STRING "MASTER_TXN_LIMIT_MISMATCH:" AC-ID(WS-K) DELIMITED BY SIZE INTO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE AC-MNY-HITL(WS-K) TO BX-MNY
    IF MAST-HITL-LIMIT NOT = BX-MNY-V99
        STRING "MASTER_HITL_LIMIT_MISMATCH:" AC-ID(WS-K) DELIMITED BY SIZE INTO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF

    MOVE SPACES TO WS-EXP-STR WS-ACT-STR
    STRING AC-AGENT(WS-K) "|" AC-NAME(WS-K) "|" AC-CLASS(WS-K) "|" AC-TIER(WS-K)
           "|" AC-ST(WS-K) "|" AC-SEQ(WS-K) "|" AC-OPEN(WS-K) "|" AC-LAST(WS-K)
           "|" AC-POSTS(WS-K)
        DELIMITED BY SIZE INTO WS-EXP-STR
    END-STRING
    MOVE MAST-LAST-SEQ   TO WS-SEQ-FMT
    MOVE MAST-POST-COUNT TO WS-POST-FMT
    STRING MAST-AGENT-ID "|" MAST-ACCT-NAME "|" MAST-CLASS "|" MAST-TIER
           "|" MAST-STATUS "|" WS-SEQ-FMT "|" MAST-OPEN-DATE "|" MAST-LAST-POST-DATE
           "|" WS-POST-FMT
        DELIMITED BY SIZE INTO WS-ACT-STR
    END-STRING
    IF WS-EXP-STR NOT = WS-ACT-STR
        STRING "MASTER_META_MISMATCH:" AC-ID(WS-K) DELIMITED BY SIZE INTO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

COMPARE-HOLDS.
    MOVE SPACES TO WS-PATH
    STRING "master/holds.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_HOLDS" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-K
    PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-TEXT-REC = SPACES EXIT PERFORM CYCLE END-IF
                ADD 1 TO WS-K
                IF WS-K > HL-N
                    MOVE "HOLDS_EXTRA_ROW" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                MOVE FD-TEXT-REC(1:128) TO HOLD-REC
                MOVE SPACES TO WS-EXP-STR WS-ACT-STR
                MOVE HL-MNY(WS-K) TO BX-MNY
                MOVE BX-MNY-V99   TO WS-MNY-FMT
                STRING HL-ID(WS-K) "|" HL-PAYER(WS-K) "|" HL-PAYEE(WS-K) "|"
                       WS-MNY-FMT "|" HL-CREATE(WS-K) "|" HL-EXPIRY(WS-K) "|"
                       HL-ST(WS-K) "|" HL-AGENT(WS-K)
                    DELIMITED BY SIZE INTO WS-EXP-STR
                END-STRING
                MOVE HOLD-AMOUNT TO WS-MNY-FMT
                STRING HOLD-ID "|" HOLD-PAYER-ACCT "|" HOLD-PAYEE-ACCT "|"
                       WS-MNY-FMT "|" HOLD-CREATE-DATE "|" HOLD-EXPIRY-DATE "|"
                       HOLD-STATUS "|" HOLD-AGENT-ID
                    DELIMITED BY SIZE INTO WS-ACT-STR
                END-STRING
                IF WS-EXP-STR NOT = WS-ACT-STR
                    STRING "HOLDS_MISMATCH:" FUNCTION TRIM(HL-ID(WS-K))
                        DELIMITED BY SIZE INTO LK-REASON
                    PERFORM FAIL-WITH
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    IF WS-FAIL = 0 AND WS-K NOT = HL-N
        MOVE "HOLDS_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

COMPARE-PENDING.
    MOVE SPACES TO WS-PATH
    STRING "master/pending.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_PENDING" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-K
    PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-TEXT-REC = SPACES EXIT PERFORM CYCLE END-IF
                ADD 1 TO WS-K
                IF WS-K > PD-N
                    MOVE "PENDING_EXTRA_ROW" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                MOVE FD-TEXT-REC(1:128) TO PEND-REC
                MOVE SPACES TO WS-EXP-STR WS-ACT-STR
                MOVE PD-MNY(WS-K) TO BX-MNY
                MOVE BX-MNY-V99   TO WS-MNY-FMT
                STRING PD-ID(WS-K) "|" PD-AGENT(WS-K) "|" PD-DR(WS-K) "|"
                       PD-CR(WS-K) "|" WS-MNY-FMT "|" PD-CREATE(WS-K) "|"
                       PD-EXPIRY(WS-K) "|" PD-ST(WS-K)
                    DELIMITED BY SIZE INTO WS-EXP-STR
                END-STRING
                MOVE PEND-AMOUNT TO WS-MNY-FMT
                STRING PEND-ID "|" PEND-AGENT-ID "|" PEND-DR-ACCT "|"
                       PEND-CR-ACCT "|" WS-MNY-FMT "|" PEND-CREATE-DATE "|"
                       PEND-EXPIRY-DATE "|" PEND-STATUS
                    DELIMITED BY SIZE INTO WS-ACT-STR
                END-STRING
                IF WS-EXP-STR NOT = WS-ACT-STR
                    STRING "PENDING_MISMATCH:" FUNCTION TRIM(PD-ID(WS-K))
                        DELIMITED BY SIZE INTO LK-REASON
                    PERFORM FAIL-WITH
                END-IF
                IF WS-FAIL = 0
                    AND (PD-MEMO(WS-K)(1:7) = "RPTGRP|" OR PEND-MEMO(1:7) = "RPTGRP|")
                    AND PD-MEMO(WS-K) NOT = PEND-MEMO
                    STRING "PENDING_RPTGRP_MEMO_MISMATCH:" FUNCTION TRIM(PD-ID(WS-K))
                        DELIMITED BY SIZE INTO LK-REASON
                    PERFORM FAIL-WITH
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    IF WS-FAIL = 0 AND WS-K NOT = PD-N
        MOVE "PENDING_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

COMPARE-GROUPS.
    MOVE SPACES TO WS-PATH
    STRING "master/groups.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_GROUPS" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > GH-N OR WS-FAIL = 1
        MOVE 0 TO WS-GRP-KEEP
        IF WS-IS-CLOSE = 1
            MOVE 1 TO WS-GRP-KEEP
        ELSE
            PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > PD-N
                IF PD-ID(WS-J) = GH-ID(WS-I)
                    MOVE 1 TO WS-GRP-KEEP
                    EXIT PERFORM
                END-IF
            END-PERFORM
        END-IF
        IF WS-GRP-KEEP = 1
            MOVE GH-MNY-EA(WS-I) TO WS-GRP-CENTS-15
            MOVE GH-CNT(WS-I)    TO WS-RPT-CNT-4
            MOVE GH-K(WS-I)      TO WS-RPT-K-DISP
            MOVE SPACES TO WS-GRP-EXP-LINE
            STRING "GRP-HDR|" GH-ID(WS-I) "|" GH-AGENT(WS-I) "|"
                   GH-DR(WS-I) "|" GH-CR(WS-I) "|" WS-GRP-CENTS-15 "|"
                   WS-RPT-CNT-4 "|" WS-RPT-K-DISP "|" GH-DIGEST(WS-I)
                DELIMITED BY SIZE INTO WS-GRP-EXP-LINE
            END-STRING
            PERFORM READ-NEXT-GROUP-LINE
            IF WS-FAIL = 0 AND FD-TEXT-REC NOT = WS-GRP-EXP-LINE
                STRING "GROUPS_HDR_MISMATCH:" FUNCTION TRIM(GH-ID(WS-I))
                    DELIMITED BY SIZE INTO LK-REASON
                PERFORM FAIL-WITH
            END-IF
            PERFORM VARYING WS-GRP-M FROM 1 BY 1 UNTIL WS-GRP-M > GM-N OR WS-FAIL = 1
                IF GM-GRP-ID(WS-GRP-M) = GH-ID(WS-I)
                    MOVE GM-SEQ(WS-GRP-M) TO WS-RPT-SEQ-4
                    MOVE GM-MNY(WS-GRP-M) TO WS-GRP-CENTS-15
                    MOVE SPACES TO WS-GRP-EXP-LINE
                    STRING "GRP-MEM|" GM-GRP-ID(WS-GRP-M) "|" WS-RPT-SEQ-4 "|"
                           GM-REC-NO(WS-GRP-M) "|" GM-TXN-REF(WS-GRP-M) "|"
                           WS-GRP-CENTS-15 "|" GM-FEE-CODE(WS-GRP-M) "|"
                           FUNCTION TRIM(GM-MEMO(WS-GRP-M) TRAILING)
                        DELIMITED BY SIZE INTO WS-GRP-EXP-LINE
                    END-STRING
                    PERFORM READ-NEXT-GROUP-LINE
                    IF WS-FAIL = 0 AND FD-TEXT-REC NOT = WS-GRP-EXP-LINE
                        STRING "GROUPS_MEM_MISMATCH:" FUNCTION TRIM(GM-TXN-REF(WS-GRP-M))
                            DELIMITED BY SIZE INTO LK-REASON
                        PERFORM FAIL-WITH
                    END-IF
                END-IF
            END-PERFORM
        END-IF
    END-PERFORM
    IF WS-FAIL = 0
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-TEXT-REC
            READ TEXT-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-TEXT-REC NOT = SPACES
                        MOVE "GROUPS_EXTRA_ROW" TO LK-REASON
                        PERFORM FAIL-WITH
                        EXIT PERFORM
                    END-IF
            END-READ
        END-PERFORM
    END-IF
    CLOSE TEXT-FILE
    .

READ-NEXT-GROUP-LINE.
    PERFORM UNTIL WS-EOF = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END
                MOVE 1 TO WS-EOF
                MOVE "GROUPS_MISSING_ROW" TO LK-REASON
                PERFORM FAIL-WITH
                EXIT PERFORM
            NOT AT END
                IF FD-TEXT-REC NOT = SPACES
                    EXIT PERFORM
                END-IF
        END-READ
    END-PERFORM
    .

COMPARE-PQ-KEYS.
    MOVE SPACES TO WS-PATH
    STRING "master/pq-keys.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_PQ_KEYS" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-K
    PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-TEXT-REC = SPACES EXIT PERFORM CYCLE END-IF
                ADD 1 TO WS-K
                IF WS-K > PQ-N
                    MOVE "PQ_KEYS_EXTRA_ROW" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                MOVE SPACES TO WS-EXP-STR
                STRING PQ-AGENT(WS-K) "|" PQ-HEIGHT(WS-K) "|" PQ-ROOT(WS-K)
                    DELIMITED BY SIZE INTO WS-EXP-STR
                END-STRING
                IF FD-TEXT-REC(1:80) NOT = WS-EXP-STR(1:80)
                    OR FD-TEXT-REC(81:) NOT = SPACES
                    STRING "PQ_KEYS_MISMATCH:" FUNCTION TRIM(PQ-AGENT(WS-K))
                        DELIMITED BY SIZE INTO LK-REASON
                    PERFORM FAIL-WITH
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    IF WS-FAIL = 0 AND WS-K NOT = PQ-N
        MOVE "PQ_KEYS_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

COMPARE-REJECTS.
    MOVE SPACES TO WS-PATH
    STRING "master/rejects.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_REJECTS" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-K
    PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-TEXT-REC = SPACES EXIT PERFORM CYCLE END-IF
                ADD 1 TO WS-K
                IF WS-K > RN-N
                    MOVE "REJECTS_EXTRA_ROW" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                MOVE FD-TEXT-REC(1:160) TO REJ-REC
                MOVE SPACES TO WS-EXP-STR WS-ACT-STR
                STRING RN-AGENT(WS-K) "|" RN-REC(WS-K) "|" RN-REF(WS-K) "|" RN-CODE(WS-K)
                    DELIMITED BY SIZE INTO WS-EXP-STR
                END-STRING
                STRING REJ-AGENT-ID "|" REJ-REC-NUM "|" REJ-TXN-REF "|" REJ-CODE
                    DELIMITED BY SIZE INTO WS-ACT-STR
                END-STRING
                IF WS-EXP-STR NOT = WS-ACT-STR
                    STRING "REJECTS_MISMATCH:" RN-CODE(WS-K) "/" FUNCTION TRIM(RN-REF(WS-K))
                        DELIMITED BY SIZE INTO LK-REASON
                    PERFORM FAIL-WITH
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    IF WS-FAIL = 0 AND WS-K NOT = RN-N
        MOVE "REJECTS_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

COMPARE-JOURNAL.
    *> Sort expected legs by (JN-ACCT, JN-SEQ) matching COBOL SORT in batch/close
    IF JN-N > 1
        PERFORM SORT-EXPECTED-JOURNAL
    END-IF

    MOVE SPACES TO WS-PATH
    STRING "master/journal.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_JOURNAL" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-K
    PERFORM UNTIL WS-EOF = 1 OR WS-FAIL = 1
        MOVE SPACES TO FD-TEXT-REC
        READ TEXT-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF FD-TEXT-REC = SPACES EXIT PERFORM CYCLE END-IF
                ADD 1 TO WS-K
                IF WS-K > JN-N
                    MOVE "JOURNAL_EXTRA_LEG" TO LK-REASON
                    PERFORM FAIL-WITH
                    EXIT PERFORM
                END-IF
                MOVE FD-TEXT-REC(1:160) TO JRN-REC
                MOVE SPACES TO WS-EXP-STR WS-ACT-STR
                MOVE JN-MNY(WS-K) TO BX-MNY
                MOVE BX-MNY-V99   TO WS-MNY-FMT
                STRING JN-ACCT(WS-K) "|" JN-SEQ(WS-K) "|" JN-REF(WS-K) "|"
                       JN-CODE(WS-K) "|" JN-AGENT(WS-K) "|" JN-CTR(WS-K) "|"
                       JN-SIGN(WS-K) "|" WS-MNY-FMT "|" JN-SRC(WS-K)
                    DELIMITED BY SIZE INTO WS-EXP-STR
                END-STRING
                MOVE JRN-AMOUNT TO WS-MNY-FMT
                STRING JRN-ACCT-ID "|" JRN-ENTRY-SEQ "|" JRN-TXN-REF "|"
                       JRN-TXN-CODE "|" JRN-AGENT-ID "|" JRN-COUNTER-ACCT "|"
                       JRN-SIGN "|" WS-MNY-FMT "|" JRN-SOURCE
                    DELIMITED BY SIZE INTO WS-ACT-STR
                END-STRING
                IF WS-EXP-STR NOT = WS-ACT-STR
                    STRING "JOURNAL_LEG_MISMATCH:" FUNCTION TRIM(JN-REF(WS-K))
                        DELIMITED BY SIZE INTO LK-REASON
                    PERFORM FAIL-WITH
                END-IF
        END-READ
    END-PERFORM
    CLOSE TEXT-FILE
    IF WS-FAIL = 0 AND WS-K NOT = JN-N
        MOVE "JOURNAL_COUNT_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

SORT-EXPECTED-JOURNAL.
    *> Insertion sort over (JN-ACCT, JN-SEQ) for exact key order
    PERFORM VARYING WS-I FROM 2 BY 1 UNTIL WS-I > JN-N
        MOVE JN-ACCT(WS-I) TO WS-JN-TMP-ACCT
        MOVE JN-SEQ(WS-I)  TO WS-JN-TMP-SEQ
        MOVE JN-REF(WS-I)  TO PL-REF
        MOVE JN-CODE(WS-I) TO PL-CODE
        MOVE JN-AGENT(WS-I) TO PL-AGENT
        MOVE JN-CTR(WS-I)  TO PL-CTR
        MOVE JN-SIGN(WS-I) TO PL-SIGN
        MOVE JN-MNY(WS-I)  TO PL-MNY
        MOVE JN-SRC(WS-I)  TO PL-SRC
        COMPUTE WS-J = WS-I - 1
        PERFORM UNTIL WS-J = 0
            IF JN-ACCT(WS-J) < WS-JN-TMP-ACCT
                OR (JN-ACCT(WS-J) = WS-JN-TMP-ACCT AND JN-SEQ(WS-J) <= WS-JN-TMP-SEQ)
                EXIT PERFORM
            END-IF
            MOVE JN(WS-J) TO JN(WS-J + 1)
            SUBTRACT 1 FROM WS-J
        END-PERFORM
        ADD 1 TO WS-J
        MOVE WS-JN-TMP-ACCT TO JN-ACCT(WS-J)
        MOVE WS-JN-TMP-SEQ  TO JN-SEQ(WS-J)
        MOVE PL-REF         TO JN-REF(WS-J)
        MOVE PL-CODE        TO JN-CODE(WS-J)
        MOVE PL-AGENT       TO JN-AGENT(WS-J)
        MOVE PL-CTR         TO JN-CTR(WS-J)
        MOVE PL-SIGN        TO JN-SIGN(WS-J)
        MOVE PL-MNY         TO JN-MNY(WS-J)
        MOVE PL-SRC         TO JN-SRC(WS-J)
    END-PERFORM
    .

COMPARE-SUMMARY.
    MOVE SPACES TO WS-PATH
    STRING "master/summary.g" WS-CUR-STR DELIMITED BY SIZE INTO WS-PATH
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE "CANNOT_OPEN_NEW_SUMMARY" TO LK-REASON
        PERFORM FAIL-WITH
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO FD-TEXT-REC
    READ TEXT-FILE
        AT END
            CLOSE TEXT-FILE
            MOVE "EMPTY_NEW_SUMMARY" TO LK-REASON
            PERFORM FAIL-WITH
            EXIT PARAGRAPH
    END-READ
    CLOSE TEXT-FILE
    MOVE FD-TEXT-REC TO SUMMARY-REC
    MOVE JN-N TO WS-SEQ-FMT
    IF SUM-FILES-FOUND NOT = TY-FOUND
        OR SUM-FILES-MISSING NOT = TY-MISS
        OR SUM-FILES-SKIPPED NOT = TY-SKIP
        OR SUM-FILES-REJECTED NOT = TY-FREJ
        OR SUM-RECS-READ NOT = TY-READ
        OR SUM-RECS-POSTED NOT = TY-POST
        OR SUM-RECS-HELD NOT = TY-HELD
        OR SUM-RECS-REJECTED NOT = TY-REJ
        OR SUM-RECS-SKIPPED NOT = TY-RSKIP
        OR SUM-JRN-LEGS NOT = WS-SEQ-FMT
        MOVE "SUMMARY_TALLY_MISMATCH" TO LK-REASON
        PERFORM FAIL-WITH
    END-IF
    .

END PROGRAM DECIDE-GEN.
