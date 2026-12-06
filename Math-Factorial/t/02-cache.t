use Test;
use Math::Factorial;

sub slow(Int $n) { my Int $p = 1; $p *= $_ for 1..$n; $p }
sub held() { Math::Factorial::cached() }

factorial(500);
is-deeply held(), (), 'a call without :cache keeps nothing';

is factorial(5000, :cache), slow(5000), '5000!, from scratch';
is-deeply held(), (5000,), 'kept';
is factorial(5000, :cache), slow(5000), 'a hit is the same value';

is factorial(6000, :cache), slow(6000), '6000!, up from 5000!';
is factorial(4000, :cache), slow(4000), '4000!, up from the table';
is factorial(5999, :cache), slow(5999), '5999!, next to 6000!';
is factorial(5001, :cache), slow(5001), '5001!, up from 5000!';
is-deeply held(), (4000, 5000, 5001, 5999, 6000), 'kept in order';

factorial(10, :cache);
is held().elems, 5, 'the table is not cached';

is factorial(4500), slow(4500), 'without :cache, a value between kept ones';
is held().elems, 5, '... is not kept';

factorial-cache-clear();
is-deeply held(), (), 'cleared';
is factorial(5000, :cache), slow(5000), 'and filled again';
is-deeply held(), (5000,), 'kept again';

# Many threads asking for overlapping values at once: every answer right,
# every n held once.
factorial-cache-clear();
my @n = flat (300..340).pick(*) xx 4;
my @got = await @n.map(-> $n { start { $n => factorial($n, :cache) } });
is @got.grep({ .value != slow(.key) }).elems, 0, 'threaded answers';
is-deeply held().Array, [300..340], 'each n held once, in order';

factorial-cache-clear();
done-testing;
