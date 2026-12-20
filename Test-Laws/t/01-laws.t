use Test;
use lib $*PROGRAM.parent(2).add('lib').Str;
use Test::Laws;

plan 61;

# The generator.
ok rnd(10) ~~ ^10, 'rnd(n) is below n';
ok (rnd(1000) xx 200).unique.elems > 100, 'rnd is not constant';
ok rnd-bits(200) < 2 ** 200, 'rnd-bits(b) has at most b bits';
ok (rnd-bits(8) xx 300).max < 256, 'rnd-bits(8) stays below 256';
ok laws-seed() ~~ Int && laws-seed() >= 0, 'there is always a seed';
{
    my $lib = $*PROGRAM.parent(2).add('lib').Str;
    my $code = 'use Test::Laws; print laws-seed, " ", rnd(1000000), " ", rnd(1000000)';
    my &with-seed = -> $seed { my %env = %*ENV; %env<LAWS_SEED> = $seed; run($*EXECUTABLE, '-I', $lib, '-e', $code, :out, :%env).out.slurp(:close) };
    is with-seed('12345').words[0], '12345', 'LAWS_SEED sets the seed';
    is with-seed('12345'), with-seed('12345'), 'the same seed draws the same numbers';
    isnt with-seed('12345'), with-seed('54321'), 'another seed draws other numbers';
    my %both = %*ENV; %both<LAWS_SEED> = '12345';
    is run($*EXECUTABLE, '-I', $lib, '-e', $code, '--seed=777', :out, :env(%both)).out.slurp(:close).words[0], '777',
        '--seed=N on the command line sets the seed, ahead of LAWS_SEED';
    my %env = %*ENV; %env<LAWS_SEED>:delete;
    my @two = (^2).map({ run($*EXECUTABLE, '-I', $lib, '-e', $code, :out, :%env).out.slurp(:close) });
    isnt @two[0], @two[1], 'with no LAWS_SEED, two runs differ';
}
ok one-of(<a b c>) eq any(<a b c>), 'one-of picks an element';

# The domains.
ok ints.all ~~ Int, 'ints are Ints';
ok ints.first(*.abs > 2 ** 64).defined && ints.first(0).defined, 'ints reach past 64 bits and include 0';
ok rats.all ~~ Rat, 'rats are Rats';
ok small-rats.all ~~ Rat, 'small-rats are Rats';
ok finite-nums.all ~~ Num && !finite-nums.first({ $_ != $_ || .abs == Inf }).defined, 'finite-nums are finite Nums';
ok nums.first(Inf).defined && nums.first(-Inf).defined, 'nums include the infinities';
ok naturals.min >= 0 && positives.min >= 1, 'naturals start at 0 and positives at 1';
ok complexes.all ~~ Complex, 'complexes are Complex';
is pairs-of(ints, rats, :n(50)).elems, 50, 'pairs-of gives the number asked for';
ok pairs-of(ints, rats, :n(50)).map({ .[0] ~~ Int && .[1] ~~ Rat }).all, 'a pair has one value of each domain';
is triples-of(1 .. 3, 4 .. 6, 7 .. 9, :n(20)).map(*.elems).unique, (3,), 'triples-of gives triples';
is pairs-of(1 .. 30, 1 .. 30).map(*.join(' ')).unique.elems, 900, 'every pair, when there are few';
is triples-of(<a b>, (1, 2), (3, 4)).elems, 8, 'and every triple';
is pairs-of(1 .. 100, 1 .. 100).elems, 400, 'of many pairs 400 are drawn';
is-deeply pairs-of([[1, 2], [3]], ('x',)).map(*.[0]).List, ([1, 2], [3]), 'a list in a domain stays one value';

# The comparisons.
ok near(0.1e0 + 0.2e0, 0.3e0) && !near(1, 1.001) && near(1 + 2i, Complex.new(1, 2 + 1e-12)), 'near allows rounding and nothing more';
ok same(1, 1) && !same(1, 1e0) && same(NaN, NaN), 'same wants the type as well as the value';
ok is-nan(NaN) && !is-nan(1e0) && is-neg-zero(-0e0) && !is-neg-zero(0e0), 'is-nan and is-neg-zero';

# The checker.
is-deeply counterexamples(ints, -> $n { $n + 0 == $n }), [], 'a true law has no counterexamples';
is-deeply counterexamples([1, 2, 3, 4], -> $n { $n < 3 }), ['3', '4'], 'a false law names the values that break it';
is counterexamples((1 .. 100).list, -> $n { $n < 0 }, :limit(5)).elems, 5, 'the number of counterexamples is limited';
like counterexamples([0], -> $n { 1 div $n == 1 })[0], /^ '0' .* 'X::'/, 'a law that throws is broken, and says what was thrown';

# Saying more about a broken law.
is counterexamples([(1, 2),], -> $a, $b { $a > $b })[0], "\$(1, 2)\n        \$a = 1, \$b = 2", 'the arguments of a law that takes several are named';
is-deeply counterexamples([4], { $_ < 3 }), ['4'], 'a law of one argument shows just the value';
is counterexamples([2], -> $x { equal $x * 2, 5 })[0], "2\n        got 4, expected 5", 'equal says what it got and what it expected';
is counterexamples([2], -> $x { equal($x, 2) && near($x * 1e0, 3e0) })[0], "2\n        got 2e0, expected 3e0 (up to rounding)",
    'in a chain of &&, the comparison that failed is the one reported';
is counterexamples([2], -> $x { ('double' => equal($x * 2, 4), 'square' => equal($x ** 2, 5), 'odd' => $x % 2 == 1) })[0],
    "2\n        fails: square, odd\n        square: got 4, expected 5", 'named parts say which of them failed';

# Strings and lists.
ok strings.all ~~ Str && strings.grep(* eq '') && strings.grep(*.chars > 50), 'strings has the empty string and long ones';
ok ascii-strings.all ~~ /^ <[a..zA..Z0..9\ ]>* $/, 'ascii-strings stays in ASCII';
ok words-domain.all ~~ /^ \S+ $/, 'words-domain has no spaces and no empty word';
ok int-lists.all ~~ Array && int-lists.grep(*.elems == 0) && int-lists.grep(*.elems > 3), 'int-lists has empty and longer lists';
is counterexamples(int-lists, -> @a { @a.reverse.reverse.List eqv @a.List }).elems, 0, 'a list from lists-of is one argument';
is counterexamples(['ab'], -> $s { same-str($s.uc, 'Ab') && alike($s.comb, 1) })[0], "\"ab\"\n        got \"AB\", expected \"Ab\" (as strings)",
    'same-str and alike say what they got';


# Awkward values.
is counterexamples([Mu, 1], -> Mu $v { $v.defined }), ['Mu'], 'Mu may be in a domain';
is lists-of([(1, 2),], :n(0))[1].elems, 1, 'a list of one tuple holds the tuple, not its parts';
is counterexamples([(a => 1, b => 2),], -> $p, $q { $p.value > $q.value })[0], "\$(:a(1), :b(2))\n        \$p = :a(1), \$q = :b(2)", 'a tuple of pairs is named like any other';
ok !same('a', 'b') && same('a', 'a') && !same('1', 1), 'same compares strings as values, not as numbers';

# A value that cannot be printed breaks its law only, not the run.
my class Sour { method raku { die 'no text' }; method gist { die 'nor this' } }
is counterexamples([1], -> $x { alike(Sour.new, 2) })[0], "1\n        got a Sour that cannot be written (X::AdHoc), expected 2 (by eqv)",
    'a result that cannot be printed is named by its type';
is counterexamples([Sour.new], -> $x { False })[0], 'a Sour that cannot be written (X::AdHoc)', 'and so is such a value of the domain';

# What code throws.
ok throws-a({ die 'x' }) && throws-a({ 1 div 0 }, X::Numeric::DivideByZero), 'throws-a sees an exception and its type';
ok !throws-a({ 42 }) && !throws-a({ die 'x' }, X::Numeric::DivideByZero), 'throws-a wants an exception, of the type asked for';
ok throws-a({ (1, 2).map({ die 'late' }) }) && throws-a({ fail 'soft' }), 'throws-a reaches a lazy result and a Failure';
ok !exception-of({ 1 }).defined, 'exception-of code that runs to the end is undefined';

# Answers that could never be false, and laws that try nothing.
is counterexamples([2], -> $x { $x > 5 ?? True !! -1 })[0], "2\n        answers with Int, which is always true: an answer is True or False",
    'a number is no answer';
is counterexamples([2], -> $x { ('list' => $x.list, 'less' => $x < 5) })[0],
    "2\n        fails: list\n        list: answers with List, which is always true: an answer is True or False", 'nor is a list, in a named part';
is counterexamples([1, 2], -> $x { 'small' => $x < 2 })[0], "2\n        fails: small", 'a single part is checked like several';
is-deeply counterexamples([1, 2], -> $x { $x == 1 | 2 }), [], 'a junction is an answer';
is-deeply counterexamples([0], -> $x { $x }), ['0'], 'a value that counts as false breaks the law as before';
{
    my $lib = $*PROGRAM.parent(2).add('lib').Str;
    my $out = run($*EXECUTABLE, '-I', $lib, '-e', 'use Test::Laws; law "of nothing", ().List, -> $x { True }; done-laws', :out).out.slurp(:close);
    like $out, /'not ok 1 - of nothing' .* 'nothing to check'/, 'a law that tries nothing does not hold';
}
{
    my $lib = $*PROGRAM.parent(2).add('lib').Str;
    my %env = %*ENV; %env<LAWS_TABLE> = '1';
    my $out = run($*EXECUTABLE, '-I', $lib, '-e', 'use Test::Laws; table "kinds", (1, 2), -> $n { $n == 1 ?? Failure !! 5 }; done-laws', :out, :%env).out.slurp(:close);
    ok $out.contains("kinds\t1\t") && $out.contains("kinds\t2\tInt 5"), 'a table goes on after the type Failure itself';
}
