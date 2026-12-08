>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. TEST-PQ.
*> Pure-COBOL unit tests for L-LMS-SHA256 post-quantum signatures (PQ-LMS).
*> Proves: deterministic keygen, valid sign/verify across leaves, and strict
*> rejection on tampered message, tampered WOTS chain, tampered auth path,
*> wrong leaf index, and wrong public root.

DATA DIVISION.
WORKING-STORAGE SECTION.
01  WS-OP                     PIC X(1) VALUE "K".
01  WS-SEED-HEX               PIC X(64) VALUE
    "4c4544474552424f4c2d50512d534545442d3030303030303030303030303031".
01  WS-HEIGHT                 PIC 9(2) COMP-5 VALUE 2.
01  WS-LEAF-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-MSG-HASH               PIC X(64) VALUE
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad".
01  WS-PUB-ROOT               PIC X(64) VALUE SPACES.
01  WS-PUB-ROOT-2             PIC X(64) VALUE SPACES.
01  WS-BAD-MSG                PIC X(64) VALUE SPACES.
01  WS-BAD-ROOT               PIC X(64) VALUE SPACES.
01  WS-SIG-TBL.
    05 WS-SIG-ITEM            PIC X(64) OCCURS 133 TIMES.
01  WS-AUTH-TBL.
    05 WS-AUTH-ITEM           PIC X(64) OCCURS 10 TIMES.
01  WS-STAT                   PIC 9 VALUE 0.
01  WS-PASS                   PIC 9(4) VALUE 0.
01  WS-FAIL                   PIC 9(4) VALUE 0.
01  WS-SAVED-CH               PIC X(1) VALUE SPACE.

PROCEDURE DIVISION.
MAIN-PARA.
    *> 1. Deterministic Keygen (height=2 => 4 one-time leaves)
    MOVE "K" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    IF WS-STAT = 0 AND WS-PUB-ROOT NOT = SPACES
        DISPLAY "PASS: L-LMS-SHA256 keygen (h=2) root=" WS-PUB-ROOT(1:16) "..."
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Keygen failed"
        ADD 1 TO WS-FAIL
    END-IF

    *> 2. Sign with leaf 0 and verify
    MOVE "S" TO WS-OP
    MOVE 0 TO WS-LEAF-IDX
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT-2 WS-SIG-TBL WS-AUTH-TBL WS-STAT
    IF WS-STAT = 0 AND WS-PUB-ROOT-2 = WS-PUB-ROOT
        DISPLAY "PASS: Sign leaf 0 matches keygen public root"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Sign leaf 0 root mismatch"
        ADD 1 TO WS-FAIL
    END-IF

    MOVE "V" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    IF WS-STAT = 0
        DISPLAY "PASS: Verify valid signature (leaf 0)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Valid signature (leaf 0) rejected"
        ADD 1 TO WS-FAIL
    END-IF

    *> 3. Negative: Tampered message digest (1 hex char flipped)
    MOVE WS-MSG-HASH TO WS-BAD-MSG
    MOVE "c" TO WS-BAD-MSG(1:1)
    MOVE "V" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-BAD-MSG WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected tampered message digest"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted tampered message digest!"
        ADD 1 TO WS-FAIL
    END-IF

    *> 4. Negative: Tampered WOTS signature chain element
    MOVE WS-SIG-ITEM(10)(1:1) TO WS-SAVED-CH
    IF WS-SAVED-CH = "0"
        MOVE "1" TO WS-SIG-ITEM(10)(1:1)
    ELSE
        MOVE "0" TO WS-SIG-ITEM(10)(1:1)
    END-IF
    MOVE "V" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    MOVE WS-SAVED-CH TO WS-SIG-ITEM(10)(1:1)
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected tampered WOTS chain value"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted tampered WOTS chain value!"
        ADD 1 TO WS-FAIL
    END-IF

    *> 5. Negative: Tampered Merkle auth path sibling
    MOVE WS-AUTH-ITEM(1)(1:1) TO WS-SAVED-CH
    IF WS-SAVED-CH = "0"
        MOVE "1" TO WS-AUTH-ITEM(1)(1:1)
    ELSE
        MOVE "0" TO WS-AUTH-ITEM(1)(1:1)
    END-IF
    MOVE "V" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    MOVE WS-SAVED-CH TO WS-AUTH-ITEM(1)(1:1)
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected tampered Merkle authentication path"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted tampered auth path!"
        ADD 1 TO WS-FAIL
    END-IF

    *> 6. Negative: Wrong leaf index (replay signature at leaf 1)
    MOVE 1 TO WS-LEAF-IDX
    MOVE "V" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected wrong leaf index"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted wrong leaf index!"
        ADD 1 TO WS-FAIL
    END-IF

    *> 7. Sign & verify with rightmost leaf (leaf 3, both parity bits = 1)
    MOVE 3 TO WS-LEAF-IDX
    MOVE "S" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT-2 WS-SIG-TBL WS-AUTH-TBL WS-STAT
    MOVE "V" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    IF WS-STAT = 0
        DISPLAY "PASS: Sign & verify rightmost leaf (leaf 3)"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Failed verify on leaf 3"
        ADD 1 TO WS-FAIL
    END-IF

    *> 8. Negative: Wrong public root
    MOVE WS-PUB-ROOT TO WS-BAD-ROOT
    IF WS-BAD-ROOT(1:1) = "0"
        MOVE "1" TO WS-BAD-ROOT(1:1)
    ELSE
        MOVE "0" TO WS-BAD-ROOT(1:1)
    END-IF
    MOVE "V" TO WS-OP
    CALL "PQ-LMS" USING WS-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-BAD-ROOT WS-SIG-TBL WS-AUTH-TBL WS-STAT
    IF WS-STAT NOT = 0
        DISPLAY "PASS: Rejected wrong public key root"
        ADD 1 TO WS-PASS
    ELSE
        DISPLAY "FAIL: Accepted wrong public key root!"
        ADD 1 TO WS-FAIL
    END-IF

    DISPLAY "TEST-PQ SUMMARY: pass=" WS-PASS " fail=" WS-FAIL
    IF WS-FAIL > 0
        MOVE 1 TO RETURN-CODE
    ELSE
        MOVE 0 TO RETURN-CODE
    END-IF
    STOP RUN.
