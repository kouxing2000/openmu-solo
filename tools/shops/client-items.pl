#!/usr/bin/perl
# Changes the item data of the client, so that it shows what these files in server/settings have set:
# 2026-12-27-upgrades.sql, 2026-12-27-jewel-prices.sql and 2026-12-28-cheaper-jewels.sql. That is the values of
# the additional option up to level 7 (+28), the texts of the Jewel of Soul and the Jewel of Life, the two jewels
# for excellent options, and the prices of the jewels.
#
#   perl client-items.pl <client>/Data/Items
#
# Can be repeated: what is already changed stays as it is.
use strict; use warnings; use utf8;

my $folder = shift or die "usage: perl client-items.pl <client>/Data/Items\n";

sub change {
    my ($name, $edit) = @_;
    my $file = "$folder/$name";
    open my $in, '<:raw:utf8', $file or die "$file: $!";
    my $before = do { local $/; <$in> }; close $in;
    my $newLine = $before =~ /\r\n/ ? "\r\n" : "\n";
    local $_ = $before; s/\r\n/\n/g;
    $edit->();
    s/\n/$newLine/g;
    return if $_ eq $before;
    open my $out, '>:raw:utf8', $file or die "$file: $!"; print $out $_; close $out;
}

# The lists with four levels get the levels 5 to 7. Those of the jewelry have only three levels and stay.
sub add_levels {
    for my $step (1, 4, 5) {
        my $four = join ',\s*', map { $_ * $step } 1 .. 4;
        s{("values": \[)(\s*)$four(\s*\])}{ $1 . $2 . join(",$2", map { $_ * $step } 1 .. 7) . $3 }ge;
    }
}
change('Options/Option.json', \&add_levels);
change('Options/Wings.json', \&add_levels);

# Changes the entry of one item, from its number to the end of its block.
sub change_item {
    my ($number, $edit) = @_;
    s{(\n    \{\n      "number": $number,\n)(.*?)(\n    \})}{ my ($start, $end) = ($1, $3); local $_ = $2; $edit->(); $start . $_ . $end }se
        or die "item $number not found";
}
# Sets the price for which a merchant sells the item. The client calculates the one of the packed jewels from it.
sub change_price {
    my ($number, $price) = @_;
    change_item($number, sub {
        s{\n      "buyPrice": \d+,}{};
        s{(\n      "height": \d+,)}{$1\n      "buyPrice": $price,} or die "item $number has no height";
    });
}
change('Group14_Potion.json', sub {
    change_item(14, sub {
        s/("description": .*?"en": ")[^"]*/$1Raises the level of an item by 1, up to +15/s;
        s/("description": .*?"zh-CN": ")[^"]*/$1装备等级提高 1 级，一颗一颗最高砸到 +15/s;
    });
    change_item(16, sub {
        s/("description": .*?"en": ")[^"]*/$1Raises the additional option of an item by 1 level, up to +28/s;
        s/("description": .*?"zh-CN": ")[^"]*/$1装备追加属性提高一级，最高砸到追 28/s;
    });
    for my $jewel (
        [161, 5_000_000, 'Jewel of Excellence', 'Juwel der Exzellenz', '卓越宝石',
            'Makes a normal item excellent, with 1 to 3 random excellent options',
            'Macht einen normalen Gegenstand exzellent, mit 1 bis 3 zufälligen exzellenten Optionen',
            '砸在普通装备上，变成卓越，随机得到 1 到 3 条属性'],
        [160, 2_000_000, 'Jewel of Renewal', 'Juwel der Erneuerung', '刷新卓越属性',
            'Replaces the excellent options of an item by 1 to 3 other random ones',
            'Ersetzt die exzellenten Optionen eines Gegenstands durch 1 bis 3 andere zufällige',
            '砸在卓越装备上，卓越属性重新随机，得到 1 到 3 条'],
    ) {
        my ($number, $price, @text) = @$jewel;
        change_item($number, sub {
            $_ = sprintf <<'ITEM' =~ s/\n\z//r, @text, $price;
      "name": {
        "en": "%s",
        "de": "%s",
        "zh-CN": "%s"
      },
      "description": [
        {
          "text": {
            "en": "%s",
            "de": "%s",
            "zh-CN": "%s"
          }
        }
      ],
      "nameLines": [
        {
          "color": "yellow"
        }
      ],
      "groundLabels": [
        {
          "style": "jewel"
        }
      ],
      "width": 1,
      "height": 1,
      "buyPrice": %d,
      "repairable": false
ITEM
        });
    }
    change_price(13, 1_000_000);
    change_price(14, 1_500_000);
    change_price(16, 2_000_000);
    change_price(22, 5_000_000);
    change_price(31, 10_000_000);
});
change('Group12_Wing.json', sub { change_price(15, 500_000) });
