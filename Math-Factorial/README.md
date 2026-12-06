# Math::Factorial

Exact factorials, fast on every engine, with a cache you can turn on. On
**Raku++** the engine's own product tree does the multiplying; everywhere else
(Rakudo, mutsu, any other engine) the module does it in pure Raku. No
dependencies. The same program runs on all of them.

> Version 0.0.1.

```raku
use Math::Factorial;

say factorial(20);              # 2432902008176640000
say factorial(100_000).chars;   # 456574

factorial-cache(True);          # from now on, keep every answer
factorial(50_000);              # computed and kept
factorial(50_010);              # 50000! times ten numbers
factorial(49_990);              # 50000! divided by ten numbers (Raku++)
say factorial-cached();         # (49990 50000 50010)
factorial-cache(False);         # stop, and let the memory go

say factorial-backend();        # 'core' on Raku++, 'raku' elsewhere
```

## The interface

| routine | does |
|---|---|
| `factorial(Int:D $n, :$cache)` | `$n!` as an `Int`; a negative `$n` fails with `X::OutOfRange` |
| `factorial-cache()` | whether the cache is on |
| `factorial-cache(True)` | turns it on |
| `factorial-cache(False)` | turns it off **and empties it** |
| `factorial-cache-clear()` | empties it, and leaves it on or off |
| `factorial-cached()` | the `n` whose `n!` is held, smallest first |
| `factorial-backend()` | `'core'` (the engine's `[*]`) or `'raku'` (this module's tree) |

`:cache` on one call overrides the switch for that call: `factorial($n,
:cache)` uses and fills the cache while it is off, `factorial($n, :!cache)`
leaves it alone while it is on.

## Why it is fast

`n!` is the product of `1..n`. Multiplying left to right is a running
product: every step multiplies a number that is already most of the answer by
one small number, so the cost grows with the square of the answer's length.
Splitting the range in half, taking each half's product the same way and
multiplying the two makes the big multiplications few and balanced, which is
where Karatsuba pays.

On Raku++ the engine already answers `[*] $lo..$hi` that way, in C++, and the
module hands it the range. On every other engine the module splits the range
itself, down to leaves of a few numbers. How a leaf is multiplied depends on
the engine too. On mutsu, whose own `[*]` folds a short range quickly, a leaf
is `[*]` over up to 256 numbers. On Rakudo, where `[*]` costs more than a loop
even over a few numbers, and on any engine not yet measured, a leaf is a Raku
loop over 24. `0!` to `20!`, the ones that fit in 64 bits, come from a table.

Measured 2026-12-06 on arm64 with `tools/bench.raku`. `factorial($n)` with
this module:

| | Raku++ (af2bf7b6) | Rakudo 2026.11 | mutsu 2026.07 |
|---|---:|---:|---:|
| `10000!` | 2.5 ms | 8.8 ms | 5.2 ms |
| `100000!` | 28 ms | 61 ms | 49 ms |
| `300000!` | 126 ms | 283 ms | 230 ms |

The engine's own `[*] 1..$n`, without the module:

| | Raku++ (af2bf7b6) | Raku++ 5.11 | Rakudo 2026.11 | mutsu 2026.07 |
|---|---:|---:|---:|---:|
| `10000!` | 2.5 ms | 1.7 ms | 36 ms | 6.9 ms |
| `100000!` | 28 ms | 103 ms | 1,913 ms | 1,062 ms |
| `300000!` | 126 ms | 657 ms | | 9,085 ms |

Raku++ answers `[*]` itself, so its column is the same in both tables. Its
first column is the commit that multiplies big integers by number-theoretic
transform, whose cost grows about as n log n. Raku++ 5.11 used Karatsuba.
Rakudo and mutsu fold `[*]` left to right, so the module is much
faster there at `100000!`: 31 times on Rakudo, 22 on mutsu.

Time the computation, not `say`. On Rakudo, `say [*] 1..100000` takes 56 s,
and 53 s of that is turning the 456,574-digit result into text (`.Str`).
Raku++ does that step in 6 ms, because it stores big integers in decimal.

## The cache

Off by default, because a factorial is big: `100000!` is 190 kB, and a cache
of them is memory the program did not ask for. When it is on, every answer is
kept, and a new one is built from the nearest kept answer instead of from 1:

- from the **nearest one below**, `m!`, as `m! × (m+1)⋯n`;
- from the **nearest one above**, `M!`, as `M! ÷ (n+1)⋯M`, on Raku++ only and
  only when `M` is much closer — under a sixty-fourth of the distance to `m`
  and a thousandth of `n`. A division costs far more than a multiplication.
  On Rakudo dividing a big `Int` costs about the same whatever it is divided
  by — 3 s for `300000!`, ten times computing it — so there it is never taken.
  Nor on mutsu, or any engine not measured: only Raku++ divides.

With `300000!` held:

| | Raku++ | Rakudo | mutsu |
|---|---:|---:|---:|
| `300000!` again | 0.0 ms | 0.1 ms | 0.1 ms |
| `301000!` | 13 ms | 16 ms | 7 ms |
| `299900!` | 77 ms | 276 ms | 240 ms |

`299900!` is a division on Raku++ and computed afresh on the other two.

Lookups and insertions are under a lock, so threads can share the cache; the
multiplications run outside it, and two threads asking for the same new `n`
at once may both compute it, one of them keeping it.

## Backends

`factorial-backend()` says which multiplies:

- **`core`**: the engine's own `[*]`. The module uses it only on an engine
  known to multiply a range as a product tree. Today that list is Raku++
  alone (`@TREE-REDUCE` in the module).
- **`raku`**: the module's own tree, on every other engine. That is Rakudo,
  mutsu, and any engine nobody has measured yet. Rakudo and mutsu both fold
  `[*]` left to right (mutsu takes 1.06 s for `[*] 1..100000`, the module
  49 ms), and the tree is correct everywhere and never quadratic, so an
  unknown engine is safe with it.

`MATH_FACTORIAL_BACKEND=raku` or `=core` forces either one on any
engine. Use it to compare the two, or to try a new engine before it goes on
the list. An engine belongs on the list once its `[*] 1..100000` beats the
module's tree on that engine. The suite checks the engine's answer against
the tree wherever `core` is in use.

```bash
raku   -Ilib tools/bench.raku
rakupp -Ilib tools/bench.raku
mutsu  -Ilib tools/bench.raku
MATH_FACTORIAL_BACKEND=raku rakupp -Ilib tools/bench.raku
```

On a Raku++ released before 5.12 `[*]` over a range is a left-to-right fold
again, and `'core'` is slower than `'raku'`; the answers are the same.

## Scope

Integers only: no Gamma function, no `postfix:<!>`, no double or multi
factorials, no binomials.
