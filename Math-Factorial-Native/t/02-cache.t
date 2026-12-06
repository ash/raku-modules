use Test;
use Math::Factorial::Native;

sub slow(Int $n) { my Int $p = 1; $p *= $_ for 1..$n; $p }

nok factorial-cache(), 'off by default';
factorial(500);
is-deeply factorial-cached(), (), 'nothing is kept while off';

ok factorial-cache(True), 'turned on';
ok factorial-cache(), 'and says so';

is factorial(5000), slow(5000), '5000!, from scratch';
is-deeply factorial-cached(), (5000,), 'kept';
is factorial(5000), slow(5000), 'a hit is the same value';

is factorial(6000), slow(6000), '6000!, up from 5000!';
is factorial(4000), slow(4000), '4000!, up from the table';
is factorial(5999), slow(5999), '5999!, next to 6000!';
is factorial(5001), slow(5001), '5001!, up from 5000!';
is-deeply factorial-cached(), (4000, 5000, 5001, 5999, 6000), 'kept in order';

factorial(10);
is-deeply factorial-cached().elems, 5, 'the table is not cached';

factorial-cache-clear();
is-deeply factorial-cached(), (), 'cleared';
ok factorial-cache(), 'and still on';

factorial(300);
nok factorial-cache(False), 'turned off';
is-deeply factorial-cached(), (), 'turning off empties it';

is factorial(700, :cache), slow(700), ':cache for one call';
is-deeply factorial-cached(), (700,), 'that call fills it';
nok factorial-cache(), 'and the cache stays off';

factorial-cache(True);
is factorial(800, :!cache), slow(800), ':!cache for one call';
is-deeply factorial-cached(), (700,), 'that call leaves it alone';

# Many threads asking for overlapping values at once: every answer right,
# every n held once.
factorial-cache-clear();
my @n = flat (300..340).pick(*) xx 4;
my @got = await @n.map(-> $n { start { $n => factorial($n) } });
is @got.grep({ .value != slow(.key) }).elems, 0, 'threaded answers';
my @held = factorial-cached();
is-deeply @held, [300..340], 'each n held once, in order';

factorial-cache(False);
done-testing;
