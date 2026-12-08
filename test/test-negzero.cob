>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-NEGZERO.
*> Wave 4 proof: packed-decimal negative zero (x'0D' sign nibble) must ALWAYS
*> normalize and format as positive 0.00 (never -0.00) in greenbar reports.

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-RAW-BUF                PIC X(8) VALUE X"000000000000000D".
01  WS-MNY-NEGZERO REDEFINES WS-RAW-BUF PIC S9(13)V99 COMP-3.
01  WS-FMT-EDIT               PIC ---,---,---,--9.99.
01  WS-OUT                    PIC X(18) VALUE SPACES.
01  WS-FAILS                  PIC 9(2) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    *> Verify raw packed x'0D' compares equal to 0
    IF WS-MNY-NEGZERO = 0
        DISPLAY "PASS: packed negative zero (x'0D') compares equal to 0"
    ELSE
        DISPLAY "FAIL: packed negative zero did not compare equal to 0"
        ADD 1 TO WS-FAILS
    END-IF

    *> Apply the report normalization rule: IF = 0 MOVE 0
    IF WS-MNY-NEGZERO = 0
        MOVE 0 TO WS-MNY-NEGZERO
    END-IF
    MOVE WS-MNY-NEGZERO TO WS-FMT-EDIT
    MOVE WS-FMT-EDIT TO WS-OUT

    IF FUNCTION TRIM(WS-OUT) = "0.00"
        DISPLAY "PASS: normalized negative zero formats as '0.00' (no minus sign)"
    ELSE
        DISPLAY "FAIL: formatted as '" FUNCTION TRIM(WS-OUT) "'"
        ADD 1 TO WS-FAILS
    END-IF

    IF WS-FAILS > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
