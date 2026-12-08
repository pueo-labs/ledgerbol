      *> Control file record (160 bytes, LINE SEQUENTIAL)
       01  CTRL-REC.
           05 CTRL-GEN-NUM           PIC 9(4).
           05 CTRL-BUS-DATE          PIC 9(8).
           05 CTRL-MASTER-HASH       PIC X(64).
           05 CTRL-CHAIN-HASH        PIC X(64).
           05 CTRL-ACCT-COUNT        PIC 9(6).
           05 CTRL-HOLD-COUNT        PIC 9(6).
           05 CTRL-PEND-COUNT        PIC 9(6).
           05 CTRL-STATUS            PIC X(2).
