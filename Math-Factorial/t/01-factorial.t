use Test;
use Math::Factorial;

# Values against the plain definition, on whichever backend answers, and
# against this module's own Raku tree, so on Raku++ the engine's `[*]` and
# the tree are checked against each other.

diag "factorial-backend: {factorial-backend}";
ok factorial-backend() eq 'core' | 'raku', 'a known backend';

is factorial(0), 1, '0!';
is factorial(1), 1, '1!';
is factorial(5), 120, '5!';
is factorial(20), 2432902008176640000, '20!, the last from the table';
is factorial(21), 51090942171709440000, '21!, the first computed';
is factorial(25), 15511210043330985984000000, '25!';

sub slow(Int $n) { my Int $p = 1; $p *= $_ for 1..$n; $p }
for 0..200 -> $n {
    die "$n! differs" unless factorial($n) == slow($n);
}
pass '0! .. 200! equal a running product';

for 1000, 3001, 10007 -> $n {
    is factorial($n), slow($n), "$n!";
}

is Math::Factorial::tree-product(1, 10007), slow(10007),
    'the Raku tree agrees too';
# Raku++ goes over to prime swing at 2000!
for 1999, 2000, 2001, 30_011 -> $n {
    ok factorial($n) == Math::Factorial::tree-product(1, $n),
        "$n! equals the Raku tree's";
}
is Math::Factorial::tree-product(5, 4), 1, 'an empty range is 1';
is Math::Factorial::tree-product(7, 7), 7, 'one number is itself';

is factorial(100_000).chars, 456574, '100000! has 456574 digits';
is factorial(1000) % 10**249, 0, '1000! ends in 249 zeros';
isnt factorial(1000) % 10**250, 0, '... and not 250';

isa-ok factorial(30), Int, 'an Int';
fails-like { factorial(-1) }, X::OutOfRange, 'a negative argument fails';
throws-like { factorial(2.5) }, X::TypeCheck, 'a Rat is refused';

done-testing;
