>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. WRITER-MUTEX.
*> Only one program at a time may write to a ledger. The lock on master/writer.lock
*> belongs to the process: it is taken in one step, stays until the program ends, and
*> the system drops it when the program is killed. master/batch.lock is something
*> else, a note that says a close was interrupted.
*>
*>   LK-OP     : T take the lock, R release it at the end of the program
*>   LK-RESULT : 0 the lock is held, 1 another program holds it, 2 it cannot be made
ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT MUTEX-FILE ASSIGN TO "master/writer.lock"
        ORGANIZATION IS LINE SEQUENTIAL
        LOCK MODE IS EXCLUSIVE
        FILE STATUS IS WS-FSTAT.
DATA DIVISION.
FILE SECTION.
FD  MUTEX-FILE.
01  MUTEX-REC                 PIC X(1).
WORKING-STORAGE SECTION.
01  WS-FSTAT                  PIC XX VALUE SPACES.
LINKAGE SECTION.
01  LK-OP                     PIC X(1).
01  LK-RESULT                 PIC 9.

PROCEDURE DIVISION USING LK-OP LK-RESULT.
MAIN-PARA.
    MOVE 0 TO LK-RESULT
    IF LK-OP = "R"
        CLOSE MUTEX-FILE
        GOBACK
    END-IF
    OPEN OUTPUT MUTEX-FILE
    EVALUATE WS-FSTAT
        WHEN "00"  MOVE 0 TO LK-RESULT
        WHEN "61"  MOVE 1 TO LK-RESULT
        WHEN OTHER MOVE 2 TO LK-RESULT
    END-EVALUATE
    GOBACK.
