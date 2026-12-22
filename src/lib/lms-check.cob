>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LMS-CHECK.
*> Checks one standard LMS signature as an envelope carries it (SPEC 3.4).
*>
*> The key registry has 64 characters for each key. For a standard key they are
*> the commitment SHA-256("LMS-PUB|" and the public key in hex). No L-LMS root is
*> made from such a text, so a registered value fits one algorithm only.
*>
*>   "C" : put the commitment to LK-PUB-HEX in LK-ROOT
*>   "V" : LK-STATUS is 0 only if the public key has the commitment LK-ROOT, its
*>         types are the ones of this profile and of height LK-HEIGHT, the
*>         signature uses leaf LK-LEAF, has the exact length and verifies

DATA DIVISION.
WORKING-STORAGE SECTION.
COPY "lms-area.cpy".
01  WS-SHA-MODE               PIC X(1) VALUE "M".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 120.
01  WS-ROOT                   PIC X(64) VALUE SPACES.
01  WS-ERR                    PIC 9 VALUE 0.
01  WS-TYPES                  PIC X(16) VALUE SPACES.
01  WS-NEED                   PIC 9(4) COMP-5 VALUE 0.
01  WS-HEX-MODE               PIC X(1) VALUE "D".
01  WS-HEX                    PIC X(8192) VALUE SPACES.
01  WS-BYTES                  PIC X(4096) VALUE LOW-VALUES.
01  WS-LEN                    PIC 9(4) COMP-5 VALUE 0.
01  WS-Q-X.
    05 WS-Q                   PIC 9(9) COMP.

LINKAGE SECTION.
01  LK-MODE                   PIC X(1).
01  LK-ROOT                   PIC X(64).
01  LK-HEIGHT                 PIC 9(2) COMP-5.
01  LK-LEAF                   PIC 9(4) COMP-5.
01  LK-TEXT                   PIC X(379).
01  LK-PUB-HEX                PIC X(112).
01  LK-SIG-HEX                PIC X(5120).
01  LK-SIG-HEX-LEN            PIC 9(4) COMP-5.
01  LK-STATUS                 PIC 9.

PROCEDURE DIVISION USING LK-MODE LK-ROOT LK-HEIGHT LK-LEAF LK-TEXT
                         LK-PUB-HEX LK-SIG-HEX LK-SIG-HEX-LEN LK-STATUS.
MAIN-PARA.
    MOVE 1 TO LK-STATUS
    MOVE SPACES TO WS-SHA-DATA
    STRING "LMS-PUB|" LK-PUB-HEX DELIMITED BY SIZE INTO WS-SHA-DATA
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ROOT WS-ERR
    IF WS-ERR NOT = 0 GOBACK END-IF
    IF LK-MODE = "C"
        MOVE WS-ROOT TO LK-ROOT
        MOVE 0 TO LK-STATUS
        GOBACK
    END-IF

    *> LMS_SHA256_M32_H5 or _H10 with LMOTS_SHA256_N32_W4
    EVALUATE LK-HEIGHT
        WHEN 5
            MOVE "0000000500000003" TO WS-TYPES
            MOVE 2348 TO WS-NEED
        WHEN 10
            MOVE "0000000600000003" TO WS-TYPES
            MOVE 2508 TO WS-NEED
        WHEN OTHER
            GOBACK
    END-EVALUATE
    IF WS-ROOT NOT = LK-ROOT OR LK-PUB-HEX(1:16) NOT = WS-TYPES
        OR LK-SIG-HEX-LEN NOT = 2 * WS-NEED
        GOBACK
    END-IF

    MOVE LK-PUB-HEX TO WS-HEX
    MOVE 56 TO WS-LEN
    CALL "HEX-CODEC" USING WS-HEX-MODE WS-BYTES WS-LEN WS-HEX WS-ERR
    IF WS-ERR NOT = 0 GOBACK END-IF
    MOVE WS-BYTES(1:56) TO LMS-PUB
    MOVE 56 TO LMS-PUB-LEN

    MOVE LK-SIG-HEX TO WS-HEX
    MOVE WS-NEED TO WS-LEN
    CALL "HEX-CODEC" USING WS-HEX-MODE WS-BYTES WS-LEN WS-HEX WS-ERR
    IF WS-ERR NOT = 0 GOBACK END-IF
    MOVE WS-BYTES(1:WS-NEED) TO LMS-SIG
    MOVE WS-NEED TO LMS-SIG-LEN
    MOVE LK-LEAF TO WS-Q
    IF LMS-SIG(1:4) NOT = WS-Q-X GOBACK END-IF

    MOVE LK-TEXT TO LMS-MSG
    MOVE 379 TO LMS-MSG-LEN
    MOVE "V" TO LMS-OP
    CALL "LMS" USING LMS-AREA
    MOVE LMS-STATUS TO LK-STATUS
    GOBACK.

END PROGRAM LMS-CHECK.
