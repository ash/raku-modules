# Times factorial() on this engine: cold, then what the cache saves.
#   raku   -Ilib tools/bench.raku
#   rakupp -Ilib tools/bench.raku
#   MATH_FACTORIAL_BACKEND=raku rakupp -Ilib tools/bench.raku
use Math::Factorial;

sub ms(&code) { my $t = now; code(); sprintf '%8.1f ms', (now - $t) * 1000 }

say "{$*RAKU.compiler.name} {$*RAKU.compiler.version}, backend {factorial-backend}";
my @n = @*ARGS ?? @*ARGS».Int !! (10_000, 100_000, 300_000);
for @n -> $n {
    say sprintf '%8d!  plain %s', $n, ms { factorial($n) };
}
my $n = @n.max;
say ":cache, $n:";
say '  first     ', ms { factorial($n, :cache) };
say '  again     ', ms { factorial($n, :cache) };
say "  {$n + 1000}     ", ms({ factorial($n + 1000, :cache) }), '  (from the kept one)';
say "  {$n - 100}     ", ms({ factorial($n - 100, :cache) }), '  (from the kept one)';
