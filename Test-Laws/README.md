# Test::Laws

Testing by laws.

## Version

0.0.3

## Synopsis

```raku
use Test::Laws;

law 'abs(-x) == abs(x)',             reals, -> $x { (-$x).abs == $x.abs };
law 'a + b == b + a',                pairs-of(ints, rats), -> $a, $b { $a + $b == $b + $a };
law 'sqrt(x)**2 is x',               tame-nums, -> $x { near $x.sqrt ** 2, $x };

done-laws;
```

```
# seed 2871640235
ok 1 - abs(-x) == abs(x) (414 values)
ok 2 - a + b == b + a (400 values)
ok 3 - sqrt(x)**2 is x (159 values)
1..3
# 973 checks, 0 laws broken, seed 2871640235
```

A broken law prints up to three counterexamples, and what was thrown if the
predicate threw:

```
not ok 1 - x ** -1 == 1 / x
    counterexample: -16
```

## Laws vs. tests

A test checks one value:

```raku
use Test;

is sign(-100), -1;
```

A law checks every value of a domain:

```raku
use Test::Laws;

law 'sign(-x) == -sign(x)', 
    reals, 
    -> $x { sign(-$x) == -sign($x) };
```

The test says `sign(-100)` is `-1`. The law says `sign(-x) == -sign(x)` for
every real `x`, and is then tried on a few hundred values chosen where bugs
live: zero and its neighbours, the 32-, 53- and 64-bit boundaries, big integers,
denormal and huge floating-point numbers, the infinities.

## The same values everywhere, and new ones every run

Every random value comes from one integer generator written in plain `Int`
arithmetic, so a seed gives the same domains on every Raku implementation.

With nothing set, the seed is new on every run, so each run tries values no run
has tried before. It is printed before the first law and again by `done-laws`.
Pass `--seed=N` to the law file, or set `LAWS_SEED`, to replay a run, and always in a gate, where a law that breaks
on one seed in ten must not make the result flicker. The edge values (zero, the
53- and 64-bit boundaries, the infinities) are in every domain whatever the seed.

## Routines

### The checker

| | |
|---|---|
| `law($name, @domain, &pred)` | Tries `&pred` on every value of `@domain`, prints one TAP line, returns whether the law held. A predicate of one parameter gets each value whole, also when it is a list; one of several parameters gets a tuple, one part each. It answers with `True` or `False`, with what a comparison below returned, or with named parts, `('abs' => ..., 'sign' => ...)`, and then a broken law says which parts failed. Any other answer that counts as true, such as `-1` or a list, could never fail, so it breaks the law and is named; so does an empty domain, where nothing was checked. |
| `counterexamples(@domain, &pred, :$limit = 3)` | The values that break the law, written with `.raku`. Prints nothing. |
| `table($name, @domain, &f, :&format)` | Not a law: prints the value of `&f` at every point, one tab-separated line each, when `LAWS_TABLE` is set. Two implementations' tables can be compared line by line. |
| `done-laws` | Prints the plan and a summary, and exits with 1 if a law was broken. |

### The domains

| | |
|---|---|
| `ints`, `naturals`, `positives`, `small-ints` | Integers: edge values and random ones of up to 140 bits |
| `rats`, `small-rats` | Rats that stay Rats; `small-rats` stay Rats through sums and products of three |
| `finite-nums`, `nums`, `tame-nums` | Nums built exactly from a mantissa and a power of two; `nums` adds the infinities; `tame-nums` are of ordinary size |
| `reals`, `finite-reals` | All of the above together. `NaN` is never included: add it where a law is about it. |
| `complexes` | Complex numbers |
| `strings`, `ascii-strings`, `words-domain` | Strings: edge cases (empty, spaces, line ends, combining marks, characters outside the BMP) and random ones; ASCII only; words without spaces |
| `lists-of(@a, :$n, :$max)`, `int-lists` | Lists drawn from a domain, the empty list and repeats among them; `int-lists` holds small integers |
| `pairs-of(@a, @b, :$n)`, `triples-of(@a, @b, @c, :$n)` | Pairs and triples: all of them when there are at most `$n` (1,000 when it is left out), otherwise `$n` (400) drawn at random |
| `rnd($n)`, `rnd-bits($bits)`, `one-of(@a)` | The generator itself, for building domains of your own |

### The comparisons

| | |
|---|---|
| `equal($a, $b)` | Equal by `==` |
| `near($a, $b, :$tol = 1e-9)` | Equal up to rounding, for real and complex numbers |
| `same($a, $b)` | The same value and the same type |
| `same-str($a, $b)` | The same string |
| `alike($a, $b)` | Equivalent by `eqv` |
| `throws-a(&code, $type = Exception)` | The code throws, or fails with, an exception of that type |
| `exception-of(&code)` | The exception itself, or `Nil` |
| `is-nan($x)`, `is-neg-zero($x)` | What `==` cannot tell |
| `show($v)`, `rounded($v)` | How a result is written in a table: exactly, or to ten significant digits |

The first six return a false value that remembers both sides when they fail, so
a broken law can say what it got and what it expected:

```
not ok 9 - a Cool object uses its Numeric
        stated at cool-num.raku line 30
    counterexample: 1
        fails: abs, sign
        abs: got 0e0, expected 1
        sign: got 0, expected 1
```

## See also

[RakuLaws](https://github.com/ash/rakulaws): the laws of Raku itself, written
with this module and laid out as Roast is, to run on any Raku implementation.

[Laws](https://github.com/FCO/Laws) by FCO: the same idea taken to proofs, laws
about Raku code proved by a solver for every value instead of tried on many.

## Background

- Inspired by [the message by SmokeMachine](https://irclogs.raku.org/raku/2026-12-18.html#17:18)
  on `#raku`, asking whether laws make sense for Raku.
- [Rattle](https://github.com/anthropics/rattle), the language whose contracts
  and proofs set off the question of what a test leaves unsaid.
- [Raku beyond Roast: what is enough?](https://raku-advent.blog/2026/12/06/day-6-raku-beyond-roast-what-is-enough/),
  the Raku Advent Calendar post of 6 December 2026.

## Author

Andrew Shitov

https://github.com/ash

## License

Artistic-2.0
