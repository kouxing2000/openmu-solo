#!/usr/bin/perl
# Creates the SQL of the bots' Chinese dialogs from the two text files next to this script.
#   psql -d openmu -At -c "select \"CustomConfiguration\" from config.\"PlugInConfiguration\" where \"TypeId\"='b3234cc4-1365-463a-b0de-603f9d7d86a2'" > before.json
#   perl build.pl before.json > ../<date>-bot-chat.sql
# Lines which the configuration contains already are not added again. Restart the server afterwards.
use strict; use warnings; use utf8; use JSON::PP; use FindBin;
binmode STDOUT, ':encoding(UTF-8)';
my $json = JSON::PP->new->canonical;
open my $in, '<:encoding(UTF-8)', $ARGV[0] or die "$ARGV[0]: $!"; my $config = $json->decode(do { local $/; <$in> }); close $in;
my %places = (A => 0, T => 1, H => 2);
my (@conversations, %changed);

# How often a player hears a conversation next to them.
$changed{ConversationInterval} = '00:01:30';

# Only the bots in the party of a player have conversations.
$changed{ConversationsInPartyOnly} = JSON::PP::true;
sub read_lines { open my $f, '<:encoding(UTF-8)', "$FindBin::Bin/$_[0]" or die "$_[0]: $!"; my @l = grep { /\S/ && !/^#/ } <$f>; s/\s+$// for @l; return @l }
for (read_lines('conversations.zh-CN.txt')) {
    my ($place, $opener, $reply, $riposte, $rest) = split /\|/;
    die "Wrong line: $_\n" if !defined $reply || defined $rest || !exists $places{$place};
    push @conversations, { '$id' => '', Opener => $opener, Reply => $reply, Riposte => $riposte, Where => $places{$place}, When => 0 };
}
$changed{Conversations} = { '$id' => '', '$values' => \@conversations };
for (read_lines('lines.zh-CN.txt')) {
    my ($list, $text) = split /\|/;
    # The purchases came later, so the configuration might not know them yet.
    my $lines = $config->{$list} // ($list eq 'PurchaseLines' ? { '$id' => '', '$values' => [] } : die "Unknown list: $list\n");
    push @{$lines->{'$values'}}, { '$id' => '', Text => $text, When => 0, Gesture => $lines->{'$values'}[0]{Gesture} // 0 } unless grep { $_->{Text} eq $text } @{$lines->{'$values'}};
    $changed{$list} = $lines;
}
my $text = $json->encode(\%changed);
print <<"SQL";
-- Switches on the chat of the bots, with Chinese dialogs. Created by bot-chat/build.pl, for a stopped server.
\\set ON_ERROR_STOP on
begin;
update config."PlugInConfiguration"
set "IsActive"=true, "CustomConfiguration"=(("CustomConfiguration"::jsonb) || \$chat\$$text\$chat\$::jsonb)::text
where "TypeId"='b3234cc4-1365-463a-b0de-603f9d7d86a2';
commit;
SQL
