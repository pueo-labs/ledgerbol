>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-SHA3-512.
*> Official NIST FIPS 202 SHA3-512 pure-COBOL verification test suite.
*> Tests empty string, "abc", 71-byte & 72-byte exact sponge rate boundary,
*> 112-byte multi-block NIST vector, and streaming file mode ("F").

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TMP-FILE ASSIGN TO ".agents/sha3-512-test.dat"
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  TMP-FILE.
01  TMP-REC                   PIC X(3).

WORKING-STORAGE SECTION.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-MODE                   PIC X(1) VALUE "M".
01  WS-DATA                   PIC X(4096) VALUE SPACES.
01  WS-LEN                    PIC 9(6) COMP-5 VALUE 0.
01  WS-HEX-OUT                PIC X(128) VALUE SPACES.
01  WS-HEX-EXP                PIC X(128) VALUE SPACES.
01  WS-ERR                    PIC 9 VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-LABEL                  PIC X(48) VALUE SPACES.

PROCEDURE DIVISION.
MAIN-PARA.
    *> Vector 1: Empty string ""
    MOVE "M" TO WS-MODE
    MOVE SPACES TO WS-DATA
    MOVE 0 TO WS-LEN
    MOVE "a69f73cca23a9ac5c8b567dc185a756e97c982164fe25859e0d1dcc1475c80a615b2123af1f5f94c11e3e9402c3ac558f500199d95b6d3e301758586281dcd26"
        TO WS-HEX-EXP
    MOVE "NIST FIPS 202 SHA3-512 empty string" TO WS-LABEL
    PERFORM RUN-AND-CHECK

    *> Vector 2: "abc"
    MOVE "M" TO WS-MODE
    MOVE "abc" TO WS-DATA
    MOVE 3 TO WS-LEN
    MOVE "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0"
        TO WS-HEX-EXP
    MOVE "NIST FIPS 202 SHA3-512 'abc'" TO WS-LABEL
    PERFORM RUN-AND-CHECK

    *> Vector 3: 71 bytes ('a' x 71, exact single-byte pad 0x86 boundary)
    MOVE "M" TO WS-MODE
    MOVE SPACES TO WS-DATA
    MOVE ALL "a" TO WS-DATA(1:71)
    MOVE 71 TO WS-LEN
    MOVE "070faf98d2a8fddf8ed886408744dc06456096c2e045f26f3c7b010530e6bbb3db535a54d636856f4e0e1e982461cb9a7e8e57ff8895cff1619af9f0e486e28c"
        TO WS-HEX-EXP
    MOVE "SHA3-512 71-byte single-byte 0x86 pad boundary" TO WS-LABEL
    PERFORM RUN-AND-CHECK

    *> Vector 4: 72 bytes ('a' x 72, exact 2-block rate boundary)
    MOVE "M" TO WS-MODE
    MOVE SPACES TO WS-DATA
    MOVE ALL "a" TO WS-DATA(1:72)
    MOVE 72 TO WS-LEN
    MOVE "a8ae722a78e10cbbc413886c02eb5b369a03f6560084aff566bd597bb7ad8c1ccd86e81296852359bf2faddb5153c0a7445722987875e74287adac21adebe952"
        TO WS-HEX-EXP
    MOVE "SHA3-512 72-byte two-block rate boundary" TO WS-LABEL
    PERFORM RUN-AND-CHECK

    *> Vector 5: 112-byte NIST multi-block vector
    MOVE "M" TO WS-MODE
    MOVE "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"
        TO WS-DATA
    MOVE 112 TO WS-LEN
    MOVE "afebb2ef542e6579c50cad06d2e578f9f8dd6881d7dc824d26360feebf18a4fa73e3261122948efcfd492e74e82e2189ed0fb440d187f382270cb455f21dd185"
        TO WS-HEX-EXP
    MOVE "NIST FIPS 202 SHA3-512 112-byte multi-block" TO WS-LABEL
    PERFORM RUN-AND-CHECK

    *> Vector 6: Streaming file mode ("F") on "abc"
    OPEN OUTPUT TMP-FILE
    MOVE "abc" TO TMP-REC
    WRITE TMP-REC
    CLOSE TMP-FILE
    MOVE "F" TO WS-MODE
    MOVE ".agents/sha3-512-test.dat" TO WS-DATA
    MOVE 25 TO WS-LEN
    MOVE "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0"
        TO WS-HEX-EXP
    MOVE "NIST FIPS 202 SHA3-512 file mode 'abc'" TO WS-LABEL
    PERFORM RUN-AND-CHECK

    *> Vector 7: Streaming I/U/E over 112-byte vector (40 + 40 + 32 bytes across 72-byte rate)
    MOVE "I" TO WS-MODE
    MOVE "abcdefghbcdefghicdefghijdefghijkefghijkl" TO WS-DATA
    MOVE 40 TO WS-LEN
    CALL "SHA3-512" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    IF WS-ERR = 0
        MOVE "U" TO WS-MODE
        MOVE "fghijklmghijklmnhijklmnoijklmnopjklmnopq" TO WS-DATA
        MOVE 40 TO WS-LEN
        CALL "SHA3-512" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    END-IF
    MOVE "E" TO WS-MODE
    MOVE "klmnopqrlmnopqrsmnopqrstnopqrstu" TO WS-DATA
    MOVE 32 TO WS-LEN
    MOVE "afebb2ef542e6579c50cad06d2e578f9f8dd6881d7dc824d26360feebf18a4fa73e3261122948efcfd492e74e82e2189ed0fb440d187f382270cb455f21dd185"
        TO WS-HEX-EXP
    MOVE "NIST FIPS 202 SHA3-512 streaming I/U/E 112-byte" TO WS-LABEL
    IF WS-ERR = 0
        PERFORM RUN-AND-CHECK
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: " FUNCTION TRIM(WS-LABEL) " stream err=" WS-ERR
    END-IF

    DISPLAY "TEST-SHA3-512 SUMMARY: pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

RUN-AND-CHECK.
    CALL "SHA3-512" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    IF WS-ERR = 0 AND WS-HEX-OUT = WS-HEX-EXP
        ADD 1 TO WS-PASS
        DISPLAY "PASS: " FUNCTION TRIM(WS-LABEL)
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: " FUNCTION TRIM(WS-LABEL) " err=" WS-ERR
        DISPLAY "  EXP: " WS-HEX-EXP
        DISPLAY "  GOT: " WS-HEX-OUT
    END-IF
    .
