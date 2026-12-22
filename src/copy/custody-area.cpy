*> Work area of PQ-CUSTODY: key files and signatures of ledgerbol-pq and ledgerbol-witness
01  CUSTODY-AREA.
    05 CUS-OP                 PIC X(1).
    05 CUS-RC                 PIC 9(2).
    05 CUS-SEED-PATH          PIC X(256).
    05 CUS-STATE-PATH         PIC X(256).
    05 CUS-HEIGHT             PIC 9(2).
    05 CUS-PUB-PATH           PIC X(256).
    05 CUS-OLD-SCHEME         PIC 9(1).
    05 CUS-SIGNER             PIC X(12).
    05 CUS-LEDGER-ID          PIC X(24).
    05 CUS-PURPOSE            PIC X(16).
    05 CUS-EXPIRY             PIC X(8).
    05 CUS-FILE               PIC X(256).
    05 CUS-TEXT               PIC X(256).
    05 CUS-TEXT-LEN           PIC 9(4) COMP-5.
    05 CUS-SIG-PATH           PIC X(256).
    05 CUS-APPEND             PIC 9(1).
