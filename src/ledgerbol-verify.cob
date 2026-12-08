>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-VERIFY.
*> Independent genesis-to-tip chain and invariant replay verifier.
*> Replays master.g0000 through master.gNNNN, verifying at every generation:
*>   1. Transaction balance (sum of journal.gNNNN legs = 0.00)
*>   2. Per-account roll-forward (master.g<k-1> + journal.g<k> = master.g<k>)
*>   3. Trial balance (sum of master.g<k> balances = 0.00)
*>   4. Escrow conservation (-GL(29000000) = sum of open holds in holds.g<k>)
*>   5. Pure-COBOL SHA-256 chain continuity from g0000 to master/control.dat

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT JRN-FILE ASSIGN TO WS-JRN-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT HOLD-FILE ASSIGN TO WS-HOLD-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SUM-FILE ASSIGN TO WS-SUM-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MERK-FILE ASSIGN TO WS-MERK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  JRN-FILE.
01  FD-JRN-REC                PIC X(160).

FD  HOLD-FILE.
01  FD-HOLD-REC               PIC X(128).

FD  SUM-FILE.
COPY "summary-rec.cpy".

FD  MERK-FILE.
01  FD-MERK-REC               PIC X(160).

WORKING-STORAGE SECTION.
COPY "jrn-rec.cpy".
COPY "hold-rec.cpy".

01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-FAILS                  PIC 9(4) VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-TIP-GEN                PIC 9(4) VALUE 0.
01  WS-TIP-MAST-HASH          PIC X(64) VALUE SPACES.
01  WS-TIP-CHAIN-HASH         PIC X(64) VALUE SPACES.
01  WS-GEN                    PIC 9(4) VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-GENESIS-DATE           PIC 9(8) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.

01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-JRN-PATH               PIC X(64) VALUE SPACES.
01  WS-HOLD-PATH              PIC X(64) VALUE SPACES.
01  WS-SUM-PATH               PIC X(64) VALUE SPACES.
01  WS-MERK-PATH              PIC X(64) VALUE SPACES.

01  WS-MST-OP                 PIC X(1) VALUE "B".
01  WS-MST-TGT                PIC 9(4) COMP-5 VALUE 1.
01  WS-MST-CNT                PIC 9(4) COMP-5 VALUE 0.
01  WS-MST-LEAVES.
    05 WS-MST-LEAF OCCURS 256 TIMES.
       10 WML-ACCT-ID         PIC 9(8).
       10 WML-AGENT-ID        PIC X(12).
       10 WML-STATUS          PIC X(1).
       10 WML-MNY-BAL         PIC S9(13)V99 COMP-3.
01  WS-MST-DEPTH              PIC 9(2) COMP-5 VALUE 0.
01  WS-MST-ROOT               PIC X(64) VALUE SPACES.
01  WS-MST-MNY-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MST-PROOF-DUMMY.
    05 WS-MST-P-STEP OCCURS 8 TIMES.
       10 WMP-DIR             PIC X(1).
       10 WMP-HASH            PIC X(64).
       10 WMP-MNY-SUM         PIC S9(13)V99 COMP-3.
01  WS-MST-STAT               PIC 9 VALUE 0.

01  WS-SHA-MODE               PIC X(1) VALUE "F".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-MAST-HASH              PIC X(64) VALUE SPACES.
01  WS-JRN-HASH               PIC X(64) VALUE SPACES.
01  WS-CHAIN-HASH             PIC X(64) VALUE SPACES.
01  WS-PREV-CHAIN             PIC X(64) VALUE SPACES.
01  WS-SHA-ERR                PIC 9 VALUE 0.

01  WS-ACCT-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-ACCT-TBL.
    05 WS-ACCT-ITEM OCCURS 256 TIMES.
       10 VA-ACCT-ID          PIC 9(8).
       10 VA-MNY-EXP-BAL      PIC S9(13)V99 COMP-3.

01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-J                      PIC 9(4) COMP-5 VALUE 0.
01  WS-INS-POS                PIC 9(4) COMP-5 VALUE 0.
01  WS-SHFT                   PIC 9(4) COMP-5 VALUE 0.
01  WS-FIND-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-MNY-TRIAL-BAL          PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-TXN-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-LEG                PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESCR-GL            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-ESCR-REG           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-GEN-OK                 PIC 9 VALUE 1.

PROCEDURE DIVISION.
MAIN-PARA.
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot open master/control.dat"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    READ CTRL-FILE
        AT END
            DISPLAY "VERIFY FAIL: Empty master/control.dat"
            CLOSE CTRL-FILE
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-READ
    CLOSE CTRL-FILE

    MOVE CTRL-GEN-NUM     TO WS-TIP-GEN
    MOVE CTRL-MASTER-HASH TO WS-TIP-MAST-HASH
    MOVE CTRL-CHAIN-HASH  TO WS-TIP-CHAIN-HASH

    DISPLAY "LEDGERBOL-VERIFY: Replaying genesis g0000 -> g" WS-TIP-GEN
    PERFORM VERIFY-GENESIS

    PERFORM VARYING WS-GEN FROM 1 BY 1 UNTIL WS-GEN > WS-TIP-GEN
        PERFORM VERIFY-GENERATION
    END-PERFORM

    IF WS-MAST-HASH NOT = WS-TIP-MAST-HASH
        DISPLAY "VERIFY FAIL: Tip master hash != control.dat"
        ADD 1 TO WS-FAILS
    END-IF
    IF WS-CHAIN-HASH NOT = WS-TIP-CHAIN-HASH
        DISPLAY "VERIFY FAIL: Tip chain seal != control.dat"
        ADD 1 TO WS-FAILS
    END-IF

    IF WS-SIZE-ERR NOT = 0
        DISPLAY "VERIFY FAIL: Arithmetic size error during replay"
        ADD 1 TO WS-FAILS
    END-IF
    IF WS-FAILS > 0
        DISPLAY "VERIFY RESULT: FAIL (" WS-FAILS " errors)"
        MOVE 1 TO RETURN-CODE
    ELSE
        DISPLAY "VERIFY RESULT: PASS (all generations g0000..g" WS-TIP-GEN " proved)"
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

VERIFY-GENESIS.
    MOVE "master/master.g0000" TO WS-MAST-PATH
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL: Cannot open master/master.g0000"
        ADD 1 TO WS-FAILS
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-ACCT-CNT WS-MNY-TRIAL-BAL WS-GENESIS-DATE
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-ACCT-CNT
                MOVE MAST-ACCT-ID TO VA-ACCT-ID(WS-ACCT-CNT)
                MOVE MAST-BALANCE TO VA-MNY-EXP-BAL(WS-ACCT-CNT)
                IF WS-GENESIS-DATE = 0
                    MOVE MAST-OPEN-DATE TO WS-GENESIS-DATE
                END-IF
                ADD MAST-BALANCE TO WS-MNY-TRIAL-BAL
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    IF WS-MNY-TRIAL-BAL NOT = 0
        DISPLAY "VERIFY FAIL [g0000]: Genesis trial balance nonzero"
        ADD 1 TO WS-FAILS
    END-IF

    MOVE "F" TO WS-SHA-MODE
    MOVE WS-MAST-PATH TO WS-SHA-DATA
    MOVE 19 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MAST-HASH WS-SHA-ERR

    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING "GENESIS|0000|" WS-GENESIS-DATE "|" WS-MAST-HASH
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE 86 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CHAIN-HASH WS-SHA-ERR

    DISPLAY "  [g0000] PASS  accts=" WS-ACCT-CNT "  seal=" WS-CHAIN-HASH(1:16) "..."
    .

VERIFY-GENERATION.
    MOVE 1 TO WS-GEN-OK
    MOVE WS-CHAIN-HASH TO WS-PREV-CHAIN
    MOVE WS-GEN TO WS-GEN-STR
    MOVE SPACES TO WS-MAST-PATH WS-JRN-PATH WS-HOLD-PATH WS-SUM-PATH
    STRING "master/master.g"  WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/journal.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-JRN-PATH
    STRING "master/holds.g"   WS-GEN-STR DELIMITED BY SIZE INTO WS-HOLD-PATH
    STRING "master/summary.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-SUM-PATH

    *> Read summary for business date and expected chain hash
    OPEN INPUT SUM-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open summary"
        ADD 1 TO WS-FAILS
        EXIT PARAGRAPH
    END-IF
    READ SUM-FILE
        AT END
            DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Empty summary"
            CLOSE SUM-FILE
            ADD 1 TO WS-FAILS
            EXIT PARAGRAPH
    END-READ
    CLOSE SUM-FILE
    MOVE SUM-BUS-DATE TO WS-BUS-DATE

    *> Replay journal.gNNNN onto expected balances from g<N-1>
    OPEN INPUT JRN-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open journal"
        ADD 1 TO WS-FAILS
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-MNY-TXN-SUM
    PERFORM UNTIL WS-EOF = 1
        READ JRN-FILE INTO JRN-REC
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                MOVE JRN-AMOUNT TO WS-MNY-LEG
                IF JRN-SIGN = "-"
                    SUBTRACT WS-MNY-LEG FROM 0 GIVING WS-MNY-LEG
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-SUBTRACT
                END-IF
                ADD WS-MNY-LEG TO WS-MNY-TXN-SUM
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                MOVE 0 TO WS-FIND-IDX
                PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ACCT-CNT
                    IF VA-ACCT-ID(WS-I) = JRN-ACCT-ID
                        MOVE WS-I TO WS-FIND-IDX
                        EXIT PERFORM
                    END-IF
                END-PERFORM
                IF WS-FIND-IDX = 0
                    *> Dynamically opened account in this generation starts at 0.00
                    IF WS-ACCT-CNT < 256
                        PERFORM INSERT-VER-ACCT-FROM-JRN
                        ADD WS-MNY-LEG TO VA-MNY-EXP-BAL(WS-INS-POS)
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-ADD
                    ELSE
                        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Account table overflow"
                        MOVE 0 TO WS-GEN-OK
                        ADD 1 TO WS-FAILS
                    END-IF
                ELSE
                    ADD WS-MNY-LEG TO VA-MNY-EXP-BAL(WS-FIND-IDX)
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-ADD
                END-IF
        END-READ
    END-PERFORM
    CLOSE JRN-FILE

    IF WS-MNY-TXN-SUM NOT = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Journal legs do not sum to 0.00"
        MOVE 0 TO WS-GEN-OK
        ADD 1 TO WS-FAILS
    END-IF

    *> Compare master.gNNNN against replayed balances and check Trial Balance
    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Cannot open master"
        ADD 1 TO WS-FAILS
        EXIT PARAGRAPH
    END-IF
    MOVE 0 TO WS-EOF WS-I WS-MNY-TRIAL-BAL WS-MNY-ESCR-GL
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-I
                IF WS-I <= 256
                    MOVE MAST-ACCT-ID  TO WML-ACCT-ID(WS-I)
                    MOVE MAST-AGENT-ID TO WML-AGENT-ID(WS-I)
                    MOVE MAST-STATUS   TO WML-STATUS(WS-I)
                    MOVE MAST-BALANCE  TO WML-MNY-BAL(WS-I)
                END-IF
                *> If master.gNNNN has a newly opened account with 0 journal legs,
                *> register it at 0.00 opening balance and assert MAST-BALANCE = 0.00!
                IF WS-I > WS-ACCT-CNT OR MAST-ACCT-ID < VA-ACCT-ID(WS-I)
                    IF WS-ACCT-CNT < 256
                        COMPUTE WS-INS-POS = WS-I
                        PERFORM VARYING WS-SHFT FROM WS-ACCT-CNT BY -1
                                UNTIL WS-SHFT < WS-INS-POS
                            MOVE WS-ACCT-ITEM(WS-SHFT) TO WS-ACCT-ITEM(WS-SHFT + 1)
                        END-PERFORM
                        ADD 1 TO WS-ACCT-CNT
                        MOVE MAST-ACCT-ID TO VA-ACCT-ID(WS-INS-POS)
                        MOVE 0            TO VA-MNY-EXP-BAL(WS-INS-POS)
                    END-IF
                END-IF
                IF WS-I > WS-ACCT-CNT OR MAST-ACCT-ID NOT = VA-ACCT-ID(WS-I)
                    OR MAST-BALANCE NOT = VA-MNY-EXP-BAL(WS-I)
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Roll-forward mismatch acct " MAST-ACCT-ID
                    MOVE 0 TO WS-GEN-OK
                    ADD 1 TO WS-FAILS
                END-IF
                ADD MAST-BALANCE TO WS-MNY-TRIAL-BAL
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-ADD
                IF MAST-ACCT-ID = 29000000
                    SUBTRACT MAST-BALANCE FROM 0 GIVING WS-MNY-ESCR-GL
                        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                    END-SUBTRACT
                END-IF
        END-READ
    END-PERFORM
    CLOSE MAST-FILE

    IF WS-MNY-TRIAL-BAL NOT = 0
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Trial balance nonzero"
        MOVE 0 TO WS-GEN-OK
        ADD 1 TO WS-FAILS
    END-IF

    *> Verify Escrow Conservation against holds.gNNNN
    MOVE 0 TO WS-MNY-ESCR-REG
    OPEN INPUT HOLD-FILE
    IF WS-FSTAT = "00"
        MOVE 0 TO WS-EOF
        PERFORM UNTIL WS-EOF = 1
            READ HOLD-FILE INTO HOLD-REC
                AT END MOVE 1 TO WS-EOF
                NOT AT END
                    IF HOLD-STATUS = "O"
                        ADD HOLD-AMOUNT TO WS-MNY-ESCR-REG
                            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                        END-ADD
                    END-IF
            END-READ
        END-PERFORM
        CLOSE HOLD-FILE
    END-IF
    IF WS-MNY-ESCR-GL NOT = WS-MNY-ESCR-REG
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Escrow conservation mismatch"
        MOVE 0 TO WS-GEN-OK
        ADD 1 TO WS-FAILS
    END-IF

    *> Recompute SHA-256 seals
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-MAST-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-MAST-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MAST-HASH WS-SHA-ERR

    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE WS-JRN-PATH TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-JRN-PATH)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-JRN-HASH WS-SHA-ERR

    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    STRING WS-PREV-CHAIN "|" WS-GEN-STR "|" WS-BUS-DATE "|"
           WS-MAST-HASH "|" WS-JRN-HASH
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE 208 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CHAIN-HASH WS-SHA-ERR

    IF WS-CHAIN-HASH NOT = SUM-CHAIN-HASH
        DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Chain seal mismatch"
        MOVE 0 TO WS-GEN-OK
        ADD 1 TO WS-FAILS
    END-IF

    *> Independently verify Maxwell Merkle Sum Root if master/merkle.gNNNN exists
    MOVE SPACES TO WS-MERK-PATH
    STRING "master/merkle.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MERK-PATH
    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "00"
        READ MERK-FILE
            AT END
                DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Empty merkle file"
                MOVE 0 TO WS-GEN-OK
                ADD 1 TO WS-FAILS
            NOT AT END
                MOVE WS-I TO WS-MST-CNT
                MOVE "B"  TO WS-MST-OP
                MOVE 1    TO WS-MST-TGT
                CALL "MERKLE-SUM" USING WS-MST-OP WS-MST-CNT WS-MST-TGT
                                        WS-MST-LEAVES WS-MST-DEPTH WS-MST-ROOT
                                        WS-MST-MNY-SUM WS-MST-PROOF-DUMMY
                                        WS-MST-STAT
                IF WS-MST-STAT NOT = 0 OR WS-MST-MNY-SUM NOT = 0
                    OR FD-MERK-REC(1:9) NOT = "MST-ROOT|"
                    OR FD-MERK-REC(40:64) NOT = WS-MST-ROOT
                    DISPLAY "VERIFY FAIL [g" WS-GEN-STR "]: Merkle Sum Root mismatch"
                    MOVE 0 TO WS-GEN-OK
                    ADD 1 TO WS-FAILS
                END-IF
        END-READ
        CLOSE MERK-FILE
    END-IF

    IF WS-GEN-OK = 1
        DISPLAY "  [g" WS-GEN-STR "] PASS  date=" WS-BUS-DATE
                "  seal=" WS-CHAIN-HASH(1:16) "..."
    END-IF
    .

INSERT-VER-ACCT-FROM-JRN.
    COMPUTE WS-INS-POS = WS-ACCT-CNT + 1
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-ACCT-CNT
        IF VA-ACCT-ID(WS-J) > JRN-ACCT-ID
            MOVE WS-J TO WS-INS-POS
            EXIT PERFORM
        END-IF
    END-PERFORM
    PERFORM VARYING WS-SHFT FROM WS-ACCT-CNT BY -1 UNTIL WS-SHFT < WS-INS-POS
        MOVE WS-ACCT-ITEM(WS-SHFT) TO WS-ACCT-ITEM(WS-SHFT + 1)
    END-PERFORM
    ADD 1 TO WS-ACCT-CNT
    MOVE JRN-ACCT-ID TO VA-ACCT-ID(WS-INS-POS)
    MOVE 0           TO VA-MNY-EXP-BAL(WS-INS-POS)
    .
