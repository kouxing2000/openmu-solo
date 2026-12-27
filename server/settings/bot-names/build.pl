#!/usr/bin/perl
# Creates the SQL which lets new bots take their names from the text file next to this script.
#   perl build.pl [percent] > ../<date>-bot-names.sql
# Restart the server afterwards. The bots which exist already keep their names, see rename.pl.
use strict; use warnings; use utf8; use FindBin;
binmode STDOUT, ':encoding(UTF-8)';
my $percent = $ARGV[0] // 75;
open my $in, '<:encoding(UTF-8)', "$FindBin::Bin/names.zh-CN.txt" or die "names.zh-CN.txt: $!";
my $names = join ' ', map { split } grep { !/^#/ } <$in>;
die "The names can't contain quotes.\n" if $names =~ /['"\\]/;
print <<"SQL";
-- New bots take their names from a list of Chinese names, $percent % of them. Created by bot-names/build.pl, for a stopped server.
\\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"CharacterNamesPercent": $percent, "CharacterNames": "$names"}'::jsonb)::text
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
commit;
SQL
