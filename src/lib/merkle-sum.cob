>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. MERKLE-SUM.
*> Pure-COBOL signed-balance Merkle Sum Tree (MST-SHA256, node format 2).
*> Commits every account balance into a binary SHA-256 sum tree whose root also
*> carries the exact trial balance sum (0.00).
*>
*> Operations (LK-OP):
*>   "B" : Build tree -> returns LK-ROOT-HASH, LK-MNY-ROOT-SUM, LK-DEPTH
*>   "P" : Build tree & extract proof for LK-TARGET-IDX (1..LK-LEAF-CNT)
*>   "V" : Verify single-leaf proof against LK-ROOT-HASH AND root_sum = 0.00
*>   "L" : Build with the format 1 node rule, only to replay old generations
*>
*> Format 1 hashed both child hashes with their total. The split was not bound,
*> so one root could prove to each of two depositors that the other held 0.
*> Format 2 hashes each child's own sum. Replay rebuilds the whole tree from the
*> master and never relied on the split; inclusion proofs did, so "P" and "V"
*> exist in format 2 only.
*>
*> A verified proof shows that one leaf is included in a tree that adds up to
*> 0.00. It does not show that assets exist or that nobody was left out.

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-SHA-MODE               PIC X(1) VALUE "M".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-ERR                PIC 9 VALUE 0.

01  WS-PAD-CNT                PIC 9(4) COMP-5 VALUE 1.
01  WS-DEPTH                  PIC 9(2) COMP-5 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-IDX4                   PIC 9(4) VALUE 0.
01  WS-LVL                    PIC 9(2) COMP-5 VALUE 0.
01  WS-CNT                    PIC 9(4) COMP-5 VALUE 0.
01  WS-PAIR                   PIC 9(4) COMP-5 VALUE 0.
01  WS-L-IDX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-R-IDX                  PIC 9(4) COMP-5 VALUE 0.
01  WS-TRACK                  PIC 9(4) COMP-5 VALUE 0.
01  WS-PARITY                 PIC 9(1) COMP-5 VALUE 0.
01  WS-LEGACY                 PIC 9 VALUE 0.
01  WS-SIDE-L                 PIC X(81) VALUE SPACES.
01  WS-SIDE-R                 PIC X(81) VALUE SPACES.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-BAL-SIGN-FMT           PIC S9(13)V99 SIGN LEADING SEPARATE.
01  WS-MNY-NORM               PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-MNY-CUR-SUM            PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-CUR-HASH               PIC X(64) VALUE SPACES.

01  WS-CUR-LVL-TBL.
    05 WS-CUR-NODE OCCURS 256 TIMES.
       10 WCN-HASH            PIC X(64).
       10 WCN-MNY-SUM         PIC S9(13)V99 COMP-3.

01  WS-NXT-LVL-TBL.
    05 WS-NXT-NODE OCCURS 256 TIMES.
       10 WNN-HASH            PIC X(64).
       10 WNN-MNY-SUM         PIC S9(13)V99 COMP-3.

LINKAGE SECTION.
01  LK-OP                     PIC X(1).
01  LK-LEAF-CNT               PIC 9(4) COMP-5.
01  LK-TARGET-IDX             PIC 9(4) COMP-5.
01  LK-LEAF-TBL.
    05 LK-LEAF-ITEM OCCURS 256 TIMES.
       10 LKL-ACCT-ID         PIC 9(8).
       10 LKL-AGENT-ID        PIC X(12).
       10 LKL-STATUS          PIC X(1).
       10 LKL-MNY-BAL         PIC S9(13)V99 COMP-3.
01  LK-DEPTH                  PIC 9(2) COMP-5.
01  LK-ROOT-HASH              PIC X(64).
01  LK-MNY-ROOT-SUM           PIC S9(13)V99 COMP-3.
01  LK-PROOF-TBL.
    05 LK-PROOF-STEP OCCURS 8 TIMES.
       10 LKP-DIR             PIC X(1).
       10 LKP-SIB-HASH        PIC X(64).
       10 LKP-SIB-MNY-SUM     PIC S9(13)V99 COMP-3.
01  LK-STATUS                 PIC 9.

PROCEDURE DIVISION USING LK-OP LK-LEAF-CNT LK-TARGET-IDX LK-LEAF-TBL
                         LK-DEPTH LK-ROOT-HASH LK-MNY-ROOT-SUM
                         LK-PROOF-TBL LK-STATUS.
MAIN-PARA.
    MOVE 1 TO LK-STATUS
    MOVE 0 TO WS-SIZE-ERR WS-LEGACY

    EVALUATE LK-OP
        WHEN "L"
            MOVE 1 TO WS-LEGACY
            PERFORM BUILD-MST
            IF WS-SIZE-ERR = 0
                MOVE 0 TO LK-STATUS
            END-IF
        WHEN "B"
            PERFORM BUILD-MST
            IF WS-SIZE-ERR = 0
                MOVE 0 TO LK-STATUS
            END-IF
        WHEN "P"
            IF LK-TARGET-IDX < 1 OR LK-TARGET-IDX > LK-LEAF-CNT
                GOBACK
            END-IF
            PERFORM BUILD-MST-WITH-PROOF
            IF WS-SIZE-ERR = 0
                MOVE 0 TO LK-STATUS
            END-IF
        WHEN "V"
            PERFORM VERIFY-MST-PROOF
        WHEN OTHER
            MOVE 1 TO LK-STATUS
    END-EVALUATE
    GOBACK.

INIT-LEAVES.
    MOVE 1 TO WS-PAD-CNT
    MOVE 0 TO WS-DEPTH
    PERFORM UNTIL WS-PAD-CNT >= LK-LEAF-CNT OR WS-PAD-CNT >= 256
        MULTIPLY WS-PAD-CNT BY 2 GIVING WS-PAD-CNT
        ADD 1 TO WS-DEPTH
    END-PERFORM
    IF WS-DEPTH = 0
        MOVE 2 TO WS-PAD-CNT
        MOVE 1 TO WS-DEPTH
    END-IF
    MOVE WS-DEPTH TO LK-DEPTH

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-PAD-CNT
        IF WS-I <= LK-LEAF-CNT
            MOVE LKL-MNY-BAL(WS-I) TO WS-MNY-NORM
            IF WS-MNY-NORM = 0
                MOVE 0 TO WS-MNY-NORM
            END-IF
            MOVE WS-MNY-NORM TO WS-BAL-SIGN-FMT WCN-MNY-SUM(WS-I)
            MOVE SPACES TO WS-SHA-DATA
            STRING "MST-LEAF|" LKL-ACCT-ID(WS-I) "|" WS-BAL-SIGN-FMT "|"
                   LKL-STATUS(WS-I) "|" LKL-AGENT-ID(WS-I)
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE 49 TO WS-SHA-LEN
            CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                WCN-HASH(WS-I) WS-SHA-ERR
        ELSE
            MOVE 0 TO WCN-MNY-SUM(WS-I)
            MOVE WS-I TO WS-IDX4
            MOVE SPACES TO WS-SHA-DATA
            STRING "MST-PAD|" WS-IDX4 DELIMITED BY SIZE INTO WS-SHA-DATA
            MOVE 12 TO WS-SHA-LEN
            CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                                WCN-HASH(WS-I) WS-SHA-ERR
        END-IF
    END-PERFORM
    .

BUILD-MST.
    IF LK-LEAF-CNT < 1 OR LK-LEAF-CNT > 256
        MOVE 1 TO WS-SIZE-ERR
        EXIT PARAGRAPH
    END-IF
    PERFORM INIT-LEAVES
    MOVE WS-PAD-CNT TO WS-CNT
    PERFORM VARYING WS-LVL FROM 1 BY 1 UNTIL WS-LVL > WS-DEPTH
        DIVIDE WS-CNT BY 2 GIVING WS-CNT
        PERFORM FOLD-ONE-LEVEL
    END-PERFORM
    MOVE WCN-HASH(1)    TO LK-ROOT-HASH
    MOVE WCN-MNY-SUM(1) TO LK-MNY-ROOT-SUM
    .

BUILD-MST-WITH-PROOF.
    IF LK-LEAF-CNT < 1 OR LK-LEAF-CNT > 256
        MOVE 1 TO WS-SIZE-ERR
        EXIT PARAGRAPH
    END-IF
    PERFORM INIT-LEAVES
    MOVE WS-PAD-CNT TO WS-CNT
    COMPUTE WS-TRACK = LK-TARGET-IDX - 1
    PERFORM VARYING WS-LVL FROM 1 BY 1 UNTIL WS-LVL > WS-DEPTH
        DIVIDE WS-TRACK BY 2 GIVING WS-PAIR REMAINDER WS-PARITY
        IF WS-PARITY = 0
            *> Current node is LEFT; sibling is RIGHT at (WS-TRACK + 2)
            MOVE "R"                      TO LKP-DIR(WS-LVL)
            MOVE WCN-HASH(WS-TRACK + 2)   TO LKP-SIB-HASH(WS-LVL)
            MOVE WCN-MNY-SUM(WS-TRACK + 2) TO LKP-SIB-MNY-SUM(WS-LVL)
        ELSE
            *> Current node is RIGHT; sibling is LEFT at (WS-TRACK)
            MOVE "L"                    TO LKP-DIR(WS-LVL)
            MOVE WCN-HASH(WS-TRACK)     TO LKP-SIB-HASH(WS-LVL)
            MOVE WCN-MNY-SUM(WS-TRACK)  TO LKP-SIB-MNY-SUM(WS-LVL)
        END-IF
        MOVE WS-PAIR TO WS-TRACK
        DIVIDE WS-CNT BY 2 GIVING WS-CNT
        PERFORM FOLD-ONE-LEVEL
    END-PERFORM
    MOVE WCN-HASH(1)    TO LK-ROOT-HASH
    MOVE WCN-MNY-SUM(1) TO LK-MNY-ROOT-SUM
    .

FOLD-ONE-LEVEL.
    PERFORM VARYING WS-PAIR FROM 1 BY 1 UNTIL WS-PAIR > WS-CNT
        COMPUTE WS-L-IDX = (WS-PAIR * 2) - 1
        COMPUTE WS-R-IDX = WS-L-IDX + 1
        ADD WCN-MNY-SUM(WS-L-IDX) WCN-MNY-SUM(WS-R-IDX)
            GIVING WNN-MNY-SUM(WS-PAIR)
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
        IF WS-LEGACY = 1
            MOVE WNN-MNY-SUM(WS-PAIR) TO WS-MNY-NORM
            PERFORM FORMAT-SIGNED
            MOVE SPACES TO WS-SHA-DATA
            STRING "MST-NODE|" WCN-HASH(WS-L-IDX) "|" WCN-HASH(WS-R-IDX) "|"
                   WS-BAL-SIGN-FMT
                DELIMITED BY SIZE INTO WS-SHA-DATA
            END-STRING
            MOVE 155 TO WS-SHA-LEN
        ELSE
            MOVE WCN-MNY-SUM(WS-L-IDX) TO WS-MNY-NORM
            PERFORM FORMAT-SIGNED
            STRING WCN-HASH(WS-L-IDX) "|" WS-BAL-SIGN-FMT DELIMITED BY SIZE INTO WS-SIDE-L
            MOVE WCN-MNY-SUM(WS-R-IDX) TO WS-MNY-NORM
            PERFORM FORMAT-SIGNED
            STRING WCN-HASH(WS-R-IDX) "|" WS-BAL-SIGN-FMT DELIMITED BY SIZE INTO WS-SIDE-R
            PERFORM BUILD-NODE-DATA
        END-IF
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN
                            WNN-HASH(WS-PAIR) WS-SHA-ERR
    END-PERFORM
    PERFORM VARYING WS-PAIR FROM 1 BY 1 UNTIL WS-PAIR > WS-CNT
        MOVE WS-NXT-NODE(WS-PAIR) TO WS-CUR-NODE(WS-PAIR)
    END-PERFORM
    .

FORMAT-SIGNED.
    IF WS-MNY-NORM = 0
        MOVE 0 TO WS-MNY-NORM
    END-IF
    MOVE WS-MNY-NORM TO WS-BAL-SIGN-FMT
    .

BUILD-NODE-DATA.
    MOVE SPACES TO WS-SHA-DATA
    STRING "MST-NODE2|" WS-SIDE-L "|" WS-SIDE-R DELIMITED BY SIZE INTO WS-SHA-DATA
    MOVE 173 TO WS-SHA-LEN
    .

VERIFY-MST-PROOF.
    IF LK-DEPTH < 1 OR LK-DEPTH > 8
        MOVE 1 TO LK-STATUS
        EXIT PARAGRAPH
    END-IF
    *> Target leaf is placed in LK-LEAF-ITEM(1)
    MOVE LKL-MNY-BAL(1) TO WS-MNY-NORM
    IF WS-MNY-NORM = 0
        MOVE 0 TO WS-MNY-NORM
    END-IF
    MOVE WS-MNY-NORM TO WS-BAL-SIGN-FMT WS-MNY-CUR-SUM
    MOVE SPACES TO WS-SHA-DATA
    STRING "MST-LEAF|" LKL-ACCT-ID(1) "|" WS-BAL-SIGN-FMT "|"
           LKL-STATUS(1) "|" LKL-AGENT-ID(1)
        DELIMITED BY SIZE INTO WS-SHA-DATA
    END-STRING
    MOVE 49 TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CUR-HASH WS-SHA-ERR

    PERFORM VARYING WS-LVL FROM 1 BY 1 UNTIL WS-LVL > LK-DEPTH
        MOVE WS-MNY-CUR-SUM TO WS-MNY-NORM
        PERFORM FORMAT-SIGNED
        STRING WS-CUR-HASH "|" WS-BAL-SIGN-FMT DELIMITED BY SIZE INTO WS-SIDE-L
        MOVE LKP-SIB-MNY-SUM(WS-LVL) TO WS-MNY-NORM
        PERFORM FORMAT-SIGNED
        STRING LKP-SIB-HASH(WS-LVL) "|" WS-BAL-SIGN-FMT DELIMITED BY SIZE INTO WS-SIDE-R
        EVALUATE LKP-DIR(WS-LVL)
            WHEN "R"
                PERFORM BUILD-NODE-DATA
            WHEN "L"
                MOVE WS-SIDE-L   TO WS-SHA-DATA
                MOVE WS-SIDE-R   TO WS-SIDE-L
                MOVE WS-SHA-DATA TO WS-SIDE-R
                PERFORM BUILD-NODE-DATA
            WHEN OTHER
                MOVE 1 TO WS-SIZE-ERR
                EXIT PERFORM
        END-EVALUATE
        ADD LKP-SIB-MNY-SUM(WS-LVL) TO WS-MNY-CUR-SUM
            ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
        END-ADD
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-CUR-HASH WS-SHA-ERR
    END-PERFORM

    MOVE WS-MNY-CUR-SUM TO LK-MNY-ROOT-SUM
    *> Both the root hash and a root sum of exactly 0.00 are required
    IF WS-SIZE-ERR = 0 AND WS-CUR-HASH = LK-ROOT-HASH AND WS-MNY-CUR-SUM = 0
        MOVE 0 TO LK-STATUS
    ELSE
        MOVE 1 TO LK-STATUS
    END-IF
    .
