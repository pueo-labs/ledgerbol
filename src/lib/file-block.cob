>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. FILE-BLOCK.
*> Reads any file as 4096-byte blocks plus an exact-length final block, for the
*> SHA-256, SHA-512 and SHA3-512 file modes. One READ per byte costs one system
*> call per byte in GnuCOBOL; one READ per block costs one per 4096.
*>
*>   LK-OP = "O" : open LK-PATH and prime the look-ahead record
*>   LK-OP = "N" : next block in LK-BUF(1:LK-LEN); LK-LEN = 0 means end of file
*>   LK-ERR      : 0 ok, 1 cannot open, or the file changed while being read
*>
*> COBOL does not report how many bytes a short final fixed-length READ
*> delivered, so the length is proved, never assumed:
*>   1. The record area is filled with X"01" before every READ.
*>   2. If the final record ends in X"01", the file is read again over X"02".
*>      A byte that follows both fills was never delivered; no real byte can.
*>   3. If it ends in a space or X"00", which a runtime could also have used as
*>      padding, the bytes are counted one READ at a time.
*>   4. Any other final byte was delivered, so the record is full.
*>   5. A block before the last that ends in X"01" might not be full either, so
*>      the file must be long enough to have filled it.
*>
*> GnuCOBOL 3.2 keeps the shorter record size after a short READ, even across
*> CLOSE, OPEN and CANCEL, so the next file would be read in short pieces. One
*> full WRITE through the same file description restores it; the record goes to
*> /dev/null and nothing is stored.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT BLOCK-FILE ASSIGN TO WS-FILE-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT BYTE-FILE ASSIGN TO WS-FILE-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  BLOCK-FILE.
01  FD-BLOCK                  PIC X(4096).

FD  BYTE-FILE.
01  FD-BYTE                   PIC X(1).

WORKING-STORAGE SECTION.
01  WS-FILE-PATH              PIC X(512) VALUE SPACES.
01  WS-KEEP-PATH              PIC X(512) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-OPEN                   PIC 9 VALUE 0.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-HOLD                   PIC X(4096) VALUE SPACES.
01  WS-RECS                   USAGE BINARY-DOUBLE UNSIGNED VALUE 0.
01  WS-RECS-2                 USAGE BINARY-DOUBLE UNSIGNED VALUE 0.
01  WS-BYTES                  USAGE BINARY-DOUBLE UNSIGNED VALUE 0.
01  WS-LEN                    USAGE BINARY-LONG UNSIGNED VALUE 0.

LINKAGE SECTION.
01  LK-OP                     PIC X(1).
01  LK-PATH                   PIC X(512).
01  LK-BUF                    PIC X(4096).
01  LK-LEN                    USAGE BINARY-LONG UNSIGNED.
01  LK-ERR                    PIC 9.

PROCEDURE DIVISION USING LK-OP LK-PATH LK-BUF LK-LEN LK-ERR.
MAIN-PARA.
    MOVE 0 TO LK-ERR LK-LEN
    IF LK-OP = "O"
        PERFORM OPEN-BLOCKS
    ELSE
        PERFORM NEXT-BLOCK
    END-IF
    GOBACK.

OPEN-BLOCKS.
    IF WS-OPEN = 1
        CLOSE BLOCK-FILE
        MOVE 0 TO WS-OPEN
    END-IF
    MOVE 0 TO WS-EOF WS-RECS WS-BYTES
    MOVE LK-PATH TO WS-FILE-PATH
    PERFORM RESTORE-RECORD-SIZE
    IF LK-ERR NOT = 0
        EXIT PARAGRAPH
    END-IF
    OPEN INPUT BLOCK-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO LK-ERR
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-OPEN
    PERFORM READ-AHEAD
    .

RESTORE-RECORD-SIZE.
    MOVE WS-FILE-PATH TO WS-KEEP-PATH
    MOVE "/dev/null" TO WS-FILE-PATH
    OPEN OUTPUT BLOCK-FILE
    IF WS-FSTAT = "00"
        WRITE FD-BLOCK
        IF WS-FSTAT NOT = "00" MOVE 1 TO LK-ERR END-IF
        CLOSE BLOCK-FILE
    ELSE
        MOVE 1 TO LK-ERR
    END-IF
    MOVE WS-KEEP-PATH TO WS-FILE-PATH
    .

READ-AHEAD.
    MOVE ALL X"01" TO FD-BLOCK
    READ BLOCK-FILE
        AT END
            MOVE 1 TO WS-EOF
            CLOSE BLOCK-FILE
            MOVE 0 TO WS-OPEN
        NOT AT END
            ADD 1 TO WS-RECS
    END-READ
    IF WS-EOF = 0 AND WS-FSTAT(1:1) NOT = "0"
        MOVE 1 TO LK-ERR WS-EOF
        CLOSE BLOCK-FILE
        MOVE 0 TO WS-OPEN
    END-IF
    .

NEXT-BLOCK.
    IF WS-OPEN = 0
        EXIT PARAGRAPH
    END-IF
    MOVE FD-BLOCK TO WS-HOLD
    PERFORM READ-AHEAD
    IF LK-ERR NOT = 0
        EXIT PARAGRAPH
    END-IF
    MOVE 4096 TO WS-LEN
    IF WS-EOF = 1
        EVALUATE WS-HOLD(4096:1)
            WHEN X"01"
                PERFORM PROVE-LENGTH-BY-SECOND-FILL
            WHEN SPACE
            WHEN X"00"
                PERFORM PROVE-LENGTH-BY-COUNT
        END-EVALUATE
    ELSE
        IF WS-HOLD(4096:1) = X"01"
            *> WS-RECS already counts the look-ahead record after this one
            PERFORM COUNT-BYTES
            COMPUTE WS-RECS-2 = (WS-RECS - 1) * 4096
            IF WS-BYTES <= WS-RECS-2 MOVE 1 TO LK-ERR END-IF
        END-IF
    END-IF
    IF LK-ERR = 0
        MOVE WS-HOLD TO LK-BUF
        MOVE WS-LEN  TO LK-LEN
    END-IF
    .

PROVE-LENGTH-BY-SECOND-FILL.
    PERFORM RESTORE-RECORD-SIZE
    IF LK-ERR NOT = 0
        EXIT PARAGRAPH
    END-IF
    OPEN INPUT BLOCK-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO LK-ERR
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-RECS-2
    PERFORM WS-RECS TIMES
        MOVE ALL X"02" TO FD-BLOCK
        READ BLOCK-FILE
            AT END EXIT PERFORM
            NOT AT END ADD 1 TO WS-RECS-2
        END-READ
    END-PERFORM
    PERFORM UNTIL WS-LEN = 0
        IF WS-HOLD(WS-LEN:1) NOT = X"01" OR FD-BLOCK(WS-LEN:1) NOT = X"02"
            EXIT PERFORM
        END-IF
        SUBTRACT 1 FROM WS-LEN
    END-PERFORM
    IF WS-RECS-2 NOT = WS-RECS OR WS-LEN = 0
        MOVE 1 TO LK-ERR
    ELSE
        IF WS-HOLD(1:WS-LEN) NOT = FD-BLOCK(1:WS-LEN)
            MOVE 1 TO LK-ERR
        END-IF
    END-IF
    CLOSE BLOCK-FILE
    .

PROVE-LENGTH-BY-COUNT.
    PERFORM COUNT-BYTES
    IF LK-ERR NOT = 0
        EXIT PARAGRAPH
    END-IF
    COMPUTE WS-RECS-2 = (WS-RECS - 1) * 4096
    IF WS-BYTES <= WS-RECS-2 OR WS-BYTES > WS-RECS-2 + 4096
        MOVE 1 TO LK-ERR
    ELSE
        COMPUTE WS-LEN = WS-BYTES - WS-RECS-2
    END-IF
    .

COUNT-BYTES.
    IF WS-BYTES > 0
        EXIT PARAGRAPH
    END-IF
    OPEN INPUT BYTE-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO LK-ERR
        EXIT PARAGRAPH
    END-IF
    PERFORM UNTIL WS-FSTAT(1:1) NOT = "0"
        READ BYTE-FILE
            AT END CONTINUE
            NOT AT END ADD 1 TO WS-BYTES
        END-READ
    END-PERFORM
    CLOSE BYTE-FILE
    .
