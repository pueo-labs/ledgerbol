>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-PROVE.
*> Pure-COBOL Maxwell Merkle Sum Tree publisher, inclusion proof generator,
*> and standalone light inclusion verifier.
*> Usage:
*>   bin/ledgerbol-prove ROOT [gen4]
*>   bin/ledgerbol-prove PROVE <acct-id> <out-proof-file> [gen4]
*>   bin/ledgerbol-prove VERIFY <expected-root-hex> <proof-file>

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT CTRL-FILE ASSIGN TO "master/control.dat"
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MAST-FILE ASSIGN TO WS-MAST-PATH
        ORGANIZATION IS RECORD SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT MERK-FILE ASSIGN TO WS-MERK-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT PROOF-FILE ASSIGN TO WS-PROOF-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  CTRL-FILE.
COPY "ctrl-rec.cpy".

FD  MAST-FILE.
COPY "mast-rec.cpy".

FD  MERK-FILE.
01  MERK-REC                  PIC X(160).

FD  PROOF-FILE.
01  PROOF-REC                 PIC X(160).

WORKING-STORAGE SECTION.
01  WS-CMD                    PIC X(512) VALUE SPACES.
01  WS-OP                     PIC X(16) VALUE SPACES.
01  WS-A1                     PIC X(128) VALUE SPACES.
01  WS-A2                     PIC X(256) VALUE SPACES.
01  WS-A3                     PIC X(32) VALUE SPACES.
01  WS-A4                     PIC X(32) VALUE SPACES.
01  WS-LINES                  PIC 9(4) COMP-5 VALUE 0.
01  WS-LINE-X                 PIC X(160) VALUE SPACES.
01  WS-ROOT-REC               PIC X(160) VALUE SPACES.
01  WS-BAD                    PIC 9 VALUE 0.

01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-GEN                    PIC 9(4) VALUE 0.
01  WS-GEN-STR                PIC 9(4) VALUE 0.
01  WS-MAST-PATH              PIC X(64) VALUE SPACES.
01  WS-MERK-PATH              PIC X(64) VALUE SPACES.
01  WS-PROOF-PATH             PIC X(256) VALUE SPACES.

01  WS-MST-OP                 PIC X(1) VALUE "B".
01  WS-OLD-PROOF              PIC 9 VALUE 0.
01  WS-PUB-LINES              PIC 9(4) COMP-5 VALUE 0.
01  WS-PUB-REC                PIC X(160) VALUE SPACES.
01  WS-LEAF-CNT               PIC 9(4) COMP-5 VALUE 0.
01  WS-LEAF-CNT-D             PIC 9(4) VALUE 0.
01  WS-TARGET-IDX             PIC 9(4) COMP-5 VALUE 0.
01  WS-TARGET-ACCT            PIC 9(8) VALUE 0.
01  WS-LEAF-TBL.
    05 WS-LEAF-ITEM OCCURS 256 TIMES.
       10 WL-ACCT-ID          PIC 9(8).
       10 WL-AGENT-ID         PIC X(12).
       10 WL-STATUS           PIC X(1).
       10 WL-MNY-BAL          PIC S9(13)V99 COMP-3.
01  WS-DEPTH                  PIC 9(2) COMP-5 VALUE 0.
01  WS-DEPTH-D                PIC 9(2) VALUE 0.
01  WS-ROOT-HASH              PIC X(64) VALUE SPACES.
01  WS-MNY-ROOT-SUM           PIC S9(13)V99 COMP-3 VALUE 0.
01  WS-PROOF-TBL.
    05 WS-PROOF-STEP OCCURS 8 TIMES.
       10 WP-DIR              PIC X(1).
       10 WP-SIB-HASH         PIC X(64).
       10 WP-SIB-MNY-SUM      PIC S9(13)V99 COMP-3.
01  WS-STAT                   PIC 9 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-BAL-RAW                PIC X(16) VALUE SPACES.
01  WS-BAL-FMT REDEFINES WS-BAL-RAW
                              PIC S9(13)V99 SIGN LEADING SEPARATE.
01  WS-MNY-TMP                PIC S9(13)V99 COMP-3 VALUE 0.

PROCEDURE DIVISION.
MAIN-PARA.
    ACCEPT WS-CMD FROM COMMAND-LINE
    UNSTRING FUNCTION TRIM(WS-CMD) DELIMITED BY ALL SPACE
        INTO WS-OP WS-A1 WS-A2 WS-A3 WS-A4
    END-UNSTRING
    IF WS-A4 NOT = SPACES OR WS-A2(256:1) NOT = SPACE
        PERFORM USAGE-STOP
    END-IF

    EVALUATE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-OP))
        WHEN "ROOT"   PERFORM DO-ROOT
        WHEN "PROVE"  PERFORM DO-PROVE
        WHEN "VERIFY" PERFORM DO-VERIFY
        WHEN OTHER
            PERFORM USAGE-STOP
    END-EVALUATE
    STOP RUN.

USAGE-STOP.
    DISPLAY "USAGE: ledgerbol-prove ROOT [gen4] | PROVE <acct8> <new-file> [gen4] | VERIFY <root> <file>"
    MOVE 2 TO RETURN-CODE
    STOP RUN.

LOAD-MASTER-FOR-GEN.
    OPEN INPUT CTRL-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "PROVE ERROR: Cannot open master/control.dat"
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    READ CTRL-FILE
        AT END
            DISPLAY "PROVE ERROR: Empty master/control.dat"
            CLOSE CTRL-FILE
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-READ
    CLOSE CTRL-FILE
    MOVE CTRL-GEN-NUM TO WS-GEN

    IF WS-A3 NOT = SPACES
        IF WS-A3(1:4) IS NOT NUMERIC OR WS-A3(5:) NOT = SPACES
            PERFORM USAGE-STOP
        END-IF
        MOVE WS-A3(1:4) TO WS-GEN
    END-IF
    MOVE WS-GEN TO WS-GEN-STR
    MOVE SPACES TO WS-MAST-PATH WS-MERK-PATH
    STRING "master/master.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MAST-PATH
    STRING "master/merkle.g" WS-GEN-STR DELIMITED BY SIZE INTO WS-MERK-PATH

    OPEN INPUT MAST-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "PROVE ERROR: Cannot open " FUNCTION TRIM(WS-MAST-PATH)
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    MOVE 0 TO WS-EOF WS-LEAF-CNT
    PERFORM UNTIL WS-EOF = 1
        READ MAST-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                IF WS-LEAF-CNT >= 256
                    DISPLAY "PROVE ERROR: Master exceeds 256-account Merkle cap"
                    CLOSE MAST-FILE
                    MOVE 1 TO RETURN-CODE
                    STOP RUN
                END-IF
                ADD 1 TO WS-LEAF-CNT
                MOVE MAST-ACCT-ID  TO WL-ACCT-ID(WS-LEAF-CNT)
                MOVE MAST-AGENT-ID TO WL-AGENT-ID(WS-LEAF-CNT)
                MOVE MAST-STATUS   TO WL-STATUS(WS-LEAF-CNT)
                MOVE MAST-BALANCE  TO WL-MNY-BAL(WS-LEAF-CNT)
        END-READ
        IF WS-FSTAT(1:1) > "1"
            DISPLAY "PROVE ERROR: Cannot read " FUNCTION TRIM(WS-MAST-PATH)
                    " (status=" WS-FSTAT ")"
            MOVE 1 TO RETURN-CODE
            STOP RUN
        END-IF
    END-PERFORM
    CLOSE MAST-FILE
    MOVE WS-LEAF-CNT TO WS-LEAF-CNT-D
    .

DO-ROOT.
    IF WS-A2 NOT = SPACES OR WS-A1(33:) NOT = SPACES
        PERFORM USAGE-STOP
    END-IF
    MOVE WS-A1 TO WS-A3
    PERFORM LOAD-MASTER-FOR-GEN
    MOVE "B" TO WS-MST-OP
    CALL "MERKLE-SUM" USING WS-MST-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT NOT = 0 OR WS-MNY-ROOT-SUM NOT = 0
        DISPLAY "PROVE ROOT FAIL: Trial balance sum nonzero (" WS-MNY-ROOT-SUM ")"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM READ-PUBLISHED-ROOT
    IF WS-PUB-LINES > 0
        IF WS-PUB-LINES > 1 OR WS-PUB-REC NOT = WS-ROOT-REC
            PERFORM REFUSE-OTHER-ROOT
            EXIT PARAGRAPH
        END-IF
    ELSE
        *> A root in the middle of an older history would leave a gap after it
        IF WS-GEN NOT = CTRL-GEN-NUM
            DISPLAY "NOT PUBLISHED: g" WS-GEN-STR " is not the latest generation. Root computed only:"
            DISPLAY "  MST-RTV2: " WS-ROOT-HASH
            MOVE 0 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
        OPEN OUTPUT MERK-FILE
        IF WS-FSTAT = "00"
            WRITE MERK-REC FROM WS-ROOT-REC
            IF WS-FSTAT NOT = "00" MOVE 1 TO WS-BAD END-IF
            CLOSE MERK-FILE
        END-IF
        IF WS-FSTAT NOT = "00" OR WS-BAD = 1
            DISPLAY "PROVE ERROR: Cannot write " FUNCTION TRIM(WS-MERK-PATH)
            MOVE 1 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF

    DISPLAY "MERKLE-SUM ROOT (g" WS-GEN-STR "): depth=" WS-DEPTH-D
            " leaves=" WS-LEAF-CNT-D " sum=" WS-BAL-FMT
    DISPLAY "  MST-ROOT: " WS-ROOT-HASH
    MOVE 0 TO RETURN-CODE
    .

READ-PUBLISHED-ROOT.
    *> A committed close sealed this file: compare all of it, never replace it.
    *> WS-PUB-LINES = 0 only when the file does not exist.
    MOVE WS-DEPTH TO WS-DEPTH-D
    MOVE WS-MNY-ROOT-SUM TO WS-BAL-FMT
    MOVE SPACES TO WS-ROOT-REC WS-PUB-REC
    STRING "MST-RTV2|" WS-GEN-STR "|" WS-DEPTH-D "|" WS-LEAF-CNT-D "|"
           WS-BAL-FMT "|" WS-ROOT-HASH
        DELIMITED BY SIZE INTO WS-ROOT-REC
    END-STRING
    MOVE 0 TO WS-PUB-LINES
    OPEN INPUT MERK-FILE
    IF WS-FSTAT = "35"
        EXIT PARAGRAPH
    END-IF
    IF WS-FSTAT = "00"
        PERFORM UNTIL WS-FSTAT NOT = "00" OR WS-PUB-LINES > 1
            READ MERK-FILE
                AT END CONTINUE
                NOT AT END
                    ADD 1 TO WS-PUB-LINES
                    IF WS-PUB-LINES = 1 MOVE MERK-REC TO WS-PUB-REC END-IF
            END-READ
        END-PERFORM
        IF WS-FSTAT NOT = "10" MOVE 2 TO WS-PUB-LINES END-IF
        CLOSE MERK-FILE
    END-IF
    *> Present but empty or unreadable is not the same as absent
    IF WS-PUB-LINES = 0 MOVE 2 TO WS-PUB-LINES END-IF
    .

REFUSE-OTHER-ROOT.
    IF WS-PUB-REC(1:9) = "MST-ROOT|"
        DISPLAY "PROVE ERROR: g" WS-GEN-STR " published a format 1 root, which cannot"
                " support inclusion proofs. Close a new generation first."
    ELSE
        DISPLAY "PROVE ERROR: master.g" WS-GEN-STR " does not match its published root"
    END-IF
    MOVE 1 TO RETURN-CODE
    .

DO-PROVE.
    IF WS-A1(1:8) IS NOT NUMERIC OR WS-A1(9:) NOT = SPACES OR WS-A2 = SPACES
        PERFORM USAGE-STOP
    END-IF
    MOVE WS-A1(1:8) TO WS-TARGET-ACCT
    MOVE FUNCTION TRIM(WS-A2) TO WS-PROOF-PATH
    PERFORM LOAD-MASTER-FOR-GEN

    MOVE 0 TO WS-TARGET-IDX
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-LEAF-CNT
        IF WL-ACCT-ID(WS-I) = WS-TARGET-ACCT
            MOVE WS-I TO WS-TARGET-IDX
            EXIT PERFORM
        END-IF
    END-PERFORM
    IF WS-TARGET-IDX = 0
        DISPLAY "PROVE ERROR: Account " WS-TARGET-ACCT " not found"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    MOVE "P" TO WS-MST-OP
    CALL "MERKLE-SUM" USING WS-MST-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT NOT = 0
        DISPLAY "PROVE ERROR: Merkle Sum proof build failed"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    PERFORM READ-PUBLISHED-ROOT
    IF WS-PUB-LINES > 1 OR (WS-PUB-LINES = 1 AND WS-PUB-REC NOT = WS-ROOT-REC)
        PERFORM REFUSE-OTHER-ROOT
        EXIT PARAGRAPH
    END-IF

    *> Only a new file outside master/ is written
    MOVE 0 TO WS-LINES
    INSPECT WS-PROOF-PATH TALLYING WS-LINES FOR ALL "master/"
    IF WS-LINES > 0
        DISPLAY "PROVE ERROR: proofs are not written into master/"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    OPEN INPUT PROOF-FILE
    IF WS-FSTAT NOT = "35"
        IF WS-FSTAT(1:1) = "0" CLOSE PROOF-FILE END-IF
        DISPLAY "PROVE ERROR: " FUNCTION TRIM(WS-PROOF-PATH)
                " exists or cannot be created; name a new file"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    OPEN OUTPUT PROOF-FILE
    IF WS-FSTAT(1:1) NOT = "0"
        PERFORM PROOF-WRITE-FAILED
        EXIT PARAGRAPH
    END-IF
    MOVE SPACES TO PROOF-REC
    STRING "PRF-HD2|" WS-GEN-STR "|" WS-DEPTH-D "|" WS-ROOT-HASH
        DELIMITED BY SIZE INTO PROOF-REC
    END-STRING
    WRITE PROOF-REC
    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-BAD END-IF

    MOVE WL-MNY-BAL(WS-TARGET-IDX) TO WS-BAL-FMT
    MOVE SPACES TO PROOF-REC
    STRING "PRF-LEAF|" WL-ACCT-ID(WS-TARGET-IDX) "|" WS-BAL-FMT "|"
           WL-STATUS(WS-TARGET-IDX) "|" WL-AGENT-ID(WS-TARGET-IDX)
        DELIMITED BY SIZE INTO PROOF-REC
    END-STRING
    WRITE PROOF-REC
    IF WS-FSTAT NOT = "00" MOVE 1 TO WS-BAD END-IF

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-DEPTH
        MOVE WP-SIB-MNY-SUM(WS-I) TO WS-BAL-FMT
        MOVE SPACES TO PROOF-REC
        STRING "PRF-STEP|" WP-DIR(WS-I) "|" WS-BAL-FMT "|" WP-SIB-HASH(WS-I)
            DELIMITED BY SIZE INTO PROOF-REC
        END-STRING
        WRITE PROOF-REC
        IF WS-FSTAT NOT = "00" MOVE 1 TO WS-BAD END-IF
    END-PERFORM
    CLOSE PROOF-FILE
    IF WS-BAD = 1 OR WS-FSTAT(1:1) NOT = "0"
        PERFORM PROOF-WRITE-FAILED
        EXIT PARAGRAPH
    END-IF

    DISPLAY "PROVE OK: Wrote O(log N) inclusion proof for acct " WS-TARGET-ACCT
            " (" WS-DEPTH-D " hashes) -> " FUNCTION TRIM(WS-PROOF-PATH)
    MOVE 0 TO RETURN-CODE
    .

PROOF-WRITE-FAILED.
    DISPLAY "PROVE ERROR: Cannot write " FUNCTION TRIM(WS-PROOF-PATH)
            " (status=" WS-FSTAT ")"
    MOVE 1 TO RETURN-CODE
    .

DO-VERIFY.
    IF WS-A2 = SPACES OR WS-A3 NOT = SPACES OR WS-A1(65:) NOT = SPACES
        PERFORM USAGE-STOP
    END-IF
    MOVE FUNCTION TRIM(WS-A1) TO WS-ROOT-HASH
    MOVE FUNCTION TRIM(WS-A2) TO WS-PROOF-PATH
    OPEN INPUT PROOF-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "PROOF VERIFY FAIL: Cannot open " FUNCTION TRIM(WS-PROOF-PATH)
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    MOVE 0 TO WS-EOF WS-I WS-DEPTH WS-LINES
    PERFORM UNTIL WS-EOF = 1 OR WS-BAD = 1 OR WS-OLD-PROOF = 1
        READ PROOF-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                ADD 1 TO WS-LINES
                IF WS-FSTAT = "00"
                    PERFORM PARSE-PROOF-LINE
                ELSE
                    MOVE 1 TO WS-BAD
                END-IF
        END-READ
        IF WS-FSTAT(1:1) > "1" MOVE 1 TO WS-BAD END-IF
    END-PERFORM
    CLOSE PROOF-FILE

    IF WS-OLD-PROOF = 1
        DISPLAY "PROOF VERIFY FAIL: format 1 proofs do not bind the sibling sums;"
                " ask for a new proof"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-BAD = 1 OR WS-DEPTH < 1 OR WS-DEPTH > 8 OR WS-I NOT = WS-DEPTH
        DISPLAY "PROOF VERIFY FAIL: malformed or truncated proof file"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    MOVE "V" TO WS-MST-OP
    MOVE 1 TO WS-LEAF-CNT WS-TARGET-IDX
    CALL "MERKLE-SUM" USING WS-MST-OP WS-LEAF-CNT WS-TARGET-IDX WS-LEAF-TBL
                            WS-DEPTH WS-ROOT-HASH WS-MNY-ROOT-SUM
                            WS-PROOF-TBL WS-STAT
    IF WS-STAT = 0
        MOVE WL-MNY-BAL(1) TO WS-BAL-FMT
        DISPLAY "PROOF VERIFY PASS: acct " WL-ACCT-ID(1) " balance " WS-BAL-FMT
                " included in 0.00-sum root " WS-ROOT-HASH(1:16) "..."
        MOVE 0 TO RETURN-CODE
    ELSE
        DISPLAY "PROOF VERIFY FAIL: root or sum mismatch (sum=" WS-MNY-ROOT-SUM ")"
        MOVE 1 TO RETURN-CODE
    END-IF
    .

PARSE-PROOF-LINE.
    *> One header, one leaf, then exactly the promised steps. Each line is built
    *> again from its parsed values and must match, so no extra text passes.
    MOVE SPACES TO WS-LINE-X
    EVALUATE TRUE
        WHEN WS-LINES = 1 AND PROOF-REC(1:8) = "PRF-HDR|"
            MOVE 1 TO WS-OLD-PROOF
            EXIT PARAGRAPH
        WHEN WS-LINES = 1
            IF PROOF-REC(9:4) IS NOT NUMERIC OR PROOF-REC(14:2) IS NOT NUMERIC
                MOVE 1 TO WS-BAD
                EXIT PARAGRAPH
            END-IF
            MOVE PROOF-REC(9:4)  TO WS-GEN-STR
            MOVE PROOF-REC(14:2) TO WS-DEPTH-D
            MOVE WS-DEPTH-D      TO WS-DEPTH
            IF WS-DEPTH > 8 MOVE 1 TO WS-BAD END-IF
            STRING "PRF-HD2|" WS-GEN-STR "|" WS-DEPTH-D "|" WS-ROOT-HASH
                DELIMITED BY SIZE INTO WS-LINE-X
        WHEN WS-LINES = 2
            MOVE PROOF-REC(19:16) TO WS-BAL-RAW
            IF PROOF-REC(10:8) IS NOT NUMERIC
                MOVE 1 TO WS-BAD
                EXIT PARAGRAPH
            END-IF
            PERFORM CHECK-PROOF-AMOUNT
            IF WS-BAD = 1 EXIT PARAGRAPH END-IF
            MOVE PROOF-REC(10:8)  TO WL-ACCT-ID(1)
            MOVE WS-BAL-FMT       TO WL-MNY-BAL(1)
            MOVE PROOF-REC(36:1)  TO WL-STATUS(1)
            MOVE PROOF-REC(38:12) TO WL-AGENT-ID(1)
            STRING "PRF-LEAF|" WL-ACCT-ID(1) "|" WS-BAL-RAW "|" WL-STATUS(1) "|"
                   WL-AGENT-ID(1)
                DELIMITED BY SIZE INTO WS-LINE-X
        WHEN WS-LINES <= WS-DEPTH + 2
            ADD 1 TO WS-I
            MOVE PROOF-REC(12:16) TO WS-BAL-RAW
            PERFORM CHECK-PROOF-AMOUNT
            IF WS-BAD = 1 EXIT PARAGRAPH END-IF
            MOVE PROOF-REC(10:1)  TO WP-DIR(WS-I)
            MOVE WS-BAL-FMT       TO WP-SIB-MNY-SUM(WS-I)
            MOVE PROOF-REC(29:64) TO WP-SIB-HASH(WS-I)
            STRING "PRF-STEP|" WP-DIR(WS-I) "|" WS-BAL-RAW "|" WP-SIB-HASH(WS-I)
                DELIMITED BY SIZE INTO WS-LINE-X
        WHEN OTHER
            MOVE 1 TO WS-BAD
    END-EVALUATE
    IF PROOF-REC NOT = WS-LINE-X MOVE 1 TO WS-BAD END-IF
    .

CHECK-PROOF-AMOUNT.
    IF (WS-BAL-RAW(1:1) NOT = "+" AND WS-BAL-RAW(1:1) NOT = "-")
        OR WS-BAL-RAW(2:15) IS NOT NUMERIC
        MOVE 1 TO WS-BAD
    END-IF
    .
