>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-SHA512.
*> Official NIST FIPS 180-4 SHA-512 test vectors (memory and file mode).

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-MODE                   PIC X(1) VALUE "M".
01  WS-DATA                   PIC X(4096) VALUE SPACES.
01  WS-LEN                    PIC 9(6) COMP-5 VALUE 0.
01  WS-OUT                    PIC X(128) VALUE SPACES.
01  WS-EXP                    PIC X(128) VALUE SPACES.
01  WS-ERR                    PIC 9 VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    *> 1. NIST empty string ""
    MOVE "M" TO WS-MODE
    MOVE SPACES TO WS-DATA
    MOVE 0 TO WS-LEN
    CALL "SHA512" USING WS-MODE WS-DATA WS-LEN WS-OUT WS-ERR
    STRING "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce"
           "47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e"
        DELIMITED BY SIZE INTO WS-EXP
    END-STRING
    IF WS-ERR = 0 AND WS-OUT = WS-EXP
        DISPLAY "PASS: NIST FIPS 180-4 SHA-512 empty string"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: SHA-512 empty got=" WS-OUT
        ADD 1 TO WS-FAIL
    END-IF

    *> 2. NIST "abc"
    MOVE "M" TO WS-MODE
    MOVE "abc" TO WS-DATA
    MOVE 3 TO WS-LEN
    CALL "SHA512" USING WS-MODE WS-DATA WS-LEN WS-OUT WS-ERR
    STRING "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a"
           "2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f"
        DELIMITED BY SIZE INTO WS-EXP
    END-STRING
    IF WS-ERR = 0 AND WS-OUT = WS-EXP
        DISPLAY "PASS: NIST FIPS 180-4 SHA-512 'abc'"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: SHA-512 'abc' got=" WS-OUT
        ADD 1 TO WS-FAIL
    END-IF

    *> 3. NIST 112-byte multi-block vector
    MOVE "M" TO WS-MODE
    MOVE SPACES TO WS-DATA
    STRING "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmno"
           "ijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"
        DELIMITED BY SIZE INTO WS-DATA
    END-STRING
    MOVE 112 TO WS-LEN
    CALL "SHA512" USING WS-MODE WS-DATA WS-LEN WS-OUT WS-ERR
    STRING "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018"
           "501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909"
        DELIMITED BY SIZE INTO WS-EXP
    END-STRING
    IF WS-ERR = 0 AND WS-OUT = WS-EXP
        DISPLAY "PASS: NIST FIPS 180-4 SHA-512 112-byte 2-block vector"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: SHA-512 112-byte got=" WS-OUT
        ADD 1 TO WS-FAIL
    END-IF

    *> 4. Streaming I/U/E over the same 112-byte vector (40 + 40 + 32 bytes)
    MOVE "I" TO WS-MODE
    MOVE "abcdefghbcdefghicdefghijdefghijkefghijkl" TO WS-DATA
    MOVE 40 TO WS-LEN
    CALL "SHA512" USING WS-MODE WS-DATA WS-LEN WS-OUT WS-ERR
    IF WS-ERR = 0
        MOVE "U" TO WS-MODE
        MOVE "fghijklmghijklmnhijklmnoijklmnopjklmnopq" TO WS-DATA
        MOVE 40 TO WS-LEN
        CALL "SHA512" USING WS-MODE WS-DATA WS-LEN WS-OUT WS-ERR
    END-IF
    IF WS-ERR = 0
        MOVE "E" TO WS-MODE
        MOVE "klmnopqrlmnopqrsmnopqrstnopqrstu" TO WS-DATA
        MOVE 32 TO WS-LEN
        CALL "SHA512" USING WS-MODE WS-DATA WS-LEN WS-OUT WS-ERR
    END-IF
    IF WS-ERR = 0 AND WS-OUT = WS-EXP
        DISPLAY "PASS: NIST FIPS 180-4 SHA-512 streaming I/U/E 112-byte vector"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: SHA-512 streaming I/U/E got=" WS-OUT
        ADD 1 TO WS-FAIL
    END-IF

    DISPLAY "TEST-SHA512 SUMMARY: pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
