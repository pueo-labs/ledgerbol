      *> Batch close summary scorecard (LINE SEQUENTIAL, 1 record per generation)
       01  SUMMARY-REC.
           05 SUM-GEN-NUM            PIC 9(4).
           05 SUM-BUS-DATE           PIC 9(8).
           05 SUM-DRY-RUN            PIC X(1).
           05 SUM-FILES-FOUND        PIC 9(6).
           05 SUM-FILES-MISSING      PIC 9(6).
           05 SUM-FILES-SKIPPED      PIC 9(6).
           05 SUM-FILES-REJECTED     PIC 9(6).
           05 SUM-RECS-READ          PIC 9(6).
           05 SUM-RECS-POSTED        PIC 9(6).
           05 SUM-RECS-HELD          PIC 9(6).
           05 SUM-RECS-REJECTED      PIC 9(6).
           05 SUM-RECS-SKIPPED       PIC 9(6).
           05 SUM-JRN-LEGS           PIC 9(6).
           05 SUM-INV-TXN-OK         PIC X(1).
           05 SUM-INV-TB-OK          PIC X(1).
           05 SUM-INV-ROLL-OK        PIC X(1).
           05 SUM-INV-CTRL-OK        PIC X(1).
           05 SUM-INV-ESCR-OK        PIC X(1).
           05 SUM-INV-HASH-OK        PIC X(1).
           05 SUM-INV-ZERO-OK        PIC X(1).
           05 SUM-MNY-TRIAL-BAL      PIC S9(13)V99 SIGN LEADING SEPARATE.
           05 SUM-MNY-ESCROW-GL      PIC S9(13)V99 SIGN LEADING SEPARATE.
           05 SUM-MNY-ESCROW-REG     PIC S9(13)V99 SIGN LEADING SEPARATE.
           05 SUM-MNY-ROUND-BAL      PIC S9(13)V99 SIGN LEADING SEPARATE.
           05 SUM-PREV-CHAIN-HASH    PIC X(64).
           05 SUM-MAST-HASH          PIC X(64).
           05 SUM-JRN-HASH           PIC X(64).
           05 SUM-CHAIN-HASH         PIC X(64).
