      *> Escrow hold record (128 bytes, LINE SEQUENTIAL)
       01  HOLD-REC.
           05 HOLD-ID                PIC X(12).
           05 HOLD-PAYER-ACCT        PIC 9(8).
           05 HOLD-PAYEE-ACCT        PIC 9(8).
           05 HOLD-AMOUNT            PIC 9(13)V99.
           05 HOLD-CREATE-DATE       PIC 9(8).
           05 HOLD-EXPIRY-DATE       PIC 9(8).
           05 HOLD-STATUS            PIC X(1).
           05 HOLD-AGENT-ID          PIC X(12).
           05 HOLD-MEMO              PIC X(56).
