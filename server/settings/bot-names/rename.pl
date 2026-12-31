#!/usr/bin/perl
# Creates the SQL which gives the names of the text files next to this script to bots which exist already: to those whose
# name doesn't suit their gender, and to as many others with an English name that the wanted share has a Chinese one.
#   psql -d openmu -At -F' ' -f bots.sql > bots.txt
#   perl rename.pl bots.txt [percent] [seed] > rename.sql
# Run it for a stopped server, and make a backup before. update.ps1 does all of this once, with 0 percent.
#
# The build and the style of a bot follow from its name (BotBuild.cs, BotStyle.cs, BotProgression.cs). So a bot only gets
# a name with the same build, outfit style and number of weapons; an elf who heals still heals afterwards. One who spends
# nearly everything for energy keeps her light set, too, and whether it should be an ancient or an excellent one.
use strict; use warnings; use utf8;
# The folder of this script. FindBin of the perl of Git doesn't understand a path like C:\game\rename.pl.
BEGIN { (my $folder = $0) =~ tr!\\!/!; unshift @INC, $folder =~ m!^(.*)/! ? $1 : '.' }
use names;
binmode STDOUT, ':encoding(UTF-8)'; binmode STDERR, ':encoding(UTF-8)';
my ($file, $percent, $seed) = ($ARGV[0], $ARGV[1] // 75, $ARGV[2] // 1);
srand $seed;

# The number of builds of a class for both variants, by the number of the class.
my %builds;
@builds{0, 2, 3} = ([3, 2]) x 3;
@builds{4, 6, 7, 8, 10, 11, 12, 13} = ([3, 3]) x 8;
@builds{16, 17, 20, 22, 23, 24, 25} = ([2, 2]) x 7;
my %may_have_two_weapons = map { $_ => 1 } 4, 6, 7, 12, 13;
my %is_elf = map { $_ => 1 } 8, 10, 11;
my %is_female = map { $_ => 1 } 8, 10, 11, 20, 22, 23;

# The English names which only suit one gender, see BotNameGenerator.cs.
my $first_name = join '|', qw(Kaiser Loki Odin Ronin Kenji Marco Diego Lucas Ivan Sven Aiden Hugo Leon Felix Oscar Ryu Max Neo Tank
    Dante Vlad Igor Hiro Shin Kai Axel Bruno Cain Ezra Kato Kenzo Koda Milo Niko Orion Otto Pablo Rex Rocco Taro Theo Zane Jester
    Prophet Rusty Sarge Ozzy Daiki Bjorn Erik Matteo Rafael Tiago Andre Yusuf Omar Tariq Amir Dmitri Boris Cosmo Falco Hector Jasper
    Logan Nash Otis Ruben Silas Tobias Vince Diesel Ludo);
my $for_men = qr/^Mr[A-Z]|^(?:i|x|The|Lil)?(?:$first_name)[a-z]?$|[a-z](?:Lord|King|Boar|Stag|Bull|Baron|Brute|Chief|Duke|Monk|Priest|Prince|Wizard|Warlock)$|^[A-Z][a-z]+(?:dor|rik|gar|ric|mir|dan|ron|oth|ius)$/;
my $for_women = qr/^Miss[A-Z]|^(?:i|x|The|Lil)?(?:Kira|Sakura|Elena|Nina|Luna|Mia|Faye|Gaia|Hana|Iris|Juno|Lexi|Lyra|Maya|Rhea|Freya|Astrid|Ingrid)[a-z]?$|[a-z](?:Queen|Witch)$|^[A-Z][a-z]+(?:ana|ella|ara|une)$/;

sub mul { return ($_[0] * $_[1]) & 0xFFFFFFFF }
sub style_hash {
    my ($name, $topic, $value) = @_;
    my $hash = 2166136261;
    $hash = mul($hash ^ ord, 16777619) for split //, $name;
    $hash = mul($hash ^ $topic, 16777619);
    $hash = mul($hash ^ ($value // 0), 2654435761);
    $hash = mul($hash ^ ($hash >> 16), 2246822519);
    $hash = mul($hash ^ ($hash >> 13), 3266489917);
    return $hash ^ ($hash >> 16);
}

sub get_key {
    my ($name, $class) = @_;
    my $variant = 0; $variant += ord for split //, $name; $variant %= 2;
    my $outfit = style_hash($name, 1) % 100;
    my $counts = $builds{$class} // die "Unknown class: $class\n";
    if ($is_elf{$class} && $variant == 1 && style_hash($name, 3) % 3 == 2) {
        my ($set) = sort { style_hash($name, 5, ($a << 8) + 7) <=> style_hash($name, 5, ($b << 8) + 7) } 12 .. 14;
        return join '-', 'pure', $set, style_hash($name, 7) % 2;
    }
    return join '-', $variant, $outfit < 60 ? 'set' : $outfit < 85 ? 'mixed' : 'practical',
        style_hash($name, 3) % $counts->[$variant], $may_have_two_weapons{$class} && style_hash($name, 2) % 100 < 40 ? 'two' : 'one';
}

sub shuffle { my @l = @_; for my $i (reverse 1 .. $#l) { my $j = int rand($i + 1); @l[$i, $j] = @l[$j, $i] } return @l }

open my $in, '<:encoding(UTF-8)', $file or die "$file: $!";
my @bots = map { s/\s+$//; [split / /] } grep { /\S/ } <$in>; close $in;
my %used = map { lc $_->[0] => 1 } @bots;
@bots = grep { $_->[1] ne '-' } @bots; # The others are no bots, or they keep their name.
my (%only_for, %names);
$only_for{$_} = 0 for read_names('names-male');
$only_for{$_} = 1 for read_names('names-female');
$names{all} = [shuffle(grep { !$used{lc $_} } read_names('names'))];
$names{$_} = [shuffle(grep { !$used{lc $_} } read_names($_ ? 'names-female' : 'names-male'))] for 0, 1;

sub is_unsuitable {
    my ($name, $class) = @_;
    my $female = $is_female{$class} ? 1 : 0;
    return $only_for{$name} != $female if exists $only_for{$name};
    return $name =~ ($female ? $for_men : $for_women);
}

my $chinese = qr/[^\x00-\x7f]/;
my @unsuitable = grep { is_unsuitable(@$_) } @bots;
my %is_unsuitable = map { $_->[0] => 1 } @unsuitable;
my $count = @unsuitable + int(@bots * $percent / 100 + 0.5) - grep { $_->[0] =~ $chinese || $is_unsuitable{$_->[0]} } @bots;
my (@pairs, $missing);
for my $bot (shuffle(@unsuitable), shuffle(grep { !$is_unsuitable{$_->[0]} && $_->[0] !~ $chinese } @bots)) {
    last if @pairs >= $count && !$is_unsuitable{$bot->[0]};
    my ($old, $class) = @$bot;
    my $key = get_key($old, $class);
    my $new;
    # The names for the own gender first: they make the difference.
    for my $list (@names{$is_female{$class} ? 1 : 0, 'all'}) {
        my ($index) = grep { get_key($list->[$_], $class) eq $key } 0 .. $#$list;
        next if !defined $index;
        $new = splice(@$list, $index, 1);
        last;
    }
    if (!defined $new) { $missing++; print STDERR "There was no fitting name for $old ($key).\n"; next }
    push @pairs, [$old, $new];
}
exit if !@pairs;
my $values = join ",\n", map { "    ('$_->[0]', '$_->[1]')" } sort { $a->[0] cmp $b->[0] } @pairs;
my $total = @pairs;
print <<"SQL";
-- Gives $total of @{[scalar @bots]} bots Chinese names. Created by bot-names/rename.pl, for a stopped server.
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
