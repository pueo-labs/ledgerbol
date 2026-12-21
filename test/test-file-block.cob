>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-FILE-BLOCK.
*> Prints the three file-mode digests for every path given, one line per path:
*>   <sha256> <sha512> <sha3-512> <path>
*> The runner compares them with independent implementations over files whose
*> lengths straddle every block boundary and whose last bytes match the fill
*> and padding values FILE-BLOCK has to tell apart from real data.

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG-I                  PIC 9(4) COMP-5 VALUE 0.
01  WS-MODE                   PIC X(1) VALUE "F".
01  WS-DATA                   PIC X(4096) VALUE SPACES.
01  WS-LEN                    PIC 9(6) COMP-5 VALUE 0.
01  WS-H256                   PIC X(64) VALUE SPACES.
01  WS-H512                   PIC X(128) VALUE SPACES.
01  WS-H3                     PIC X(128) VALUE SPACES.
01  WS-ERR                    PIC 9 VALUE 0.
01  WS-BAD                    PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    MOVE 0 TO RETURN-CODE
    PERFORM VARYING WS-ARG-I FROM 1 BY 1 UNTIL WS-ARG-I > WS-ARGC
        MOVE SPACES TO WS-DATA
        ACCEPT WS-DATA FROM ARGUMENT-VALUE
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-DATA)) TO WS-LEN
        CALL "SHA256" USING WS-MODE WS-DATA WS-LEN WS-H256 WS-ERR
        IF WS-ERR NOT = 0 PERFORM HASH-FAILED END-IF
        CALL "SHA512" USING WS-MODE WS-DATA WS-LEN WS-H512 WS-ERR
        IF WS-ERR NOT = 0 PERFORM HASH-FAILED END-IF
        CALL "SHA3-512" USING WS-MODE WS-DATA WS-LEN WS-H3 WS-ERR
        IF WS-ERR NOT = 0 PERFORM HASH-FAILED END-IF
        DISPLAY WS-H256 " " WS-H512 " " WS-H3 " " WS-DATA(1:WS-LEN)
    END-PERFORM
    *> CALL resets RETURN-CODE, so set it last
    MOVE WS-BAD TO RETURN-CODE
    STOP RUN.

HASH-FAILED.
    DISPLAY "FAIL: cannot hash " WS-DATA(1:WS-LEN) UPON SYSERR
    MOVE 1 TO WS-BAD
    .
