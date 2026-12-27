# Creates the SQL which adds the Chinese texts of server-texts.tsv to the plugin settings of the server
# ("English||zh-CN=Chinese"). Texts which are translated already stay as they are. For a stopped server.
#   psql -d openmu -At -c "select \"Id\"||E'\t'||translate(\"CustomConfiguration\", E'\r\n', '') from config.\"PlugInConfiguration\" where \"CustomConfiguration\" like '{%'" > settings.txt
#   perl server-texts.pl server-texts.tsv settings.txt server-texts.sql
use strict; use warnings; use utf8;
my ($list, $in, $out) = @ARGV; my (%zh, $count, $settings);
open my $l, '<:encoding(UTF-8)', $list or die "$list: $!"; while (<$l>) { s/[\r\n]+$//; my ($en, $cn) = split /\t/; $zh{$en} = $cn }
open my $f, '<:encoding(UTF-8)', $in or die "$in: $!"; open my $o, '>:raw:encoding(UTF-8)', $out or die "$out: $!";
print $o "\\set ON_ERROR_STOP on\nbegin;\n";
while (<$f>) {
    s/[\r\n]+$//; my ($id, $json) = split /\t/, $_, 2; next if !defined $json; my $changed = 0;
    $json =~ s{("(?:Text|[A-Za-z]*Message)": ")((?:[^"\\]|\\.)*)(")}{
        my ($head, $text, $end) = ($1, $2, $3); (my $plain = $text) =~ s/\|\|.*//; $plain =~ s/\\u([0-9A-Fa-f]{4})/chr hex $1/ge;
        if ($text !~ /\|\|zh/ && exists $zh{$plain}) { $changed++; my $cn = $zh{$plain}; $cn =~ s/([\\"])/\\$1/g; my ($texts, $meta) = $text =~ /^(.*?)(\|\|\@.*)?$/; $text = "$texts||zh-CN=$cn" . ($meta // '') }
        "$head$text$end" }ge;
    next if !$changed; $count += $changed; $settings++;
    print $o "update config.\"PlugInConfiguration\" set \"CustomConfiguration\"=\$texts\$$json\$texts\$ where \"Id\"='$id';\n";
}
print $o "commit;\n"; close $o or die "$out: $!"; print +($count // 0), " texts in ", ($settings // 0), " settings\n";
