>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. OPEN-CHECK.
*> Before a close: do the files of the newest generation still match its manifest?
*> The close reads holds, approvals, file numbers and the journal of the night
*> before, and a change in one of them would become part of the next generation.
*>
*> A ledger from before manifests has nothing to compare. Then no generation may
*> have a manifest, or somebody removed the newest one.
*>
*>   LK-OK : 1 the generation may be closed on, 0 it may not, and LK-WHY tells why
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT MANIF-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
DATA DIVISION.
FILE SECTION.
FD  MANIF-FILE.
01  MANIF-REC                 PIC X(160).
WORKING-STORAGE SECTION.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-PATH                   PIC X(64) VALUE SPACES.
01  WS-DIR                    PIC X(192) VALUE ".".
01  WS-STATE                  PIC X(24) VALUE SPACES.
01  WS-REASON                 PIC X(32) VALUE SPACES.
01  WS-SEAL                   PIC X(64) VALUE SPACES.
01  WS-G                      PIC 9(4) VALUE 0.
01  WS-TIP                    PIC 9(4) VALUE 0.
01  WS-N                      PIC 9(5) COMP-5 VALUE 0.
LINKAGE SECTION.
01  LK-CTRL                   PIC X(160).
01  LK-OK                     PIC 9.
01  LK-WHY                    PIC X(64).

PROCEDURE DIVISION USING LK-CTRL LK-OK LK-WHY.
MAIN-PARA.
    MOVE 0 TO LK-OK
    CALL "SNAP-CHECK" USING WS-DIR WS-STATE WS-REASON WS-SEAL LK-CTRL
    MOVE SPACES TO LK-WHY
    STRING FUNCTION TRIM(WS-STATE) ", " FUNCTION TRIM(WS-REASON) DELIMITED BY SIZE INTO LK-WHY
    IF WS-STATE = "VERIFIED-MANIFEST" MOVE 1 TO LK-OK END-IF
    IF WS-STATE = "UNVERIFIED-NO-MANIFEST"
        MOVE 1 TO LK-OK
        MOVE LK-CTRL(1:4) TO WS-TIP
        PERFORM VARYING WS-N FROM 1 BY 1 UNTIL WS-N > WS-TIP OR LK-OK = 0
            MOVE WS-N TO WS-G
            MOVE SPACES TO WS-PATH
            STRING "master/manifest.g" WS-G DELIMITED BY SIZE INTO WS-PATH
            OPEN INPUT MANIF-FILE
            IF WS-FSTAT = "00" CLOSE MANIF-FILE END-IF
            IF WS-FSTAT NOT = "35" MOVE 0 TO LK-OK END-IF
        END-PERFORM
    END-IF
    GOBACK.
