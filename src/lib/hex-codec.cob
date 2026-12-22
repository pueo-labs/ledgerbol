>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. HEX-CODEC.
*> Bytes to lowercase hex ("E") and back ("D"). LK-LEN counts bytes, at most 4096.
*> "D" sets LK-ERR to 1 for anything but 0-9 and a-f, so each value has one spelling.

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-DIGITS                 PIC X(16) VALUE "0123456789abcdef".
01  WS-I                      PIC 9(9) COMP-5 VALUE 0.
01  WS-HI                     PIC 9(4) COMP-5 VALUE 0.
01  WS-LO                     PIC 9(4) COMP-5 VALUE 0.
01  WS-V                      PIC 9(4) COMP-5 VALUE 0.
01  WS-B                      USAGE BINARY-CHAR UNSIGNED VALUE 0.
01  WS-B-X REDEFINES WS-B     PIC X(1).

LINKAGE SECTION.
01  LK-MODE                   PIC X(1).
01  LK-BYTES                  PIC X(4096).
01  LK-LEN                    PIC 9(4) COMP-5.
01  LK-HEX                    PIC X(8192).
01  LK-ERR                    PIC 9.

PROCEDURE DIVISION USING LK-MODE LK-BYTES LK-LEN LK-HEX LK-ERR.
MAIN-PARA.
    MOVE 0 TO LK-ERR
    IF LK-LEN > 4096 OR (LK-MODE NOT = "E" AND LK-MODE NOT = "D")
        MOVE 1 TO LK-ERR
        GOBACK
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > LK-LEN
        IF LK-MODE = "E"
            MOVE LK-BYTES(WS-I:1) TO WS-B-X
            DIVIDE WS-B BY 16 GIVING WS-HI REMAINDER WS-LO
            MOVE WS-DIGITS(WS-HI + 1:1) TO LK-HEX(2 * WS-I - 1:1)
            MOVE WS-DIGITS(WS-LO + 1:1) TO LK-HEX(2 * WS-I:1)
        ELSE
            MOVE 0 TO WS-HI WS-LO
            INSPECT WS-DIGITS TALLYING WS-HI FOR CHARACTERS BEFORE INITIAL LK-HEX(2 * WS-I - 1:1)
            INSPECT WS-DIGITS TALLYING WS-LO FOR CHARACTERS BEFORE INITIAL LK-HEX(2 * WS-I:1)
            IF WS-HI > 15 OR WS-LO > 15
                MOVE 1 TO LK-ERR
                GOBACK
            END-IF
            COMPUTE WS-V = WS-HI * 16 + WS-LO
            MOVE WS-V TO WS-B
            MOVE WS-B-X TO LK-BYTES(WS-I:1)
        END-IF
    END-PERFORM
    GOBACK.

END PROGRAM HEX-CODEC.
