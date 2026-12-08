      *> Reject register record (160 bytes, LINE SEQUENTIAL)
       01  REJ-REC.
           05 REJ-GEN                PIC 9(4).
           05 REJ-BUS-DATE           PIC 9(8).
           05 REJ-AGENT-ID           PIC X(12).
           05 REJ-REC-NUM            PIC 9(6).
           05 REJ-TXN-REF            PIC X(12).
           05 REJ-CODE               PIC X(4).
           05 REJ-DETAIL             PIC X(114).
