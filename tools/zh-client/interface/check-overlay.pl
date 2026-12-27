# Compares the Chinese texts with the English ones: perl check-overlay.pl <src/Localization> <overlay folder>
# printf placeholders must be the same in the same order; also lists what has no Chinese text.
# One text is shown without printf, so its %% has to be a single %.
use strict; use warnings; use utf8; binmode STDOUT, ':utf8'; my ($src, $over) = @ARGV; my $bad = 0; my $lines = sub { my $n = () = $_[0] =~ m{\n}g; $n };
sub load { my %h; open my $f, '<:encoding(UTF-8)', $_[0] or return \%h; local $/; my $x = <$f>; while ($x =~ m{<data name="([^"]*)"[^>]*>\s*<value>(.*?)</value>}gs) { my ($k, $v) = ($1, $2); $k =~ s/&quot;/"/g; $h{$k} = $v } \%h }
sub marks { join ' ', ($_[0] =~ /%%|%[-+ 0#]*[0-9]*(?:\.[0-9]+)?(?:I64|ll|l|h)?[a-zA-Z]|\{[^}]*\}|\\n|&lt;|&gt;/g) }
for my $g (qw(Game Dialog Metadata)) {
    my ($en, $zh, $ov) = (load("$src/$g.en.resx"), load("$src/$g.zh-CN.resx"), load("$over/$g.zh-CN.resx")); my (%all) = (%$zh, %$ov); my @left;
    for my $k (sort keys %$ov) { if (!exists $en->{$k}) { print "UNKNOWN KEY $g: $k\n"; $bad++ } elsif ($k ne "one of the certain weapons to 50%%." && marks($en->{$k}) ne marks($ov->{$k}) || $lines->($en->{$k}) != $lines->($ov->{$k})) { print "PLACEHOLDER $g: $k | $en->{$k} | $ov->{$k}\n"; $bad++ } }
    for my $k (sort keys %$en) { my $v = $all{$k}; next if defined $v && $v =~ /\p{Han}/; (my $w = $v // $en->{$k}) =~ s/%[-+.0-9]*[a-zA-Z]+|\\n|\{[^}]*\}|&\w+;//g; push @left, $v // $en->{$k} if $w =~ /[A-Za-z]{2}/ }
    print "$g: ", scalar(keys %$en), " texts, ", scalar(@left), " without Chinese\n"; print "   ", join(' | ', map { substr($_, 0, 40) } @left), "\n" if @left;
}
print $bad ? "FAIL: $bad\n" : "PASS\n"; exit($bad ? 1 : 0);
