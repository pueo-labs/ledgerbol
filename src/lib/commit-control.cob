>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. COMMIT-CONTROL.
*> The one place that moves master/control.dat to a new generation (Issue #19).
*>
*> COBOL has no atomic file replace: OPEN OUTPUT empties control.dat before the
*> new record is written, so a close killed between the two would leave a ledger
*> with no commit record. The new record is therefore written, closed and read
*> back in master/control.next first. If control.dat is then found empty,
*> ledgerbol-recover finishes the commit from that copy.
*>
*>   LK-OP = "C" : write control.next, then control.dat, reading both back
*>   LK-OP = "F" : write control.dat only. Recovery uses this, because the
*>                 control.next it works from is the one good copy left
*>   LK-OP = "Q" : LK-ERR = 3 when control.next holds a record, which means a
*>                 commit was never finished, even if someone removed the lock
*>   LK-OP = "E" : remove control.next (start of a close, and end of one)
*>   LK-ERR      : 0 ok
*>                 1 failed before control.dat was touched, old generation stands
*>                 2 failed while writing control.dat, recovery is needed
*>
*> Each file is on disk before the next step begins. COMMIT does not flush a
*> record still in the LINE SEQUENTIAL buffer: only CLOSE writes that. So each
*> file is closed, opened again with EXTEND, and synced then.
*>
*> control.next exists only while a commit is being finished. Its presence with
*> the same record as control.dat means the steps after the commit may be undone.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT NEXT-FILE ASSIGN TO "master/control.next"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  NEXT-FILE.
01  FD-NEXT-REC               PIC X(160).
FD  CTRL-FILE.
01  FD-CTRL-REC               PIC X(160).

WORKING-STORAGE SECTION.
01  WS-FSTAT                  PIC XX VALUE SPACES.

LINKAGE SECTION.
01  LK-OP                     PIC X(1).
01  LK-REC                    PIC X(160).
01  LK-ERR                    PIC 9.

PROCEDURE DIVISION USING LK-OP LK-REC LK-ERR.
MAIN-PARA.
    MOVE 0 TO LK-ERR
    EVALUATE LK-OP
        WHEN "C"
            PERFORM WRITE-NEXT
            IF LK-ERR = 0 PERFORM WRITE-CONTROL END-IF
        WHEN "F"
            PERFORM WRITE-CONTROL
        WHEN "Q"
            PERFORM QUERY-NEXT
        WHEN "E"
            PERFORM REMOVE-NEXT
        WHEN OTHER
            MOVE 1 TO LK-ERR
    END-EVALUATE
    GOBACK.

WRITE-NEXT.
    MOVE 1 TO LK-ERR
    OPEN OUTPUT NEXT-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    MOVE LK-REC TO FD-NEXT-REC
    WRITE FD-NEXT-REC
    IF WS-FSTAT NOT = "00"
        CLOSE NEXT-FILE
        EXIT PARAGRAPH
    END-IF
    CLOSE NEXT-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    OPEN EXTEND NEXT-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    COMMIT
    CLOSE NEXT-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    *> A full disk can surface only when buffers are flushed, so read it back
    OPEN INPUT NEXT-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    MOVE SPACES TO FD-NEXT-REC
    READ NEXT-FILE
        AT END CONTINUE
    END-READ
    IF WS-FSTAT = "00" AND FD-NEXT-REC = LK-REC
        MOVE 0 TO LK-ERR
    END-IF
    CLOSE NEXT-FILE
    .

WRITE-CONTROL.
    MOVE 2 TO LK-ERR
    OPEN OUTPUT CTRL-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    MOVE LK-REC TO FD-CTRL-REC
    WRITE FD-CTRL-REC
    IF WS-FSTAT NOT = "00"
        CLOSE CTRL-FILE
        EXIT PARAGRAPH
    END-IF
    CLOSE CTRL-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    OPEN EXTEND CTRL-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    COMMIT
    CLOSE CTRL-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    MOVE SPACES TO FD-CTRL-REC
    READ CTRL-FILE
        AT END CONTINUE
    END-READ
    IF WS-FSTAT = "00" AND FD-CTRL-REC = LK-REC
        MOVE 0 TO LK-ERR
    END-IF
    CLOSE CTRL-FILE
    .

QUERY-NEXT.
    OPEN INPUT NEXT-FILE
    IF WS-FSTAT = "35" EXIT PARAGRAPH END-IF
    MOVE 3 TO LK-ERR
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    READ NEXT-FILE
        AT END MOVE 0 TO LK-ERR
    END-READ
    CLOSE NEXT-FILE
    .

REMOVE-NEXT.
    DELETE FILE NEXT-FILE
    *> "35" and "05" mean there was nothing to remove
    IF WS-FSTAT NOT = "00" AND WS-FSTAT NOT = "05" AND WS-FSTAT NOT = "35"
        MOVE 1 TO LK-ERR
    END-IF
    .

END PROGRAM COMMIT-CONTROL.
