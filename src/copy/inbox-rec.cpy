      *> Inbox file record (128 bytes, LINE SEQUENTIAL: H / D / T)
       01  INBOX-REC.
           05 INB-REC-TYPE           PIC X(1).
           05 INB-BODY               PIC X(127).
       01  INBOX-HDR-REC REDEFINES INBOX-REC.
           05 HDR-REC-TYPE           PIC X(1).
           05 HDR-AGENT-ID           PIC X(12).
           05 HDR-BATCH-SEQ          PIC 9(6).
           05 HDR-BUS-DATE           PIC 9(8).
           05 HDR-PRIMARY-ACCT       PIC 9(8).
           05 HDR-FILLER             PIC X(93).
       01  INBOX-DTL-REC REDEFINES INBOX-REC.
           05 DTL-REC-TYPE           PIC X(1).
           05 DTL-TXN-REF            PIC X(12).
           05 DTL-TXN-CODE           PIC X(3).
           05 DTL-DR-ACCT            PIC 9(8).
           05 DTL-CR-ACCT            PIC 9(8).
           05 DTL-DC-FLAG            PIC X(1).
           05 DTL-AMOUNT             PIC 9(13)V99.
           05 DTL-EXPIRY-DATE        PIC 9(8).
           05 DTL-FEE-CODE           PIC X(4).
           05 DTL-MEMO               PIC X(68).
       01  INBOX-TRL-REC REDEFINES INBOX-REC.
           05 TRL-REC-TYPE           PIC X(1).
           05 TRL-DETAIL-COUNT       PIC 9(6).
           05 TRL-AMOUNT-SUM         PIC 9(13)V99.
           05 TRL-ACCT-HASH          PIC 9(16).
           05 TRL-FILLER             PIC X(90).
