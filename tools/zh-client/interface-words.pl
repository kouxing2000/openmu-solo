# Replaces the words which are written directly in the interface files (Data\Interface\RmlUi) by the Chinese ones of
# interface-words.tsv. Only whole texts between two tags are replaced; the diagnostics window stays English.
# perl interface-words.pl <list> <RmlUi folder> <backup folder>
use strict; use warnings; use utf8; use File::Find; use File::Copy; use File::Path; use File::Basename; binmode STDOUT, ':utf8';
my ($list, $root, $backup) = @ARGV; my %zh;
open my $l, '<:encoding(UTF-8)', $list or die $!; while (<$l>) { s/[\r\n]+$//; my ($en, $cn) = split /\t/; $zh{$en} = $cn }
find({ no_chdir => 1, wanted => sub {
    return if !/\.rml$/ || /diagnostics/; my $file = $_; open my $f, '<:raw:encoding(UTF-8)', $file or die $!; local $/; my $text = <$f>; close $f; my $count = 0;
    $text =~ s{(<title>.*?</title>)|(>\s*)([^<>\s](?:[^<>]*[^<>\s])?)(\s*<)}{ defined $1 ? $1 : exists $zh{$3} ? do { $count++; "$2$zh{$3}$4" } : "$2$3$4" }gse;
    return if !$count; (my $name = $file) =~ s{^\Q$root\E/?}{}; mkpath(dirname("$backup/$name")); copy($file, "$backup/$name") or die $! if !-e "$backup/$name";
    open my $o, '>:raw:encoding(UTF-8)', $file or die $!; print $o $text; close $o; print "$name: $count\n";
} }, $root);
