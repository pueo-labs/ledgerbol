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
*> The lock names the generation its close started from (OPEN=nnnn):
*>   control.dat good, generation = OPEN     : old generation stands
*>   control.dat good, generation = OPEN + 1 : new generation stands,
*>                                             finish the key registry
*>   a lock from an older release has no OPEN, so say only what is certain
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
01  WS-GEN-N                  PIC 9(4) VALUE 0.
01  WS-G                      PIC 9(4) VALUE 0.
01  WS-OLD-LEDGER             PIC 9 VALUE 1.
01  WS-KEEP-LIVE              PIC 9 VALUE 0.
01  WS-SHA-MODE               PIC X(1) VALUE "F".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-OUT                PIC X(64) VALUE SPACES.
01  WS-DATE-X                 PIC X(8) VALUE SPACES.

01  WS-CHK-DIR                PIC X(192) VALUE ".".
01  WS-CHK-STATE              PIC X(24) VALUE SPACES.
01  WS-CHK-REASON             PIC X(32) VALUE SPACES.
01  WS-CHK-SEAL               PIC X(64) VALUE SPACES.

01  WS-MUTEX                  PIC 9 VALUE 0.
01  WS-MUTEX-OP               PIC X(1) VALUE "T".
01  WS-END-RC                 PIC S9(4) COMP-5 VALUE 0.
01  WS-SNAP-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-SNAP-KEYS.
    05 WS-SNAP-KEY            PIC X(80) OCCURS 64 TIMES.
01  WS-LIVE-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-LIVE-SAME              PIC 9 VALUE 1.

PROCEDURE DIVISION.
MAIN-PARA.
    PERFORM PARSE-ARGUMENTS
    IF WS-APPLY = 1
        CALL "WRITER-MUTEX" USING WS-MUTEX-OP WS-MUTEX
        IF WS-MUTEX = 1
            DISPLAY "RECOVER REFUSED: another program is writing to this ledger" UPON SYSERR
            MOVE 3 TO RETURN-CODE
            PERFORM END-RUN
        END-IF
        IF WS-MUTEX = 2
            DISPLAY "RECOVER FATAL: Cannot create master/writer.lock" UPON SYSERR
            MOVE 4 TO RETURN-CODE
            PERFORM END-RUN
        END-IF
    END-IF
    PERFORM READ-LOCK
    PERFORM READ-BOTH-CONTROLS
    PERFORM DECIDE-OUTCOME

    IF WS-APPLY = 0
        DISPLAY "RECOVER: nothing was changed. Make sure no close is running, then use --writer-stopped"
            UPON SYSERR
        MOVE 3 TO RETURN-CODE
        PERFORM END-RUN
    END-IF

    IF WS-OUTCOME = "ROLL-FORWARD"
        PERFORM FINISH-COMMIT
    END-IF
    PERFORM CHECK-STANDING-GENERATION
    IF WS-OUTCOME = "NOT-KNOWN"
        *> When the newest generation was written by the other kind of close, or
        *> by ledgerbol-init, the interrupted one cannot have written it
        IF CTRL-GEN-NUM = 0
            MOVE "OLD-STANDS" TO WS-OUTCOME
        ELSE
            PERFORM FIND-WRITER
            MOVE 0 TO WS-I
            INSPECT WS-LOCK-KEEP TALLYING WS-I FOR ALL "LEDGERBOL-CLOSE"
            IF (WS-I > 0 AND WS-FROM-BATCH = 1) OR (WS-I = 0 AND WS-FROM-BATCH = 0)
                MOVE "OLD-STANDS" TO WS-OUTCOME
            END-IF
        END-IF
    END-IF
    *> Without control.next the registry was already finished, or never due.
    *> Only a lock from before Wave 26 leaves that open.
    IF (WS-OUTCOME NOT = "OLD-STANDS" AND WS-UNFINISHED NOT = 0)
        OR WS-OUTCOME = "NOT-KNOWN"
        PERFORM FIND-WRITER
        IF WS-FROM-BATCH = 1 PERFORM FINISH-KEY-REGISTRY END-IF
    END-IF
    PERFORM RELEASE-LOCK

    DISPLAY "RECOVER OK: g" WS-GEN-X " stands (" FUNCTION TRIM(WS-OUTCOME)
            "), writer lock released"
    EVALUATE WS-OUTCOME
        WHEN "OLD-STANDS"
            DISPLAY "  The interrupted close did not commit. Run it again."
        WHEN "NOT-KNOWN"
            DISPLAY "  This lock is from an older release and does not say which close it was."
            DISPLAY "  The ledger stands at business date " WS-DATE-X
                    ". Do not run that date again."
        WHEN OTHER
            DISPLAY "  The interrupted close committed. Do not run it again."
            DISPLAY "  Its advice files, statements or metrics may be missing. They are not ledger evidence."
    END-EVALUATE
    MOVE 0 TO RETURN-CODE
    PERFORM END-RUN.

*> RETURN-CODE would be lost in the CALL
END-RUN.
    MOVE RETURN-CODE TO WS-END-RC
    MOVE "R" TO WS-MUTEX-OP
    CALL "WRITER-MUTEX" USING WS-MUTEX-OP WS-MUTEX
    MOVE WS-END-RC TO RETURN-CODE
    STOP RUN
    .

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
            PERFORM END-RUN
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
            PERFORM END-RUN
        END-IF
    END-IF
    MOVE "Q" TO WS-OP
    CALL "COMMIT-CONTROL" USING WS-OP WS-NXT-REC WS-UNFINISHED
    IF WS-LOCK-KEEP(1:7) NOT = "LOCKED|" AND WS-UNFINISHED = 0
        DISPLAY "RECOVER: nothing to do, no close holds the writer lock"
        MOVE 0 TO RETURN-CODE
        PERFORM END-RUN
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
        MOVE 0 TO WS-I
        INSPECT WS-LOCK-KEEP TALLYING WS-I FOR CHARACTERS BEFORE INITIAL "|OPEN="
        IF WS-LOCK-KEEP(1:7) = "LOCKED|" AND WS-I < 100
            MOVE WS-LOCK-KEEP(WS-I + 7:4) TO WS-GEN-X
            IF WS-GEN-X IS NUMERIC
                MOVE WS-GEN-X TO WS-GEN-N
                EVALUATE TRUE
                    WHEN CTRL-GEN-NUM = WS-GEN-N
                        MOVE "OLD-STANDS" TO WS-OUTCOME
                    WHEN CTRL-GEN-NUM = WS-GEN-N + 1
                        MOVE "NEW-STANDS" TO WS-OUTCOME
                END-EVALUATE
            END-IF
        ELSE
            EVALUATE TRUE
                WHEN WS-NXT-STATE = "G" AND WS-NXT-REC = WS-CUR-REC
                    MOVE "NEW-STANDS" TO WS-OUTCOME
                WHEN WS-LOCK-KEEP(1:7) = "LOCKED|"
                    MOVE "NOT-KNOWN" TO WS-OUTCOME
                WHEN OTHER
                    MOVE "OLD-STANDS" TO WS-OUTCOME
            END-EVALUATE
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
        PERFORM END-RUN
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
        PERFORM END-RUN
    END-IF
    .

CHECK-STANDING-GENERATION.
    CALL "SNAP-CHECK" USING WS-CHK-DIR WS-CHK-STATE WS-CHK-REASON
                            WS-CHK-SEAL CTRL-REC
    IF WS-CHK-STATE = "VERIFIED-MANIFEST" EXIT PARAGRAPH END-IF
    *> The opening generation never has a manifest, and neither has a ledger from
    *> before manifests. Then no generation may have one, and the master must
    *> match control.dat.
    IF WS-CHK-STATE = "UNVERIFIED-NO-MANIFEST"
        PERFORM CHECK-LEDGER-BEFORE-MANIFESTS
        IF WS-OLD-LEDGER = 1 EXIT PARAGRAPH END-IF
    END-IF
    DISPLAY "RECOVER REFUSED: g" WS-GEN-X " is " FUNCTION TRIM(WS-CHK-STATE)
            " (" FUNCTION TRIM(WS-CHK-REASON) "); the writer lock stays held"
        UPON SYSERR
    MOVE 1 TO RETURN-CODE
    PERFORM END-RUN
    .

CHECK-LEDGER-BEFORE-MANIFESTS.
    PERFORM VARYING WS-G FROM 1 BY 1 UNTIL WS-G > CTRL-GEN-NUM
        MOVE SPACES TO WS-CTRL-PATH
        STRING "master/manifest.g" WS-G DELIMITED BY SIZE INTO WS-CTRL-PATH
        OPEN INPUT CTRL-FILE
        IF WS-FSTAT NOT = "35"
            MOVE 0 TO WS-OLD-LEDGER
            IF WS-FSTAT = "00" CLOSE CTRL-FILE END-IF
            EXIT PERFORM
        END-IF
    END-PERFORM
    MOVE SPACES TO WS-SHA-DATA
    STRING "master/master.g" WS-GEN-X DELIMITED BY SIZE INTO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-SHA-DATA)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SHA-OUT WS-ERR
    IF WS-ERR NOT = 0 OR WS-SHA-OUT NOT = CTRL-MASTER-HASH
        MOVE 0 TO WS-OLD-LEDGER
    END-IF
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
    IF WS-OUTCOME = "NOT-KNOWN"
        *> Replace the registry only when it cannot be an operator's edit: it is
        *> empty, or still exactly what the previous generation held.
        MOVE 1 TO WS-KEEP-LIVE
        IF CTRL-GEN-NUM > 1
            COMPUTE WS-G = CTRL-GEN-NUM - 1
            PERFORM LOAD-KEY-SNAPSHOT
            PERFORM COMPARE-LIVE-KEYS
            IF WS-LIVE-SAME = 1 MOVE 0 TO WS-KEEP-LIVE END-IF
        END-IF
    END-IF
    MOVE CTRL-GEN-NUM TO WS-G
    PERFORM LOAD-KEY-SNAPSHOT
    PERFORM COMPARE-LIVE-KEYS
    IF WS-LIVE-SAME = 1 EXIT PARAGRAPH END-IF
    IF WS-KEEP-LIVE = 1 AND WS-LIVE-CNT > 0
        DISPLAY "RECOVER WARNING: schedules/pq-keys.dat differs from master/pq-keys.g" WS-GEN-X
                "; compare them before the next close" UPON SYSERR
        EXIT PARAGRAPH
    END-IF
    OPEN OUTPUT KEYS-FILE
    IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-SNAP-CNT
        MOVE SPACES TO FD-KEYS-REC
        MOVE WS-SNAP-KEY(WS-I) TO FD-KEYS-REC(1:80)
        WRITE FD-KEYS-REC
        IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    END-PERFORM
    *> COMMIT does not flush a buffered record, so sync after CLOSE has
    CLOSE KEYS-FILE
    OPEN EXTEND KEYS-FILE
    IF WS-FSTAT NOT = "00" PERFORM KEY-REGISTRY-FAIL END-IF
    COMMIT
    CLOSE KEYS-FILE
    PERFORM COMPARE-LIVE-KEYS
    IF WS-LIVE-SAME = 0 PERFORM KEY-REGISTRY-FAIL END-IF
    DISPLAY "RECOVER: schedules/pq-keys.dat restored from master/pq-keys.g" WS-GEN-X
    .

LOAD-KEY-SNAPSHOT.
    MOVE SPACES TO WS-KEYS-PATH WS-SNAP-KEYS
    MOVE 0 TO WS-SNAP-CNT WS-EOF
    STRING "master/pq-keys.g" WS-G DELIMITED BY SIZE INTO WS-KEYS-PATH
    OPEN INPUT KEYS-FILE
    *> Generations from before key snapshots have none
    IF WS-FSTAT = "35" AND WS-OUTCOME = "NOT-KNOWN" EXIT PARAGRAPH END-IF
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
    PERFORM END-RUN
    .

RELEASE-LOCK.
    MOVE "E" TO WS-OP
    CALL "COMMIT-CONTROL" USING WS-OP WS-NXT-REC WS-ERR
    OPEN OUTPUT LOCK-FILE
    IF WS-ERR NOT = 0 OR WS-FSTAT NOT = "00"
        DISPLAY "RECOVER FATAL: could not release master/batch.lock" UPON SYSERR
        MOVE 4 TO RETURN-CODE
        PERFORM END-RUN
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
