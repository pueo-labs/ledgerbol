>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-MERKLE.
*> Pure-COBOL unit tests for Maxwell Signed-Balance Merkle Sum Trees (MERKLE-SUM).

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-OP                     PIC X(1) VALUE "B".
01  WS-LEAF-CNT               PIC 9(4) COMP-5 VALUE 4.
01  WS-TARGET-IDX             PIC 9(4) COMP-5 VALUE 1.
01  WS-LEAF-TBL.
    05 WS-LEAF-ITEM OCCURS 256 TIMES.
       10 WL-ACCT-ID          PIC 9(8).
       10 WL-AGENT-ID         PIC X(12).
       10 WL-STATUS           PIC X(1).
       10 WL-MNY-BAL          PIC S9(13)V99 COMP-3.
01  WS-SINGLE-TBL.
    05 WS-SINGLE-ITEM OCCURS 256 TIMES.
       10 WS-S-ACCT-ID        PIC 9(8).
       10 WS-S-AGENT-ID       PIC X(12).
       10 WS-S-STATUS         PIC X(1).
       10 WS-S-MNY-BAL        PIC S9(13)V99 COMP-3.
01  WS-DEPTH                  PIC 9(2) COMP-5 VALUE 0.
01  WS-ROOT-HASH              PIC X(64) VALUE SPACES.
01  WS-MNY-ROOT-SUM           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-PROOF-TBL.
    05 WS-PROOF-STEP OCCURS 8 TIMES.
       10 WP-DIR              PIC X(1).
       10 WP-SIB-HASH         PIC X(64).
       10 WP-SIB-MNY-SUM      PIC S9(13)V99 COMP-3.
01  WS-STAT                   PIC 9 VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-I                      PIC 9(2) COMP-5 VALUE 0.
01  WS-SAVED-CH               PIC X(1) VALUE SPACE.
01  WS-SIZE-ERR               PIC 9 VALUE 0.

01  WS-F-MODE                 PIC X(1) VALUE "M".
01  WS-F-DATA                 PIC X(4096) VALUE SPACES.
01  WS-F-LEN                  PIC 9(6) COMP-5 VALUE 0.
01  WS-F-ERR                  PIC 9 VALUE 0.
01  WS-F-A                    PIC X(64) VALUE SPACES.
01  WS-F-B                    PIC X(64) VALUE SPACES.
01  WS-F-NODE                 PIC X(64) VALUE SPACES.
01  WS-F-ACCEPTED             PIC 9 VALUE 0.
01  WS-F-LAST                 PIC 9 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    *> Construct balanced 4-account ledger (+1000, -400, -350, -250 => sum = 0.00)
    MOVE 10000000 TO WL-ACCT-ID(1)
    MOVE "SYSTEM" TO WL-AGENT-ID(1)
    MOVE "A"      TO WL-STATUS(1)
    MOVE 1000.00  TO WL-MNY-BAL(1)

    MOVE 20000001 TO WL-ACCT-ID(2)
    MOVE "RESEARCHER" TO WL-AGENT-ID(2)
    MOVE "A"      TO WL-STATUS(2)
    MOVE -400.00  TO WL-MNY-BAL(2)

    MOVE 20000002 TO WL-ACCT-ID(3)
    MOVE "CODER"  TO WL-AGENT-ID(3)
    MOVE "A"      TO WL-STATUS(3)
    MOVE -350.00  TO WL-MNY-BAL(3)

    MOVE 30000000 TO WL-ACCT-ID(4)
    MOVE "SYSTEM" TO WL-AGENT-ID(4)
    MOVE "A"      TO WL-STATUS(4)
    MOVE -250.00  TO WL-MNY-BAL(4)

    *> 1. Build root and verify sum = 0.00
    MOVE "B" TO WS-OP
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT = 0 AND WS-MNY-ROOT-SUM = 0 AND WS-DEPTH = 2
        DISPLAY "PASS: Maxwell Merkle Sum Tree built (depth=2, sum=0.00, root="
                WS-ROOT-HASH(1:16) "...)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Merkle Sum Tree build failed"
        ADD 1 TO WS-FAIL
    END-IF

    *> 2. Generate & verify inclusion proof for all 4 leaves
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 4
        MOVE "P" TO WS-OP
        MOVE WS-I TO WS-TARGET-IDX
        CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                                WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                                WS-PROOF-TBL WS-STAT
        MOVE WS-LEAF-ITEM(WS-I) TO WS-SINGLE-ITEM(1)
        MOVE "V" TO WS-OP
        CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-SINGLE-TBL
                                WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                                WS-PROOF-TBL WS-STAT
        IF WS-STAT = 0
            DISPLAY "PASS: Inclusion + 0.00 sum proof verified for leaf " WS-I
            ADD 1 TO WS-PASS
        ELSE
            DISPLAY "FAIL: Proof failed for leaf " WS-I
            ADD 1 TO WS-FAIL
        END-IF
    END-PERFORM

    *> 3. Negative: 1-cent balance lie on leaf 2
    MOVE "P" TO WS-OP
    MOVE 2 TO WS-TARGET-IDX
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    MOVE WS-LEAF-ITEM(2) TO WS-SINGLE-ITEM(1)
    ADD 0.01 TO WS-S-MNY-BAL(1)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    MOVE "V" TO WS-OP
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-SINGLE-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected 1-cent balance lie in Merkle Sum proof"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted 1-cent balance lie!"
        ADD 1 TO WS-FAIL
    END-IF

    *> 4. Negative: Tampered sibling hash
    MOVE WS-LEAF-ITEM(2) TO WS-SINGLE-ITEM(1)
    MOVE WP-SIB-HASH(1)(1:1) TO WS-SAVED-CH
    IF WS-SAVED-CH = "0"
        MOVE "1" TO WP-SIB-HASH(1)(1:1)
    ELSE
        MOVE "0" TO WP-SIB-HASH(1)(1:1)
    END-IF
    MOVE "V" TO WS-OP
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-SINGLE-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    MOVE WS-SAVED-CH TO WP-SIB-HASH(1)(1:1)
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected tampered sibling hash in Merkle Sum proof"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted tampered sibling hash!"
        ADD 1 TO WS-FAIL
    END-IF

    *> 5. Negative: Unbalanced ledger (sum = +0.01 != 0.00) must fail
    ADD 0.01 TO WL-MNY-BAL(1)
        ON SIZE ERROR MOVE 1 TO WS-SIZE-ERR
    END-ADD
    MOVE "P" TO WS-OP
    MOVE 2 TO WS-TARGET-IDX
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    MOVE WS-LEAF-ITEM(2) TO WS-SINGLE-ITEM(1)
    MOVE "V" TO WS-OP
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-SINGLE-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected proof against unbalanced (+0.01) Merkle Sum Root"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted proof against unbalanced root!"
        ADD 1 TO WS-FAIL
    END-IF

    PERFORM SPLIT-FORGERY

    DISPLAY "TEST-MERKLE SUMMARY: pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0 OR WS-SIZE-ERR > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.

SPLIT-FORGERY.
    *> 6. Vault holds 400.00 but two depositors are owed 400.00 each. The forger
    *> publishes one root and tells each depositor that the other one holds 0.
    MOVE 20000001 TO WL-ACCT-ID(1)
    MOVE "ALICE"  TO WL-AGENT-ID(1)
    MOVE -400.00  TO WL-MNY-BAL(1)
    MOVE 20000002 TO WL-ACCT-ID(2)
    MOVE "BOB"    TO WL-AGENT-ID(2)
    MOVE 0        TO WL-MNY-BAL(2)
    MOVE 10000000 TO WL-ACCT-ID(3)
    MOVE "SYSTEM" TO WL-AGENT-ID(3)
    MOVE 400.00   TO WL-MNY-BAL(3)
    MOVE 0        TO WL-MNY-BAL(4)
    *> Leaf hashes of the true claims: ALICE -400.00 (WS-F-A), BOB -400.00 (WS-F-B)
    MOVE "MST-LEAF|20000001|-000000000040000|A|ALICE       " TO WS-F-DATA
    MOVE 49 TO WS-F-LEN
    CALL "SHA256" USING WS-F-MODE WS-F-DATA WS-F-LEN WS-F-A WS-F-ERR
    MOVE "MST-LEAF|20000002|-000000000040000|A|BOB         " TO WS-F-DATA
    CALL "SHA256" USING WS-F-MODE WS-F-DATA WS-F-LEN WS-F-B WS-F-ERR
    *> The right half (vault, empty account) comes from an honest proof
    MOVE "P" TO WS-OP
    MOVE 1 TO WS-TARGET-IDX
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT

    *> 6a. Format 1 node: the total -400.00 fits both stories, so it must be refused
    MOVE SPACES TO WS-F-DATA
    STRING "MST-NODE|" WS-F-A "|" WS-F-B "|-000000000040000" DELIMITED BY SIZE INTO WS-F-DATA
    MOVE 155 TO WS-F-LEN
    CALL "SHA256" USING WS-F-MODE WS-F-DATA WS-F-LEN WS-F-NODE WS-F-ERR
    MOVE SPACES TO WS-F-DATA
    STRING "MST-NODE|" WS-F-NODE "|" WP-SIB-HASH(2) "|+000000000000000"
        DELIMITED BY SIZE INTO WS-F-DATA
    CALL "SHA256" USING WS-F-MODE WS-F-DATA WS-F-LEN WS-ROOT-HASH WS-F-ERR
    PERFORM ASK-BOTH-DEPOSITORS
    IF WS-F-ACCEPTED = 0
        DISPLAY "PASS: Refused both split-sum proofs built with the format 1 node rule"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted a format 1 split-sum proof"
        ADD 1 TO WS-FAIL
    END-IF

    *> 6b. Format 2 node: the forger must commit to one story, and BOB sees it
    MOVE SPACES TO WS-F-DATA
    STRING "MST-NODE2|" WS-F-A "|-000000000040000|" WS-F-B "|+000000000000000"
        DELIMITED BY SIZE INTO WS-F-DATA
    MOVE 173 TO WS-F-LEN
    CALL "SHA256" USING WS-F-MODE WS-F-DATA WS-F-LEN WS-F-NODE WS-F-ERR
    MOVE SPACES TO WS-F-DATA
    STRING "MST-NODE2|" WS-F-NODE "|-000000000040000|" WP-SIB-HASH(2) "|+000000000040000"
        DELIMITED BY SIZE INTO WS-F-DATA
    CALL "SHA256" USING WS-F-MODE WS-F-DATA WS-F-LEN WS-ROOT-HASH WS-F-ERR
    PERFORM ASK-BOTH-DEPOSITORS
    IF WS-F-ACCEPTED = 1 AND WS-F-LAST = 1
        DISPLAY "PASS: One root cannot tell two depositors that the other holds 0.00"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Split-sum forgery accepted by " WS-F-ACCEPTED " depositors"
        ADD 1 TO WS-FAIL
    END-IF
    .

ASK-BOTH-DEPOSITORS.
    MOVE 0 TO WS-F-ACCEPTED WS-F-LAST
    MOVE "V" TO WS-OP
    MOVE WS-LEAF-ITEM(1) TO WS-SINGLE-ITEM(1)
    MOVE "R"    TO WP-DIR(1)
    MOVE WS-F-B TO WP-SIB-HASH(1)
    MOVE 0      TO WP-SIB-MNY-SUM(1)
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-SINGLE-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT = 0
        ADD 1 TO WS-F-ACCEPTED
        MOVE 1 TO WS-F-LAST
    END-IF
    MOVE WS-LEAF-ITEM(2) TO WS-SINGLE-ITEM(1)
    MOVE -400.00 TO WS-S-MNY-BAL(1)
    MOVE "L"    TO WP-DIR(1)
    MOVE WS-F-A TO WP-SIB-HASH(1)
    CALL "MERKLE-SUM" USING WS-OP WS-LEAF-CNT WS-TARGET-IDX WS-SINGLE-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT = 0
        ADD 1 TO WS-F-ACCEPTED
        MOVE 2 TO WS-F-LAST
    END-IF
    .
