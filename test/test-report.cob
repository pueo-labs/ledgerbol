>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-REPORT.
*> Pure-COBOL byte-for-byte comparator proving the generated 132-column greenbar
*> report matches the committed golden fixture exactly.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT ACTUAL-FILE ASSIGN TO WS-ACT-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-ASTAT.
    SELECT EXPECT-FILE ASSIGN TO WS-EXP-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-ESTAT.

DATA DIVISION.
FILE SECTION.
FD  ACTUAL-FILE.
01  ACT-BYTE                  PIC X(1).

FD  EXPECT-FILE.
01  EXP-BYTE                  PIC X(1).

WORKING-STORAGE SECTION.
01  WS-CMD                    PIC X(512) VALUE SPACES.
01  WS-ACT-PATH               PIC X(256) VALUE SPACES.
01  WS-EXP-PATH               PIC X(256) VALUE SPACES.
01  WS-ASTAT                  PIC XX VALUE SPACES.
01  WS-ESTAT                  PIC XX VALUE SPACES.
01  WS-A-EOF                  PIC 9 VALUE 0.
01  WS-E-EOF                  PIC 9 VALUE 0.
01  WS-BYTE-POS               PIC 9(9) VALUE 0.
01  WS-DIFF-FOUND             PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-CMD FROM COMMAND-LINE
    UNSTRING FUNCTION TRIM(WS-CMD) DELIMITED BY ALL SPACE
        INTO WS-ACT-PATH WS-EXP-PATH
    END-UNSTRING

    IF WS-ACT-PATH = SPACES OR WS-EXP-PATH = SPACES
        DISPLAY "FAIL: Usage: test-report <actual> <expected>"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF

    OPEN INPUT ACTUAL-FILE
    IF WS-ASTAT NOT = "00"
        DISPLAY "FAIL: Cannot open actual report " FUNCTION TRIM(WS-ACT-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    OPEN INPUT EXPECT-FILE
    IF WS-ESTAT NOT = "00"
        DISPLAY "FAIL: Cannot open expected report " FUNCTION TRIM(WS-EXP-PATH)
        CLOSE ACTUAL-FILE
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE 0 TO WS-A-EOF WS-E-EOF WS-BYTE-POS WS-DIFF-FOUND
    PERFORM UNTIL WS-A-EOF = 1 AND WS-E-EOF = 1
        READ ACTUAL-FILE
            AT END MOVE 1 TO WS-A-EOF
        END-READ
        READ EXPECT-FILE
            AT END MOVE 1 TO WS-E-EOF
        END-READ
        IF WS-A-EOF NOT = WS-E-EOF
            DISPLAY "FAIL: File length mismatch at byte " WS-BYTE-POS
            MOVE 1 TO WS-DIFF-FOUND
            EXIT PERFORM
        END-IF
        IF WS-A-EOF = 0
            ADD 1 TO WS-BYTE-POS
            IF ACT-BYTE NOT = EXP-BYTE
                DISPLAY "FAIL: Byte mismatch at offset " WS-BYTE-POS
                MOVE 1 TO WS-DIFF-FOUND
                EXIT PERFORM
            END-IF
        END-IF
    END-PERFORM

    CLOSE ACTUAL-FILE
    CLOSE EXPECT-FILE

    IF WS-DIFF-FOUND = 0 AND WS-BYTE-POS > 0
        DISPLAY "PASS: Greenbar report matches golden fixture byte-for-byte ("
                WS-BYTE-POS " bytes)"
        MOVE 0 TO RETURN-CODE
    ELSE
        MOVE 1 TO RETURN-CODE
    END-IF
    STOP RUN.
