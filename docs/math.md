# Decimal math

The ledger must be exact, and where rounding is unavoidable it must be single, specified and auditable. This page defines the number formats, proves the arithmetic is exact where it claims to be, and specifies every rounding.

Tags: **[source]** primary documentation, linked; **[measured]** a scratch check on GnuCOBOL 3.2.0 on Dec 7, 2026 (PT), to be reproduced by committed tests; **[derived]** proven here.

## 1. Formats

| quantity | PICTURE | storage | range |
|---|---|---|---|
| Money amount, balance | `S9(13)V99 COMP-3` | 8 bytes packed decimal | +-9,999,999,999,999.99 |
| Interest rate (annual) | `9V9(6) COMP-3` | 4 bytes | 0 to 9.999999 |
| Day count | `9(3) COMP-3` | 2 bytes | 0 to 999 |
| Intermediate products | `S9(31) COMP-3` | 16 bytes | 31 digits |

A scratch program stored and displayed a 31-digit packed value without loss **[measured]**.

Money is an integer number of cents with an implied decimal point. Addition and subtraction of money are exact integer operations on cents **[derived]**, so posting, journal totals and trial balances involve no rounding at all. Every arithmetic statement on money carries `ON SIZE ERROR`, which stops the batch rather than truncating high-order digits.

**Capacity bound [derived].** With balances limited to 13 integer digits and a daily batch capped at N details each at most A in magnitude, a balance changes by at most N x A per night. With A = 10^9 (a configuration limit) and N = 10^4, a single night moves at most 10^13, so the cap, not the field, is what an agent hits first. The cap is a validation rule with its own reject reason.

## 2. Rounding modes

GnuCOBOL supports COBOL 2014 `ROUNDED MODE` phrases; 3.2 NEWS documents a behavior fix for `ROUNDING MODE PROHIBITED` **[source]** ([NEWS](https://sourceforge.net/p/gnucobol/code/HEAD/tree/tags/gnucobol-3.2/NEWS)). Scratch results storing values into `S9(7)V99` **[measured]**:

| input | plain `ROUNDED` | `ROUNDED MODE IS NEAREST-EVEN` | no ROUNDED (truncate) | `TOWARD-GREATER` |
|---|---|---|---|---|
| 0.1250 | 0.13 | 0.12 | 0.12 | 0.13 |
| 0.1350 | 0.14 | 0.14 | 0.13 | 0.14 |
| -0.1250 | -0.13 | -0.12 | -0.12 | -0.12 |
| 0.1251 | 0.13 | 0.13 | 0.12 | 0.13 |

So plain `ROUNDED` rounds half away from zero, and omitting `ROUNDED` truncates. **ledgerbol never relies on either default:** every rounding statement names its mode, and the language-rule auditor rejects a money `COMPUTE`, `MULTIPLY` or `DIVIDE` without an explicit `ROUNDED MODE` or an explicit integer quotient-and-remainder (section 3).

**Why half-even.** Suppose rounded amounts carry a third decimal digit that is uniform on 0..9. Half away from zero rounds the tie digit 5 up, so the expected rounding error per operation is +0.5 / 10 x 0.01 = +0.0005 currency units for positive amounts **[derived]**; over 10^5 postings that is a 50-unit drift in one direction. Half-even rounds ties to the even cent, so tie errors cancel in expectation, and the non-tie errors are symmetric under either rule. The ledger stays balanced either way (section 5); half-even keeps the rounding account small.

## 3. Interest without double rounding

Daily interest on balance B (cents), annual rate r (micro-units, r_u = r x 10^6) for d days on an actual/365 basis:

**The nightly close always uses d = 1.** One close posts one day of interest, also when dates were left out. It does not count the days in between, because a wrong date in one command would then create interest for months, and a close cannot be taken back. After a gap, run one close for each missing date. Two closes for one date post interest twice.

    I = B x r x d / 365       (in cents, before rounding)

The exact quotient is generally not a terminating decimal, so computing it into a field with k extra decimals and then rounding to cents can **double round**. Example: a true value of 0.0149999998 currency units, first rounded to seven decimals, becomes 0.0150000; rounding that half-even to cents gives 0.02, while the correctly rounded value is 0.01.

ledgerbol computes the correctly rounded result with integers only **[derived]**:

    N = B x r_u x d                       (exact integer, at most 31 digits)
    D = 365 x 10^6
    q = N div D,   rem = N mod D          (DIVIDE N BY D GIVING q REMAINDER rem)
    if 2 rem > D:   I = q + 1
    if 2 rem < D:   I = q
    if 2 rem = D:   I = q if q even else q + 1     (half-even)

for N >= 0, and the mirror image for N < 0 (apply the rule to |N| and restore the sign). Correctness: N / D = q + rem / D with 0 <= rem < D, so the fractional part is rem / D, compared with one half exactly by comparing 2 rem with D in integers. No intermediate is ever rounded.

**Digit bound [derived].** |B| < 10^15 cents, r_u < 10^7, d <= 999 < 10^3, so |N| < 10^25, inside 31 digits with six digits to spare.

**Posting order and sign.** Accounts are accrued in ascending account number order after inbox postings, standing orders and hold expiries, using the first matching row of `rates.gNNNN` (matching `tier` and side `C` for `B < 0`, `D` for `B > 0`) for accounts with status `A` or `F` and nonzero balance `B`. For deposit interest (`B < 0`, `I < 0`, magnitude `A = -I`), the offset account is debited `+A` and the customer account is credited `-A`. For overdraft interest (`B > 0`, `I > 0`), the customer account is debited `+I` and the offset account is credited `-I`. Each pair updates working balances immediately before the next account is evaluated.

## 4. Fee calculation and exact splits

### 4.1 Basis-point fee without double rounding

A fee schedule may specify a flat fee `F_flat` (integer cents) plus a rate `r_bps` in basis points (1 bps = 1/10,000, stored as `PIC 9(4) COMP-3`) applied to a positive transaction amount `A` (integer cents), clamped to `[F_min, F_max]`:

    N = A x r_bps                        (exact integer, at most 19 digits)
    D = 10000
    q = N div D,   rem = N mod D         (DIVIDE N BY D GIVING q REMAINDER rem)
    if 2 rem > D:   F_var = q + 1
    if 2 rem < D:   F_var = q
    if 2 rem = D:   F_var = q if q even else q + 1     (half-even)
    F = F_flat + F_var
    if F_min > 0 and F < F_min: F = F_min
    if F_max > 0 and F > F_max: F = F_max

A zero `F_min` or `F_max` disables that bound (no clamping on that side). If `A = 0`, `F = 0`. When multiple rows in `fees.gNNNN` share a transaction code, the first matching row applies. This uses the same single-step integer quotient-and-remainder proof as section 3: no floating or intermediate rounded decimal is ever formed **[derived]**.

### 4.2 Splitting a fee exactly

A fee of T cents split across k accounts in proportion to weights w_i (integers, W = sum w_i) must sum to exactly T. Largest remainder method **[derived]**:

    a_i = floor(T w_i / W),   f_i = T w_i mod W
    R = T - sum a_i
    add 1 cent to the R accounts with the largest f_i, ties broken by ascending account number

Proof that it is exact: sum_i T w_i / W = T, and sum_i a_i = T - sum_i f_i / W, so R = sum_i f_i / W. Each f_i / W is in [0, 1), so 0 <= R < k, and R is an integer because T and sum a_i are. Giving one cent to R distinct accounts makes the total exactly T. Each share differs from its exact proportional value by less than one cent. The tie rule makes the result deterministic and auditable.

When posting a fee split, the payer debit leg carries the full fee `T` with `FEE-SPLIT-ACCT(1)` as its counter-account, and only split slots with a nonzero share (`share_i > 0`) emit credit legs, in schedule slot order.

## 5. Double entry and the invariants the batch proves

Sign convention: debits positive, credits negative, every account carries a signed balance.

1. **Transaction balance.** Every transaction's journal lines sum to zero. Rounding never breaks this: when a computed amount is rounded (interest, fees, splits), the same rounded amount is posted to both sides, and any residual from a multi-party rule goes to the named `39990000` (`ROUNDING`) account. Since all postings are integers of cents, the check is exact **[derived]**.
2. **Trial balance.** The sum of all account balances is zero. It follows from (1) by induction over postings, starting from an opening master that sums to zero **[derived]**.
3. **Roll-forward.** For every account, opening balance + sum of postings = closing balance.
4. **Control totals.** For each inbox file: detail record count, the sum of amounts and a hash total of account numbers (the sum of `DR-ACCT + CR-ACCT`, meaningless as a number and useful as a checksum) must equal the trailer. For the whole batch: records read = posted + held + rejected + skipped.
5. **Escrow conservation.** Active escrow holds are tracked on-ledger in `29000000` (Escrow Holds Liability, credit normal). At close, `(-GL_BALANCE(29000000))` must equal the exact sum of all open hold records in `holds.gNNNN` **[derived]**.
6. **Hash chain continuity.** Before posting begins, the pure-COBOL SHA-256 digest of the opening master must match `CTRL-MASTER-HASH` stored in `control.dat`. SHA-256 uses unsigned 32-bit binary arithmetic (`PIC 9(9) COMP-5`) and bitwise intrinsic functions, completely separate from packed-decimal money fields.
7. **Zero normalization and idempotency.** Any zero closing balance is normalized to positive zero (`+0.00`) so packed negative zero (`x'0D'`) never leaks into reports. Each agent's header carries a batch sequence number; the master stores the last posted one per agent. A sequence number at or below it is skipped and reported, so running the batch twice posts nothing twice.

Checks 1 to 7 must all pass before the next master generation is committed. The greenbar report prints each check, its computed values and PASS or FAIL.

## 6. Master generations instead of in-place updates

The master is a sequential file written as a new generation each night (`master.g0001`, `master.g0002`, ...), with a small control file naming the current generation. The control file is rewritten only after the new generation passes every check, so a failed batch leaves the previous generation current. This is the old-master/new-master pattern of tape-era batch processing, done with plain COBOL file I/O and no ISAM library.
