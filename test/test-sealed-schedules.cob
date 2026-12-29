>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-SEALED-SCHEDULES.
*> Pure-COBOL assertions for Issue #29 (sealed schedule snapshots and MF-VER|2).
*> Reads master/control.dat, master/manifest.gNNNN, and the sealed schedule
*> snapshots (rates, fees, standing) and asserts version 2 structure and counts.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MANIF-FILE ASSIGN TO WS-MANIF-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SCH-FILE ASSIGN TO WS-SCH-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MANIF-FILE.
01  FD-MANIF-REC              PIC X(160).

FD  SCH-FILE.
01  FD-SCH-REC                PIC X(160).

WORKING-STORAGE SECTION.
01  WS-ARG                    PIC X(32) VALUE SPACES.
01  WS-MODE                   PIC X(20) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-MANIF-PATH             PIC X(64) VALUE SPACES.
01  WS-SCH-PATH               PIC X(64) VALUE SPACES.
01  WS-LINES                  PIC 9(4) COMP-5 VALUE 0.
01  WS-VER2-SEEN              PIC 9 VALUE 0.
01  WS-RATES-SEEN             PIC 9 VALUE 0.
01  WS-FEES-SEEN              PIC 9 VALUE 0.
01  WS-STND-SEEN              PIC 9 VALUE 0.
01  WS-SEAL-SEEN              PIC 9 VALUE 0.
01  WS-RATE-ROWS              PIC 9(4) COMP-5 VALUE 0.
01  WS-FSCH-ROWS              PIC 9(4) COMP-5 VALUE 0.
01  WS-STND-ROWS              PIC 9(4) COMP-5 VALUE 0.
01  WS-SNAP-DIR               PIC X(192) VALUE ".".
01  WS-SNAP-STATE             PIC X(24) VALUE SPACES.
01  WS-SNAP-REASON            PIC X(32) VALUE SPACES.
01  WS-SNAP-SEAL              PIC X(64) VALUE SPACES.
01  WS-CTRL-BUF               PIC X(160) VALUE SPACES.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARG FROM COMMAND-LINE
    MOVE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-ARG)) TO WS-MODE

    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "FAIL: Cannot open master/control.dat"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    READ CTRL-FILE
    CLOSE CTRL-FILE
    MOVE CTRL-REC TO WS-CTRL-BUF
    MOVE CTRL-GEN-NUM TO WS-GEN-STR

    MOVE SPACES TO WS-MANIF-PATH
    STRING "master/manifest.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MANIF-PATH
    MOVE 0 TO WS-EOF WS-LINES WS-VER2-SEEN WS-RATES-SEEN WS-FEES-SEEN
              WS-STND-SEEN WS-SEAL-SEEN
    OPEN INPUT MANIF-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            MOVE SPACES TO FD-MANIF-REC
            READ MANIF-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    ADD 1 TO WS-LINES
                    EVALUATE TRUE
                        WHEN FUNCTION TRIM(FD-MANIF-REC) = "MF-VER|2"
                            MOVE 1 TO WS-VER2-SEEN
                        WHEN FD-MANIF-REC(1:13) = "MF-SHA|RATES|"
                            MOVE 1 TO WS-RATES-SEEN
                        WHEN FD-MANIF-REC(1:12) = "MF-SHA|FEES|"
                            MOVE 1 TO WS-FEES-SEEN
                        WHEN FD-MANIF-REC(1:16) = "MF-SHA|STANDING|"
                            MOVE 1 TO WS-STND-SEEN
                        WHEN FD-MANIF-REC(1:8) = "MF-SEAL|"
                            MOVE 1 TO WS-SEAL-SEEN
                    END-EVALUATE
            END-READ
        END-PERFORM
        CLOSE MANIF-FILE
    END-IF

    MOVE SPACES TO WS-SCH-PATH
    STRING "master/rates.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-SCH-PATH
    PERFORM COUNT-SCH-ROWS
    MOVE WS-EOF TO WS-RATE-ROWS

    MOVE SPACES TO WS-SCH-PATH
    STRING "master/fees.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-SCH-PATH
    PERFORM COUNT-SCH-ROWS
    MOVE WS-EOF TO WS-FSCH-ROWS

    MOVE SPACES TO WS-SCH-PATH
    STRING "master/standing.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-SCH-PATH
    PERFORM COUNT-SCH-ROWS
    MOVE WS-EOF TO WS-STND-ROWS

    CALL "SNAP-CHECK" USING WS-SNAP-DIR WS-SNAP-STATE WS-SNAP-REASON
                            WS-SNAP-SEAL WS-CTRL-BUF

    IF WS-LINES = 20 AND WS-VER2-SEEN = 1 AND WS-RATES-SEEN = 1
        AND WS-FEES-SEEN = 1 AND WS-STND-SEEN = 1 AND WS-SEAL-SEEN = 1
        AND WS-SNAP-STATE = "VERIFIED-MANIFEST"
        ADD 1 TO WS-PASS
    ELSE
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: MF-VER|2 structure or SNAP-CHECK failed (lines=" WS-LINES
                " v2=" WS-VER2-SEEN " state=" FUNCTION TRIM(WS-SNAP-STATE)
                " reason=" FUNCTION TRIM(WS-SNAP-REASON) ")"
    END-IF

    EVALUATE WS-MODE
        WHEN "BATCH"
            IF WS-RATE-ROWS > 0 AND WS-FSCH-ROWS > 0 AND WS-STND-ROWS > 0
                ADD 1 TO WS-PASS
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Expected non-empty schedule snapshots for nightly batch (r="
                        WS-RATE-ROWS " f=" WS-FSCH-ROWS " s=" WS-STND-ROWS ")"
            END-IF
        WHEN "CLOSE"
            IF WS-RATE-ROWS = 0 AND WS-FSCH-ROWS = 0 AND WS-STND-ROWS = 0
                ADD 1 TO WS-PASS
            ELSE
                ADD 1 TO WS-FAIL
                DISPLAY "FAIL: Expected empty schedule snapshots for period close (r="
                        WS-RATE-ROWS " f=" WS-FSCH-ROWS " s=" WS-STND-ROWS ")"
            END-IF
        WHEN OTHER
            ADD 1 TO WS-FAIL
            DISPLAY "FAIL: Unknown mode " FUNCTION TRIM(WS-MODE)
    END-EVALUATE

    DISPLAY "TEST-SEALED-SCHEDULES [" FUNCTION TRIM(WS-MODE) "] g" WS-GEN-STR
            " pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

COUNT-SCH-ROWS.
    MOVE 0 TO WS-EOF
    OPEN INPUT SCH-FILE
    IF WS-FSTAT NOT = "00"
        ADD 1 TO WS-FAIL
        DISPLAY "FAIL: Cannot open " FUNCTION TRIM(WS-SCH-PATH)
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-FSTAT NOT = "00"
        MOVE SPACES TO FD-SCH-REC
        READ SCH-FILE
            AT END EXIT PERFORM
            NOT AT END
                IF FD-SCH-REC NOT = SPACES ADD 1 TO WS-EOF END-IF
        END-READ
    END-PERFORM
    CLOSE SCH-FILE
    .
