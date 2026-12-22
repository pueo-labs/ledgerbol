>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. PEND-DIGEST.
*> The digest an approval must carry (Issue #20): SHA-256 of the open pending
*> row exactly as it stands in master/pending.gNNNN, without trailing spaces or
*> the line end. It covers the reference, agent, both accounts, amount, both
*> dates and memo, so an approval cannot be used for anything else.
*> Check by hand:
*>   grep '^MY-REF ' master/pending.g0001 | tr -d '\n' | sha256sum

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-MODE                   PIC X(1) VALUE "M".
01  WS-DATA                   PIC X(4096) VALUE SPACES.
01  WS-LEN                    PIC 9(6) COMP-5 VALUE 0.

LINKAGE SECTION.
01  LK-PEND                   PIC X(128).
01  LK-HEX                    PIC X(64).
01  LK-ERR                    PIC 9.

PROCEDURE DIVISION USING LK-PEND LK-HEX LK-ERR.
MAIN-PARA.
    MOVE SPACES TO LK-HEX
    MOVE LK-PEND TO WS-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(LK-PEND TRAILING)) TO WS-LEN
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN LK-HEX LK-ERR
    GOBACK.

END PROGRAM PEND-DIGEST.
