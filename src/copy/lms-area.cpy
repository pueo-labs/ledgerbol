*> Work area of the LMS library (RFC 8554, NIST SP 800-208). Bytes, not hex.
01  LMS-AREA.
    05 LMS-OP                 PIC X(1).
    05 LMS-STATUS             PIC 9(1).
    05 LMS-TREE-TYPE          PIC 9(9) COMP-5.
    05 LMS-OTS-TYPE           PIC 9(9) COMP-5.
    05 LMS-SEED               PIC X(32).
    05 LMS-KEY-ID             PIC X(16).
    05 LMS-LEAF               PIC 9(9) COMP-5.
    05 LMS-RANDOMIZER         PIC X(32).
    05 LMS-MSG-LEN            PIC 9(9) COMP-5.
    05 LMS-MSG                PIC X(4096).
    05 LMS-PUB-LEN            PIC 9(9) COMP-5.
    05 LMS-PUB                PIC X(60).
    05 LMS-SIG-LEN            PIC 9(9) COMP-5.
    05 LMS-SIG                PIC X(32768).
    *> Leaf values of the tree. They are public. "K" fills them, and "S" and "R"
    *> use them instead of building the tree if LMS-HAVE-LEAVES is 1.
    05 LMS-HAVE-LEAVES        PIC 9(1).
    05 LMS-LEAF-VALUE         PIC X(32) OCCURS 1024 TIMES.
