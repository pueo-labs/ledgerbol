      *> Posted journal record (160 bytes, LINE SEQUENTIAL)
       01  JRN-REC.
           05 JRN-GEN                PIC 9(4).
           05 JRN-BUS-DATE           PIC 9(8).
           05 JRN-ENTRY-SEQ          PIC 9(6).
           05 JRN-TXN-REF            PIC X(12).
           05 JRN-TXN-CODE           PIC X(3).
           05 JRN-AGENT-ID           PIC X(12).
           05 JRN-ACCT-ID            PIC 9(8).
           05 JRN-COUNTER-ACCT       PIC 9(8).
           05 JRN-SIGN               PIC X(1).
           05 JRN-AMOUNT             PIC 9(13)V99.
           05 JRN-SOURCE             PIC X(4).
           05 JRN-MEMO               PIC X(79).
