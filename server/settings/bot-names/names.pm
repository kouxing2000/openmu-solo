# Reads the names of the text files next to this module, for build.pl and rename.pl.
use strict; use warnings; use utf8;
my $folder = __FILE__ =~ m!^(.*)/! ? $1 : '.';

sub read_names {
    my ($file) = @_;
    open my $in, '<:encoding(UTF-8)', "$folder/$file.zh-CN.txt" or die "$file.zh-CN.txt: $!";
    my @names = map { split } grep { !/^#/ } <$in>;
    die "The names can't contain quotes.\n" if grep { /['"\\]/ } @names;
    return @names;
}

1;
