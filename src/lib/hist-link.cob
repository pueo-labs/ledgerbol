>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. HIST-LINK.
*> One step of the history hash (SPEC 8.1). It binds the chain seal and the manifest
*> seal of every generation, and so every file of the ledger. The chain seal alone
*> covers the master and the journal, but not holds, approvals or rejects.
*>
*>   H(g) = SHA-256("HIST|" H(g-1) "|" gen "|" date "|" chain seal "|" manifest seal)
*>
*> Before g0000, and for a generation without a manifest, a hash is 64 zeros.

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-MODE                   PIC X(1) VALUE "M".
01  WS-DATA                   PIC X(4096) VALUE SPACES.
01  WS-LEN                    PIC 9(6) COMP-5 VALUE 213.

LINKAGE SECTION.
01  LK-HIST                   PIC X(64).
01  LK-GEN                    PIC 9(4).
01  LK-DATE                   PIC 9(8).
01  LK-CHAIN                  PIC X(64).
01  LK-SEAL                   PIC X(64).
01  LK-ERR                    PIC 9.

PROCEDURE DIVISION USING LK-HIST LK-GEN LK-DATE LK-CHAIN LK-SEAL LK-ERR.
MAIN-PARA.
    MOVE SPACES TO WS-DATA
    STRING "HIST|" LK-HIST "|" LK-GEN "|" LK-DATE "|" LK-CHAIN "|" LK-SEAL
        DELIMITED BY SIZE INTO WS-DATA
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN LK-HIST LK-ERR
    GOBACK.

END PROGRAM HIST-LINK.
