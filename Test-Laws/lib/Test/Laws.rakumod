# Test::Laws: a law is a predicate; a domain is a list of values; `law` tries one on the other.
#
# Everything random here comes from one integer generator written in plain Int
# arithmetic, so the same seed gives the same domains on every Raku implementation.
# That is what lets `table` lines from two implementations be compared line by line.

unit module Test::Laws;

# The seed is --seed=N on the law file's command line, else LAWS_SEED, and otherwise new
# on every run, so that each run tries values no run has tried. It is printed before the
# first law, to replay a run.
my $seed-argument = @*ARGS.map({ $_ ~~ /^ '--seed=' (\d+) $/ ?? ~$0 !! Empty }).head;
my Int $seed = ($seed-argument // %*ENV<LAWS_SEED> // (^4294967296).pick).Int;
my Bool $announced = False;
sub announce { say "# seed $seed" unless $announced; $announced = True }
my Int $state = $seed;
my Bool $tables = ?%*ENV<LAWS_TABLE>;

# The seed in use: --seed=N, LAWS_SEED, or one picked for this run.
sub laws-seed(--> Int) is export { $seed }
my Int $failed = 0;
my Int $laws = 0;
my Int $checked = 0;

# ---- the generator ----

sub rnd(Int $n --> Int) is export {
    $state = ($state * 6364136223846793005 + 1442695040888963407) % 18446744073709551616;
    ($state +> 16) % $n
}

# A non-negative Int of at most $bits bits.
sub rnd-bits(Int $bits --> Int) is export {
    my $v = 0;
    $v = $v * 4294967296 + rnd(4294967296) for ^(($bits + 31) div 32);
    $v % 2 ** $bits
}

sub one-of(@a) is export { my @all := @a.List; @all[rnd(+@all)] }

# ---- domains ----

my @int-edges = 0, 1, 2, 3, 7, 10, 255, 256, 2**31 - 1, 2**31, 2**32 - 1, 2**32, 2**32 + 1,
    2**53 - 1, 2**53, 2**53 + 1, 2**62, 2**63 - 1, 2**63, 2**63 + 1, 2**64 - 1, 2**64, 2**64 + 1,
    10**18, 10**19, 10**40, 2**127 - 1, 2**128, 2**200 + 1;

sub ints(Int :$n = 150) is export {
    my @v = flat @int-edges, @int-edges.map(-*);
    for ^$n {
        my $bits = rnd(2) ?? rnd(9) !! rnd(140);       # half of them small
        my $x = rnd-bits($bits);
        @v.push: rnd(2) ?? $x !! -$x;
    }
    @v
}

sub small-ints(Int :$max = 30) is export { (-$max .. $max).list }
sub naturals(Int :$n = 150) is export { ints(:$n).map(*.abs).list }
sub positives(Int :$n = 150) is export { ints(:$n).map(*.abs + 1).list }

# Rats that stay Rats: denominators well under 64 bits.
sub rats(Int :$n = 150) is export {
    my @v = 0.0, 1.0, -1.0, 2.0, -3.0, 0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 0.1, -0.1, 1/3, -1/3, 2/3,
        0.49999, 0.50001, 99.99, -99.99, 1/1000000007, 10**15 + 0.5, -(10**15) - 0.5, 123456789.987654321;
    for ^$n {
        my $num = rnd-bits(rnd(2) ?? rnd(8) !! rnd(50));
        my $den = 1 + rnd-bits(rnd(2) ?? rnd(5) !! rnd(28));
        @v.push: (rnd(2) ?? $num !! -$num) / $den;
    }
    @v
}

# Rats small enough that sums and products of three of them are still Rats.
sub small-rats(Int :$n = 150) is export {
    my @v = 0.0, 1.0, -1.0, 0.5, -0.5, 1/3, -2/3, 2.5, -7.25, 0.1;
    @v.push: (rnd(2001) - 1000) / (1 + rnd(60)) for ^$n;
    @v
}

# Finite Nums, each built exactly from an integer mantissa and a power of two.
sub finite-nums(Int :$n = 150) is export {
    my @v = 0e0, -0e0, 1e0, -1e0, 0.5e0, -0.5e0, 1.5e0, 2.5e0, -2.5e0, 0.1e0, 0.49999999999999994e0,
        -0.49999999999999994e0, 4503599627370495.5e0, 4503599627370497e0, 9007199254740992e0,
        9007199254740994e0, 9223372036854775808e0, 18446744073709551616e0, 1e15, 1e22, 1e23, 1e100,
        1.7976931348623157e308, -1.7976931348623157e308, 5e-324, -5e-324, 2.2250738585072014e-308,
        1e-7, 123456789.123e0, 3.141592653589793e0;
    for ^$n {
        my $m = rnd-bits(rnd(3) ?? 53 !! rnd(12));
        my $e = rnd(2) ?? rnd(70) - 60 !! rnd(2000) - 1070;
        my $x = $e >= 0 ?? ($m * 2 ** $e).Num !! FatRat.new($m, 2 ** -$e).Num;
        @v.push: rnd(2) ?? $x !! -$x;
    }
    @v.grep({ $_ != Inf && $_ != -Inf }).list
}

sub nums(Int :$n = 150) is export { flat finite-nums(:$n), Inf, -Inf }

# Every real except NaN. finite-reals leaves the infinities out too.
sub reals(Int :$n = 100) is export { flat ints(:$n), rats(:$n), nums(:$n) }
sub finite-reals(Int :$n = 100) is export { flat ints(:$n), rats(:$n), finite-nums(:$n) }

# Nums of ordinary size, for laws about functions that overflow or lose all precision at the ends.
sub tame-nums(Int :$n = 150) is export {
    my @v = 1e0, 0.5e0, 2e0, 10e0, 0.1e0, 3.7e0, 100.25e0, 1e-3, 12345.678e0;
    @v.push: (1 + rnd(2000000)) / (1 + rnd(2000)) + 0e0 for ^$n;
    @v
}

sub complexes(Int :$n = 100) is export {
    my @v = 0+0i, 1+0i, 0+1i, -1+0i, 0-1i, 1+1i, -1-1i, 3+4i, 0.5-2.5i, 1e3+1e-3i;
    @v.push: Complex.new((rnd(4001) - 2000) / (1 + rnd(40)), (rnd(4001) - 2000) / (1 + rnd(40))) for ^$n;
    @v
}

# Samples of pairs and triples. The full cross product is too large to be useful.
sub pairs-of(@a, @b, Int :$n = 400) is export {
    my @v; @v.push: (one-of(@a), one-of(@b)) for ^$n; @v.List
}
sub triples-of(@a, @b, @c, Int :$n = 400) is export {
    my @v; @v.push: (one-of(@a), one-of(@b), one-of(@c)) for ^$n; @v.List
}

# ---- comparisons laws need ----

# What a comparison returns when it fails: false, and it remembers both sides, so a
# broken law can say what it got. `a && b && c` gives back the first of these that failed.
class Mismatch is export {
    has $.got;
    has $.want;
    has Str $.how = '';
    method Bool(--> False) { }
    method gist { "got {$!got.raku}, expected {$!want.raku}" ~ ($!how ?? " ($!how)" !! '') }
}

sub close-enough($a, $b, $tol) {
    return True if $a === $b;
    if $a ~~ Complex || $b ~~ Complex {
        my ($x, $y) = $a + 0i, $b + 0i;
        return close-enough($x.re, $y.re, $tol) && close-enough($x.im, $y.im, $tol);
    }
    return True if $a == $b;
    return False if $a != $a || $b != $b || $a.abs == Inf || $b.abs == Inf;
    ($a - $b).abs <= $tol * (1, $a.abs, $b.abs).max
}

# Equal up to rounding: for laws about functions that are computed in floating point.
sub near($a, $b, :$tol = 1e-9) is export {
    close-enough($a, $b, $tol) || Mismatch.new(got => $a, want => $b, how => 'up to rounding')
}

# Equal by ==.
sub equal($a, $b) is export {
    $a == $b || Mismatch.new(got => $a, want => $b)
}

# Same value and same type.
sub same($a, $b) is export {
    ($a.WHAT === $b.WHAT && ($a === $b || ($a != $a && $b != $b)))
        || Mismatch.new(got => $a, want => $b, how => 'same type and value')
}

sub is-nan($x) is export { $x ~~ Num && $x != $x }
sub is-neg-zero($x) is export { $x ~~ Num && $x == 0 && atan2($x, -1e0) < 0 }

# ---- the checker ----

# The arguments of a law that takes several, each under the law's own name for it.
sub named-arguments($x, &pred) {
    my @names = try &pred.signature.params.map(*.name).list;
    my @values = $x ~~ List ?? $x.list !! ($x,);
    return Nil unless @names > 1 && @names == @values && @names.all.chars > 1;
    (@names Z @values).map(-> ($n, $v) { "$n = {$v.raku}" }).join(', ')
}

# The values of a domain that break a law, each written out, with what it threw if it threw.
#
# A predicate may answer with one truth value, or with a list of named parts
# ('abs' => ..., 'sign' => ...): the law holds when every part does.
#
# The first line of a counterexample is the value. More may follow, indented: the
# arguments by name, the parts that failed, and for a part (or a whole answer) that
# came from `near`, `equal` or `same`, what was got and what was expected.
#
# `law` and `table` take the whole domain before they start, so that a domain still
# being generated draws the same random numbers whether or not the law holds.
sub counterexamples(@domain, &pred, Int :$limit = 3) is export {
    my @bad;
    my @all = @domain.eager;
    for @all -> $x {
        $checked++;
        my $r = try pred(|$x);
        my $err = $!;
        $err = $r.exception if !$err && $r ~~ Failure;
        my @details;
        my $held;
        if $err {
            $held = False;
        }
        elsif $r ~~ Positional && $r.elems && $r.list.all ~~ Pair {
            my @failed = $r.list.grep({ !.value });
            $held = !@failed;
            @details.push: 'fails: ' ~ @failed.map(*.key).join(', ') if @failed;
            @details.push: "{.key}: {.value.gist}" for @failed.grep({ .value ~~ Mismatch });
        }
        else {
            $held = ?$r;
            @details.push: $r.gist if $r ~~ Mismatch;
        }
        unless $held {
            my $line = $x.raku;
            $line ~= "  ({$err.^name}: {$err.message.lines[0] // ''})" if $err;
            @details.unshift: $_ with named-arguments($x, &pred);
            @bad.push: ($line, |@details.map({ "        $_" })).join("\n");
            last if @bad >= $limit;
        }
    }
    @bad
}

# Tries a law on a domain and prints one TAP line. Returns whether the law held.
sub law(Str $name, @domain, &pred --> Bool) is export {
    announce;
    my @bad = counterexamples(@domain, &pred);
    $laws++;
    if @bad {
        $failed++;
        say "not ok $laws - $name";
        my $where = try { &pred.file.IO.basename ~ ' line ' ~ &pred.line };
        say "        stated at $where" if $where;
        say "    counterexample: $_" for @bad;
    }
    else {
        say "ok $laws - $name ({+@domain} values)";
    }
    !@bad
}

# How a result is written into a table: its type and value, or the type of what it threw.
sub show($v) is export {
    return 'undefined ' ~ $v.^name unless $v.defined;
    $v.^name ~ ' ' ~ ($v ~~ Num | Complex | Rat | FatRat | Int | Str | Bool ?? $v.raku !! $v.gist)
}

# Not a law: the value of &f at every point of a domain, printed for another
# implementation to be compared against. Only printed when LAWS_TABLE is set.
sub table(Str $name, @domain, &f, :&format = &show) is export {
    my @all = @domain.eager;
    return unless $tables;
    announce;
    for @all -> $x {
        my $r = try f(|$x);
        my $err = $!;
        $err = $r.exception if !$err && $r ~~ Failure;
        my $out;
        if $err { $out = "throws {$err.^name}" }
        else {
            $out = try format($r);
            $out = "cannot be written: {$!.^name}" if $!;
        }
        say "T\t$name\t{$x.raku}\t$out";
    }
}

# For results in floating point, where the last digits may honestly differ.
sub rounded($v) is export {
    return show($v) unless $v.defined;
    return 'Complex ' ~ rounded($v.re) ~ ' ' ~ rounded($v.im) if $v ~~ Complex;
    return show($v) unless $v ~~ Num;
    return "Num $v" if $v != $v || $v.abs == Inf || $v == 0;
    # Ten significant digits, worked out without sprintf or pow.
    my ($m, $e) = $v.abs, 0;
    while $m >= 10e0 { $m = $m / 10e0; $e++ }
    while $m <  1e0  { $m = $m * 10e0; $e-- }
    my $digits = ($m * 1e9).round;
    if $digits >= 10 ** 10 { $digits = $digits div 10; $e++ }
    "Num {$v < 0 ?? '-' !! ''}{$digits}e{$e - 9}"
}

sub done-laws is export {
    say "1..$laws";
    say "# $checked checks, $failed law{$failed == 1 ?? '' !! 's'} broken, seed $seed";
    exit $failed ?? 1 !! 0;
}
