>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. FILE-PROOF.
*> Syncs a finished output file to disk and proves it holds what was written
*> (Issue #19).
*>
*> GnuCOBOL buffers LINE SEQUENTIAL output. When the disk is full, the error for
*> the last buffer appears only inside CLOSE, and CLOSE still reports "00". The
*> file is then short, and a digest taken from it would seal the loss as valid.
*> So the writer counts what it writes, and the counts are checked against the
*> file itself before anything is committed.
*>
*>   LK-OP = "P" : sync, then compare with LK-RECS records and LK-BYTES bytes
*>                 (sum of record lengths without trailing spaces)
*>   LK-OP = "S" : sync only, for fixed length files whose every WRITE reports
*>                 its own status
*>   LK-ERR      : 0 ok, 1 the file is missing, short or different
*>
*> COMMIT syncs open files, but not a record that is still buffered. So this runs
*> after CLOSE. An empty OPEN EXTEND adds nothing, and gives COMMIT a handle on a
*> file that a SORT or an earlier CLOSE completed.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT PROOF-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  PROOF-FILE.
01  FD-PROOF-REC              PIC X(512).

WORKING-STORAGE SECTION.
01  WS-PATH                   PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-RECS                   PIC 9(9) COMP-5 VALUE 0.
01  WS-BYTES                  PIC 9(9) COMP-5 VALUE 0.

LINKAGE SECTION.
01  LK-OP                     PIC X(1).
01  LK-PATH                   PIC X(256).
01  LK-RECS                   PIC 9(9) COMP-5.
01  LK-BYTES                  PIC 9(9) COMP-5.
01  LK-ERR                    PIC 9.

PROCEDURE DIVISION USING LK-OP LK-PATH LK-RECS LK-BYTES LK-ERR.
MAIN-PARA.
    MOVE 1 TO LK-ERR
    MOVE LK-PATH TO WS-PATH
    *> EXTEND would create a missing file, so make sure it is there first
    OPEN INPUT PROOF-FILE
    IF WS-FSTAT NOT = "00" GOBACK END-IF
    CLOSE PROOF-FILE
    OPEN EXTEND PROOF-FILE
    IF WS-FSTAT NOT = "00" GOBACK END-IF
    COMMIT
    CLOSE PROOF-FILE
    IF LK-OP = "S"
        MOVE 0 TO LK-ERR
        GOBACK
    END-IF

    MOVE 0 TO WS-EOF WS-RECS WS-BYTES
    OPEN INPUT PROOF-FILE
    IF WS-FSTAT NOT = "00" GOBACK END-IF
    PERFORM UNTIL WS-EOF = 1
        READ PROOF-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-RECS
                ADD FUNCTION LENGTH(FUNCTION TRIM(FD-PROOF-REC TRAILING)) TO WS-BYTES
        END-READ
        IF WS-FSTAT(1:1) NOT = "0" AND WS-FSTAT NOT = "10"
            CLOSE PROOF-FILE
            GOBACK
        END-IF
    END-PERFORM
    CLOSE PROOF-FILE
    IF WS-RECS = LK-RECS AND WS-BYTES = LK-BYTES
        MOVE 0 TO LK-ERR
    END-IF
    GOBACK.

END PROGRAM FILE-PROOF.
