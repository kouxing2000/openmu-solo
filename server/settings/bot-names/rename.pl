#!/usr/bin/perl
# Creates the SQL which gives the names of the text file next to this script to bots which exist already.
#   psql -d openmu -At -F' ' -c "select c.\"Name\", cc.\"Number\" from data.\"Character\" c join data.\"Account\" a on a.\"Id\"=c.\"AccountId\" join config.\"CharacterClass\" cc on cc.\"Id\"=c.\"CharacterClassId\" where a.\"IsBot\" order by 1" > bots.txt
#   perl rename.pl bots.txt [percent] [seed] > rename.sql
# Run it for a stopped server, and make a backup before.
#
# The build and the style of a bot follow from its name (BotBuild.cs, BotStyle.cs, BotProgression.cs). So a bot only gets
# a name with the same build, outfit style and number of weapons; an elf who heals still heals afterwards.
use strict; use warnings; use utf8; use FindBin;
binmode STDOUT, ':encoding(UTF-8)'; binmode STDERR, ':encoding(UTF-8)';
my ($file, $percent, $seed) = ($ARGV[0], $ARGV[1] // 75, $ARGV[2] // 1);
srand $seed;

# The number of builds of a class for both variants, by the number of the class.
my %builds;
@builds{0, 2, 3} = ([3, 2]) x 3;
@builds{4, 6, 7, 8, 10, 11, 12, 13} = ([3, 3]) x 8;
@builds{16, 17, 20, 22, 23, 24, 25} = ([2, 2]) x 7;
my %may_have_two_weapons = map { $_ => 1 } 4, 6, 7, 12, 13;

sub mul { return ($_[0] * $_[1]) & 0xFFFFFFFF }
sub style_hash {
    my ($name, $topic) = @_;
    my $hash = 2166136261;
    $hash = mul($hash ^ ord, 16777619) for split //, $name;
    $hash = mul($hash ^ $topic, 16777619);
    $hash = mul($hash, 2654435761);
    $hash = mul($hash ^ ($hash >> 16), 2246822519);
    $hash = mul($hash ^ ($hash >> 13), 3266489917);
    return $hash ^ ($hash >> 16);
}

sub get_key {
    my ($name, $class) = @_;
    my $variant = 0; $variant += ord for split //, $name; $variant %= 2;
    my $outfit = style_hash($name, 1) % 100;
    my $counts = $builds{$class} // die "Unknown class: $class\n";
    return join '-', $variant, $outfit < 60 ? 'set' : $outfit < 85 ? 'mixed' : 'practical',
        style_hash($name, 3) % $counts->[$variant], $may_have_two_weapons{$class} && style_hash($name, 2) % 100 < 40 ? 'two' : 'one';
}

sub shuffle { my @l = @_; for my $i (reverse 1 .. $#l) { my $j = int rand($i + 1); @l[$i, $j] = @l[$j, $i] } return @l }

open my $in, '<:encoding(UTF-8)', "$FindBin::Bin/names.zh-CN.txt" or die "names.zh-CN.txt: $!";
my @names = map { split } grep { !/^#/ } <$in>; close $in;
open $in, '<:encoding(UTF-8)', $file or die "$file: $!";
my @bots = map { s/\s+$//; [split / /] } grep { /\S/ } <$in>; close $in;
my %used = map { lc $_->[0] => 1 } @bots;
@names = shuffle(grep { !$used{lc $_} } @names);
my $count = int(@bots * $percent / 100 + 0.5) - grep { $_->[0] =~ /[^\x00-\x7f]/ } @bots;
my (@pairs, $missing);
for my $bot (shuffle(grep { $_->[0] !~ /[^\x00-\x7f]/ } @bots)) {
    last if @pairs >= $count;
    my ($old, $class) = @$bot;
    my $key = get_key($old, $class);
    my ($index) = grep { get_key($names[$_], $class) eq $key } 0 .. $#names;
    if (!defined $index) { $missing++; next }
    push @pairs, [$old, splice(@names, $index, 1)];
}
printf STDERR "%d of %d bots get a new name, there was no fitting name for %d.\n", scalar @pairs, scalar @bots, $missing // 0;
my $values = join ",\n", map { "    ('$_->[0]', '$_->[1]')" } sort { $a->[0] cmp $b->[0] } @pairs;
my $total = @pairs;
print <<"SQL";
-- Gives bots Chinese names. Created by bot-names/rename.pl, for a stopped server.
\\set ON_ERROR_STOP on
begin;
create temporary table bot_names(old text primary key, new text unique) on commit drop;
insert into bot_names values
$values;
do \$\$
declare renamed integer;
begin
    update data."Character" c set "Name"=n.new
    from bot_names n, data."Account" a
    where c."Name"=n.old and a."Id"=c."AccountId" and a."IsBot";
    get diagnostics renamed = row_count;
    if renamed <> $total then raise exception 'Only % of $total bots were found.', renamed; end if;
end \$\$;
commit;
SQL
