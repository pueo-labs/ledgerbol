>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-PHOSPHOR.
*> Pure-COBOL verifier for the phosphor-proof terminal transcript.
*> Reads raw PTY output byte-by-byte and checks for green (32), amber/yellow
*> (33) and black background (40) ANSI SGR sequences, plus screen text.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT TRANSCRIPT-FILE ASSIGN TO WS-TR-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-TR-STATUS.

DATA DIVISION.
FILE SECTION.
FD  TRANSCRIPT-FILE.
01  TR-BYTE                   PIC X(1).

WORKING-STORAGE SECTION.
01  WS-TR-PATH                PIC X(256) VALUE SPACES.
01  WS-TR-STATUS              PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-BUF                    PIC X(32768) VALUE SPACES.
01  WS-LEN                    PIC 9(6) COMP-5 VALUE 0.

01  WS-ESC                    PIC X VALUE X"1B".
01  WS-IN-CSI                 PIC 9 VALUE 0.
01  WS-CSI-SEQ                PIC X(64) VALUE SPACES.
01  WS-CSI-LEN                PIC 9(3) COMP-5 VALUE 0.
01  WS-I                      PIC 9(6) COMP-5 VALUE 0.
01  WS-CH                     PIC X VALUE SPACE.

01  WS-FOUND-GREEN            PIC 9 VALUE 0.
01  WS-FOUND-AMBER            PIC 9 VALUE 0.
01  WS-FOUND-BLACK-BG         PIC 9 VALUE 0.
01  WS-FOUND-TEXT             PIC 9 VALUE 0.
01  WS-MATCH-CNT              PIC 9(4) COMP-5 VALUE 0.
01  WS-FAILS                  PIC 9(4) VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-TR-PATH FROM COMMAND-LINE
    IF WS-TR-PATH = SPACES
        MOVE ".agents/phosphor-transcript.bin" TO WS-TR-PATH
    END-IF

    OPEN INPUT TRANSCRIPT-FILE
    IF WS-TR-STATUS NOT = "00"
        DISPLAY "FAIL: Cannot open transcript " FUNCTION TRIM(WS-TR-PATH)
                " (status=" WS-TR-STATUS ")"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF

    MOVE 0 TO WS-EOF
    MOVE 0 TO WS-LEN
    PERFORM UNTIL WS-EOF = 1
        READ TRANSCRIPT-FILE
            AT END
                MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-LEN < 32768
                    ADD 1 TO WS-LEN
                    MOVE TR-BYTE TO WS-BUF(WS-LEN:1)
                END-IF
        END-READ
    END-PERFORM
    CLOSE TRANSCRIPT-FILE

    *> Parse CSI SGR sequences: ESC [ <params> m
    MOVE 0 TO WS-IN-CSI
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-LEN
        MOVE WS-BUF(WS-I:1) TO WS-CH
        IF WS-IN-CSI = 0
            IF WS-CH = WS-ESC
                IF WS-I < WS-LEN AND WS-BUF(WS-I + 1:1) = "["
                    MOVE 1 TO WS-IN-CSI
                    MOVE SPACES TO WS-CSI-SEQ
                    MOVE 0 TO WS-CSI-LEN
                    ADD 1 TO WS-I
                END-IF
            END-IF
        ELSE
            EVALUATE TRUE
                WHEN WS-CH = "m"
                    PERFORM INSPECT-SGR-SEQ
                    MOVE 0 TO WS-IN-CSI
                WHEN (WS-CH >= "0" AND WS-CH <= "9") OR WS-CH = ";"
                    IF WS-CSI-LEN < 64
                        ADD 1 TO WS-CSI-LEN
                        MOVE WS-CH TO WS-CSI-SEQ(WS-CSI-LEN:1)
                    END-IF
                WHEN OTHER
                    MOVE 0 TO WS-IN-CSI
            END-EVALUATE
        END-IF
    END-PERFORM

    IF WS-LEN > 0
        MOVE 0 TO WS-MATCH-CNT
        INSPECT WS-BUF(1:WS-LEN) TALLYING WS-MATCH-CNT
            FOR ALL "PHOSPHOR GREEN PROOF"
        IF WS-MATCH-CNT > 0
            MOVE 1 TO WS-FOUND-TEXT
        END-IF
    END-IF

    IF WS-FOUND-TEXT = 1
        DISPLAY "PASS: phosphor proof text rendered"
    ELSE
        DISPLAY "FAIL: phosphor proof text missing from transcript"
        ADD 1 TO WS-FAILS
    END-IF

    IF WS-FOUND-GREEN = 1
        DISPLAY "PASS: green SGR (32) emitted by SCREEN SECTION"
    ELSE
        DISPLAY "FAIL: green SGR (32) not found in transcript"
        ADD 1 TO WS-FAILS
    END-IF

    IF WS-FOUND-AMBER = 1
        DISPLAY "PASS: amber/yellow SGR (33) emitted by SCREEN SECTION"
    ELSE
        DISPLAY "FAIL: amber/yellow SGR (33) not found in transcript"
        ADD 1 TO WS-FAILS
    END-IF

    IF WS-FOUND-BLACK-BG = 1
        DISPLAY "PASS: black background SGR (40) emitted by SCREEN SECTION"
    ELSE
        DISPLAY "FAIL: black background SGR (40) not found in transcript"
        ADD 1 TO WS-FAILS
    END-IF

    IF WS-FAILS > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

INSPECT-SGR-SEQ.
    IF WS-CSI-LEN = 0
        EXIT PARAGRAPH
    END-IF
    *> Wrap with semicolons so exact token matching (;32;, ;33;, ;40;) never
    *> confuses 32 with 132.
    MOVE 0 TO WS-MATCH-CNT
    INSPECT FUNCTION CONCATENATE(";", WS-CSI-SEQ(1:WS-CSI-LEN), ";")
        TALLYING WS-MATCH-CNT FOR ALL ";32;"
    IF WS-MATCH-CNT > 0
        MOVE 1 TO WS-FOUND-GREEN
    END-IF

    MOVE 0 TO WS-MATCH-CNT
    INSPECT FUNCTION CONCATENATE(";", WS-CSI-SEQ(1:WS-CSI-LEN), ";")
        TALLYING WS-MATCH-CNT FOR ALL ";33;"
    IF WS-MATCH-CNT > 0
        MOVE 1 TO WS-FOUND-AMBER
    END-IF

    MOVE 0 TO WS-MATCH-CNT
    INSPECT FUNCTION CONCATENATE(";", WS-CSI-SEQ(1:WS-CSI-LEN), ";")
        TALLYING WS-MATCH-CNT FOR ALL ";40;"
    IF WS-MATCH-CNT > 0
        MOVE 1 TO WS-FOUND-BLACK-BG
    END-IF
    .
