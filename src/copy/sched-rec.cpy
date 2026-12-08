      *> Schedule records (LINE SEQUENTIAL)
       01  RATE-SCHED-REC.
           05 RATE-TIER              PIC X(4).
           05 RATE-BAL-SIDE          PIC X(1).
           05 RATE-ANNUAL            PIC 9V9(6).
           05 RATE-OFFSET-ACCT       PIC 9(8).
           05 RATE-DESC              PIC X(44).

       01  FEE-SCHED-REC.
           05 FEE-TXN-CODE           PIC X(3).
           05 FEE-FLAT-AMT           PIC 9(13)V99.
           05 FEE-BPS-RATE           PIC 9(4).
           05 FEE-MIN-AMT            PIC 9(13)V99.
           05 FEE-MAX-AMT            PIC 9(13)V99.
           05 FEE-SPLIT-CNT          PIC 9(1).
           05 FEE-SPLITS OCCURS 3 TIMES.
              10 FEE-SPLIT-ACCT      PIC 9(8).
              10 FEE-SPLIT-WT        PIC 9(4).
           05 FEE-FILLER             PIC X(7).

       01  STND-SCHED-REC.
           05 STND-ID                PIC X(12).
           05 STND-RULE              PIC X(8).
           05 STND-DR-ACCT           PIC 9(8).
           05 STND-CR-ACCT           PIC 9(8).
           05 STND-AMOUNT            PIC 9(13)V99.
           05 STND-MEMO              PIC X(77).
