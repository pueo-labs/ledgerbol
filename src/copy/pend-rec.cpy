      *> HITL pending approval record (128 bytes, LINE SEQUENTIAL)
       01  PEND-REC.
           05 PEND-ID                PIC X(12).
           05 PEND-AGENT-ID          PIC X(12).
           05 PEND-DR-ACCT           PIC 9(8).
           05 PEND-CR-ACCT           PIC 9(8).
           05 PEND-AMOUNT            PIC 9(13)V99.
           05 PEND-CREATE-DATE       PIC 9(8).
           05 PEND-EXPIRY-DATE       PIC 9(8).
           05 PEND-STATUS            PIC X(1).
           05 PEND-MEMO              PIC X(56).
