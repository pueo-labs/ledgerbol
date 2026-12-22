>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. LEDGERBOL-PQ.
*> Pure-COBOL Post-Quantum Keygen, Envelope Signer, and Standalone Verifier.
*> New keys use standard LMS (RFC 8554, SPEC 3.4), or L-LMS-SHA256 on request:
*>   bin/ledgerbol-pq KEYGEN-SAFE <seed-file> <state-file> <height> <pub-file> [L-LMS]
*>   bin/ledgerbol-pq SIGN-SAFE <seed-file> <state-file> <height> <signer> <ledger-id>
*>                    <purpose> <expiry8> <txn-file> <sig-file> [APPEND]
*>   bin/ledgerbol-pq VERIFY <registered-value> <txn-file> <sig-file>
*> For tests only, the seed is visible to other users and no leaf is recorded:
*>   bin/ledgerbol-pq KEYGEN <seed-phrase> <height> <out-pub-file>
*>   bin/ledgerbol-pq SIGN <seed-phrase> <height> <leaf-idx> <signer-id> <txn-file> <sig-file> [APPEND]

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT PUB-FILE ASSIGN TO WS-PUB-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.
    SELECT SIG-FILE ASSIGN TO WS-SIG-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  PUB-FILE.
01  PUB-REC                   PIC X(128).

FD  SIG-FILE.
01  SIG-REC                   PIC X(160).

WORKING-STORAGE SECTION.
01  WS-OP                     PIC X(256) VALUE SPACES.
01  WS-ARG                    PIC X(4096) VALUE SPACES.
01  WS-ARG-TBL.
    05 WS-A1                  PIC X(256).
    05 WS-A2                  PIC X(256).
    05 WS-A3                  PIC X(256).
    05 WS-A4                  PIC X(256).
    05 WS-A5                  PIC X(256).
    05 WS-A6                  PIC X(256).
    05 WS-A7                  PIC X(256).
    05 WS-A8                  PIC X(256).
    05 WS-A9                  PIC X(256).
    05 WS-A10                 PIC X(256).
01  WS-ARG-LIST REDEFINES WS-ARG-TBL.
    05 WS-A                   PIC X(256) OCCURS 10 TIMES.
01  WS-ARGC                   PIC 9(4) COMP-5 VALUE 0.
01  WS-LEDGER-ID              PIC X(24) VALUE SPACES.
01  WS-PURPOSE                PIC X(16) VALUE SPACES.
01  WS-EXPIRY                 PIC X(8) VALUE SPACES.
01  WS-RAW-MSG-SHA            PIC X(64) VALUE SPACES.
01  WS-SIG-VER                PIC 9 VALUE 1.
01  WS-SIG-SHA512-FILE        PIC X(128) VALUE SPACES.
01  WS-ACT-SHA512             PIC X(128) VALUE SPACES.
01  WS-SIG-SHA3-FILE          PIC X(128) VALUE SPACES.
01  WS-ACT-SHA3               PIC X(128) VALUE SPACES.
01  WS-PUB-PATH               PIC X(256) VALUE SPACES.
01  WS-SIG-PATH               PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-EOF                    PIC 9 VALUE 0.
01  WS-SHA-MODE               PIC X(1) VALUE "M".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-ERR                PIC 9 VALUE 0.
01  WS-PQ-OP                  PIC X(1) VALUE "K".
01  WS-SEED-HEX               PIC X(64) VALUE SPACES.
01  WS-HEIGHT                 PIC 9(2) COMP-5 VALUE 2.
01  WS-HEIGHT-D               PIC 9(2) VALUE 2.
01  WS-LEAF-IDX               PIC 9(4) COMP-5 VALUE 0.
01  WS-LEAF-D                 PIC 9(4) VALUE 0.
01  WS-MSG-HASH               PIC X(64) VALUE SPACES.
01  WS-PUB-ROOT               PIC X(64) VALUE SPACES.
01  WS-SIG-TBL.
    05 WS-SIG-ITEM            PIC X(64) OCCURS 133 TIMES.
01  WS-AUTH-TBL.
    05 WS-AUTH-ITEM           PIC X(64) OCCURS 10 TIMES.
01  WS-PQ-STAT                PIC 9 VALUE 0.
01  WS-I                      PIC 9(4) COMP-5 VALUE 0.
01  WS-SIGNER-ID              PIC X(12) VALUE SPACES.
01  WS-ALGO                   PIC X(21) VALUE SPACES.
01  WS-ALGO-OLD               PIC X(21) VALUE "L-LMS-SHA256-RESEARCH".
01  WS-STD                    PIC 9 VALUE 0.
01  WS-ENDED                  PIC 9 VALUE 0.
01  WS-TEXT                   PIC X(379) VALUE SPACES.
01  WS-CHK-MODE               PIC X(1) VALUE "V".
01  WS-PUB-HEX                PIC X(112) VALUE SPACES.
01  WS-SIG-HEX                PIC X(5120) VALUE SPACES.
01  WS-SIG-HEX-LEN            PIC 9(4) COMP-5 VALUE 0.
COPY "custody-area.cpy".

PROCEDURE DIVISION.
MAIN-PARA.
    PERFORM READ-ARGUMENTS

    EVALUATE FUNCTION UPPER-CASE(FUNCTION TRIM(WS-OP))
        WHEN "KEYGEN"      PERFORM DO-CLI-KEYGEN
        WHEN "KEYGEN-SAFE" PERFORM DO-CLI-KEYGEN-SAFE
        WHEN "SIGN"        PERFORM DO-CLI-SIGN
        WHEN "SIGN-SAFE"   PERFORM DO-CLI-SIGN-SAFE
        WHEN "VERIFY"      PERFORM DO-CLI-VERIFY
        WHEN OTHER
            DISPLAY "USAGE: ledgerbol-pq KEYGEN|KEYGEN-SAFE|SIGN|SIGN-SAFE|VERIFY ..."
            MOVE 1 TO RETURN-CODE
            STOP RUN
    END-EVALUATE
    STOP RUN.

*> An argument that does not fit is refused. A path that is cut names another file.
READ-ARGUMENTS.
    MOVE SPACES TO WS-ARG-TBL
    ACCEPT WS-ARGC FROM ARGUMENT-NUMBER
    IF WS-ARGC > 11
        DISPLAY "PQ FAIL: too many arguments" UPON SYSERR
        MOVE 1 TO RETURN-CODE
        STOP RUN
    END-IF
    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-ARGC
        MOVE SPACES TO WS-ARG
        ACCEPT WS-ARG FROM ARGUMENT-VALUE
        IF WS-ARG(241:) NOT = SPACES
            DISPLAY "PQ FAIL: argument " WS-I " is longer than 240 characters" UPON SYSERR
            MOVE 1 TO RETURN-CODE
            STOP RUN
        END-IF
        IF WS-I = 1
            MOVE WS-ARG TO WS-OP
        ELSE
            MOVE WS-ARG TO WS-A(WS-I - 1)
        END-IF
    END-PERFORM
    .

DERIVE-SEED.
    *> Hash arbitrary seed phrase to canonical 64-hex seed
    MOVE "M" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE FUNCTION TRIM(WS-A1) TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-A1)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-SEED-HEX WS-SHA-ERR
    .

DO-CLI-KEYGEN.
    IF WS-A1 = SPACES OR WS-A2 = SPACES
        DISPLAY "PQ-KEYGEN FAIL: missing seed or height"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM DERIVE-SEED
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-A2)) TO WS-HEIGHT WS-HEIGHT-D
    MOVE FUNCTION TRIM(WS-A3) TO WS-PUB-PATH

    MOVE "K" TO WS-PQ-OP
    CALL "PQ-LMS" USING WS-PQ-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL
                        WS-PQ-STAT
    IF WS-PQ-STAT NOT = 0
        DISPLAY "PQ-KEYGEN FAIL (height=" WS-HEIGHT-D ")"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    IF WS-PUB-PATH NOT = SPACES
        OPEN OUTPUT PUB-FILE
        MOVE SPACES TO PUB-REC
        STRING "PQ-PUB|" WS-HEIGHT-D "|" WS-PUB-ROOT
            DELIMITED BY SIZE INTO PUB-REC
        END-STRING
        WRITE PUB-REC
        CLOSE PUB-FILE
    END-IF
    DISPLAY "PQ-KEYGEN OK: height=" WS-HEIGHT-D " root=" WS-PUB-ROOT
    MOVE 0 TO RETURN-CODE
    .

*> The work is done in PQ-CUSTODY, which the witness uses too
DO-CLI-KEYGEN-SAFE.
    *> Usage: ledgerbol-pq KEYGEN-SAFE <seed-file> <state-file> <height> <out-pub-file> [L-LMS]
    IF WS-A1 = SPACES OR WS-A2 = SPACES OR WS-A3 = SPACES OR WS-A4 = SPACES
        OR (WS-A5 NOT = SPACES AND WS-A5 NOT = "L-LMS")
        DISPLAY "PQ-KEYGEN-SAFE FAIL: usage: KEYGEN-SAFE seed-file state-file height pub-file [L-LMS]"
            UPON SYSERR
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    INITIALIZE CUSTODY-AREA
    MOVE "K" TO CUS-OP
    MOVE WS-A1 TO CUS-SEED-PATH
    MOVE WS-A2 TO CUS-STATE-PATH
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-A3)) TO CUS-HEIGHT
    MOVE WS-A4 TO CUS-PUB-PATH
    IF WS-A5 = "L-LMS" MOVE 1 TO CUS-OLD-SCHEME END-IF
    CALL "PQ-CUSTODY" USING CUSTODY-AREA
    MOVE CUS-RC TO RETURN-CODE
    .

DO-CLI-SIGN-SAFE.
    *> Usage: ledgerbol-pq SIGN-SAFE <seed-file> <state-file> <height> <signer>
    *>        <ledger-id> <purpose> <expiry8> <txn-file> <sig-file> [APPEND]
    IF WS-A1 = SPACES OR WS-A2 = SPACES OR WS-A8 = SPACES OR WS-A9 = SPACES
        OR WS-A4(13:) NOT = SPACES OR WS-A5(25:) NOT = SPACES
        OR WS-A6(17:) NOT = SPACES OR WS-A7(9:) NOT = SPACES
        DISPLAY "PQ-SIGN-SAFE FAIL: missing or too long arguments" UPON SYSERR
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    INITIALIZE CUSTODY-AREA
    MOVE "S" TO CUS-OP
    MOVE WS-A1 TO CUS-SEED-PATH
    MOVE WS-A2 TO CUS-STATE-PATH
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-A3)) TO CUS-HEIGHT
    MOVE WS-A4 TO CUS-SIGNER
    MOVE WS-A5 TO CUS-LEDGER-ID
    MOVE WS-A6 TO CUS-PURPOSE
    MOVE WS-A7 TO CUS-EXPIRY
    MOVE WS-A8 TO CUS-FILE
    MOVE WS-A9 TO CUS-SIG-PATH
    IF FUNCTION UPPER-CASE(FUNCTION TRIM(WS-A10)) = "APPEND" MOVE 1 TO CUS-APPEND END-IF
    CALL "PQ-CUSTODY" USING CUSTODY-AREA
    MOVE CUS-RC TO RETURN-CODE
    .

DO-CLI-SIGN.
    IF WS-A1 = SPACES OR WS-A5 = SPACES OR WS-A6 = SPACES
        DISPLAY "PQ-SIGN FAIL: missing seed, txn-file, or sig-file"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    PERFORM DERIVE-SEED
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-A2)) TO WS-HEIGHT WS-HEIGHT-D
    MOVE FUNCTION NUMVAL(FUNCTION TRIM(WS-A3)) TO WS-LEAF-IDX WS-LEAF-D
    MOVE FUNCTION TRIM(WS-A4) TO WS-SIGNER-ID
    MOVE FUNCTION TRIM(WS-A6) TO WS-SIG-PATH

    *> Hash target .txn file
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE FUNCTION TRIM(WS-A5) TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-A5)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MSG-HASH WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        DISPLAY "PQ-SIGN FAIL: Cannot hash " FUNCTION TRIM(WS-A5)
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    MOVE "S" TO WS-PQ-OP
    CALL "PQ-LMS" USING WS-PQ-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                        WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL
                        WS-PQ-STAT
    IF WS-PQ-STAT NOT = 0
        DISPLAY "PQ-SIGN FAIL (status=" WS-PQ-STAT ")"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    IF FUNCTION UPPER-CASE(FUNCTION TRIM(WS-A7)) = "APPEND"
        OPEN EXTEND SIG-FILE
        IF WS-FSTAT NOT = "00"
            OPEN OUTPUT SIG-FILE
        END-IF
    ELSE
        OPEN OUTPUT SIG-FILE
    END-IF

    MOVE SPACES TO SIG-REC
    STRING "SIG-HDR|" WS-SIGNER-ID "|" WS-HEIGHT-D "|" WS-LEAF-D "|"
           WS-PUB-ROOT
        DELIMITED BY SIZE INTO SIG-REC
    END-STRING
    WRITE SIG-REC

    MOVE SPACES TO SIG-REC
    STRING "SIG-MSG|" WS-MSG-HASH DELIMITED BY SIZE INTO SIG-REC
    WRITE SIG-REC

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 133
        MOVE SPACES TO SIG-REC
        STRING "SIG-WOT|" WS-SIG-ITEM(WS-I) DELIMITED BY SIZE INTO SIG-REC
        WRITE SIG-REC
    END-PERFORM

    PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-HEIGHT
        MOVE SPACES TO SIG-REC
        STRING "SIG-AUT|" WS-AUTH-ITEM(WS-I) DELIMITED BY SIZE INTO SIG-REC
        WRITE SIG-REC
    END-PERFORM

    MOVE "SIG-END" TO SIG-REC
    WRITE SIG-REC
    CLOSE SIG-FILE

    DISPLAY "PQ-SIGN OK: signer=" FUNCTION TRIM(WS-SIGNER-ID)
            " leaf=" WS-LEAF-D " root=" WS-PUB-ROOT(1:16) "..."
    MOVE 0 TO RETURN-CODE
    .

DO-CLI-VERIFY.
    MOVE FUNCTION TRIM(WS-A1) TO WS-PUB-ROOT
    MOVE FUNCTION TRIM(WS-A3) TO WS-SIG-PATH

    *> Hash target .txn file (SHA-256 always; SHA-512 when SIG-VER|2)
    MOVE "F" TO WS-SHA-MODE
    MOVE SPACES TO WS-SHA-DATA
    MOVE FUNCTION TRIM(WS-A2) TO WS-SHA-DATA
    MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-A2)) TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-RAW-MSG-SHA WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0
        DISPLAY "PQ-VERIFY FAIL: Cannot hash " FUNCTION TRIM(WS-A2)
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    MOVE WS-RAW-MSG-SHA TO WS-MSG-HASH

    OPEN INPUT SIG-FILE
    IF WS-FSTAT NOT = "00"
        DISPLAY "PQ-VERIFY FAIL: Cannot open " FUNCTION TRIM(WS-SIG-PATH)
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    INITIALIZE WS-SIG-TBL WS-AUTH-TBL
    MOVE 1 TO WS-SIG-VER
    MOVE 0 TO WS-SIG-HEX-LEN
    MOVE SPACES TO WS-ALGO WS-PUB-HEX WS-SIG-HEX
    MOVE SPACES TO WS-LEDGER-ID WS-PURPOSE WS-EXPIRY WS-SIG-SHA512-FILE WS-SIG-SHA3-FILE
    MOVE 0 TO WS-EOF WS-I WS-HEIGHT WS-LEAF-IDX WS-ENDED
    PERFORM UNTIL WS-EOF = 1
        READ SIG-FILE
            AT END MOVE 1 TO WS-EOF
            NOT AT END
                EVALUATE TRUE
                    WHEN SIG-REC(1:9) = "SIG-VER|2"
                        MOVE 2 TO WS-SIG-VER
                    WHEN SIG-REC(1:9) = "SIG-META|"
                        MOVE SIG-REC(10:24) TO WS-LEDGER-ID
                        MOVE SIG-REC(35:16) TO WS-PURPOSE
                        MOVE SIG-REC(52:21) TO WS-ALGO
                        MOVE SIG-REC(74:8)  TO WS-EXPIRY
                    WHEN SIG-REC(1:11) = "SIG-SHA512|"
                        MOVE SIG-REC(12:128) TO WS-SIG-SHA512-FILE
                    WHEN SIG-REC(1:9) = "SIG-SHA3|"
                        MOVE SIG-REC(10:128) TO WS-SIG-SHA3-FILE
                    WHEN SIG-REC(1:8) = "SIG-HDR|"
                        INITIALIZE WS-SIG-TBL WS-AUTH-TBL
                        MOVE FUNCTION NUMVAL(SIG-REC(22:2)) TO WS-HEIGHT
                        MOVE FUNCTION NUMVAL(SIG-REC(25:4)) TO WS-LEAF-IDX
                        MOVE 0 TO WS-I
                    WHEN SIG-REC(1:8) = "SIG-PUB|"
                        MOVE SIG-REC(9:112) TO WS-PUB-HEX
                    WHEN SIG-REC(1:8) = "SIG-LMS|"
                        *> Too long for any signature becomes a wrong length
                        IF WS-SIG-HEX-LEN <= 4992
                            MOVE SIG-REC(9:128) TO WS-SIG-HEX(WS-SIG-HEX-LEN + 1:128)
                            ADD FUNCTION LENGTH(FUNCTION TRIM(SIG-REC(9:128))) TO WS-SIG-HEX-LEN
                        END-IF
                    WHEN SIG-REC(1:8) = "SIG-WOT|"
                        IF WS-I < 133
                            ADD 1 TO WS-I
                            MOVE SIG-REC(9:64) TO WS-SIG-ITEM(WS-I)
                        END-IF
                    WHEN SIG-REC(1:8) = "SIG-AUT|"
                        IF WS-I >= 133
                            ADD 1 TO WS-I
                            IF WS-I - 133 <= 10
                                MOVE SIG-REC(9:64) TO WS-AUTH-ITEM(WS-I - 133)
                            END-IF
                        END-IF
                    WHEN SIG-REC(1:8) = "SIG-END "
                        MOVE 1 TO WS-EOF WS-ENDED
                END-EVALUATE
        END-READ
    END-PERFORM
    CLOSE SIG-FILE

    MOVE 0 TO WS-STD
    IF WS-SIG-VER = 2 AND WS-ALGO NOT = WS-ALGO-OLD
        MOVE 1 TO WS-STD
        IF WS-ALGO NOT = "LMS-SHA256-M32-H5-W4" AND WS-ALGO NOT = "LMS-SHA256-M32-H10-W4"
            DISPLAY "PQ-VERIFY FAIL: unknown signature algorithm"
            MOVE 1 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF
    IF WS-ENDED = 0
        DISPLAY "PQ-VERIFY FAIL: the signature file has no SIG-END line"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF
    IF WS-STD = 0 AND (WS-HEIGHT < 1 OR WS-HEIGHT > 10 OR WS-I NOT = (133 + WS-HEIGHT))
        DISPLAY "PQ-VERIFY FAIL: malformed or truncated signature envelope"
        MOVE 1 TO RETURN-CODE
        EXIT PARAGRAPH
    END-IF

    IF WS-SIG-VER = 2
        MOVE "F" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        MOVE FUNCTION TRIM(WS-A2) TO WS-SHA-DATA
        MOVE FUNCTION LENGTH(FUNCTION TRIM(WS-A2)) TO WS-SHA-LEN
        CALL "SHA512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ACT-SHA512 WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 OR WS-ACT-SHA512 NOT = WS-SIG-SHA512-FILE
            DISPLAY "PQ-VERIFY FAIL: v2 dual-family SHA-512 mismatch"
            MOVE 1 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
        CALL "SHA3-512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-ACT-SHA3 WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0 OR WS-ACT-SHA3 NOT = WS-SIG-SHA3-FILE
            DISPLAY "PQ-VERIFY FAIL: v2 dual-family SHA3-512 mismatch"
            MOVE 1 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
        MOVE "M" TO WS-SHA-MODE
        MOVE SPACES TO WS-SHA-DATA
        STRING "PQ-V2|" WS-LEDGER-ID "|" WS-PURPOSE "|" WS-EXPIRY "|"
               WS-RAW-MSG-SHA "|" WS-ACT-SHA512 "|" WS-ACT-SHA3
            DELIMITED BY SIZE INTO WS-SHA-DATA
        END-STRING
        MOVE WS-SHA-DATA TO WS-TEXT
        MOVE 379 TO WS-SHA-LEN
        CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-MSG-HASH WS-SHA-ERR
        IF WS-SHA-ERR NOT = 0
            DISPLAY "PQ-VERIFY FAIL: v2 domain digest failed"
            MOVE 1 TO RETURN-CODE
            EXIT PARAGRAPH
        END-IF
    END-IF

    IF WS-STD = 1
        MOVE "V" TO WS-CHK-MODE
        CALL "LMS-CHECK" USING WS-CHK-MODE WS-PUB-ROOT WS-HEIGHT WS-LEAF-IDX WS-TEXT
                               WS-PUB-HEX WS-SIG-HEX WS-SIG-HEX-LEN WS-PQ-STAT
    ELSE
        MOVE "L-LMS-SHA256" TO WS-ALGO
        MOVE "V" TO WS-PQ-OP
        CALL "PQ-LMS" USING WS-PQ-OP WS-SEED-HEX WS-HEIGHT WS-LEAF-IDX
                            WS-MSG-HASH WS-PUB-ROOT WS-SIG-TBL WS-AUTH-TBL
                            WS-PQ-STAT
    END-IF
    IF WS-PQ-STAT = 0
        DISPLAY "PQ-VERIFY PASS: valid " FUNCTION TRIM(WS-ALGO) " v" WS-SIG-VER
                " signature (leaf=" WS-LEAF-IDX ")"
        MOVE 0 TO RETURN-CODE
    ELSE
        DISPLAY "PQ-VERIFY FAIL: invalid signature"
        MOVE 1 TO RETURN-CODE
    END-IF
    .
