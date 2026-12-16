=begin pod

=head1 Math::Factorial

Exact factorials, fast on every engine, with a cache you can ask for. No
dependencies.

=head2 Synopsis

    use Math::Factorial;

    say factorial(20);              # 2432902008176640000
    say factorial(100_000).chars;   # 456574

    factorial(50_000, :cache);      # computed and kept
    factorial(50_010, :cache);      # 50000! times ten numbers
    factorial(49_990, :cache);      # 50000! divided by ten (Raku++)
    factorial-cache-clear();        # let the memory go

    say factorial-backend();        # 'core' on Raku++, 'raku' elsewhere

=head2 How

C<n!> is the product of C<1..n>, and the way to make that fast is to never
multiply a huge number by a small one: split the range in half, take each
half's product the same way, multiply the two. The big multiplications are
then few and balanced, which is where Karatsuba pays.

On Raku++ the engine has a faster way still for C<[*] 1..$n>, prime swing in
C++, and the module asks it to (C<factorial-backend> says C<'core'>).
Everywhere else the module builds the tree in Raku (C<'raku'>); on Rakudo
that is about 25 times faster than C<[*] 1..$n>, which multiplies left to
right.

C<0!> to C<20!> come from a table on every engine.

=head2 The cache

C<factorial($n, :cache)> keeps its answer, and builds it from the nearest
answer already kept rather than from 1:

=item from the B<nearest one below>, C<m!>, as C<m! × (m+1)⋯n>. On Raku++
only when C<m> is at least two thirds of C<n>: below that the engine computes
C<n!> afresh sooner;
=item from the B<nearest one above>, C<M!>, as C<M! ÷ (n+1)⋯M>, when C<M> is
much closer, on Raku++ only. A division costs far more than a multiplication,
so it is taken for 16 numbers at most, and when C<M - n> is under a 256th of
C<n - m> and a thousandth of C<n>; on Rakudo dividing a big C<Int> costs ten
times computing it, so there it is never taken.

A call without C<:cache> neither reads the cache nor adds to it. It is off by
default because a factorial is big: C<100000!> is 190 kB. What is kept stays
until C<factorial-cache-clear()> empties the cache.

Lookups and insertions are under a lock, so threads can share the cache; the
multiplications run outside it.

=end pod

unit module Math::Factorial;

# Which engine's own `[*]` over a range is fast: Raku++ computes `[*] 1..$n` by
# prime swing and any other range by product tree, in C++. On those the module
# hands the range over ('core'); on every other engine — Rakudo and
# mutsu fold `[*]` left to right, and an engine nobody has measured yet is
# assumed to — it builds the tree itself ('raku'), which is right everywhere
# and never quadratic. An engine joins the list once its `[*] 1..100000` beats
# this module's tree on it.
my constant @FAST-REDUCE = 'Raku++';

# MATH_FACTORIAL_BACKEND=raku forces the module's tree, =core the
# engine's `[*]`, on any engine: to measure one against the other, or to try an
# engine that is not on the list.
my Bool $CORE = do given %*ENV<MATH_FACTORIAL_BACKEND> // '' {
    when 'raku' { False }
    when 'core' { True }
    default     { so $*RAKU.compiler.name eq any(@FAST-REDUCE) }
};

# 0! .. 20!, the ones that fit in 64 bits.
my constant @SMALL =
    1, 1, 2, 6, 24, 120, 720, 5040, 40320, 362880, 3628800, 39916800,
    479001600, 6227020800, 87178291200, 1307674368000, 20922789888000,
    355687428096000, 6402373705728000, 121645100408832000,
    2432902008176640000;

# The engines whose own `[*]` over a SHORT range beats a Raku loop: there the
# tree's leaves are `[*] $lo..$hi` of up to 256 numbers, which made mutsu's
# 300000! 2.4 times faster (558 ms -> 234 ms). Rakudo's `[*]` costs more than
# the loop even over a few numbers (293 ms -> 550 ms), so it, and any engine
# not on the list, keeps leaves of 24 multiplied in a loop.
my constant @FAST-FOLD = 'Raku++', 'mutsu';
my Bool $FOLD = so $*RAKU.compiler.name eq any(@FAST-FOLD);
my Int  $LEAF = $FOLD ?? 256 !! 24;

# The product lo × (lo+1) × ⋯ × hi, by halving, down to leaves of $LEAF
# numbers, where the calls would cost more than they save.
our sub tree-product(Int:D $lo, Int:D $hi --> Int:D) {
    return 1 if $hi < $lo;
    if $hi - $lo < $LEAF {
        return [*] $lo .. $hi if $FOLD;
        my Int $p = $lo;
        $p *= $_ for $lo + 1 .. $hi;
        return $p;
    }
    my Int $mid = ($lo + $hi) div 2;
    tree-product($lo, $mid) * tree-product($mid + 1, $hi)
}

sub range-product(Int:D $lo, Int:D $hi --> Int:D) {
    return 1 if $hi < $lo;
    $CORE ?? ([*] $lo .. $hi) !! tree-product($lo, $hi)
}

# $n! for $n > 20, from nothing kept. The engine is asked for the whole
# `1 .. $n`, not for what is left above 20!: Raku++ has prime swing for a range
# from 1 only, and it takes half the tree's time (300000!, one core: 256 ms as
# `21 .. $n`, 116 ms as `1 .. $n`).
sub from-scratch(Int:D $n --> Int:D) {
    $CORE ?? ([*] 1 .. $n) !! @SMALL[20] * tree-product(21, $n)
}

# The cache: n => n!, and the n's in order, for finding neighbours.
my %held;
my Int @order;
my $lock = Lock.new;

# The index of the first element of @order that is > $n.
sub upper-bound(Int:D $n --> Int:D) {
    my Int $lo = 0;
    my Int $hi = +@order;
    while $lo < $hi {
        my Int $mid = ($lo + $hi) div 2;
        if @order[$mid] <= $n { $lo = $mid + 1 } else { $hi = $mid }
    }
    $lo
}

# Whether n! is cheaper as m! × (m+1)⋯n than from scratch. With the module's
# own tree it always is. Raku++ goes from scratch by prime swing and over
# (m+1)⋯n by tree, at twice the cost: measured from 5000! to 1000000!, the two
# meet when m is between 40% (all cores) and 65% (one core) of n.
sub up-pays(Int:D $n, Int:D $m --> Bool:D) {
    !$CORE || $m * 3 >= $n * 2
}

# Whether n! is cheaper as M! ÷ (n+1)⋯M. Measured on Raku++ (2026-12-16,
# arm64, one core), 300000! takes
#   100 ms from scratch,
#   14, 19, 33, 43, 65 ms as a division by 1, 4, 8, 16, 32 numbers,
#   14, 22, 36 ms up from a neighbour 500, 1000, 2000 numbers below,
# and the other sizes are alike. On Rakudo dividing a big Int costs the same at
# any divisor size — 3 s for 300000!, ten times computing it — so it never pays.
sub down-pays(Int:D $n, Int:D $m, $M --> Bool:D) {
    return False unless $CORE && $M.defined;
    my Int $d = $M - $n;
    $d <= 16 && $d * 1024 < $n && $d * 256 < $n - $m
}

sub from-cache(Int:D $n --> Int:D) {
    # Under the lock: an exact hit, or the neighbours to build from.
    my ($hit, $m, $mf, $M, $Mf) = $lock.protect: {
        with %held{$n} -> $v {
            ($v, Int, Int, Int, Int)
        }
        else {
            my Int $i = upper-bound($n);
            my ($m, $mf) = $i > 0 ?? (@order[$i - 1], %held{@order[$i - 1]})
                                  !! (20, @SMALL[20]);
            my ($M, $Mf) = $i < +@order ?? (@order[$i], %held{@order[$i]})
                                        !! (Int, Int);
            (Int, $m, $mf, $M, $Mf)
        }
    };
    return $hit if $hit.defined;

    my Int $f = down-pays($n, $m, $M) ?? $Mf div range-product($n + 1, $M)
             !! up-pays($n, $m)       ?? $mf * range-product($m + 1, $n)
             !! from-scratch($n);

    $lock.protect: {
        unless %held{$n}:exists {
            %held{$n} = $f;
            @order.splice(upper-bound($n), 0, $n);
        }
    };
    $f
}

our sub factorial(Int:D $n, Bool :$cache --> Int:D) is export {
    if $n < 0 {
        fail X::OutOfRange.new(
            what => 'Argument to factorial', got => $n, range => '0..Inf');
    }
    return @SMALL[$n] if $n <= 20;
    $cache ?? from-cache($n) !! from-scratch($n)
}

# Empties the cache, and lets its memory go.
our sub factorial-cache-clear(--> Nil) is export {
    $lock.protect: {
        %held = ();
        @order = ();
    };
}

# Not exported, for the test suite: the n whose n! is held, smallest first.
our sub cached(--> List:D) {
    $lock.protect: { @order.List }
}

# Which implementation multiplies: 'core' (the engine's own `[*]`, on an
# engine in @FAST-REDUCE) or 'raku' (this module's tree, on every other).
our sub factorial-backend(--> Str:D) is export {
    $CORE ?? 'core' !! 'raku'
}
