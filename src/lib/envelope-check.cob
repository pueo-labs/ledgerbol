>>SOURCE FORMAT FREE
IDENTIFICATION DIVISION.
PROGRAM-ID. ENVELOPE-CHECK.
*> Checks a file that holds exactly one standard LMS signature (SPEC 3.4) over
*> LK-TEXT(1:LK-LEN). The caller has the text in memory, so what is checked and what
*> is used cannot be two versions of a file. Every line must be there, once and in the order in which
*> ledgerbol-pq writes it, so nothing in the envelope can be read in two ways.
*>
*> LK-STATUS is 0 only if the signature is over that text for this
*> ledger and purpose, by this signer with the registered value and height.
*> LK-EXPIRY is then the signed date. The caller decides if it is too old.

ENVIRONMENT DIVISION.
INPUT-OUTPUT SECTION.
FILE-CONTROL.
    SELECT SIG-FILE ASSIGN TO WS-PATH
        ORGANIZATION IS LINE SEQUENTIAL
        FILE STATUS IS WS-FSTAT.

DATA DIVISION.
FILE SECTION.
FD  SIG-FILE.
01  SIG-REC                   PIC X(200).

WORKING-STORAGE SECTION.
01  WS-PATH                   PIC X(256) VALUE SPACES.
01  WS-FSTAT                  PIC XX VALUE SPACES.
01  WS-LINE                   PIC 9(4) COMP-5 VALUE 0.
01  WS-OK                     PIC 9 VALUE 0.
01  WS-DONE                   PIC 9 VALUE 0.
01  WS-ALGO                   PIC X(21) VALUE SPACES.
01  WS-LEDGER                 PIC X(24) VALUE SPACES.
01  WS-PURPOSE                PIC X(16) VALUE SPACES.
01  WS-SHA-MODE               PIC X(1) VALUE "M".
01  WS-SHA-DATA               PIC X(4096) VALUE SPACES.
01  WS-SHA-LEN                PIC 9(6) COMP-5 VALUE 0.
01  WS-SHA-ERR                PIC 9 VALUE 0.
01  WS-H256                   PIC X(64) VALUE SPACES.
01  WS-H512                   PIC X(128) VALUE SPACES.
01  WS-H3                     PIC X(128) VALUE SPACES.
01  WS-TEXT                   PIC X(379) VALUE SPACES.
01  WS-CHK-MODE               PIC X(1) VALUE "V".
01  WS-HEIGHT                 PIC 9(2) COMP-5 VALUE 0.
01  WS-LEAF                   PIC 9(4) COMP-5 VALUE 0.
01  WS-PUB-HEX                PIC X(112) VALUE SPACES.
01  WS-SIG-HEX                PIC X(5120) VALUE SPACES.
01  WS-SIG-LEN                PIC 9(4) COMP-5 VALUE 0.
01  WS-PIECE                  PIC 9(4) COMP-5 VALUE 0.

LINKAGE SECTION.
01  LK-SIG-PATH               PIC X(256).
01  LK-TEXT                   PIC X(256).
01  LK-LEN                    PIC 9(4) COMP-5.
01  LK-LEDGER                 PIC X(24).
01  LK-PURPOSE                PIC X(16).
01  LK-SIGNER                 PIC X(12).
01  LK-HEIGHT                 PIC 9(2).
01  LK-VALUE                  PIC X(64).
01  LK-EXPIRY                 PIC 9(8).
01  LK-STATUS                 PIC 9.

PROCEDURE DIVISION USING LK-SIG-PATH LK-TEXT LK-LEN LK-LEDGER LK-PURPOSE LK-SIGNER
                         LK-HEIGHT LK-VALUE LK-EXPIRY LK-STATUS.
MAIN-PARA.
    MOVE 1 TO LK-STATUS
    MOVE 0 TO LK-EXPIRY
    PERFORM HASH-TEXT
    IF WS-SHA-ERR NOT = 0 GOBACK END-IF

    MOVE LK-SIG-PATH TO WS-PATH
    MOVE 0 TO WS-LINE WS-DONE WS-SIG-LEN
    MOVE SPACES TO WS-PUB-HEX WS-SIG-HEX
    MOVE 1 TO WS-OK
    OPEN INPUT SIG-FILE
    IF WS-FSTAT NOT = "00" GOBACK END-IF
    PERFORM UNTIL WS-OK = 0
        MOVE SPACES TO SIG-REC
        READ SIG-FILE END-READ
        IF WS-FSTAT = "10" EXIT PERFORM END-IF
        ADD 1 TO WS-LINE
        *> 47 lines are the longest signature
        IF WS-FSTAT NOT = "00" OR WS-LINE > 60 OR WS-DONE = 1
            MOVE 0 TO WS-OK
        ELSE
            PERFORM TAKE-LINE
        END-IF
    END-PERFORM
    CLOSE SIG-FILE
    IF WS-OK = 0 OR WS-DONE = 0 GOBACK END-IF

    MOVE LK-LEDGER TO WS-LEDGER
    MOVE LK-PURPOSE TO WS-PURPOSE
    STRING "PQ-V2|" WS-LEDGER "|" WS-PURPOSE "|" LK-EXPIRY "|"
           WS-H256 "|" WS-H512 "|" WS-H3 DELIMITED BY SIZE INTO WS-TEXT
    CALL "LMS-CHECK" USING WS-CHK-MODE LK-VALUE WS-HEIGHT WS-LEAF WS-TEXT
                           WS-PUB-HEX WS-SIG-HEX WS-SIG-LEN LK-STATUS
    GOBACK.

HASH-TEXT.
    MOVE LK-TEXT TO WS-SHA-DATA
    MOVE LK-LEN TO WS-SHA-LEN
    CALL "SHA256" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-H256 WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 EXIT PARAGRAPH END-IF
    CALL "SHA512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-H512 WS-SHA-ERR
    IF WS-SHA-ERR NOT = 0 EXIT PARAGRAPH END-IF
    CALL "SHA3-512" USING WS-SHA-MODE WS-SHA-DATA WS-SHA-LEN WS-H3 WS-SHA-ERR
    .

TAKE-LINE.
    MOVE 0 TO WS-OK
    EVALUATE WS-LINE
        WHEN 1
            IF SIG-REC = "SIG-VER|2" MOVE 1 TO WS-OK END-IF
        WHEN 2
            MOVE "LMS-SHA256-M32-H5-W4" TO WS-ALGO
            IF LK-HEIGHT = 10 MOVE "LMS-SHA256-M32-H10-W4" TO WS-ALGO END-IF
            IF SIG-REC(1:9) = "SIG-META|" AND SIG-REC(10:24) = LK-LEDGER
                AND SIG-REC(34:1) = "|" AND SIG-REC(35:16) = LK-PURPOSE
                AND SIG-REC(51:1) = "|" AND SIG-REC(52:21) = WS-ALGO
                AND SIG-REC(73:1) = "|" AND SIG-REC(74:8) IS NUMERIC
                AND SIG-REC(82:) = SPACES
                MOVE SIG-REC(74:8) TO LK-EXPIRY
                MOVE 1 TO WS-OK
            END-IF
        WHEN 3
            IF SIG-REC(1:11) = "SIG-SHA512|" AND SIG-REC(12:) = WS-H512 MOVE 1 TO WS-OK END-IF
        WHEN 4
            IF SIG-REC(1:9) = "SIG-SHA3|" AND SIG-REC(10:) = WS-H3 MOVE 1 TO WS-OK END-IF
        WHEN 5
            IF SIG-REC(1:8) = "SIG-HDR|" AND SIG-REC(9:12) = LK-SIGNER
                AND SIG-REC(21:1) = "|" AND SIG-REC(22:2) = LK-HEIGHT
                AND SIG-REC(24:1) = "|" AND SIG-REC(25:4) IS NUMERIC
                AND SIG-REC(29:1) = "|" AND SIG-REC(30:) = LK-VALUE
                MOVE LK-HEIGHT TO WS-HEIGHT
                MOVE FUNCTION NUMVAL(SIG-REC(25:4)) TO WS-LEAF
                MOVE 1 TO WS-OK
            END-IF
        WHEN 6
            IF SIG-REC(1:8) = "SIG-MSG|" AND SIG-REC(9:) = WS-H256 MOVE 1 TO WS-OK END-IF
        WHEN 7
            IF SIG-REC(1:8) = "SIG-PUB|" AND SIG-REC(121:) = SPACES
                MOVE SIG-REC(9:112) TO WS-PUB-HEX
                MOVE 1 TO WS-OK
            END-IF
        WHEN OTHER
            IF SIG-REC = "SIG-END"
                MOVE 1 TO WS-DONE WS-OK
            ELSE
                IF SIG-REC(1:8) = "SIG-LMS|" AND SIG-REC(9:128) NOT = SPACES
                    AND SIG-REC(137:) = SPACES AND WS-SIG-LEN <= 4992
                    MOVE FUNCTION LENGTH(FUNCTION TRIM(SIG-REC(9:128) TRAILING)) TO WS-PIECE
                    MOVE SIG-REC(9:128) TO WS-SIG-HEX(WS-SIG-LEN + 1:128)
                    ADD WS-PIECE TO WS-SIG-LEN
                    MOVE 1 TO WS-OK
                END-IF
            END-IF
    END-EVALUATE
    .

END PROGRAM ENVELOPE-CHECK.
