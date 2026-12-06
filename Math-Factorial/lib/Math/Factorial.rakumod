=begin pod

=head1 Math::Factorial

Exact factorials, fast on every engine, with a cache you can turn on. No
dependencies.

=head2 Synopsis

    use Math::Factorial;

    say factorial(20);              # 2432902008176640000
    say factorial(100_000).chars;   # 456574

    factorial-cache(True);          # from now on, keep every answer
    factorial(50_000);              # computed and kept
    factorial(50_010);              # 50000! times ten numbers
    factorial(49_990);              # 50000! divided by ten (Raku++)
    say factorial-cached();         # (49990 50000 50010)
    factorial-cache(False);         # stop, and let the memory go

    say factorial-backend();        # 'core' on Raku++, 'raku' elsewhere

=head2 How

C<n!> is the product of C<1..n>, and the way to make that fast is to never
multiply a huge number by a small one: split the range in half, take each
half's product the same way, multiply the two. The big multiplications are
then few and balanced, which is where Karatsuba pays.

On Raku++ the engine already does this for C<[*] 1..$n>, in C++, and the
module asks it to (C<factorial-backend> says C<'core'>). Everywhere else the
module does it in Raku (C<'raku'>); on Rakudo that is about 25 times faster
than C<[*] 1..$n>, which multiplies left to right.

C<0!> to C<20!> come from a table on every engine.

=head2 The cache

Off by default, because a factorial is big: C<100000!> is 190 kB, and a cache
of them is memory the program did not ask for. When it is on, every answer is
kept, and a new one is built from the nearest kept answer rather than from 1:

=item from the B<nearest one below>, C<m!>, as C<m! × (m+1)⋯n>;
=item from the B<nearest one above>, C<M!>, as C<M! ÷ (n+1)⋯M>, when C<M> is
much closer, on Raku++ only. A division costs far more than a multiplication,
so it is taken only when C<M - n> is under a sixty-fourth of C<n - m> and a
thousandth of C<n>; on Rakudo dividing a big C<Int> costs ten times computing
it, so there it is never taken.

C<factorial($n, :cache)> uses and fills the cache for one call while it is
off; C<factorial($n, :!cache)> leaves it alone for one call while it is on.

Lookups and insertions are under a lock, so the cache can be shared by
threads; the multiplications run outside it.

=end pod

unit module Math::Factorial;

# Which engine multiplies a range by product tree in its own `[*]`. On those
# the module hands the range over ('core'); on every other engine — Rakudo and
# mutsu fold `[*]` left to right, and an engine nobody has measured yet is
# assumed to — it builds the tree itself ('raku'), which is right everywhere
# and never quadratic. An engine joins the list once its `[*] 1..100000` beats
# this module's tree on it.
my constant @TREE-REDUCE = 'Raku++';

# MATH_FACTORIAL_BACKEND=raku forces the module's tree, =core the
# engine's `[*]`, on any engine: to measure one against the other, or to try an
# engine that is not on the list.
my Bool $CORE = do given %*ENV<MATH_FACTORIAL_BACKEND> // '' {
    when 'raku' { False }
    when 'core' { True }
    default     { so $*RAKU.compiler.name eq any(@TREE-REDUCE) }
};

# 0! .. 20!, the ones that fit in 64 bits. (A loop, not `[\*] 1, |(1..20)`:
# mutsu does not slip the range there.)
my @SMALL = 1;
@SMALL.push(@SMALL.tail * $_) for 1..20;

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

# The cache: n => n!, and the n's in order, for finding neighbours.
my %held;
my Int @order;
my Bool $caching = False;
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

# Whether n! is cheaper as M! ÷ (n+1)⋯M than as m! × (m+1)⋯n. Measured on
# Raku++ (2026-12-06, arm64): dividing 300000! by d numbers costs about
# 0.6 ms per number, while building it from 20! costs 670 ms and stepping up
# 1000 numbers from a kept neighbour 13 ms; the two bounds keep the division
# well inside both. On Rakudo dividing a big Int costs the same at any
# divisor size — 3 s for 300000!, ten times computing it — so it never pays.
sub down-pays(Int:D $n, Int:D $m, $M --> Bool:D) {
    return False unless $CORE && $M.defined;
    my Int $d = $M - $n;
    $d * 64 < $n - $m && $d * 1024 < $n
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

    my Int $f = down-pays($n, $m, $M)
        ?? $Mf div range-product($n + 1, $M)
        !! $mf * range-product($m + 1, $n);

    $lock.protect: {
        unless %held{$n}:exists {
            %held{$n} = $f;
            @order.splice(upper-bound($n), 0, $n);
        }
    };
    $f
}

our sub factorial(Int:D $n, Bool :$cache = $caching --> Int:D) is export {
    if $n < 0 {
        fail X::OutOfRange.new(
            what => 'Argument to factorial', got => $n, range => '0..Inf');
    }
    return @SMALL[$n] if $n <= 20;
    $cache ?? from-cache($n) !! @SMALL[20] * range-product(21, $n)
}

# factorial-cache() says whether the cache is on; factorial-cache(True) turns
# it on, factorial-cache(False) turns it off and empties it.
our proto factorial-cache(|) is export {*}
our multi factorial-cache(--> Bool:D) { $caching }
our multi factorial-cache(Bool:D $on --> Bool:D) {
    $caching = $on;
    factorial-cache-clear() unless $on;
    $caching
}

# Empties the cache and leaves it on or off as it was.
our sub factorial-cache-clear(--> Nil) is export {
    $lock.protect: {
        %held = ();
        @order = ();
    };
}

# The n whose n! is held, smallest first.
our sub factorial-cached(--> List:D) is export {
    $lock.protect: { @order.List }
}

# Which implementation multiplies: 'core' (the engine's own `[*]`, on an
# engine in @TREE-REDUCE) or 'raku' (this module's tree, on every other).
our sub factorial-backend(--> Str:D) is export {
    $CORE ?? 'core' !! 'raku'
}
