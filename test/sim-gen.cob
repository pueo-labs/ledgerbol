>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. SIM-GEN.
*> Seeded workload generator for simulation testing of the nightly close
*> (issue #19). It writes one night of agent inbox files that mix valid
*> transactions with deliberate refusals. test/sim-model.cob predicts what the
*> close must do with them.
*>
*> Usage, from the bank directory, before the close of each night:
*>   sim-gen <seed> <night> <YYYYMMDD> <inbox-dir>
*> <night> counts from 1 and must be the committed generation plus one. The
*> committed master, holds, pending and journal files of that generation are
*> read only to choose targets. The same seed and the same committed files give
*> the same bytes: there is no clock and no library random function.
*> Keep the same <inbox-dir> for all nights and do not empty it: on nights 2, 4
*> and 6 one agent's file is left as it was, which is the identical replay.
*>
*> Six nights cover XFR CMP HLD CAP REL APR REJ FRZ UFR OPN LIM CLS SPL REV and
*> file faults E001 to E008, E003 and E044. Four agents named HOSTILE are opened
*> on night 1 and from then on send one crafted file each: a non-numeric field, a
*> detail after the trailer, or amounts of 9999999999999.99.
*>
*> Runs of 40 nights also fill both registers: the ordinary holds pass 256 by about
*> night 16, and on nights 10, 11, 22, 23, 34 and 35 a burst of holds and of
*> transfers over the approval limit leaves 256 of each open (E021).
*>
*> Left out: valid ROT, because it registers a signing key and every later file
*> of that agent would need an L-LMS signature (E040, E041, E045 to E047); an
*> invalid ROT (E043) is sent. Status S cannot be reached from an inbox. Two
*> inputs are left out on purpose: an amount that takes a balance past 13 integer
*> digits, which needs a huge overdraft limit or an operator debit of the vault,
*> and 29000000 in the account field that a CMP or SPL leg does not use.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT MASTER-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT TEXT-FILE ASSIGN TO WS-TEXT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT OUT-FILE ASSIGN TO WS-OUT-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  MASTER-FILE.
COPY "mast-rec.cpy".

FD  TEXT-FILE.
01  FD-TEXT-REC               PIC X(160).

FD  OUT-FILE.
01  FD-OUT-REC                PIC X(128).

WORKING-STORAGE SECTION.
COPY "inbox-rec.cpy".
COPY "hold-rec.cpy".
COPY "pend-rec.cpy".
COPY "jrn-rec.cpy".

01  ST-MASK                   PIC X(20) VALUE SPACES.
01  ST-SLOT                   PIC 99 VALUE 0.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-ARG                    PIC X(200) VALUE SPACES.
01  WS-SEED                   PIC 9(9) VALUE 0.
01  WS-NIGHT                  PIC 9(4) VALUE 0.
01  WS-PREV-GEN               PIC 9(4) VALUE 0.
01  WS-BUS-DATE               PIC 9(8) VALUE 0.
01  WS-DAY-INT                PIC 9(8) COMP-5 VALUE 0.
01  WS-OUT-DIR                PIC X(200) VALUE SPACES.
01  WS-MAST-PATH              PIC X(256) VALUE SPACES.
01  WS-TEXT-PATH              PIC X(256) VALUE SPACES.
01  WS-OUT-PATH               PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SIZE-ERR               PIC 9 VALUE 0.
01  WS-I                      PIC 9(6) COMP-5 VALUE 0.
01  WS-J                      PIC 9(6) COMP-5 VALUE 0.
01  WS-K                      PIC 9(6) COMP-5 VALUE 0.
01  WS-N                      PIC 9(6) COMP-5 VALUE 0.
01  WS-FILES                  PIC 9(4) VALUE 0.
01  WS-TOTAL-DTL              PIC 9(6) VALUE 0.

*> Linear congruential generator, modulus 2 to the 31; the high bits are used
01  WS-LCG                    PIC 9(10) COMP-5 VALUE 1.
01  WS-LCG-PROD               PIC 9(18) COMP-5 VALUE 0.
01  WS-LCG-Q                  PIC 9(18) COMP-5 VALUE 0.
01  WS-RANGE                  PIC 9(9) COMP-5 VALUE 1.
01  WS-R                      PIC 9(9) COMP-5 VALUE 0.

*> Whole cents seen as V99 money
01  WS-BOX.
    05 BX-MNY                 PIC 9(15).
01  WS-BOX-V99 REDEFINES WS-BOX.
    05 BX-MNY-V99             PIC 9(13)V99.

*> Targets read from the committed generation
01  AC-N                      PIC 9(4) COMP-5 VALUE 0.
01  AC-TBL.
    05 AC OCCURS 300 TIMES.
       10 AC-ID               PIC 9(8).
       10 AC-AGENT            PIC X(12).
       10 AC-ST               PIC X(1).
       10 AC-SEQ              PIC 9(6).
       10 AC-MNY-V99          PIC S9(13)V99 COMP-3.
       10 AC-MNY-TXNCAP       PIC S9(13)V99 COMP-3.
       10 AC-MNY-HITL         PIC S9(13)V99 COMP-3.
       10 AC-MNY-DAYCAP       PIC S9(13)V99 COMP-3.
01  PAY-N                     PIC 9(4) COMP-5 VALUE 0.
01  PAY-TBL.
    05 PAY-ID                 PIC 9(8) OCCURS 300 TIMES.
01  HL-N                      PIC 9(4) COMP-5 VALUE 0.
01  HL-TBL.
    05 HL OCCURS 500 TIMES.
       10 HL-ID               PIC X(12).
       10 HL-ACTOR            PIC X(12).
       10 HL-ACT              PIC X(3).
       10 HL-TEXT             PIC X(16).
01  PD-N                      PIC 9(4) COMP-5 VALUE 0.
01  PD-TBL.
    05 PD-ID                  PIC X(12) OCCURS 500 TIMES.
    05 PD-ROW                 PIC X(128) OCCURS 500 TIMES.
01  WS-PEND-HEX               PIC X(64) VALUE SPACES.
01  WS-PEND-ERR               PIC 9 VALUE 0.
01  RV-N                      PIC 9(4) COMP-5 VALUE 0.
01  RV-TBL.
    05 RV-REF                 PIC X(12) OCCURS 500 TIMES.
01  RV-AGENT-TBL.
    05 RV-AGENT               PIC X(12) OCCURS 500 TIMES.
*> Last HLD, CAP, REL and long CMP reference of the night before
01  RV-ODD-TBL.
    05 RV-ODD                 PIC X(12) OCCURS 4 TIMES VALUE SPACES.

01  AG-RAW.
    05 FILLER PIC X(20) VALUE "RESEARCHER  20000001".
    05 FILLER PIC X(20) VALUE "CODER       20000002".
    05 FILLER PIC X(20) VALUE "REVIEWER    20000003".
    05 FILLER PIC X(20) VALUE "DESIGNER    20000004".
    05 FILLER PIC X(20) VALUE "OPS         20000005".
    05 FILLER PIC X(20) VALUE "BROKER      20000006".
    05 FILLER PIC X(20) VALUE "ROGUE-BOT   20000007".
01  AG-TBL REDEFINES AG-RAW.
    05 AG OCCURS 7 TIMES.
       10 AG-NAME             PIC X(12).
       10 AG-ACCT             PIC 9(8).
*> Senders of crafted files: name, account, then the caps set when opened as
*> single-transaction, daily and approval limit in whole units (0 is no cap)
01  HO-RAW.
    05 FILLER PIC X(32) VALUE "HOSTILE-1   20000011000000000000".
    05 FILLER PIC X(32) VALUE "HOSTILE-2   20000012010000000000".
    05 FILLER PIC X(32) VALUE "HOSTILE-3   20000013000000000200".
    05 FILLER PIC X(32) VALUE "HOSTILE-4   20000014000003000000".
01  HO-TBL REDEFINES HO-RAW.
    05 HO OCCURS 4 TIMES.
       10 HO-NAME             PIC X(12).
       10 HO-ACCT             PIC 9(8).
       10 HO-TXN-UNITS        PIC 9(4).
       10 HO-DAY-UNITS        PIC 9(4).
       10 HO-ASK-UNITS        PIC 9(4).
*> Role tonight: 0 live, 1 to 8 a file fault, 9 identical replay, 10 conflict.
*> HOSTILE files: 11 non-numeric field, 12 detail after the trailer, 13 control
*> total too large, 14 to 17 one huge XFR, HLD, CMP or SPL, 18 a burst
01  AG-ROLES.
    05 AG-ROLE                PIC 9(4) COMP-5 OCCURS 7 TIMES.
01  WS-BASE                   PIC 9(4) COMP-5 VALUE 0.
01  WS-OFFSET                 PIC 9(4) COMP-5 VALUE 0.
01  WS-AX                     PIC 9(4) COMP-5 VALUE 0.
01  WS-FROZEN-AX              PIC 9(4) COMP-5 VALUE 0.

*> Planned items: every one is given to some live agent every night
78  IT-N                      VALUE 27.
01  IT-TBL.
    05 IT-OWNER               PIC 9(4) COMP-5 OCCURS 27 TIMES.
01  WS-ITEM                   PIC 9(4) COMP-5 VALUE 0.

*> File being built
01  WS-AGENT                  PIC X(12) VALUE SPACES.
01  WS-OWN                    PIC 9(8) VALUE 0.
01  WS-OWN-IX                 PIC 9(4) COMP-5 VALUE 0.
01  WS-FILE-SEQ               PIC 9(6) VALUE 0.
01  WS-FAULT                  PIC 9(4) COMP-5 VALUE 0.
01  DT-N                      PIC 9(4) COMP-5 VALUE 0.
01  DT-TBL.
    05 DT-REC                 PIC X(128) OCCURS 400 TIMES.
01  WS-SUM-MNY                PIC 9(18) VALUE 0.
01  WS-LATE-REC               PIC X(128) VALUE SPACES.
01  WS-HASH                   PIC 9(16) VALUE 0.
01  WS-REF-NO                 PIC 9(4) VALUE 0.
01  WS-REF-KIND               PIC X VALUE "X".
01  WS-REF                    PIC X(12) VALUE SPACES.
01  WS-PAYEE                  PIC 9(8) VALUE 0.
01  WS-MNY                    PIC 9(15) VALUE 0.
01  WS-MNY-PART               PIC 9(15) VALUE 0.
01  WS-FEE-TEXT               PIC X(4) VALUE SPACES.
01  WS-TXN                    PIC X(3) VALUE SPACES.

78  CLOSED-ACCT               VALUE 20999900.
78  NEWBIE-ACCT               VALUE 20000010.
78  UNKNOWN-ACCT              VALUE 29999999.
78  ESCROW-ACCT               VALUE 29000000.
01  MAX-MNY                   PIC 9(15) VALUE 999999999999999.
01  WS-TEMP-ACCT              PIC 9(8) VALUE 0.

*> Preimages with known SHA-256; must match the table in sim-model.cob
01  PI-RAW.
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-1".
    05 FILLER PIC X(32) VALUE "f890ac87e63b0077392a73382d2c8877".
    05 FILLER PIC X(32) VALUE "6521a365c0fd0f30687d4ea55cd0d018".
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-2".
    05 FILLER PIC X(32) VALUE "0bf9030f82e71ba76838db7f7923347b".
    05 FILLER PIC X(32) VALUE "57ef24b6a20912d8e734fbbd60d1a2ef".
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-3".
    05 FILLER PIC X(32) VALUE "f8a80a672a1618a3aae920d7c7e90e82".
    05 FILLER PIC X(32) VALUE "2cb376b40414cbd22c7c58776b003241".
    05 FILLER PIC X(16) VALUE "SIM-PREIMAGE-4".
    05 FILLER PIC X(32) VALUE "01dc55dc0f22a717c8d67cb2273ad637".
    05 FILLER PIC X(32) VALUE "af90bade126c711a147888bcba1a203b".
01  PI-TBL REDEFINES PI-RAW.
    05 PI OCCURS 4 TIMES.
       10 PI-TEXT             PIC X(16).
       10 PI-HASH             PIC X(64).
01  OP-CODES                  PIC X(24) VALUE "APRREJFRZUFROPNLIMCLSREV".

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC NOT = 4 AND 5
        DISPLAY "USAGE: sim-gen <seed> <night> <YYYYMMDD> <inbox-dir>" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    ACCEPT WS-ARG FROM ARGUMENT-VALUE
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG)) TO WS-SEED
    ACCEPT WS-ARG FROM ARGUMENT-VALUE
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG)) TO WS-NIGHT
    ACCEPT WS-ARG FROM ARGUMENT-VALUE
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-ARG)) TO WS-BUS-DATE
    ACCEPT WS-OUT-DIR FROM ARGUMENT-VALUE
    IF WS-NIGHT < 1 OR WS-NIGHT > 90
        OR FUNCTION TEST-DATE-YYYYMMDD(WS-BUS-DATE) NOT = 0
        DISPLAY "SIM-GEN ERROR: need night 1 to 90 and a valid date" UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    COMPUTE WS-DAY-INT = FUNCTION INTEGER-OF-DATE(WS-BUS-DATE)
    COMPUTE WS-PREV-GEN = WS-NIGHT - 1
    COMPUTE WS-TEMP-ACCT = CLOSED-ACCT + WS-NIGHT

    COMPUTE WS-LCG-PROD = WS-SEED * 7919 + WS-NIGHT * 104729 + 1
    DIVIDE WS-LCG-PROD BY 2147483648 GIVING WS-LCG-Q REMAINDER WS-LCG
    PERFORM NEXT-RANDOM 5 TIMES

    IF WS-ARGC = 5
        ACCEPT WS-ARG FROM ARGUMENT-VALUE
        MOVE WS-ARG TO ST-MASK
        INSPECT ST-MASK REPLACING ALL "1" BY "0"
        IF ST-MASK NOT = ALL "0" OR WS-ARG(21:) NOT = SPACES
            DISPLAY "SIM-GEN ERROR: expected 20 choice bits" UPON SYSERR
            MOVE 2 TO RETURN-CODE
            STOP RUN
        END-IF
        MOVE WS-ARG TO ST-MASK
    END-IF
    PERFORM LOAD-TARGETS
    IF WS-ARGC = 5
        PERFORM BUILD-STORY
    ELSE
        PERFORM PLAN-NIGHT
        PERFORM BUILD-OPERATOR-FILE
        PERFORM VARYING WS-AX FROM 1 BY 1 UNTIL WS-AX > 7
            IF AG-ROLE(WS-AX) NOT = 9
                PERFORM BUILD-AGENT-FILE
            END-IF
        END-PERFORM
        IF WS-NIGHT > 1
            PERFORM BUILD-NEWBIE-FILE
            PERFORM VARYING WS-ITEM FROM 1 BY 1 UNTIL WS-ITEM > 4
                PERFORM BUILD-HOSTILE-FILE
            END-PERFORM
        END-IF
        IF WS-NIGHT = 4
            PERFORM BUILD-STRANGER-FILE
        END-IF
    END-IF

    IF WS-SIZE-ERR = 1
        DISPLAY "SIM-GEN ERROR: size error" UPON SYSERR
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    DISPLAY "SIM-GEN OK seed=" WS-SEED " night=" WS-NIGHT
            " files=" WS-FILES " details=" WS-TOTAL-DTL
    MOVE 0 TO RETURN-CODE
    STOP RUN.

*> ------------------------------------------------------------------ random

NEXT-RANDOM.
    COMPUTE WS-LCG-PROD = WS-LCG * 1103515245 + 12345
    DIVIDE WS-LCG-PROD BY 2147483648 GIVING WS-LCG-Q REMAINDER WS-LCG
    .

*> WS-R = 0 .. WS-RANGE - 1
DRAW.
    PERFORM NEXT-RANDOM
    DIVIDE WS-LCG BY 1024 GIVING WS-LCG-Q
    DIVIDE WS-LCG-Q BY WS-RANGE GIVING WS-LCG-PROD REMAINDER WS-R
    .

*> Mostly small amounts, some near the caps. One in eight is a multiple of 5.00,
*> where the 10 basis point fee lands exactly on half a cent.
DRAW-MNY.
    MOVE 8 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 0
        MOVE 20 TO WS-RANGE
        PERFORM DRAW
        COMPUTE WS-MNY ROUNDED MODE IS NEAREST-EVEN = (WS-R + 1) * 500
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-COMPUTE
        EXIT PARAGRAPH
    END-IF
    MOVE 4 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 0
        MOVE 45000 TO WS-RANGE
    ELSE
        MOVE 3000 TO WS-RANGE
    END-IF
    PERFORM DRAW
    MOVE WS-R TO WS-MNY
    ADD 1 TO WS-MNY
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    .

DRAW-PAYEE.
    MOVE PAY-N TO WS-RANGE
    PERFORM DRAW
    MOVE PAY-ID(WS-R + 1) TO WS-PAYEE
    .

DRAW-FEE-CODE.
    MOVE 5 TO WS-RANGE
    PERFORM DRAW
    EVALUATE WS-R
        WHEN 0      MOVE "NONE" TO WS-FEE-TEXT
        WHEN 1      MOVE SPACES TO WS-FEE-TEXT
        WHEN OTHER  MOVE "STD " TO WS-FEE-TEXT
    END-EVALUATE
    .

*> ----------------------------------------------------------------- targets

LOAD-TARGETS.
    MOVE SPACES TO WS-MAST-PATH
    STRING "master/master.g" WS-PREV-GEN DELIMITED BY SIZE INTO WS-MAST-PATH
    OPEN INPUT MASTER-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SIM-GEN ERROR: cannot open " FUNCTION TRIM(WS-MAST-PATH) UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE 0 TO WS-EOF
    PERFORM UNTIL WS-EOF = 1
        READ MASTER-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END PERFORM LOAD-ONE-ACCT
        END-READ
    END-PERFORM
    CLOSE MASTER-FILE

    *> Masked replays need account sequence numbers only. Planning actions
    *> for yesterday's open holds would consume random draws and change
    *> unrelated transfer amounts when a hold is removed.
    IF WS-ARGC = 5 EXIT PARAGRAPH END-IF

    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/holds.g" WS-PREV-GEN DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            MOVE FD-TEXT-REC TO HOLD-REC
            IF HOLD-STATUS = "O" AND HL-N < 150
                PERFORM PLAN-ONE-HOLD
            END-IF
        END-IF
    END-PERFORM

    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/pending.g" WS-PREV-GEN DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            MOVE FD-TEXT-REC TO PEND-REC
            *> An ID that starts with E is left alone so that it expires
            IF PEND-STATUS = "P" AND PEND-ID(1:1) NOT = "E" AND PD-N < 40
                ADD 1 TO PD-N
                MOVE PEND-ID TO PD-ID(PD-N)
                MOVE PEND-REC TO PD-ROW(PD-N)
            END-IF
        END-IF
    END-PERFORM

    MOVE SPACES TO WS-TEXT-PATH
    STRING "master/journal.g" WS-PREV-GEN DELIMITED BY SIZE INTO WS-TEXT-PATH
    PERFORM OPEN-TEXT
    PERFORM UNTIL WS-EOF = 1
        PERFORM READ-TEXT
        IF WS-EOF = 0
            MOVE FD-TEXT-REC TO JRN-REC
            PERFORM CONSIDER-REVERSAL
        END-IF
    END-PERFORM
    .

LOAD-ONE-ACCT.
    ADD 1 TO AC-N
    MOVE MAST-ACCT-ID TO AC-ID(AC-N)
    MOVE MAST-AGENT-ID TO AC-AGENT(AC-N)
    MOVE MAST-STATUS TO AC-ST(AC-N)
    MOVE MAST-LAST-SEQ TO AC-SEQ(AC-N)
    MOVE MAST-BALANCE TO AC-MNY-V99(AC-N)
    MOVE MAST-TXN-LIMIT TO AC-MNY-TXNCAP(AC-N)
    MOVE MAST-HITL-LIMIT TO AC-MNY-HITL(AC-N)
    MOVE MAST-DAILY-LIMIT TO AC-MNY-DAYCAP(AC-N)
    IF MAST-CLASS = 2 AND MAST-AGENT-ID NOT = "SYSTEM" AND MAST-AGENT-ID NOT = "TEMP"
        ADD 1 TO PAY-N
        MOVE MAST-ACCT-ID TO PAY-ID(PAY-N)
    END-IF
    .

*> Decides who tries what on an open hold: payer, payee, a third party or the
*> operator, capturing or releasing, with a right or a wrong preimage
PLAN-ONE-HOLD.
    MOVE 10 TO WS-RANGE
    PERFORM DRAW
    IF WS-R < 2 AND HOLD-AGENT-ID NOT = "OPERATOR"
        EXIT PARAGRAPH
    END-IF
    *> A hold the operator opened: the payer's owner acts on it
    IF HOLD-AGENT-ID = "OPERATOR"
        MOVE 2 TO WS-R
    END-IF
    ADD 1 TO HL-N
    MOVE HOLD-ID TO HL-ID(HL-N)
    EVALUATE TRUE
        WHEN WS-R < 5    MOVE HOLD-PAYER-ACCT TO WS-PAYEE
        WHEN WS-R < 8    MOVE HOLD-PAYEE-ACCT TO WS-PAYEE
        WHEN OTHER       PERFORM DRAW-PAYEE
    END-EVALUATE
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > AC-N
        IF AC-ID(WS-I) = WS-PAYEE
            MOVE AC-AGENT(WS-I) TO HL-ACTOR(HL-N)
        END-IF
    END-PERFORM
    MOVE 6 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 0 AND HOLD-AGENT-ID NOT = "OPERATOR"
        MOVE "OPERATOR" TO HL-ACTOR(HL-N)
    END-IF
    MOVE "CAP" TO HL-ACT(HL-N)
    MOVE 2 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 0
        MOVE "REL" TO HL-ACT(HL-N)
    END-IF
    MOVE SPACES TO HL-TEXT(HL-N)
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 4
        IF HOLD-MEMO = PI-HASH(WS-I)(1:56)
            MOVE PI-TEXT(WS-I) TO HL-TEXT(HL-N)
        END-IF
    END-PERFORM
    IF HL-TEXT(HL-N) NOT = SPACES
        MOVE 4 TO WS-RANGE
        PERFORM DRAW
        IF WS-R = 0
            MOVE "WRONG GUESS" TO HL-TEXT(HL-N)
        END-IF
    END-IF
    .

CONSIDER-REVERSAL.
    EVALUATE TRUE
        WHEN JRN-TXN-CODE = "HLD"       MOVE JRN-TXN-REF TO RV-ODD(1)
        WHEN JRN-TXN-CODE = "CAP"       MOVE JRN-TXN-REF TO RV-ODD(2)
        WHEN JRN-TXN-CODE = "REL"       MOVE JRN-TXN-REF TO RV-ODD(3)
        WHEN JRN-TXN-REF(1:1) = "L"     MOVE JRN-TXN-REF TO RV-ODD(4)
    END-EVALUATE
    IF JRN-TXN-CODE NOT = "XFR" AND JRN-TXN-CODE NOT = "CMP"
        AND JRN-TXN-CODE NOT = "SPL"
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > RV-N
        IF RV-REF(WS-I) = JRN-TXN-REF
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    IF RV-N < 500
        ADD 1 TO RV-N
        MOVE JRN-TXN-REF TO RV-REF(RV-N)
        MOVE JRN-AGENT-ID TO RV-AGENT(RV-N)
    END-IF
    .

OPEN-TEXT.
    MOVE 0 TO WS-EOF
    OPEN INPUT TEXT-FILE
    IF WS-FSTAT NOT = "00"
        MOVE 1 TO WS-EOF
    END-IF
    .

READ-TEXT.
    MOVE SPACES TO FD-TEXT-REC
    READ TEXT-FILE
        AT END
            MOVE 1 TO WS-EOF
            CLOSE TEXT-FILE
    END-READ
    .

*> -------------------------------------------------------------------- plan

*> Roles rotate with the seed so that an agent with a replay or conflict role
*> had an accepted file on an earlier night
PLAN-NIGHT.
    DIVIDE WS-SEED BY 7 GIVING WS-LCG-Q REMAINDER WS-BASE
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 7
        MOVE 0 TO AG-ROLE(WS-I)
    END-PERFORM

    MOVE 0 TO WS-OFFSET
    PERFORM ROLE-AGENT
    EVALUATE TRUE
        WHEN WS-NIGHT < 3   COMPUTE AG-ROLE(WS-AX) = WS-NIGHT * 2 - 1
        WHEN WS-NIGHT < 7   COMPUTE AG-ROLE(WS-AX) = WS-NIGHT + 2
        WHEN OTHER          COMPUTE AG-ROLE(WS-AX) = FUNCTION MOD(WS-NIGHT, 8) + 1
    END-EVALUATE
    IF WS-NIGHT < 3
        MOVE 3 TO WS-OFFSET
        PERFORM ROLE-AGENT
        COMPUTE AG-ROLE(WS-AX) = WS-NIGHT * 2
    END-IF
    IF WS-NIGHT > 1
        IF FUNCTION MOD(WS-NIGHT, 2) = 0
            MOVE 4 TO WS-OFFSET
            PERFORM ROLE-AGENT
            MOVE 9 TO AG-ROLE(WS-AX)
        ELSE
            MOVE 1 TO WS-OFFSET
            PERFORM ROLE-AGENT
            MOVE 10 TO AG-ROLE(WS-AX)
        END-IF
    END-IF
    MOVE 2 TO WS-OFFSET
    PERFORM ROLE-AGENT
    MOVE WS-AX TO WS-FROZEN-AX

    PERFORM VARYING WS-ITEM FROM 1 BY 1 UNTIL WS-ITEM > IT-N
        PERFORM WITH TEST AFTER UNTIL AG-ROLE(WS-R + 1) = 0
            AND (WS-R + 1 NOT = WS-FROZEN-AX OR FUNCTION MOD(WS-NIGHT, 2) = 0)
            MOVE 7 TO WS-RANGE
            PERFORM DRAW
        END-PERFORM
        COMPUTE IT-OWNER(WS-ITEM) = WS-R + 1
    END-PERFORM
    PERFORM CHOOSE-APPROVAL-OWNER
    .

*> Item 1 must reach the approval queue, so its owner needs an approval limit
*> below the other two caps. Any live agent will do when nobody has one.
CHOOSE-APPROVAL-OWNER.
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 20
        COMPUTE WS-AX = IT-OWNER(WS-I)
        MOVE AG-ACCT(WS-AX) TO WS-OWN
        PERFORM FIND-OWN-CAPS
        IF AC-MNY-HITL(WS-OWN-IX) > 0
            AND (AC-MNY-TXNCAP(WS-OWN-IX) = 0
                OR AC-MNY-TXNCAP(WS-OWN-IX) > AC-MNY-HITL(WS-OWN-IX))
            AND (AC-MNY-DAYCAP(WS-OWN-IX) = 0
                OR AC-MNY-DAYCAP(WS-OWN-IX) > AC-MNY-HITL(WS-OWN-IX))
            MOVE WS-AX TO IT-OWNER(1)
            EXIT PARAGRAPH
        END-IF
    END-PERFORM
    .

ROLE-AGENT.
    COMPUTE WS-AX = FUNCTION MOD(WS-BASE + WS-NIGHT + WS-OFFSET, 7) + 1
    .

*> ----------------------------------------------------------------- operator

BUILD-OPERATOR-FILE.
    MOVE "OPERATOR" TO WS-AGENT
    MOVE 12000000 TO WS-OWN
    MOVE 0 TO WS-FAULT
    PERFORM START-FILE
    PERFORM OPERATOR-ACCOUNTS
    PERFORM OPERATOR-FREEZES
    PERFORM OPERATOR-APPROVALS
    PERFORM OPERATOR-REVERSALS
    PERFORM OPERATOR-MONEY
    PERFORM OPERATOR-LONG-CMP
    *> The same payment every night: made on night 1, E035 for 30 nights, made
    *> again on night 32
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE "NIGHTLY" TO DTL-TXN-REF
    MOVE 51000000 TO DTL-DR-ACCT
    MOVE 20000001 TO DTL-CR-ACCT
    MOVE 0.01 TO DTL-AMOUNT
    PERFORM ADD-DTL
    PERFORM SEND-HOLD-ACTIONS
    PERFORM WRITE-FILE
    .

*> OPN, LIM and CLS, valid and refused. One account is opened and closed on
*> night 1 to serve as the closed payee; one more is opened every night and
*> closed on the next.
OPERATOR-ACCOUNTS.
    IF WS-NIGHT = 1
        MOVE "OPN" TO WS-TXN
        PERFORM START-DTL
        MOVE NEWBIE-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
        MOVE 100.00 TO DTL-AMOUNT
        MOVE "NEWBIE      NEWBIE OPERATING        OPER" TO DTL-MEMO
        MOVE "000000000000000000000000" TO DTL-MEMO(41:24)
        PERFORM ADD-DTL
        PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 4
            PERFORM START-DTL
            MOVE HO-ACCT(WS-K) TO DTL-DR-ACCT DTL-CR-ACCT
            MOVE HO-TXN-UNITS(WS-K) TO DTL-AMOUNT
            MOVE HO-NAME(WS-K) TO DTL-MEMO
            MOVE "CRAFTED FILES           OPER" TO DTL-MEMO(13:28)
            MOVE "00000000" TO DTL-MEMO(41:8)
            STRING "0000" HO-DAY-UNITS(WS-K) "0000" HO-ASK-UNITS(WS-K)
                DELIMITED BY SIZE INTO DTL-MEMO(49:16)
            END-STRING
            PERFORM ADD-DTL
        END-PERFORM
        MOVE CLOSED-ACCT TO WS-PAYEE
        PERFORM OPEN-TEMP
        MOVE "CLS" TO WS-TXN
        PERFORM START-DTL
        MOVE CLOSED-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
        PERFORM ADD-DTL
    END-IF
    MOVE WS-TEMP-ACCT TO WS-PAYEE
    PERFORM OPEN-TEMP
    *> The same number again: E021
    PERFORM OPEN-TEMP
    MOVE 22000000 TO WS-PAYEE
    PERFORM OPEN-TEMP
    MOVE "OPN" TO WS-TXN
    PERFORM START-DTL
    MOVE 20999000 TO DTL-DR-ACCT DTL-CR-ACCT
    MOVE 5.00 TO DTL-AMOUNT
    IF FUNCTION MOD(WS-NIGHT, 2) = 0
        MOVE "SYSTEM" TO DTL-MEMO
    END-IF
    PERFORM ADD-DTL

    IF WS-NIGHT > 1
        MOVE "CLS" TO WS-TXN
        PERFORM START-DTL
        COMPUTE DTL-DR-ACCT = WS-TEMP-ACCT - 1
        PERFORM ADD-DTL
    END-IF
    MOVE "CLS" TO WS-TXN
    PERFORM START-DTL
    *> NEWBIE is often empty, so it closes now and then
    MOVE 8 TO WS-RANGE
    PERFORM DRAW
    MOVE NEWBIE-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
    IF WS-R < 7
        MOVE AG-ACCT(WS-R + 1) TO DTL-DR-ACCT DTL-CR-ACCT
    END-IF
    PERFORM ADD-DTL
    PERFORM START-DTL
    MOVE 40000000 TO DTL-DR-ACCT DTL-CR-ACCT
    PERFORM ADD-DTL
    PERFORM START-DTL
    MOVE UNKNOWN-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
    PERFORM ADD-DTL

    MOVE "LIM" TO WS-TXN
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 4
        PERFORM START-DTL
        MOVE 6 TO WS-RANGE
        PERFORM DRAW
        COMPUTE WS-AX = FUNCTION MOD(IT-OWNER(1) + WS-R, 7) + 1
        MOVE AG-ACCT(WS-AX) TO DTL-DR-ACCT DTL-CR-ACCT
        EVALUATE WS-K
            WHEN 1
                MOVE "TXN" TO DTL-FEE-CODE
                MOVE 60000 TO WS-RANGE
            WHEN 2
                MOVE "DAY" TO DTL-FEE-CODE
                MOVE 150000 TO WS-RANGE
            WHEN 3
                MOVE "HITL" TO DTL-FEE-CODE
                MOVE 50000 TO WS-RANGE
            WHEN 4
                MOVE "CRDT" TO DTL-FEE-CODE
                MOVE 60000 TO WS-RANGE
        END-EVALUATE
        PERFORM DRAW
        MOVE WS-R TO BX-MNY
        IF WS-K < 3
            ADD 15000 TO BX-MNY
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-ADD
        END-IF
        IF WS-R < 2000
            MOVE 0 TO BX-MNY
        END-IF
        MOVE BX-MNY-V99 TO DTL-AMOUNT
        PERFORM ADD-DTL
    END-PERFORM
    PERFORM START-DTL
    MOVE 20000001 TO DTL-DR-ACCT DTL-CR-ACCT
    MOVE "MAX" TO DTL-FEE-CODE
    MOVE 5.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    PERFORM START-DTL
    MOVE UNKNOWN-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
    MOVE "TXN" TO DTL-FEE-CODE
    MOVE 5.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    .

*> Opens WS-PAYEE for an owner that never sends a file
OPEN-TEMP.
    MOVE "OPN" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-PAYEE TO DTL-DR-ACCT DTL-CR-ACCT
    MOVE 250.00 TO DTL-AMOUNT
    MOVE "TEMP        TEMPORARY ACCOUNT       RSRV" TO DTL-MEMO
    MOVE "000000500000030000000200" TO DTL-MEMO(41:24)
    PERFORM ADD-DTL
    .

*> Freezes one live agent on odd nights and thaws everyone on even nights
OPERATOR-FREEZES.
    IF FUNCTION MOD(WS-NIGHT, 2) = 1
        MOVE "FRZ" TO WS-TXN
        PERFORM START-DTL
        MOVE AG-ACCT(WS-FROZEN-AX) TO DTL-DR-ACCT DTL-CR-ACCT
        PERFORM ADD-DTL
    ELSE
        PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > AC-N
            IF AC-ST(WS-K) = "F"
                MOVE "UFR" TO WS-TXN
                PERFORM START-DTL
                MOVE AC-ID(WS-K) TO DTL-DR-ACCT DTL-CR-ACCT
                PERFORM ADD-DTL
            END-IF
        END-PERFORM
    END-IF
    MOVE "FRZ" TO WS-TXN
    PERFORM START-DTL
    MOVE CLOSED-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
    PERFORM ADD-DTL
    MOVE "UFR" TO WS-TXN
    PERFORM START-DTL
    MOVE CLOSED-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
    PERFORM ADD-DTL
    PERFORM START-DTL
    MOVE UNKNOWN-ACCT TO DTL-DR-ACCT DTL-CR-ACCT
    PERFORM ADD-DTL
    .

*> The first open item is approved on even nights and denied on odd ones
OPERATOR-APPROVALS.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > PD-N
        MOVE 4 TO WS-RANGE
        PERFORM DRAW
        IF WS-K = 1
            MOVE FUNCTION MOD(WS-NIGHT, 2) TO WS-R
        END-IF
        IF WS-R < 3
            MOVE "APR" TO WS-TXN
            IF WS-R = 1
                MOVE "REJ" TO WS-TXN
            ELSE
                *> First an approval without a digest or with a wrong one: E034
                PERFORM START-DTL
                MOVE PD-ID(WS-K) TO DTL-TXN-REF
                IF FUNCTION MOD(WS-K, 2) = 1 MOVE ALL "0" TO DTL-MEMO(1:64) END-IF
                PERFORM ADD-DTL
            END-IF
            PERFORM START-DTL
            MOVE PD-ID(WS-K) TO DTL-TXN-REF
            IF WS-R NOT = 1
                CALL "PEND-DIGEST" USING PD-ROW(WS-K) WS-PEND-HEX WS-PEND-ERR
                MOVE WS-PEND-HEX TO DTL-MEMO
            END-IF
            PERFORM ADD-DTL
            *> A decided item cannot be decided again: E030
            IF WS-K = 1 AND WS-R = 1
                MOVE "APR" TO WS-TXN
                PERFORM START-DTL
                MOVE PD-ID(WS-K) TO DTL-TXN-REF
                PERFORM ADD-DTL
            END-IF
        END-IF
    END-PERFORM
    MOVE "APR" TO WS-TXN
    PERFORM START-DTL
    PERFORM ADD-DTL
    MOVE "REJ" TO WS-TXN
    PERFORM START-DTL
    PERFORM ADD-DTL
    .

OPERATOR-REVERSALS.
    MOVE "REV" TO WS-TXN
    PERFORM START-DTL
    PERFORM ADD-DTL
    *> Escrow entries, and a compound entry of 64 legs or of 65
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 4
        IF RV-ODD(WS-K) NOT = SPACES
            PERFORM START-DTL
            MOVE RV-ODD(WS-K) TO DTL-TXN-REF
            PERFORM ADD-DTL
        END-IF
    END-PERFORM
    IF RV-N = 0
        EXIT PARAGRAPH
    END-IF
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 2
        MOVE RV-N TO WS-RANGE
        PERFORM DRAW
        PERFORM START-DTL
        MOVE RV-REF(WS-R + 1) TO DTL-TXN-REF
        PERFORM ADD-DTL
        IF WS-K = 1
            PERFORM ADD-DTL
        END-IF
    END-PERFORM
    .

*> The operator moves other agents' money, unbound by caps but not by funds
OPERATOR-MONEY.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 2
        MOVE "XFR" TO WS-TXN
        PERFORM START-DTL
        MOVE 10000000 TO DTL-DR-ACCT
        PERFORM DRAW-PAYEE
        MOVE WS-PAYEE TO DTL-CR-ACCT
        IF WS-NIGHT = 1 AND WS-K = 1
            MOVE NEWBIE-ACCT TO DTL-CR-ACCT
        END-IF
        PERFORM DRAW-MNY
        PERFORM PUT-MNY
        PERFORM ADD-DTL
    END-PERFORM
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 3
        MOVE "XFR" TO WS-TXN
        PERFORM START-DTL
        IF WS-K = 3
            MOVE "HLD" TO WS-TXN
            MOVE "H" TO WS-REF-KIND
            PERFORM START-DTL
            COMPUTE DTL-EXPIRY-DATE = FUNCTION DATE-OF-INTEGER(WS-DAY-INT + 2)
        END-IF
        PERFORM DRAW-PAYEE
        MOVE WS-PAYEE TO DTL-DR-ACCT
        PERFORM DRAW-PAYEE
        MOVE WS-PAYEE TO DTL-CR-ACCT
        *> Often above the account's caps; sometimes above its funds
        MOVE 120000 TO WS-RANGE
        PERFORM DRAW
        MOVE WS-R TO WS-MNY
        IF WS-K > 1
            PERFORM DRAW-MNY
        END-IF
        PERFORM PUT-MNY
        *> Operator entries carry no fee, whatever the fee code says
        MOVE "STD" TO DTL-FEE-CODE
        IF FUNCTION MOD(WS-K + WS-NIGHT, 2) = 0
            MOVE SPACES TO DTL-FEE-CODE
        END-IF
        PERFORM ADD-DTL
    END-PERFORM
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO WS-OWN
    PERFORM SEND-CMP
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO WS-OWN
    PERFORM SEND-SPL
    MOVE 12000000 TO WS-OWN
    *> Entries that debit a closed account, then entries on escrow
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE CLOSED-ACCT TO DTL-DR-ACCT
    MOVE 20000001 TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "HLD" TO DTL-TXN-CODE
    MOVE "K" TO DTL-TXN-REF(1:1)
    PERFORM ADD-DTL
    MOVE 10000000 TO WS-OWN
    PERFORM SEND-ESCROW-ENTRIES
    MOVE 12000000 TO WS-OWN
    *> Pays for the holds of the burst nights
    IF FUNCTION MOD(WS-NIGHT, 12) = 9
        MOVE "XFR" TO WS-TXN
        PERFORM START-DTL
        MOVE 10000000 TO DTL-DR-ACCT
        MOVE HO-ACCT(1) TO DTL-CR-ACCT
        MOVE 10.00 TO DTL-AMOUNT
        PERFORM ADD-DTL
    END-IF
    .

*> 64 legs on every fourth night and 65 on the next, for REV to try later
OPERATOR-LONG-CMP.
    COMPUTE WS-N = FUNCTION MOD(WS-NIGHT, 4) + 61
    IF WS-N < 63
        EXIT PARAGRAPH
    END-IF
    MOVE "CMP" TO WS-TXN
    MOVE "L" TO WS-REF-KIND
    PERFORM START-DTL
    MOVE "D" TO DTL-DC-FLAG
    MOVE 10000000 TO DTL-DR-ACCT
    MOVE 20000001 TO DTL-CR-ACCT
    MOVE WS-N TO WS-MNY
    PERFORM PUT-MNY
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    MOVE 0.01 TO DTL-AMOUNT
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WS-N
        COMPUTE DTL-CR-ACCT = 20000001 + FUNCTION MOD(WS-K, 7)
        PERFORM ADD-DTL
    END-PERFORM
    .

*> ------------------------------------------------------------------- agents

BUILD-AGENT-FILE.
    MOVE AG-NAME(WS-AX) TO WS-AGENT
    MOVE AG-ACCT(WS-AX) TO WS-OWN
    MOVE AG-ROLE(WS-AX) TO WS-FAULT
    PERFORM START-FILE
    PERFORM SEND-HOLD-ACTIONS
    PERFORM VARYING WS-ITEM FROM 1 BY 1 UNTIL WS-ITEM > IT-N
        IF IT-OWNER(WS-ITEM) = WS-AX
            PERFORM SEND-ITEM
        END-IF
        *> A little random traffic between the planned items
        MOVE 6 TO WS-RANGE
        PERFORM DRAW
        IF WS-R = 0
            PERFORM SEND-RANDOM
        END-IF
    END-PERFORM
    PERFORM SEND-RANDOM 3 TIMES
    IF WS-FAULT = 8
        PERFORM UNTIL DT-N >= 257
            PERFORM SEND-XFR
        END-PERFORM
    END-IF
    PERFORM WRITE-FILE
    .

*> Holds opened on earlier nights that this agent acts on
SEND-HOLD-ACTIONS.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > HL-N
        IF HL-ACTOR(WS-K) = WS-AGENT
            MOVE HL-ACT(WS-K) TO WS-TXN
            PERFORM START-DTL
            MOVE HL-ID(WS-K) TO DTL-TXN-REF
            MOVE HL-TEXT(WS-K) TO DTL-MEMO
            MOVE 29000000 TO DTL-DR-ACCT
            MOVE WS-OWN TO DTL-CR-ACCT
            PERFORM ADD-DTL
        END-IF
    END-PERFORM
    .

SEND-RANDOM.
    MOVE 10 TO WS-RANGE
    PERFORM DRAW
    EVALUATE TRUE
        WHEN WS-R < 5    PERFORM SEND-XFR
        WHEN WS-R < 7    PERFORM SEND-HLD
        WHEN WS-R = 7    PERFORM SEND-CMP
        WHEN WS-R = 8    PERFORM SEND-SPL
        WHEN OTHER       PERFORM SEND-HTLC
    END-EVALUATE
    .

SEND-ITEM.
    EVALUATE WS-ITEM
        *> First, before the owner's daily cap is used
        WHEN 1   PERFORM SEND-OVER-APPROVAL
        WHEN 2   PERFORM SEND-CMP
        WHEN 3   PERFORM SEND-SPL
        WHEN 4   PERFORM SEND-HLD
        WHEN 5   PERFORM SEND-HTLC
        WHEN 6   PERFORM SEND-CMP-BAD
        WHEN 7   PERFORM SEND-SPL-BAD
        WHEN 8   PERFORM SEND-ZERO
        WHEN 9   PERFORM SEND-UNKNOWN-ACCT
        WHEN 10  PERFORM SEND-FOREIGN
        WHEN 11
            MOVE "ZZZ" TO WS-TXN
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT DTL-CR-ACCT
            MOVE 1.00 TO DTL-AMOUNT
            PERFORM ADD-DTL
        WHEN 12
            MOVE 8 TO WS-RANGE
            PERFORM DRAW
            MOVE OP-CODES(WS-R * 3 + 1:3) TO WS-TXN
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT DTL-CR-ACCT
            MOVE 1.00 TO DTL-AMOUNT
            PERFORM ADD-DTL
        WHEN 13
            *> Height 1 with a root that is not hex: E043
            MOVE "ROT" TO WS-TXN
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT DTL-CR-ACCT
            MOVE 1 TO DTL-EXPIRY-DATE
            MOVE "NOT A KEY ROOT" TO DTL-MEMO
            PERFORM ADD-DTL
        WHEN 14
            MOVE "CAP" TO WS-TXN
            PERFORM START-DTL
            PERFORM ADD-DTL
            MOVE "REL" TO WS-TXN
            PERFORM START-DTL
            PERFORM ADD-DTL
        WHEN 15
            *> One hold ID sent twice: the second is E035, or E021 when another
            *> agent's hold has the ID
            PERFORM SEND-HLD
            PERFORM ADD-DTL
        WHEN 16
            MOVE "H" TO WS-REF-KIND
            MOVE "HLD" TO WS-TXN
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT
            MOVE 20000003 TO DTL-CR-ACCT
            MOVE 0.50 TO DTL-AMOUNT
            MOVE "HTLC" TO DTL-FEE-CODE
            MOVE PI-HASH(1) TO DTL-MEMO
            MOVE "F" TO DTL-MEMO(1:1)
            PERFORM ADD-DTL
        WHEN 17  PERFORM SEND-CLOSED-PAYEE
        WHEN 18
            *> One transfer reference sent twice: one payment, then E035
            PERFORM SEND-XFR
            PERFORM ADD-DTL
        WHEN 19
            *> Holds that expire tonight, and one that never does
            PERFORM SEND-HLD
            MOVE "H" TO WS-REF-KIND
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT
            MOVE 20000002 TO DTL-CR-ACCT
            MOVE 1.25 TO DTL-AMOUNT
            MOVE WS-BUS-DATE TO DTL-EXPIRY-DATE
            PERFORM ADD-DTL
            MOVE "H" TO WS-REF-KIND
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT
            MOVE 20000004 TO DTL-CR-ACCT
            MOVE 0.75 TO DTL-AMOUNT
            PERFORM ADD-DTL
        WHEN 20  PERFORM SEND-XFR
        WHEN 21  PERFORM SEND-OVER-CAP
        WHEN 22  PERFORM SEND-AT-APPROVAL
        WHEN 23
            *> Same reference, open and captured the same night
            MOVE "H" TO WS-REF-KIND
            MOVE "HLD" TO WS-TXN
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT
            MOVE 20000006 TO DTL-CR-ACCT
            MOVE 2.00 TO DTL-AMOUNT
            PERFORM ADD-DTL
            MOVE DTL-TXN-REF TO WS-REF
            MOVE "CAP" TO WS-TXN
            PERFORM START-DTL
            MOVE WS-REF TO DTL-TXN-REF
            PERFORM ADD-DTL
        WHEN 24  PERFORM SEND-ESCROW-ENTRIES
        *> A fixed ID: refused while the register still has it, then usable again
        WHEN 25
            MOVE "HLD" TO WS-TXN
            PERFORM START-DTL
            MOVE "HREUSE" TO DTL-TXN-REF
            MOVE WS-OWN TO DTL-DR-ACCT
            MOVE 20000003 TO DTL-CR-ACCT
            MOVE 0.40 TO DTL-AMOUNT
            COMPUTE DTL-EXPIRY-DATE = FUNCTION DATE-OF-INTEGER(WS-DAY-INT + 1)
            PERFORM ADD-DTL
        WHEN 26  PERFORM SEND-OLD-REFS
        *> Last, because it uses up the account's daily cap
        WHEN 27  PERFORM SEND-OVER-DAILY
    END-EVALUATE
    .

*> References of the night before again. One of this agent's own is E035, as a
*> transfer and as both legs of a CMP. One of another agent is not a repeat.
SEND-OLD-REFS.
    MOVE 0 TO WS-J
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > RV-N
        IF RV-AGENT(WS-I) = WS-AGENT
            MOVE WS-I TO WS-J
        END-IF
    END-PERFORM
    PERFORM SEND-XFR
    IF RV-N > 0 AND RV-AGENT(1) NOT = WS-AGENT
        MOVE RV-REF(1) TO DTL-TXN-REF
        PERFORM ADD-DTL
    END-IF
    IF WS-J = 0
        EXIT PARAGRAPH
    END-IF
    MOVE RV-REF(WS-J) TO DTL-TXN-REF
    PERFORM ADD-DTL
    MOVE "CMP" TO DTL-TXN-CODE
    MOVE "NONE" TO DTL-FEE-CODE
    MOVE "D" TO DTL-DC-FLAG
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    PERFORM ADD-DTL
    .

SEND-XFR.
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    PERFORM PICK-OWN
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    PERFORM DRAW-MNY
    PERFORM PUT-MNY
    PERFORM DRAW-FEE-CODE
    MOVE WS-FEE-TEXT TO DTL-FEE-CODE
    PERFORM ADD-DTL
    .

*> The agent's first account, or now and then its reserve account
PICK-OWN.
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 5 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 0 AND WS-OWN < 20000003
        COMPUTE DTL-DR-ACCT = WS-OWN + 1000000
    END-IF
    .

SEND-HLD.
    MOVE "HLD" TO WS-TXN
    MOVE "H" TO WS-REF-KIND
    PERFORM START-DTL
    PERFORM PICK-OWN
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    PERFORM DRAW-MNY
    PERFORM PUT-MNY
    PERFORM DRAW-FEE-CODE
    MOVE WS-FEE-TEXT TO DTL-FEE-CODE
    MOVE 4 TO WS-RANGE
    PERFORM DRAW
    COMPUTE DTL-EXPIRY-DATE = FUNCTION DATE-OF-INTEGER(WS-DAY-INT + WS-R)
    PERFORM ADD-DTL
    .

SEND-HTLC.
    MOVE "HLD" TO WS-TXN
    MOVE "H" TO WS-REF-KIND
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    MOVE 2000 TO WS-RANGE
    PERFORM DRAW
    MOVE WS-R TO WS-MNY
    PERFORM PUT-MNY
    MOVE "HTLC" TO DTL-FEE-CODE
    MOVE 4 TO WS-RANGE
    PERFORM DRAW
    MOVE PI-HASH(WS-R + 1) TO DTL-MEMO
    MOVE 3 TO WS-RANGE
    PERFORM DRAW
    COMPUTE DTL-EXPIRY-DATE = FUNCTION DATE-OF-INTEGER(WS-DAY-INT + 1 + WS-R)
    PERFORM ADD-DTL
    .

*> One debit, two credits, legs out of order one time in two
SEND-CMP.
    MOVE "CMP" TO WS-TXN
    PERFORM START-DTL
    PERFORM DRAW-MNY
    ADD 2 TO WS-MNY
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    DIVIDE WS-MNY BY 3 GIVING WS-MNY-PART REMAINDER WS-HASH
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-DIVIDE
    MOVE 2 TO WS-RANGE
    PERFORM DRAW
    MOVE WS-R TO WS-N
    IF WS-N = 0
        PERFORM SEND-CMP-DEBIT
    END-IF
    MOVE "C" TO DTL-DC-FLAG
    MOVE WS-OWN TO DTL-DR-ACCT
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    MOVE WS-MNY-PART TO BX-MNY
    MOVE BX-MNY-V99 TO DTL-AMOUNT
    PERFORM ADD-DTL
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    SUBTRACT WS-MNY-PART FROM WS-MNY GIVING BX-MNY
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-SUBTRACT
    MOVE BX-MNY-V99 TO DTL-AMOUNT
    PERFORM ADD-DTL
    IF WS-N = 1
        PERFORM SEND-CMP-DEBIT
    END-IF
    .

SEND-CMP-DEBIT.
    MOVE "D" TO DTL-DC-FLAG
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000001 TO DTL-CR-ACCT
    PERFORM PUT-MNY
    PERFORM ADD-DTL
    .

*> By turns: legs off by a cent, a foreign debit, an unknown credit
SEND-CMP-BAD.
    MOVE "CMP" TO WS-TXN
    PERFORM START-DTL
    MOVE "D" TO DTL-DC-FLAG
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000003 TO DTL-CR-ACCT
    MOVE 3 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 1
        MOVE 21000001 TO DTL-DR-ACCT
        IF WS-OWN = 20000001
            MOVE 21000002 TO DTL-DR-ACCT
        END-IF
    END-IF
    MOVE 4.01 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    IF WS-R = 0
        MOVE 4.00 TO DTL-AMOUNT
    END-IF
    IF WS-R = 2
        MOVE UNKNOWN-ACCT TO DTL-CR-ACCT
    END-IF
    PERFORM ADD-DTL
    .

*> One total and three weighted recipients on different accounts
SEND-SPL.
    MOVE "SPL" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE "D" TO DTL-DC-FLAG
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    PERFORM DRAW-MNY
    PERFORM PUT-MNY
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    MOVE 0 TO DTL-AMOUNT
    MOVE 5 TO WS-RANGE
    PERFORM DRAW
    MOVE WS-R TO WS-N
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 3
        COMPUTE DTL-CR-ACCT = 20000001 + FUNCTION MOD(WS-N + WS-I * 3, 7)
        MOVE 6 TO WS-RANGE
        PERFORM DRAW
        COMPUTE DTL-EXPIRY-DATE = WS-R + 1
        PERFORM ADD-DTL
    END-PERFORM
    .

*> By turns: a zero weight, no recipient, a total of zero
SEND-SPL-BAD.
    MOVE "SPL" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000003 TO DTL-CR-ACCT
    MOVE "D" TO DTL-DC-FLAG
    MOVE 3 TO WS-RANGE
    PERFORM DRAW
    IF WS-R NOT = 2
        MOVE 6.00 TO DTL-AMOUNT
    END-IF
    PERFORM ADD-DTL
    IF WS-R = 1
        EXIT PARAGRAPH
    END-IF
    MOVE "C" TO DTL-DC-FLAG
    MOVE 0 TO DTL-AMOUNT
    MOVE 2 TO DTL-EXPIRY-DATE
    PERFORM ADD-DTL
    MOVE 20000005 TO DTL-CR-ACCT
    IF WS-R = 0
        MOVE 0 TO DTL-EXPIRY-DATE
    END-IF
    PERFORM ADD-DTL
    .

SEND-ZERO.
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000002 TO DTL-CR-ACCT
    PERFORM ADD-DTL
    MOVE "HLD" TO WS-TXN
    MOVE "H" TO WS-REF-KIND
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000002 TO DTL-CR-ACCT
    PERFORM ADD-DTL
    .

SEND-UNKNOWN-ACCT.
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE UNKNOWN-ACCT TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    PERFORM START-DTL
    MOVE UNKNOWN-ACCT TO DTL-DR-ACCT
    MOVE WS-OWN TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "HLD" TO WS-TXN
    MOVE "H" TO WS-REF-KIND
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE UNKNOWN-ACCT TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    .

*> Debits another agent's reserve account, which is never frozen
SEND-FOREIGN.
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE 21000001 TO DTL-DR-ACCT
    IF WS-OWN = 20000001
        MOVE 21000002 TO DTL-DR-ACCT
    END-IF
    MOVE WS-OWN TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "HLD" TO WS-TXN
    MOVE "H" TO WS-REF-KIND
    MOVE DTL-DR-ACCT TO WS-PAYEE
    PERFORM START-DTL
    MOVE WS-PAYEE TO DTL-DR-ACCT
    MOVE WS-OWN TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    .

SEND-CLOSED-PAYEE.
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE CLOSED-ACCT TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "HLD" TO WS-TXN
    MOVE "H" TO WS-REF-KIND
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE CLOSED-ACCT TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    .

*> Direct entries on 29000000: E013, or E018 for a whole group
SEND-ESCROW-ENTRIES.
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE ESCROW-ACCT TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "HLD" TO DTL-TXN-CODE
    MOVE "K" TO DTL-TXN-REF(1:1)
    PERFORM ADD-DTL
    PERFORM START-DTL
    MOVE ESCROW-ACCT TO DTL-DR-ACCT
    MOVE WS-OWN TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "HLD" TO DTL-TXN-CODE
    MOVE "K" TO DTL-TXN-REF(1:1)
    PERFORM ADD-DTL

    MOVE "CMP" TO WS-TXN
    PERFORM START-DTL
    MOVE "D" TO DTL-DC-FLAG
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000003 TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    MOVE ESCROW-ACCT TO DTL-CR-ACCT
    PERFORM ADD-DTL
    PERFORM START-DTL
    MOVE "D" TO DTL-DC-FLAG
    MOVE ESCROW-ACCT TO DTL-DR-ACCT
    MOVE 20000003 TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    PERFORM ADD-DTL

    MOVE "SPL" TO WS-TXN
    PERFORM START-DTL
    MOVE "D" TO DTL-DC-FLAG
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000003 TO DTL-CR-ACCT
    MOVE 1.00 TO DTL-AMOUNT
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    MOVE 0 TO DTL-AMOUNT
    MOVE 1 TO DTL-EXPIRY-DATE
    PERFORM ADD-DTL
    MOVE ESCROW-ACCT TO DTL-CR-ACCT
    PERFORM ADD-DTL
    .

*> One cent above the approval limit. On night 1 a second one is given an ID the
*> operator leaves alone, so it runs to its expiry. The repeat of an ID is E021.
SEND-OVER-APPROVAL.
    PERFORM FIND-OWN-CAPS
    IF AC-MNY-HITL(WS-OWN-IX) = 0
        PERFORM SEND-XFR
        EXIT PARAGRAPH
    END-IF
    MOVE "XFR" TO WS-TXN
    MOVE "Q" TO WS-REF-KIND
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    ADD 0.01 AC-MNY-HITL(WS-OWN-IX) GIVING DTL-AMOUNT
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    MOVE "STD" TO DTL-FEE-CODE
    PERFORM ADD-DTL
    PERFORM ADD-DTL
    IF WS-NIGHT = 1
        MOVE "E" TO DTL-TXN-REF(1:1)
        PERFORM ADD-DTL
    END-IF
    *> A fixed ID: refused while the register still has it, then usable again
    IF WS-NIGHT > 1
        MOVE "EREUSE" TO DTL-TXN-REF
        PERFORM ADD-DTL
    END-IF
    .

*> Exactly the approval limit is not held
SEND-AT-APPROVAL.
    PERFORM FIND-OWN-CAPS
    IF AC-MNY-HITL(WS-OWN-IX) = 0
        PERFORM SEND-XFR
        EXIT PARAGRAPH
    END-IF
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    PERFORM DRAW-PAYEE
    MOVE WS-PAYEE TO DTL-CR-ACCT
    MOVE AC-MNY-HITL(WS-OWN-IX) TO DTL-AMOUNT
    PERFORM ADD-DTL
    .

*> A transfer and a hold one cent above the single-transaction cap
SEND-OVER-CAP.
    PERFORM FIND-OWN-CAPS
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000003 TO DTL-CR-ACCT
    ADD 0.01 AC-MNY-TXNCAP(WS-OWN-IX) GIVING DTL-AMOUNT
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    PERFORM ADD-DTL
    MOVE "HLD" TO DTL-TXN-CODE
    MOVE "K" TO DTL-TXN-REF(1:1)
    PERFORM ADD-DTL
    .

*> Repeats the largest amount that needs no approval until a cap or the funds
*> run out
SEND-OVER-DAILY.
    PERFORM FIND-OWN-CAPS
    MOVE "XFR" TO WS-TXN
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 6
        PERFORM START-DTL
        MOVE WS-OWN TO DTL-DR-ACCT
        MOVE 20000006 TO DTL-CR-ACCT
        MOVE AC-MNY-TXNCAP(WS-OWN-IX) TO DTL-AMOUNT
        IF AC-MNY-HITL(WS-OWN-IX) > 0
            AND (AC-MNY-HITL(WS-OWN-IX) < AC-MNY-TXNCAP(WS-OWN-IX)
                OR AC-MNY-TXNCAP(WS-OWN-IX) = 0)
            MOVE AC-MNY-HITL(WS-OWN-IX) TO DTL-AMOUNT
        END-IF
        IF DTL-AMOUNT = 0
            MOVE 150.00 TO DTL-AMOUNT
        END-IF
        MOVE "STD" TO DTL-FEE-CODE
        PERFORM ADD-DTL
    END-PERFORM
    .

FIND-OWN-CAPS.
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > AC-N
        IF AC-ID(WS-J) = WS-OWN
            MOVE WS-J TO WS-OWN-IX
        END-IF
    END-PERFORM
    .

*> No overdraft and no caps but the single-transaction one, so funds decide:
*> spend the exact opening balance, then one cent more
BUILD-NEWBIE-FILE.
    MOVE "NEWBIE" TO WS-AGENT
    MOVE NEWBIE-ACCT TO WS-OWN
    MOVE 0 TO WS-FAULT
    PERFORM START-FILE
    PERFORM FIND-OWN-CAPS
    MOVE "XFR" TO WS-TXN
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000005 TO DTL-CR-ACCT
    MOVE AC-MNY-V99(WS-OWN-IX) TO DTL-AMOUNT
    IF DTL-AMOUNT > 90
        MOVE 90.00 TO DTL-AMOUNT
    END-IF
    IF WS-NIGHT NOT = 4
        PERFORM ADD-DTL
    END-IF
    PERFORM START-DTL
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000005 TO DTL-CR-ACCT
    MOVE 100.00 TO DTL-AMOUNT
    MOVE "STD" TO DTL-FEE-CODE
    PERFORM ADD-DTL
    MOVE "HLD" TO DTL-TXN-CODE
    MOVE "K" TO DTL-TXN-REF(1:1)
    PERFORM ADD-DTL
    MOVE "XFR" TO DTL-TXN-CODE
    MOVE "Y" TO DTL-TXN-REF(1:1)
    MOVE 0.01 TO DTL-AMOUNT
    PERFORM ADD-DTL
    PERFORM SEND-HOLD-ACTIONS
    PERFORM WRITE-FILE
    .

*> One crafted file. Each role alone in its file, because a refused file would
*> take the rest with it, and a huge amount leaves no room in the control total.
BUILD-HOSTILE-FILE.
    MOVE HO-NAME(WS-ITEM) TO WS-AGENT
    MOVE HO-ACCT(WS-ITEM) TO WS-OWN
    COMPUTE WS-FAULT = 11 + FUNCTION MOD(WS-SEED + WS-NIGHT + 2 * WS-ITEM, 7)
    IF FUNCTION MOD(WS-NIGHT, 12) > 9 AND (WS-ITEM = 1 OR WS-ITEM = 3)
        MOVE 18 TO WS-FAULT
    END-IF
    PERFORM START-FILE
    MOVE "XFR" TO WS-TXN
    EVALUATE WS-FAULT
        WHEN 11
            PERFORM SEND-XFR 2 TIMES
            PERFORM SPOIL-A-FIELD
            PERFORM SEND-XFR
        WHEN 12
            PERFORM SEND-XFR 2 TIMES
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT
            MOVE 20000001 TO DTL-CR-ACCT
            MOVE 1.00 TO DTL-AMOUNT
            MOVE INBOX-REC TO WS-LATE-REC
        WHEN 13
            PERFORM SEND-HUGE
            PERFORM SEND-HUGE
        WHEN 14
            PERFORM SEND-HUGE
        WHEN 15
            MOVE "HLD" TO WS-TXN
            MOVE "H" TO WS-REF-KIND
            PERFORM SEND-HUGE
        WHEN 16
            PERFORM SEND-HUGE-CMP
        WHEN 17
            MOVE "SPL" TO WS-TXN
            PERFORM SEND-HUGE
            MOVE "C" TO DTL-DC-FLAG
            MOVE 0 TO DTL-AMOUNT
            MOVE 99999999 TO DTL-EXPIRY-DATE
            PERFORM ADD-DTL
            MOVE 20000002 TO DTL-CR-ACCT
            PERFORM ADD-DTL
        WHEN 18
            PERFORM SEND-BURST
    END-EVALUATE
    PERFORM WRITE-FILE
    .

SEND-HUGE.
    PERFORM START-DTL
    MOVE "D" TO DTL-DC-FLAG
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000001 TO DTL-CR-ACCT
    MOVE MAX-MNY TO WS-MNY
    PERFORM PUT-MNY
    PERFORM DRAW-FEE-CODE
    MOVE WS-FEE-TEXT TO DTL-FEE-CODE
    PERFORM ADD-DTL
    .

*> One huge leg alone, or two equal legs that together just fit the total
SEND-HUGE-CMP.
    MOVE "CMP" TO WS-TXN
    MOVE 2 TO WS-RANGE
    PERFORM DRAW
    IF WS-R = 0
        PERFORM SEND-HUGE
        EXIT PARAGRAPH
    END-IF
    PERFORM START-DTL
    MOVE "D" TO DTL-DC-FLAG
    MOVE WS-OWN TO DTL-DR-ACCT
    MOVE 20000001 TO DTL-CR-ACCT
    MOVE 499999999999999 TO WS-MNY
    PERFORM PUT-MNY
    PERFORM ADD-DTL
    MOVE "C" TO DTL-DC-FLAG
    PERFORM ADD-DTL
    .

*> Puts a letter or a space into one number of the last detail, or blanks its
*> reference
SPOIL-A-FIELD.
    MOVE DT-REC(DT-N) TO INBOX-REC
    MOVE 9 TO WS-RANGE
    PERFORM DRAW
    EVALUATE WS-R
        WHEN 0  MOVE "X" TO INBOX-REC(18:1)
        WHEN 1  MOVE " " TO INBOX-REC(17:1)
        WHEN 2  MOVE "X" TO INBOX-REC(26:1)
        WHEN 3  MOVE " " TO INBOX-REC(32:1)
        WHEN 4  MOVE "-" TO INBOX-REC(34:1)
        WHEN 5  MOVE " " TO INBOX-REC(48:1)
        WHEN 6  MOVE "X" TO INBOX-REC(50:1)
        WHEN 7  MOVE " " TO INBOX-REC(56:1)
        WHEN 8  MOVE SPACES TO DTL-TXN-REF
    END-EVALUATE
    MOVE INBOX-REC TO DT-REC(DT-N)
    .

*> 200 one-cent holds, or 200 transfers one cent over the approval limit
SEND-BURST.
    PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 200
        IF WS-ITEM = 1
            MOVE "HLD" TO WS-TXN
            MOVE "B" TO WS-REF-KIND
        ELSE
            MOVE "Q" TO WS-REF-KIND
        END-IF
        PERFORM START-DTL
        MOVE WS-OWN TO DTL-DR-ACCT
        PERFORM DRAW-PAYEE
        MOVE WS-PAYEE TO DTL-CR-ACCT
        IF WS-ITEM = 1
            MOVE 0.01 TO DTL-AMOUNT
            COMPUTE DTL-EXPIRY-DATE = FUNCTION DATE-OF-INTEGER(WS-DAY-INT + 1)
        ELSE
            MOVE 200.01 TO DTL-AMOUNT
        END-IF
        PERFORM ADD-DTL
    END-PERFORM
    .

*> A well-formed file from a name that owns no account
BUILD-STRANGER-FILE.
    MOVE "NOBODY" TO WS-AGENT
    MOVE 20000001 TO WS-OWN
    MOVE 0 TO WS-FAULT
    PERFORM START-FILE
    PERFORM SEND-XFR
    PERFORM WRITE-FILE
    .

*> ----------------------------------------------------------------- records

START-FILE.
    MOVE 0 TO DT-N
    MOVE 1 TO WS-FILE-SEQ
    PERFORM VARYING WS-J FROM AC-N BY -1 UNTIL WS-J < 1
        IF AC-AGENT(WS-J) = WS-AGENT
            OR (WS-AGENT = "OPERATOR" AND AC-ID(WS-J) = 12000000)
            COMPUTE WS-FILE-SEQ = AC-SEQ(WS-J) + 1
        END-IF
    END-PERFORM
    IF WS-FAULT = 10 AND WS-FILE-SEQ > 1
        SUBTRACT 1 FROM WS-FILE-SEQ
    END-IF
    .

*> A blank detail with a new reference; WS-REF-KIND applies once
START-DTL.
    INITIALIZE INBOX-REC
    ADD 1 TO WS-REF-NO
    MOVE "D" TO DTL-REC-TYPE
    STRING WS-REF-KIND WS-NIGHT(3:2) WS-REF-NO DELIMITED BY SIZE INTO DTL-TXN-REF
    MOVE "X" TO WS-REF-KIND
    MOVE WS-TXN TO DTL-TXN-CODE
    MOVE 0 TO DTL-DR-ACCT DTL-CR-ACCT DTL-AMOUNT DTL-EXPIRY-DATE
    MOVE "NONE" TO DTL-FEE-CODE
    MOVE SPACES TO DTL-MEMO
    .

PUT-MNY.
    MOVE WS-MNY TO BX-MNY
    MOVE BX-MNY-V99 TO DTL-AMOUNT
    .

ADD-DTL.
    IF DT-N < 400
        ADD 1 TO DT-N
        MOVE INBOX-REC TO DT-REC(DT-N)
    END-IF
    .

WRITE-FILE.
    MOVE SPACES TO WS-OUT-PATH
    STRING FUNCTION TRIM(WS-OUT-DIR) "/" FUNCTION TRIM(WS-AGENT) ".txn"
        DELIMITED BY SIZE INTO WS-OUT-PATH
    END-STRING
    OPEN OUTPUT OUT-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "SIM-GEN ERROR: cannot write " FUNCTION TRIM(WS-OUT-PATH) UPON SYSERR
        MOVE 2 TO RETURN-CODE
        STOP RUN
    END-IF
    ADD 1 TO WS-FILES

    MOVE SPACES TO INBOX-REC
    MOVE "H" TO HDR-REC-TYPE
    MOVE WS-AGENT TO HDR-AGENT-ID
    IF WS-FAULT = 2
        MOVE "OPERATOR" TO HDR-AGENT-ID
    END-IF
    MOVE WS-FILE-SEQ TO HDR-BATCH-SEQ
    MOVE WS-BUS-DATE TO HDR-BUS-DATE
    MOVE WS-OWN TO HDR-PRIMARY-ACCT
    IF WS-FAULT NOT = 1
        WRITE FD-OUT-REC FROM INBOX-REC
    END-IF

    MOVE 0 TO WS-SUM-MNY WS-HASH
    PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > DT-N
        MOVE DT-REC(WS-J) TO INBOX-REC
        *> The trailer counts every detail; a field with a letter adds nothing
        IF DTL-AMOUNT NUMERIC
            MOVE DTL-AMOUNT TO BX-MNY-V99
            ADD BX-MNY TO WS-SUM-MNY
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-ADD
        END-IF
        IF DTL-DR-ACCT NUMERIC
            ADD DTL-DR-ACCT TO WS-HASH
        END-IF
        IF DTL-CR-ACCT NUMERIC
            ADD DTL-CR-ACCT TO WS-HASH
        END-IF
        ADD 1 TO WS-TOTAL-DTL
        WRITE FD-OUT-REC FROM INBOX-REC
    END-PERFORM
    IF WS-FAULT = 7
        MOVE SPACES TO INBOX-REC
        MOVE "Z" TO INB-REC-TYPE
        WRITE FD-OUT-REC FROM INBOX-REC
    END-IF

    EVALUATE WS-FAULT
        WHEN 4
            ADD 1 TO DT-N
        WHEN 5
            ADD 1 TO WS-SUM-MNY
                ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
            END-ADD
        WHEN 6
            ADD 1 TO WS-HASH
    END-EVALUATE
    MOVE SPACES TO INBOX-REC
    MOVE "T" TO TRL-REC-TYPE
    MOVE DT-N TO TRL-DETAIL-COUNT
    *> A sum past 13 integer digits loses its first digit here (role 13)
    MOVE WS-SUM-MNY TO BX-MNY
    MOVE BX-MNY-V99 TO TRL-AMOUNT-SUM
    MOVE WS-HASH TO TRL-ACCT-HASH
    IF WS-FAULT NOT = 3
        WRITE FD-OUT-REC FROM INBOX-REC
    END-IF
    IF WS-FAULT = 12
        ADD 1 TO WS-TOTAL-DTL
        WRITE FD-OUT-REC FROM WS-LATE-REC
    END-IF
    CLOSE OUT-FILE
    .

*> A bounded subgrammar for tools/reduce.py. Draw once per slot, even
*> when omitted. Removing a sibling never renumbers a surviving detail.
*> H and P are fixed within one history. C and R use their references.
BUILD-STORY.
    MOVE "RESEARCHER" TO WS-AGENT
    MOVE 20000001 TO WS-OWN
    PERFORM START-FILE
    PERFORM VARYING ST-SLOT FROM 1 BY 1 UNTIL ST-SLOT > 20
        IF ST-SLOT = 5
            IF DT-N > 0 PERFORM WRITE-FILE END-IF
            MOVE "REVIEWER" TO WS-AGENT
            MOVE 20000003 TO WS-OWN
            PERFORM START-FILE
        END-IF
        MOVE 9 TO WS-RANGE
        PERFORM DRAW
        IF ST-MASK(ST-SLOT:1) = "1"
            MOVE "XFR" TO WS-TXN
            IF ST-SLOT = 1 MOVE "HLD" TO WS-TXN END-IF
            IF ST-SLOT = 3 MOVE "CAP" TO WS-TXN END-IF
            MOVE ST-SLOT TO WS-REF-NO
            PERFORM START-DTL
            MOVE WS-OWN TO DTL-DR-ACCT
            COMPUTE DTL-CR-ACCT = WS-OWN + 1
            EVALUATE ST-SLOT
                WHEN 1
                    MOVE "STORY-H" TO DTL-TXN-REF
                    COMPUTE DTL-EXPIRY-DATE = FUNCTION DATE-OF-INTEGER(WS-DAY-INT + 2)
                WHEN 2 WHEN 4
                    MOVE "STORY-P" TO DTL-TXN-REF
                WHEN 3
                    MOVE "STORY-H" TO DTL-TXN-REF
                    MOVE 29000000 TO DTL-DR-ACCT
                    MOVE WS-OWN TO DTL-CR-ACCT
            END-EVALUATE
            IF ST-SLOT NOT = 3
                COMPUTE WS-MNY ROUNDED MODE IS TRUNCATION = WS-R + 1
                    ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
                END-COMPUTE
                IF ST-SLOT = 2 OR 4 MOVE 7 TO WS-MNY END-IF
                PERFORM PUT-MNY
            END-IF
            PERFORM ADD-DTL
        END-IF
    END-PERFORM
    IF DT-N > 0 PERFORM WRITE-FILE END-IF
    .
