>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-SHA256.
*> Pure-COBOL verification of SHA256 against official NIST FIPS 180-4 vectors
*> (both memory mode "M" and file streaming mode "F").

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TMP-FILE ASSIGN TO ".agents/sha256-test.dat"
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
01  WS-HEX-OUT                PIC X(64) VALUE SPACES.
01  WS-HEX-EXP                PIC X(64) VALUE SPACES.
01  WS-ERR                    PIC 9 VALUE 0.
01  WS-TEST-NAME              PIC X(64) VALUE SPACES.
01  WS-PASS-CNT               PIC 9(4) VALUE 0.
01  WS-FAIL-CNT               PIC 9(4) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    *> Vector 1: empty string ""
    MOVE "M" TO WS-MODE
    MOVE SPACES TO WS-DATA
    MOVE 0 TO WS-LEN
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    MOVE "NIST SHA-256 empty string" TO WS-TEST-NAME
    MOVE "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        TO WS-HEX-EXP
    PERFORM ASSERT-HASH

    *> Vector 2: "abc"
    MOVE "M" TO WS-MODE
    MOVE "abc" TO WS-DATA
    MOVE 3 TO WS-LEN
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    MOVE "NIST SHA-256 'abc'" TO WS-TEST-NAME
    MOVE "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        TO WS-HEX-EXP
    PERFORM ASSERT-HASH

    *> Vector 3: 56-byte multi-block boundary vector
    MOVE "M" TO WS-MODE
    MOVE "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq" TO WS-DATA
    MOVE 56 TO WS-LEN
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    MOVE "NIST SHA-256 56-byte two-block boundary" TO WS-TEST-NAME
    MOVE "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
        TO WS-HEX-EXP
    PERFORM ASSERT-HASH

    *> Vector 4: 112-byte NIST multi-block vector (exercises >128-byte block boundary)
    MOVE "M" TO WS-MODE
    MOVE SPACES TO WS-DATA
    STRING "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmn"
           "hijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"
        DELIMITED BY SIZE INTO WS-DATA
    END-STRING
    MOVE 112 TO WS-LEN
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    MOVE "NIST SHA-256 112-byte multi-block vector" TO WS-TEST-NAME
    MOVE "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1"
        TO WS-HEX-EXP
    PERFORM ASSERT-HASH

    *> Vector 5: 208-byte chain-seal-sized vector ("a" x 208)
    MOVE "M" TO WS-MODE
    MOVE ALL "a" TO WS-DATA(1:208)
    MOVE 208 TO WS-LEN
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    MOVE "SHA-256 208-byte (4-block) 'a'x208 vector" TO WS-TEST-NAME
    MOVE "8ed55b1a056d75e0a32e3edd89a154b7accfeba9ff2efcc87a7d238f0593766d"
        TO WS-HEX-EXP
    PERFORM ASSERT-HASH

    *> Vector 6: File streaming mode ("abc" written to file)
    OPEN OUTPUT TMP-FILE
    MOVE "abc" TO TMP-REC
    WRITE TMP-REC
    CLOSE TMP-FILE

    MOVE "F" TO WS-MODE
    MOVE ".agents/sha256-test.dat" TO WS-DATA
    MOVE 23 TO WS-LEN
    CALL "SHA256" USING WS-MODE WS-DATA WS-LEN WS-HEX-OUT WS-ERR
    MOVE "NIST SHA-256 file mode 'abc'" TO WS-TEST-NAME
    MOVE "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        TO WS-HEX-EXP
    PERFORM ASSERT-HASH

    DISPLAY "TEST-SHA256 SUMMARY: pass=" WS-PASS-CNT " fail=" WS-FAIL-CNT
    IF WS-FAIL-CNT > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

ASSERT-HASH.
    IF WS-ERR = 0 AND WS-HEX-OUT = WS-HEX-EXP
        DISPLAY "PASS: " FUNCTION TRIM(WS-TEST-NAME)
        ADD 1 TO WS-PASS-CNT
    ELSE
        DISPLAY "FAIL: " FUNCTION TRIM(WS-TEST-NAME)
        DISPLAY "  got: " WS-HEX-OUT " (err=" WS-ERR ")"
        DISPLAY "  exp: " WS-HEX-EXP
        ADD 1 TO WS-FAIL-CNT
    END-IF
    .
