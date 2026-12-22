>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-WITNESS.
*> Signs a ledger's checkpoint if it extends the history this witness signed before
*> (Issue #16, SPEC 8). It runs somewhere else than the ledger, for another person,
*> and all exchange is by files. It does not check the books: ledgerbol-verify does.
*>
*>   ledgerbol-witness INIT <state> <ledger-id> <operator-value> <height> [<checkpoint>]
*>   ledgerbol-witness COSIGN <state> <history> <checkpoint> <operator-sig>
*>                     <seed> <key-state> <key-height> <witness> <expiry8> <out-dir>
*>   ledgerbol-witness OPERATOR-KEY <state> <operator-value> <height>
*>   ledgerbol-witness RESUME <state>
*>   ledgerbol-witness STATUS <state>
*>
*> Exit 0 done, 1 input is not valid, 2 usage, 3 refused, 4 could not be written.
*>
*> The new state is on disk before the signature is made. After a crash between the
*> two, the same checkpoint can be signed again and another one for the same
*> generation cannot. Every file is read once, and what was checked is what is signed.

ENVIRONMENT DIVISION.
CONFIGURATION SECTION.
SPECIAL-NAMES.
    CLASS WITNESS-NAME IS "A" THRU "Z" "a" THRU "z" "0" THRU "9" "-" "_".
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT STATE-FILE ASSIGN TO WS-STATE-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT LOCK-FILE ASSIGN TO WS-LOCK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        LOCK MODE IS EXCLUSIVE
        FILE STATUS IS WS-FSTAT.
    SELECT HIST-FILE ASSIGN TO WS-HIST-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT CHK-FILE ASSIGN TO WS-CHK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OUT-SIG-FILE ASSIGN TO WS-SIG-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  OUT-SIG-FILE.
01  OUT-SIG-REC               PIC X(160).
FD  STATE-FILE.
01  STATE-REC                 PIC X(220).
FD  LOCK-FILE.
01  LOCK-REC                  PIC X(1).
FD  HIST-FILE.
01  HIST-REC                  PIC X(200).
FD  CHK-FILE.
01  CHK-REC                   PIC X(200).

WORKING-STORAGE SECTION.
COPY "custody-area.cpy".
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-RC                     PIC 9(2) VALUE 0.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-ARGS.
    05 WS-ARG                 PIC X(256) OCCURS 11 TIMES.
01  WS-STATE-PATH             PIC X(256) VALUE SPACES.
01  WS-LOCK-PATH              PIC X(256) VALUE SPACES.
01  WS-HIST-PATH              PIC X(256) VALUE SPACES.
01  WS-CHK-PATH               PIC X(256) VALUE SPACES.
01  WS-LOCKED                 PIC 9 VALUE 0.
01  WS-ZEROS                  PIC X(64) VALUE ALL "0".

*> One line for each accepted checkpoint. The last one counts.
01  WS-STATE-LINE.
    05 WSL-TAG                PIC X(7) VALUE "WIT-V1|".
    05 WSL-NO                 PIC 9(6) VALUE 0.
    05 FILLER                 PIC X(1) VALUE "|".
    05 WSL-SEEN               PIC X(1) VALUE "N".
    05 FILLER                 PIC X(1) VALUE "|".
    05 WSL-GEN                PIC 9(4) VALUE 0.
    05 FILLER                 PIC X(1) VALUE "|".
    05 WSL-HIST               PIC X(64) VALUE ALL "0".
    05 FILLER                 PIC X(1) VALUE "|".
    05 WSL-HEIGHT             PIC X(2) VALUE "05".
    05 FILLER                 PIC X(1) VALUE "|".
    05 WSL-VALUE              PIC X(64) VALUE SPACES.
    05 FILLER                 PIC X(1) VALUE "|".
    05 WSL-LEDGER             PIC X(24) VALUE SPACES.
    05 WSL-END                PIC X(4) VALUE "|END".
01  WS-IN-LINE.
    05 WIL-TAG                PIC X(7).
    05 WIL-NO                 PIC X(6).
    05 WIL-S0                 PIC X(1).
    05 WIL-SEEN               PIC X(1).
    05 WIL-S1                 PIC X(1).
    05 WIL-GEN                PIC X(4).
    05 WIL-S2                 PIC X(1).
    05 WIL-HIST               PIC X(64).
    05 WIL-S3                 PIC X(1).
    05 WIL-HEIGHT             PIC X(2).
    05 WIL-S4                 PIC X(1).
    05 WIL-VALUE              PIC X(64).
    05 WIL-S5                 PIC X(1).
    05 WIL-LEDGER             PIC X(24).
    05 WIL-END                PIC X(4).
    05 WIL-REST               PIC X(38).
01  WS-STATE-OK               PIC 9 VALUE 0.
01  WS-STATE-LINES            PIC 9(6) COMP-5 VALUE 0.
01  WS-NEW-LINE               PIC X(182) VALUE SPACES.
01  WS-CUT                    PIC 9 VALUE 0.
01  WS-CUT-LEN                PIC 9(4) COMP-5 VALUE 0.
01  WS-CUT-NO                 PIC 9(6) VALUE 0.
01  WS-LINE-OK                PIC 9 VALUE 0.
01  WS-CHK-TEXT               PIC X(256) VALUE SPACES.
01  WS-CHK-LEN                PIC 9(4) COMP-5 VALUE 151.
01  WS-OUT-CHK                PIC X(256) VALUE SPACES.
01  WS-OUT-OK                 PIC 9 VALUE 0.
01  WS-DATE-9                 PIC 9(8) VALUE 0.
01  WS-LAST-NO                PIC 9(6) VALUE 0.
01  WS-LONG-ARG               PIC X(4096) VALUE SPACES.

01  WS-CHK-OK                 PIC 9 VALUE 0.
01  WS-CHK-GEN                PIC 9(4) VALUE 0.
01  WS-CHK-DATE               PIC 9(8) VALUE 0.
01  WS-CHK-CHAIN              PIC X(64) VALUE SPACES.
01  WS-CHK-HIST               PIC X(64) VALUE SPACES.
01  WS-CHK-LINE               PIC X(200) VALUE SPACES.

01  WS-HIST-OK                PIC 9 VALUE 0.
01  WS-HIST-END               PIC 9 VALUE 0.
01  WS-HIST                   PIC X(64) VALUE SPACES.
01  WS-HIST-ERR               PIC 9 VALUE 0.
01  WS-G                      PIC 9(5) VALUE 0.
01  WS-GEN                    PIC 9(4) VALUE 0.
01  WS-DATE                   PIC 9(8) VALUE 0.
01  WS-LAST-DATE              PIC 9(8) VALUE 0.
01  WS-CHAIN                  PIC X(64) VALUE SPACES.
01  WS-SEAL                   PIC X(64) VALUE SPACES.
01  WS-OLD-SAME               PIC 9 VALUE 0.

01  WS-SIG-PATH               PIC X(256) VALUE SPACES.
01  WS-PURPOSE                PIC X(16) VALUE "CHECKPOINT".
01  WS-SIGNER                 PIC X(12) VALUE "OPERATOR".
01  WS-ENV-HEIGHT             PIC 9(2) VALUE 0.
01  WS-ENV-EXPIRY             PIC 9(8) VALUE 0.
01  WS-ENV-STAT               PIC 9 VALUE 0.
01  WS-HEX-MODE               PIC X(1) VALUE "D".
01  WS-HEX-BYTES              PIC X(4096) VALUE SPACES.
01  WS-HEX-LEN                PIC 9(4) COMP-5 VALUE 32.
01  WS-HEX-TEXT               PIC X(8192) VALUE SPACES.
01  WS-HEX-ERR                PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    MOVE SPACES TO WS-ARGS
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ARGC OR WS-I > 11
        MOVE SPACES TO WS-LONG-ARG
        ACCEPT WS-LONG-ARG FROM ARGUMENT-VALUE
        IF WS-LONG-ARG(241:) NOT = SPACES
            DISPLAY "WITNESS FAIL: argument " WS-I " is longer than 240 characters" UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
        MOVE WS-LONG-ARG TO WS-ARG(WS-I)
    END-PERFORM
    MOVE 2 TO WS-RC
    MOVE WS-ARG(2) TO WS-STATE-PATH
    EVALUATE TRUE
        WHEN WS-ARG(1) = "INIT" AND (WS-ARGC = 5 OR WS-ARGC = 6)
            PERFORM DO-INIT
        WHEN WS-ARG(1) = "COSIGN" AND WS-ARGC = 11
            PERFORM DO-COSIGN
        WHEN WS-ARG(1) = "OPERATOR-KEY" AND WS-ARGC = 4
            PERFORM DO-OPERATOR-KEY
        WHEN WS-ARG(1) = "RESUME" AND WS-ARGC = 2
            PERFORM DO-RESUME
        WHEN WS-ARG(1) = "STATUS" AND WS-ARGC = 2
            PERFORM DO-STATUS
        WHEN OTHER
            DISPLAY "USAGE: ledgerbol-witness INIT|COSIGN|OPERATOR-KEY|RESUME|STATUS ... (see docs/witness.md)"
                UPON SYSERR
    END-EVALUATE
    IF WS-LOCKED = 1 CLOSE LOCK-FILE END-IF
    MOVE WS-RC TO RETURN-CODE
    STOP RUN.

TAKE-LOCK.
    STRING FUNCTION TRIM(WS-STATE-PATH) ".lock" DELIMITED BY SIZE INTO WS-LOCK-PATH
    OPEN OUTPUT LOCK-FILE
    IF WS-FSTAT = "00"
        MOVE 1 TO WS-LOCKED
    ELSE
        DISPLAY "WITNESS REFUSED: another process uses this state, or it cannot be written (status="
                WS-FSTAT ")" UPON SYSERR
        MOVE 3 TO WS-RC
    END-IF
    .

*> A witness that begins from nothing trusts the first checkpoint it is shown. With
*> a checkpoint it signed before, it accepts only a history that contains that one.
DO-INIT.
    MOVE WS-ARG(4) TO WS-HEX-TEXT
    MOVE WS-ARG(5) TO WSL-HEIGHT
    PERFORM CHECK-OPERATOR-VALUE
    IF WS-HEX-ERR = 1 OR WS-ARG(5)(3:) NOT = SPACES OR WS-ARG(3)(1:1) = SPACE OR WS-ARG(3)(25:) NOT = SPACES
        DISPLAY "WITNESS FAIL: ledger-id has 1 to 24 characters, the operator value 64 hex digits, "
                "the height 05 or 10" UPON SYSERR
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    PERFORM TAKE-LOCK
    IF WS-LOCKED = 0 EXIT PARAGRAPH END-IF
    OPEN INPUT STATE-FILE
    IF WS-FSTAT NOT = "35"
        IF WS-FSTAT = "00" CLOSE STATE-FILE END-IF
        DISPLAY "WITNESS REFUSED: " FUNCTION TRIM(WS-STATE-PATH) " exists. A new start would forget what "
                "this witness has signed. If it is damaged, move it away first" UPON SYSERR
        MOVE 3 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ARG(3) TO WSL-LEDGER
    MOVE WS-ARG(4) TO WSL-VALUE
    IF WS-ARGC = 6
        MOVE WS-ARG(6) TO WS-CHK-PATH
        PERFORM READ-CHECKPOINT
        IF WS-CHK-OK = 0
            MOVE 1 TO WS-RC
            EXIT PARAGRAPH
        END-IF
        MOVE "S" TO WSL-SEEN
        MOVE WS-CHK-GEN TO WSL-GEN
        MOVE WS-CHK-HIST TO WSL-HIST
    ELSE
        DISPLAY "WITNESS NOTE: the first checkpoint will be trusted as it is"
    END-IF
    PERFORM STORE-STATE
    IF WS-STATE-OK = 1 DISPLAY "WITNESS INIT OK: " FUNCTION TRIM(WSL-LEDGER) END-IF
    .

CHECK-OPERATOR-VALUE.
    MOVE 1 TO WS-HEX-ERR
    IF WS-HEX-TEXT(65:) = SPACES AND (WSL-HEIGHT = "05" OR WSL-HEIGHT = "10")
        CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
    END-IF
    .

*> The person who runs the witness must know from elsewhere that the key is right
DO-OPERATOR-KEY.
    PERFORM TAKE-LOCK
    IF WS-LOCKED = 0 EXIT PARAGRAPH END-IF
    PERFORM READ-STATE
    IF WS-STATE-OK = 0 EXIT PARAGRAPH END-IF
    *> The new line would make the state look complete
    IF WS-CUT = 1
        PERFORM SAY-CUT
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ARG(3) TO WS-HEX-TEXT
    MOVE WS-ARG(4) TO WSL-HEIGHT
    PERFORM CHECK-OPERATOR-VALUE
    IF WS-HEX-ERR = 1 OR WS-ARG(4)(3:) NOT = SPACES
        DISPLAY "WITNESS FAIL: the operator value has 64 hex digits, the height is 05 or 10" UPON SYSERR
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ARG(3) TO WSL-VALUE
    PERFORM STORE-STATE
    IF WS-STATE-OK = 1 DISPLAY "WITNESS OPERATOR-KEY OK" END-IF
    .

*> The person who runs the witness has made sure that nothing newer was signed
DO-RESUME.
    PERFORM TAKE-LOCK
    IF WS-LOCKED = 0 EXIT PARAGRAPH END-IF
    PERFORM READ-STATE
    IF WS-STATE-OK = 0 EXIT PARAGRAPH END-IF
    IF WS-CUT = 0
        DISPLAY "WITNESS RESUME: the state is complete, nothing to do"
        MOVE 0 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    PERFORM STORE-STATE
    IF WS-STATE-OK = 1
        IF WSL-SEEN = "S"
            DISPLAY "WITNESS RESUME OK: continues after g" WSL-GEN
        ELSE
            DISPLAY "WITNESS RESUME OK: nothing accepted yet"
        END-IF
    END-IF
    .

DO-STATUS.
    PERFORM READ-STATE
    IF WS-STATE-OK = 0 EXIT PARAGRAPH END-IF
    IF WS-CUT = 1
        PERFORM SAY-CUT
        EXIT PARAGRAPH
    END-IF
    IF WSL-SEEN = "S"
        DISPLAY "WITNESS " FUNCTION TRIM(WSL-LEDGER) ": accepted up to g" WSL-GEN " history " WSL-HIST
    ELSE
        DISPLAY "WITNESS " FUNCTION TRIM(WSL-LEDGER) ": nothing accepted yet"
    END-IF
    MOVE 0 TO WS-RC
    .

DO-COSIGN.
    IF WS-ARG(10)(1:8) IS NUMERIC MOVE WS-ARG(10)(1:8) TO WS-DATE-9 END-IF
    IF WS-ARG(9)(1:1) = SPACE OR WS-ARG(9)(13:) NOT = SPACES
        OR FUNCTION TRIM(WS-ARG(9)) IS NOT WITNESS-NAME
        OR WS-DATE-9 < 20000101 OR WS-ARG(10)(9:) NOT = SPACES
        OR FUNCTION TEST-DATE-YYYYMMDD(WS-DATE-9) NOT = 0
        OR (WS-ARG(8) NOT = "05" AND WS-ARG(8) NOT = "10")
        DISPLAY "WITNESS FAIL: the witness name has 1 to 12 letters, digits, - or _, the key height is 05 or 10, "
                "and the expiry is YYYYMMDD" UPON SYSERR
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    PERFORM TAKE-LOCK
    IF WS-LOCKED = 0 EXIT PARAGRAPH END-IF
    PERFORM READ-STATE
    IF WS-STATE-OK = 0 EXIT PARAGRAPH END-IF
    IF WS-CUT = 1
        PERFORM SAY-CUT
        EXIT PARAGRAPH
    END-IF

    *> 1. The operator stands behind this checkpoint. Without this, anyone could show
    *>    the witness an invented history and block the real one.
    MOVE WS-ARG(4) TO WS-CHK-PATH
    PERFORM READ-CHECKPOINT
    IF WS-CHK-OK = 0
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    MOVE WS-ARG(5) TO WS-SIG-PATH
    MOVE WSL-HEIGHT TO WS-ENV-HEIGHT
    CALL "ENVELOPE-CHECK" USING WS-SIG-PATH WS-CHK-TEXT WS-CHK-LEN WSL-LEDGER WS-PURPOSE WS-SIGNER
        WS-ENV-HEIGHT WSL-VALUE WS-ENV-EXPIRY WS-ENV-STAT
    IF WS-ENV-STAT NOT = 0 OR WS-ENV-EXPIRY < WS-CHK-DATE
        DISPLAY "WITNESS REFUSED: no valid signature of the operator on this checkpoint" UPON SYSERR
        MOVE 3 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    IF WS-ARG(10)(1:8) < WS-CHK-DATE
        DISPLAY "WITNESS FAIL: the expiry is before the date of the checkpoint" UPON SYSERR
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF

    *> 2. The history leads to the checkpoint and contains what was signed before
    MOVE WS-ARG(3) TO WS-HIST-PATH
    PERFORM REPLAY-HISTORY
    IF WS-HIST-OK = 0
        DISPLAY "WITNESS FAIL: the history file is not valid, or does not lead to this checkpoint" UPON SYSERR
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    IF WSL-SEEN = "S"
        IF WS-CHK-GEN < WSL-GEN
            DISPLAY "WITNESS REFUSED: rollback. This witness signed g" WSL-GEN ", the checkpoint is g" WS-CHK-GEN
                UPON SYSERR
            MOVE 3 TO WS-RC
            EXIT PARAGRAPH
        END-IF
        IF WS-OLD-SAME = 0
            DISPLAY "WITNESS REFUSED: fork. The operator signed another history than the one this witness "
                    "signed at g" WSL-GEN ". Keep both checkpoints and signatures: they prove it" UPON SYSERR
            MOVE 3 TO WS-RC
            EXIT PARAGRAPH
        END-IF
    END-IF

    IF WS-ARG(11)(240:) NOT = SPACES
        DISPLAY "WITNESS FAIL: the output directory is longer than 239 characters" UPON SYSERR
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO WS-OUT-CHK WS-SIG-PATH
    STRING FUNCTION TRIM(WS-ARG(11)) "/" FUNCTION TRIM(WS-ARG(9)) ".chk" DELIMITED BY SIZE INTO WS-OUT-CHK
    STRING FUNCTION TRIM(WS-ARG(11)) "/" FUNCTION TRIM(WS-ARG(9)) ".sig" DELIMITED BY SIZE INTO WS-SIG-PATH
    PERFORM CHECK-OUTPUTS
    IF WS-OUT-OK = 0
        MOVE 1 TO WS-RC
        EXIT PARAGRAPH
    END-IF

    *> 3. Remember it, on disk, before anything is signed
    MOVE "S" TO WSL-SEEN
    MOVE WS-CHK-GEN TO WSL-GEN
    MOVE WS-CHK-HIST TO WSL-HIST
    PERFORM STORE-STATE
    IF WS-STATE-OK = 0 EXIT PARAGRAPH END-IF

    *> 4. Sign the text just checked. The checkpoint is written last, so a key that
    *>    cannot sign leaves the earlier answer as it was.
    INITIALIZE CUSTODY-AREA
    MOVE "S" TO CUS-OP
    MOVE WS-ARG(6) TO CUS-SEED-PATH
    MOVE WS-ARG(7) TO CUS-STATE-PATH
    MOVE WS-ARG(8)(1:2) TO CUS-HEIGHT
    MOVE WS-ARG(9) TO CUS-SIGNER
    MOVE WSL-LEDGER TO CUS-LEDGER-ID
    MOVE "WITNESS-COSIGN" TO CUS-PURPOSE
    MOVE WS-ARG(10) TO CUS-EXPIRY
    MOVE WS-CHK-TEXT TO CUS-TEXT
    MOVE WS-CHK-LEN TO CUS-TEXT-LEN
    MOVE WS-SIG-PATH TO CUS-SIG-PATH
    CALL "PQ-CUSTODY" USING CUSTODY-AREA
    MOVE CUS-RC TO WS-RC
    IF WS-RC NOT = 0 EXIT PARAGRAPH END-IF
    MOVE WS-OUT-CHK TO WS-CHK-PATH
    OPEN OUTPUT CHK-FILE
    IF WS-FSTAT = "00"
        MOVE WS-CHK-LINE TO CHK-REC
        WRITE CHK-REC
    END-IF
    IF WS-FSTAT = "00" CLOSE CHK-FILE END-IF
    IF WS-FSTAT NOT = "00"
        DISPLAY "WITNESS FAIL: cannot write " FUNCTION TRIM(WS-CHK-PATH) UPON SYSERR
        MOVE 4 TO WS-RC
    ELSE
        DISPLAY "WITNESS COSIGN OK: " FUNCTION TRIM(WS-ARG(9)) " signed g" WS-CHK-GEN " of "
                FUNCTION TRIM(WSL-LEDGER)
    END-IF
    .

*> Only earlier answers of a witness are replaced. The operator's own files and
*> anything else stay.
CHECK-OUTPUTS.
    MOVE 1 TO WS-OUT-OK
    OPEN INPUT OUT-SIG-FILE
    IF WS-FSTAT = "00"
        MOVE SPACES TO OUT-SIG-REC
        READ OUT-SIG-FILE END-READ
        IF WS-FSTAT = "00" AND OUT-SIG-REC = "SIG-VER|2"
            READ OUT-SIG-FILE END-READ
            IF OUT-SIG-REC(1:9) NOT = "SIG-META|" OR OUT-SIG-REC(35:16) NOT = "WITNESS-COSIGN"
                MOVE 0 TO WS-OUT-OK
            END-IF
        ELSE
            IF WS-FSTAT NOT = "10" MOVE 0 TO WS-OUT-OK END-IF
        END-IF
        CLOSE OUT-SIG-FILE
    END-IF
    MOVE WS-OUT-CHK TO WS-CHK-PATH
    OPEN INPUT CHK-FILE
    IF WS-FSTAT = "00"
        MOVE SPACES TO CHK-REC
        READ CHK-FILE END-READ
        IF WS-FSTAT NOT = "10" AND CHK-REC(1:5) NOT = "CHK-V" MOVE 0 TO WS-OUT-OK END-IF
        CLOSE CHK-FILE
    END-IF
    IF WS-OUT-OK = 0
        DISPLAY "WITNESS FAIL: " FUNCTION TRIM(WS-SIG-PATH) " or " FUNCTION TRIM(WS-OUT-CHK)
                " is another kind of file and would be lost" UPON SYSERR
    END-IF
    .

READ-CHECKPOINT.
    MOVE 0 TO WS-CHK-OK
    MOVE SPACES TO CHK-REC
    OPEN INPUT CHK-FILE
    IF WS-FSTAT = "00"
        READ CHK-FILE END-READ
        IF WS-FSTAT = "00" AND CHK-REC(1:7) = "CHK-V2|" AND CHK-REC(8:4) IS NUMERIC
            AND CHK-REC(12:1) = "|" AND CHK-REC(13:8) IS NUMERIC AND CHK-REC(21:1) = "|"
            AND CHK-REC(86:1) = "|" AND CHK-REC(151:) = SPACES
            MOVE CHK-REC TO WS-CHK-LINE WS-CHK-TEXT
            MOVE X"0A" TO WS-CHK-TEXT(151:1)
            MOVE CHK-REC(8:4)   TO WS-CHK-GEN
            MOVE CHK-REC(13:8)  TO WS-CHK-DATE
            MOVE CHK-REC(22:64) TO WS-CHK-CHAIN
            MOVE CHK-REC(87:64) TO WS-CHK-HIST WS-HEX-TEXT
            CALL "HEX-CODEC" USING WS-HEX-MODE WS-HEX-BYTES WS-HEX-LEN WS-HEX-TEXT WS-HEX-ERR
            READ CHK-FILE END-READ
            IF WS-FSTAT = "10" AND WS-HEX-ERR = 0 MOVE 1 TO WS-CHK-OK END-IF
        END-IF
        CLOSE CHK-FILE
    END-IF
    IF WS-CHK-OK = 0
        DISPLAY "WITNESS FAIL: " FUNCTION TRIM(WS-CHK-PATH) " is not a checkpoint of version 2" UPON SYSERR
    END-IF
    .

*> WS-HIST-OK  : every row is well formed, in order, and the last one gives the checkpoint
*> WS-OLD-SAME : the hash at the generation signed before is the one signed before
REPLAY-HISTORY.
    MOVE 0 TO WS-HIST-OK WS-HIST-END WS-OLD-SAME WS-G WS-LAST-DATE
    MOVE WS-ZEROS TO WS-HIST
    OPEN INPUT HIST-FILE
    IF WS-FSTAT NOT = "00" EXIT PARAGRAPH END-IF
    READ HIST-FILE END-READ
    IF WS-FSTAT = "00" AND HIST-REC = "HIST-V1" MOVE 1 TO WS-HIST-OK END-IF
    PERFORM UNTIL WS-HIST-OK = 0
        MOVE SPACES TO HIST-REC
        READ HIST-FILE END-READ
        IF WS-FSTAT = "10" EXIT PERFORM END-IF
        IF WS-FSTAT NOT = "00" OR WS-HIST-END = 1
            MOVE 0 TO WS-HIST-OK
        ELSE
            PERFORM TAKE-HISTORY-ROW
        END-IF
    END-PERFORM
    CLOSE HIST-FILE
    IF WS-HIST-END = 0 OR WS-G NOT = WS-CHK-GEN + 1 OR WS-HIST NOT = WS-CHK-HIST
        OR WS-DATE NOT = WS-CHK-DATE OR WS-CHAIN NOT = WS-CHK-CHAIN
        MOVE 0 TO WS-HIST-OK
    END-IF
    .

TAKE-HISTORY-ROW.
    MOVE WS-G TO WS-GEN
    IF HIST-REC(1:9) = "HIST-END|"
        MOVE 1 TO WS-HIST-END
        IF WS-G = 0 OR HIST-REC(10:4) NOT = WS-CHK-GEN OR HIST-REC(14:) NOT = SPACES
            MOVE 0 TO WS-HIST-OK
        END-IF
        EXIT PARAGRAPH
    END-IF
    IF WS-G > 9999 OR HIST-REC(1:5) NOT = "HIST|" OR HIST-REC(6:4) NOT = WS-GEN
        OR HIST-REC(10:1) NOT = "|" OR HIST-REC(11:8) IS NOT NUMERIC OR HIST-REC(19:1) NOT = "|"
        OR HIST-REC(84:1) NOT = "|" OR HIST-REC(149:) NOT = SPACES
        OR HIST-REC(11:8) < WS-LAST-DATE
        MOVE 0 TO WS-HIST-OK
        EXIT PARAGRAPH
    END-IF
    MOVE HIST-REC(11:8) TO WS-DATE WS-LAST-DATE
    MOVE HIST-REC(20:64) TO WS-CHAIN
    MOVE HIST-REC(85:64) TO WS-SEAL
    CALL "HIST-LINK" USING WS-HIST WS-GEN WS-DATE WS-CHAIN WS-SEAL WS-HIST-ERR
    IF WS-HIST-ERR NOT = 0 MOVE 0 TO WS-HIST-OK END-IF
    IF WSL-SEEN = "S" AND WS-GEN = WSL-GEN AND WS-HIST = WSL-HIST MOVE 1 TO WS-OLD-SAME END-IF
    ADD 1 TO WS-G
    .

*> A crash can cut the last line. That checkpoint was not signed. But later damage can
*> look the same, so WS-CUT is set and a person has to decide (RESUME). A cut line with
*> a complete one after it was decided before. Any other damage is refused.
READ-STATE.
    MOVE 0 TO WS-STATE-OK WS-STATE-LINES WS-LAST-NO WS-CUT
    MOVE 3 TO WS-RC
    OPEN INPUT STATE-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "WITNESS REFUSED: no state file " FUNCTION TRIM(WS-STATE-PATH)
                ". If it is lost, see docs/witness.md" UPON SYSERR
        EXIT PARAGRAPH
    END-IF
    MOVE 1 TO WS-STATE-OK
    PERFORM UNTIL WS-STATE-OK = 0
        MOVE SPACES TO STATE-REC
        READ STATE-FILE END-READ
        IF WS-FSTAT = "10" EXIT PERFORM END-IF
        IF WS-FSTAT NOT = "00" MOVE 0 TO WS-STATE-OK END-IF
        *> A new line begins with an empty one. If nothing follows, the rest is lost.
        IF STATE-REC = SPACES MOVE 1 TO WS-CUT END-IF
        IF STATE-REC NOT = SPACES AND WS-STATE-OK = 1 PERFORM TAKE-STATE-LINE END-IF
        ADD 1 TO WS-STATE-LINES
        IF WS-STATE-LINES > 99999 MOVE 0 TO WS-STATE-OK END-IF
    END-PERFORM
    CLOSE STATE-FILE
    IF WS-STATE-OK = 0 OR WSL-VALUE = SPACES
        MOVE 0 TO WS-STATE-OK
        DISPLAY "WITNESS REFUSED: the state file is damaged. See docs/witness.md" UPON SYSERR
    END-IF
    .

TAKE-STATE-LINE.
    MOVE STATE-REC TO WS-IN-LINE
    PERFORM CHECK-STATE-LINE
    IF WS-LINE-OK = 1
        *> Lines are numbered. Two with one number come from two processes that got past
        *> the lock through a link, and could stand for two histories.
        IF WIL-NO NOT = WS-LAST-NO + 1 MOVE 0 TO WS-STATE-OK END-IF
        MOVE WIL-NO TO WS-LAST-NO
        MOVE 0 TO WS-CUT
        *> The generation never goes down
        IF WSL-VALUE NOT = SPACES
            AND (WIL-GEN < WSL-GEN OR WIL-LEDGER NOT = WSL-LEDGER OR (WSL-SEEN = "S" AND WIL-SEEN = "N"))
            MOVE 0 TO WS-STATE-OK
        END-IF
        MOVE STATE-REC(1:182) TO WS-STATE-LINE
    ELSE
        *> The beginning of the next line, and nothing else: with the rest of the last
        *> complete line it must make a complete one
        MOVE FUNCTION LENGTH(FUNCTION TRIM(STATE-REC TRAILING)) TO WS-CUT-LEN
        IF WSL-VALUE = SPACES OR WS-CUT-LEN > 181
            MOVE 0 TO WS-STATE-OK
        ELSE
            COMPUTE WS-CUT-NO = WS-LAST-NO + 1
            MOVE WS-STATE-LINE TO WS-IN-LINE
            MOVE WS-CUT-NO TO WIL-NO
            MOVE STATE-REC(1:WS-CUT-LEN) TO WS-IN-LINE(1:WS-CUT-LEN)
            PERFORM CHECK-STATE-LINE
            IF WS-LINE-OK = 0 OR WIL-NO NOT = WS-CUT-NO MOVE 0 TO WS-STATE-OK END-IF
        END-IF
        MOVE 1 TO WS-CUT
    END-IF
    .

CHECK-STATE-LINE.
    MOVE 0 TO WS-LINE-OK
    IF WIL-TAG = "WIT-V1|" AND (WIL-SEEN = "S" OR WIL-SEEN = "N") AND WIL-GEN IS NUMERIC
        AND WIL-NO IS NUMERIC AND WIL-S0 = "|" AND WIL-S1 = "|" AND WIL-S2 = "|" AND WIL-S3 = "|"
        AND WIL-S4 = "|" AND WIL-S5 = "|" AND WIL-END = "|END" AND WIL-REST = SPACES
        MOVE 1 TO WS-LINE-OK
    END-IF
    .

SAY-CUT.
    IF WSL-SEEN = "S"
        DISPLAY "WITNESS REFUSED: the last line of the state file is cut off. The line before accepted g" WSL-GEN
                ". See 'Cut state' in docs/witness.md" UPON SYSERR
    ELSE
        DISPLAY "WITNESS REFUSED: the last line of the state file is cut off. The line before accepted nothing. "
                "See 'Cut state' in docs/witness.md" UPON SYSERR
    END-IF
    MOVE 3 TO WS-RC
    .

STORE-STATE.
    MOVE 0 TO WS-STATE-OK
    ADD 1 TO WSL-NO
    MOVE WS-STATE-LINE TO WS-NEW-LINE
    OPEN EXTEND STATE-FILE
    IF WS-FSTAT = "35" OPEN OUTPUT STATE-FILE END-IF
    IF WS-FSTAT = "00" OR WS-FSTAT = "05"
        MOVE SPACES TO STATE-REC
        WRITE STATE-REC
        IF WS-FSTAT = "00"
            MOVE WS-NEW-LINE TO STATE-REC
            WRITE STATE-REC
        END-IF
        IF WS-FSTAT = "00"
            CLOSE STATE-FILE
            IF WS-FSTAT = "00" OPEN EXTEND STATE-FILE END-IF
            IF WS-FSTAT = "00"
                COMMIT
                CLOSE STATE-FILE
            END-IF
            IF WS-FSTAT = "00"
                MOVE SPACES TO WSL-VALUE
                PERFORM READ-STATE
                IF WS-STATE-LINE NOT = WS-NEW-LINE MOVE 0 TO WS-STATE-OK END-IF
            END-IF
        ELSE
            CLOSE STATE-FILE
        END-IF
    END-IF
    IF WS-STATE-OK = 1
        MOVE 0 TO WS-RC
    ELSE
        DISPLAY "WITNESS FAIL: the state could not be stored, nothing was signed" UPON SYSERR
        MOVE 4 TO WS-RC
    END-IF
    .
