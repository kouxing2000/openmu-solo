#!/usr/bin/perl
# Creates the SQL which lets new bots take their names from the text files next to this script.
#   perl build.pl [percent] > ../<date>-bot-names.sql
# Restart the server afterwards. The bots which exist already keep their names, see rename.pl.
use strict; use warnings; use utf8;
# The folder of this script. FindBin of the perl of Git doesn't understand a path like C:\game\rename.pl.
BEGIN { (my $folder = $0) =~ tr!\\!/!; unshift @INC, $folder =~ m!^(.*)/! ? $1 : '.' }
use names;
binmode STDOUT, ':encoding(UTF-8)';
my $percent = $ARGV[0] // 75;
my ($all, $male, $female) = map { join ' ', read_names($_) } 'names', 'names-male', 'names-female';
print <<"SQL";
-- New bots take their names from lists of Chinese names, $percent % of them. There is a list which suits everybody, one for
-- men, and one for women, the elves and the summoners. Created by bot-names/build.pl, for a stopped server.
\\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "CustomConfiguration"=(("CustomConfiguration"::jsonb) || '{"CharacterNamesPercent": $percent, "CharacterNames": "$all",
"MaleCharacterNames": "$male",
"FemaleCharacterNames": "$female"}'::jsonb)::text
where "TypeId"='6f3a2b91-7c4e-4d88-9a1f-2e5c0b7a4d63';
commit;
SQL
