      *> Master account record (fixed-length RECORD SEQUENTIAL, COMP-3 money)
       01  MAST-REC.
           05 MAST-ACCT-ID           PIC 9(8).
           05 MAST-AGENT-ID          PIC X(12).
           05 MAST-ACCT-NAME         PIC X(24).
           05 MAST-CLASS             PIC 9(1).
           05 MAST-TIER              PIC X(4).
           05 MAST-STATUS            PIC X(1).
           05 MAST-BALANCE           PIC S9(13)V99 COMP-3.
           05 MAST-CREDIT-LIMIT      PIC S9(13)V99 COMP-3.
           05 MAST-DAILY-LIMIT       PIC S9(13)V99 COMP-3.
           05 MAST-TXN-LIMIT         PIC S9(13)V99 COMP-3.
           05 MAST-HITL-LIMIT        PIC S9(13)V99 COMP-3.
           05 MAST-LAST-SEQ          PIC 9(6) COMP-3.
           05 MAST-OPEN-DATE         PIC 9(8).
           05 MAST-LAST-POST-DATE    PIC 9(8).
           05 MAST-POST-COUNT        PIC 9(9) COMP-3.
