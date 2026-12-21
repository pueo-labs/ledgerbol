>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-RECOVER.
*> Recovers a ledger after a close was interrupted (Issue #19).
*>
*> A close that is killed leaves master/batch.lock LOCKED, and every later close
*> refuses to run. This program works out which generation stands, finishes the
*> commit when control.dat was emptied but not yet rewritten, and releases the
*> lock. The result is always the old generation or the complete new one.
*>
*>   control.dat good, control.next not equal to it : old generation stands
*>   control.dat good, control.next equal to it     : new generation stands,
*>                                                    finish the key registry
*>   control.dat empty or cut short, control.next complete : finish the commit
*>   anything else : refuse, change nothing further, keep the lock
*>
*> The generation that stands must pass the full SNAP-CHECK before the lock is
*> released. COBOL cannot see whether another process is still running, so the
*> operator states that with --writer-stopped. Without it nothing is written.
*>
*> Exit: 0 recovered or nothing to do, 1 evidence failure, 2 usage,
*>       3 lock held and --writer-stopped not given, 4 I/O failure.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT LOCK-FILE ASSIGN TO "master/batch.lock"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT CTRL-FILE ASSIGN TO WS-CTRL-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO WS-SUM-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT KEYS-FILE ASSIGN TO WS-KEYS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  LOCK-FILE.
01  FD-LOCK-REC               PIC X(128).
FD  CTRL-FILE.
01  FD-CTRL-REC               PIC X(160).
FD  SUM-FILE.
COPY "summary-rec.cpy".
FD  KEYS-FILE.
01  FD-KEYS-REC               PIC X(128).

WORKING-STORAGE SECTION.
COPY "ctrl-rec.cpy".
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-CTRL-PATH              PIC X(64) VALUE SPACES.
01  WS-KEYS-PATH              PIC X(64) VALUE SPACES.
01  WS-SUM-PATH               PIC X(64) VALUE SPACES.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG                    PIC X(64) VALUE SPACES.
01  WS-APPLY                  PIC 9 VALUE 0.
01  WS-LOCK-KEEP              PIC X(128) VALUE SPACES.
01  WS-FROM-BATCH             PIC 9 VALUE 0.
01  WS-UNFINISHED             PIC 9 VALUE 0.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-LEN                    PIC 9(4) COMP-5 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-ERR                    PIC 9 VALUE 0.
01  WS-OP                     PIC X(1) VALUE SPACES.

*> One control record as found on disk: G good, S short or empty, B bad, M missing
01  WS-RD-REC                 PIC X(160) VALUE SPACES.
01  WS-RD-STATE               PIC X(1) VALUE SPACES.
01  WS-CUR-REC                PIC X(160) VALUE SPACES.
01  WS-CUR-STATE              PIC X(1) VALUE SPACES.
01  WS-NXT-REC                PIC X(160) VALUE SPACES.
01  WS-NXT-STATE              PIC X(1) VALUE SPACES.

01  WS-OUTCOME                PIC X(12) VALUE SPACES.
01  WS-GEN-X                  PIC X(4) VALUE SPACES.
01  WS-DATE-X                 PIC X(8) VALUE SPACES.

01  WS-CHK-DIR                PIC X(192) VALUE ".".
01  WS-CHK-STATE              PIC X(24) VALUE SPACES.
01  WS-CHK-REASON             PIC X(32) VALUE SPACES.
01  WS-CHK-SEAL               PIC X(64) VALUE SPACES.

01  WS-SNAP-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-SNAP-KEYS.
    05 WS-SNAP-KEY            PIC X(80) OCCURS 64 TIMES.
01  WS-LIVE-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-LIVE-SAME              PIC 9 VALUE 1.

PROCEDURE DIVISION.
MAIN-PARA.
    PERFORM PARSE-ARGUMENTS
    PERFORM READ-LOCK
    PERFORM READ-BOTH-CONTROLS
    PERFORM DECIDE-OUTCOME

    IF WS-APPLY = 0
        DISPLAY "RECOVER: nothing was changed. Make sure no close is running, then use --writer-stopped"
            UPON SYSERR
        MOVE 3 TO RETURN-CODE
        STOP RUN
    END-IF

    IF WS-OUTCOME = "ROLL-FORWARD"
        PERFORM FINISH-COMMIT
    END-IF
    PERFORM CHECK-STANDING-GENERATION
    IF WS-OUTCOME NOT = "OLD-STANDS"
        PERFORM FIND-WRITER
        IF WS-FROM-BATCH = 1 PERFORM FINISH-KEY-REGISTRY END-IF
    END-IF
    PERFORM RELEASE-LOCK

    DISPLAY "RECOVER OK: g" WS-GEN-X " stands (" FUNCTION TRIM(WS-OUTCOME)
            "), writer lock released"
    IF WS-OUTCOME = "OLD-STANDS"
        DISPLAY "  The interrupted close did not commit. Run it again."
    ELSE
        DISPLAY "  The interrupted close committed. Do not run it again."
        DISPLAY "  Its advice files, statements or metrics may be missing. They are not ledger evidence."
    END-IF
    MOVE 0 TO RETURN-CODE
    STOP RUN.

PARSE-ARGUMENTS.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC > 0
        ACCEPT WS-ARG FROM ARGUMENT-VALUE
    END-IF
    IF WS-ARGC = 1 AND WS-ARG = "--writer-stopped"
        MOVE 1 TO WS-APPLY
    ELSE
        IF WS-ARGC > 0
            DISPLAY "Usage: ledgerbol-recover [--writer-stopped]" UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
    END-IF
    .

READ-LOCK.
    MOVE SPACES TO FD-LOCK-REC
    OPEN INPUT LOCK-FILE
    IF WS-FSTAT = "00"
        READ LOCK-FILE
            AT END MOVE SPACES TO FD-LOCK-REC
        END-READ
        MOVE FD-LOCK-REC TO WS-LOCK-KEEP
        CLOSE LOCK-FILE
    ELSE
        IF WS-FSTAT NOT = "35"
            DISPLAY "RECOVER FATAL: cannot read master/batch.lock (status=" WS-FSTAT ")"
                UPON SYSERR
            MOVE 4 TO RETURN-CODE
            STOP RUN
        END-IF
    END-IF
    MOVE "Q" TO WS-OP
    CALL "COMMIT-CONTROL" USING WS-OP WS-NXT-REC WS-UNFINISHED
    IF WS-LOCK-KEEP(1:7) NOT = "LOCKED|" AND WS-UNFINISHED = 0
        DISPLAY "RECOVER: nothing to do, no close holds the writer lock"
        MOVE 0 TO RETURN-CODE
        STOP RUN
    END-IF
    IF WS-LOCK-KEEP(1:7) = "LOCKED|"
        DISPLAY "RECOVER: lock held: " FUNCTION TRIM(WS-LOCK-KEEP)
    ELSE
        DISPLAY "RECOVER: the lock is gone but a commit was never finished"
    END-IF
    .

READ-BOTH-CONTROLS.
    MOVE "master/control.dat" TO WS-CTRL-PATH
    PERFORM READ-ONE-CONTROL
    MOVE WS-RD-REC   TO WS-CUR-REC
    MOVE WS-RD-STATE TO WS-CUR-STATE
    MOVE "master/control.next" TO WS-CTRL-PATH
    PERFORM READ-ONE-CONTROL
    MOVE WS-RD-REC   TO WS-NXT-REC
    MOVE WS-RD-STATE TO WS-NXT-STATE
    .

READ-ONE-CONTROL.
    MOVE SPACES TO WS-RD-REC
    MOVE "M" TO WS-RD-STATE
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        IF WS-FSTAT NOT = "35" MOVE "B" TO WS-RD-STATE END-IF
        EXIT PARAGRAPH
    END-IF
    MOVE "S" TO WS-RD-STATE
    MOVE SPACES TO FD-CTRL-REC
    READ CTRL-FILE
        AT END CONTINUE
        NOT AT END
            MOVE FD-CTRL-REC TO WS-RD-REC CTRL-REC
            IF CTRL-GEN-NUM IS NUMERIC AND CTRL-BUS-DATE IS NUMERIC
                AND CTRL-ACCT-COUNT IS NUMERIC AND CTRL-HOLD-COUNT IS NUMERIC
                AND CTRL-PEND-COUNT IS NUMERIC AND CTRL-STATUS = "OK"
                AND WS-FSTAT = "00"
                MOVE "G" TO WS-RD-STATE
            END-IF
    END-READ
    IF WS-FSTAT NOT = "00" AND WS-FSTAT NOT = "10"
        MOVE "B" TO WS-RD-STATE
    END-IF
    IF WS-RD-STATE = "G"
        READ CTRL-FILE
            AT END CONTINUE
            NOT AT END MOVE "B" TO WS-RD-STATE
        END-READ
    END-IF
    CLOSE CTRL-FILE
    .

DECIDE-OUTCOME.
    IF WS-CUR-STATE = "G"
        MOVE WS-CUR-REC TO CTRL-REC
        IF WS-NXT-STATE = "G" AND WS-NXT-REC = WS-CUR-REC
            MOVE "NEW-STANDS" TO WS-OUTCOME
        ELSE
            MOVE "OLD-STANDS" TO WS-OUTCOME
        END-IF
    ELSE
        *> Only an empty file or the leading part of the new record can come from
        *> an interrupted commit. Any other content is damage, not a crash.
        IF WS-CUR-STATE = "S" AND WS-NXT-STATE = "G"
            MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-CUR-REC TRAILING)) TO WS-LEN
            IF WS-CUR-REC = SPACES OR WS-CUR-REC(1:WS-LEN) = WS-NXT-REC(1:WS-LEN)
                MOVE "ROLL-FORWARD" TO WS-OUTCOME
                MOVE WS-NXT-REC TO CTRL-REC
            END-IF
        END-IF
    END-IF
    IF WS-OUTCOME = SPACES
        DISPLAY "RECOVER REFUSED: master/control.dat is missing or damaged and cannot be completed from master/control.next"
            UPON SYSERR
        DISPLAY "  Nothing was changed. Restore the ledger from a copy." UPON SYSERR
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE CTRL-GEN-NUM  TO WS-GEN-X
    MOVE CTRL-BUS-DATE TO WS-DATE-X
    DISPLAY "RECOVER: finding " FUNCTION TRIM(WS-OUTCOME) " for g" WS-GEN-X
    .

FINISH-COMMIT.
    MOVE "F" TO WS-OP
    CALL "COMMIT-CONTROL" USING WS-OP WS-NXT-REC WS-ERR
    IF WS-ERR NOT = 0
        DISPLAY "RECOVER FATAL: could not write master/control.dat; free some space and run this again"
            UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    .

CHECK-STANDING-GENERATION.
    CALL "SNAP-CHECK" USING WS-CHK-DIR WS-CHK-STATE WS-CHK-REASON
                            WS-CHK-SEAL CTRL-REC
    IF WS-CHK-STATE = "VERIFIED-MANIFEST" EXIT PARAGRAPH END-IF
    *> The opening generation never has a manifest. The next close checks its
    *> master digest before it posts anything.
    IF WS-CHK-STATE = "UNVERIFIED-NO-MANIFEST" AND WS-GEN-X = "0000"
        EXIT PARAGRAPH
    END-IF
    DISPLAY "RECOVER REFUSED: g" WS-GEN-X " is " FUNCTION TRIM(WS-CHK-STATE)
            " (" FUNCTION TRIM(WS-CHK-REASON) "); the writer lock stays held"
        UPON SYSERR
    MOVE 1 TO RETURN-CODE
    STOP RUN
    .

FIND-WRITER.
    *> Only a nightly close updates the key registry. It counts an inbox for
    *> every agent, found or missing. A period close reads none.
    MOVE SPACES TO WS-SUM-PATH
    STRING "master/summary.g" WS-GEN-X DELIMITED BY SIZE INTO WS-SUM-PATH
    OPEN INPUT SUM-FILE
    IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    READ SUM-FILE
        AT END PERFORM KEY-REGISTRY-FAIL
    END-READ
    IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    IF SUM-FILES-FOUND NOT = 0 OR SUM-FILES-MISSING NOT = 0
        MOVE 1 TO WS-FROM-BATCH
    END-IF
    CLOSE SUM-FILE
    .

FINISH-KEY-REGISTRY.
    *> A key rotated by the committed close must not fall back to the old key.
    MOVE SPACES TO WS-KEYS-PATH WS-SNAP-KEYS
    MOVE 0 TO WS-SNAP-CNT WS-EOF
    STRING "master/pq-keys.g" WS-GEN-X DELIMITED BY SIZE INTO WS-KEYS-PATH
    OPEN INPUT KEYS-FILE
    IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    PERFORM UNTIL WS-EOF = 1
        READ KEYS-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-FSTAT NOT = "00" OR WS-SNAP-CNT = 64
                    PERFORM KEY-REGISTRY-FAIL
                END-IF
                ADD 1 TO WS-SNAP-CNT
                MOVE FD-KEYS-REC(1:80) TO WS-SNAP-KEY(WS-SNAP-CNT)
        END-READ
        IF WS-FSTAT NOT = "00" AND WS-FSTAT NOT = "10"
            PERFORM KEY-REGISTRY-FAIL
        END-IF
    END-PERFORM
    CLOSE KEYS-FILE

    PERFORM COMPARE-LIVE-KEYS
    IF WS-LIVE-SAME = 1 EXIT PARAGRAPH END-IF
    OPEN OUTPUT KEYS-FILE
    IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-SNAP-CNT
        MOVE SPACES TO FD-KEYS-REC
        MOVE WS-SNAP-KEY(WS-I) TO FD-KEYS-REC(1:80)
        WRITE FD-KEYS-REC
        IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    END-PERFORM
    COMMIT
    CLOSE KEYS-FILE
    PERFORM COMPARE-LIVE-KEYS
    IF WS-LIVE-SAME = 0 PERFORM KEY-REGISTRY-FAIL END-IF
    DISPLAY "RECOVER: schedules/pq-keys.dat restored from master/pq-keys.g" WS-GEN-X
    .

COMPARE-LIVE-KEYS.
    *> Comments and blank lines in the live registry are not differences
    MOVE "schedules/pq-keys.dat" TO WS-KEYS-PATH
    MOVE 0 TO WS-LIVE-CNT WS-EOF
    MOVE 1 TO WS-LIVE-SAME
    OPEN INPUT KEYS-FILE
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-EOF = 1
            READ KEYS-FILE
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF FD-KEYS-REC(1:1) NOT = "#" AND FD-KEYS-REC NOT = SPACES
                        ADD 1 TO WS-LIVE-CNT
                        IF WS-LIVE-CNT > WS-SNAP-CNT
                            MOVE 0 TO WS-LIVE-SAME
                            MOVE 1 TO WS-EOF
                        ELSE
                            IF FD-KEYS-REC(1:80) NOT = WS-SNAP-KEY(WS-LIVE-CNT)
                                MOVE 0 TO WS-LIVE-SAME
                            END-IF
                        END-IF
                    END-IF
            END-READ
            IF WS-FSTAT(1:1) NOT = "0" AND WS-FSTAT NOT = "10"
                MOVE 0 TO WS-LIVE-SAME
                MOVE 1 TO WS-EOF
            END-IF
        END-PERFORM
        CLOSE KEYS-FILE
    END-IF
    IF WS-LIVE-CNT NOT = WS-SNAP-CNT MOVE 0 TO WS-LIVE-SAME END-IF
    .

KEY-REGISTRY-FAIL.
    DISPLAY "RECOVER FATAL: could not restore schedules/pq-keys.dat (status=" WS-FSTAT
            "); the writer lock stays held" UPON SYSERR
    MOVE 4 TO RETURN-CODE
    STOP RUN
    .

RELEASE-LOCK.
    MOVE "E" TO WS-OP
    CALL "COMMIT-CONTROL" USING WS-OP WS-NXT-REC WS-ERR
    OPEN OUTPUT LOCK-FILE
    IF WS-ERR NOT = 0 OR WS-FSTAT NOT = "00"
        DISPLAY "RECOVER FATAL: could not release master/batch.lock" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE SPACES TO FD-LOCK-REC
    STRING "FREE|GEN=" WS-GEN-X "|DATE=" WS-DATE-X "|STATUS=RECOVERED-"
           FUNCTION TRIM(WS-OUTCOME)
        DELIMITED BY SIZE INTO FD-LOCK-REC
    END-STRING
    WRITE FD-LOCK-REC
    CLOSE LOCK-FILE
    .

END PROGRAM LEDGERBOL-RECOVER.
