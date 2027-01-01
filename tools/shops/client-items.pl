#!/usr/bin/perl
# Changes the item data of the client, so that it shows what these files in server/settings have set:
# 2026-12-27-upgrades.sql, 2026-12-27-jewel-prices.sql, 2026-12-28-cheaper-jewels.sql,
# 2026-12-28-unknown-excellent-items.sql, 2026-12-28-unknown-set-items.sql, 2026-12-29-fairer-shop-prices.sql,
# 2026-12-29-panda-and-sphere-prices.sql, 2026-12-29-sell-worn-shop-goods.sql, 2026-12-29-unknown-set-jewelry.sql,
# 2026-12-30-seal-prices.sql, 2026-12-30-inherited-sets.sql, 2026-12-30-new-sets.sql,
# 2026-12-30-set-armor.sql, 2026-12-30-set-weapons.sql and 2026-12-30-single-part-bonus.sql.
# It also corrects some descriptions which promise something else than the item does, e.g. those of the seals.
# That is the values of the additional option up to level 7 (+28), the texts of the
# Jewel of Soul and the Jewel of Life, the two jewels for excellent options, the new jewel for the ancient sets, the
# prices of the jewels, and what Moss and the merchant of the ancient sets sell: the unknown weapons, 66 new items for
# the unknown armor and 13 for the unknown jewelry. The jewelry, pets and small wings which only the cash shop had can be
# sold like everything else.
# The original client also has another price than the server for the seeds and spheres of the sockets, the scrolls of the
# fighter and the last set of the summoner. The server decides what is paid, so they get what it takes. To compare all
# prices: .claude/skills/test-in-game/scripts/prices/compare.sh
#
# The 11 new sets are in Data/Local: which items belong to them in ItemSetType.bmd, names and bonuses in ItemSetOption_*.bmd.
# The bonus of each single part is in Options/Ancient.json, by the number of the set. Only the changed client reads it.
#
#   perl client-items.pl <client>/Data/Items
#
# Can be repeated: what is already changed stays as it is.
use strict; use warnings; use utf8; use Digest::MD5 'md5_hex';

my $folder = shift or die "usage: perl client-items.pl <client>/Data/Items\n";
$folder =~ tr{\\}{/};   # glob takes a backslash for something else and finds nothing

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
    change_field($number, 'buyPrice', $price);
}
# Sets a number of the item, which stands after its size.
sub change_field {
    my ($number, $field, $value) = @_;
    change_item($number, sub {
        s{\n      "$field": \d+,}{};
        s{(\n      "height": \d+)(,?)}{$1,\n      "$field": $value$2} or die "item $number has no height";
    });
}
# Without a price of its own, the client calculates it from the level, like the server does.
sub calculate_price {
    my ($number, $level) = @_;
    change_item($number, sub { s{\n      "buyPrice": \d+,}{} });
    change_field($number, 'level', $level);
}
# Replaces the first text of an item, in the languages which this file writes.
sub change_text {
    my ($number, %text) = @_;
    change_item($number, sub {
        s{("description": \[\n        \{\n          "text": \{\n)(.*?)(\n          \})}{
            my ($start, $texts, $end) = ($1, $2, $3);
            for my $language (sort keys %text) {
                $texts =~ s/("$language": ")[^"]*/$1$text{$language}/ or $texts .= qq~,\n            "$language": "$text{$language}"~;
            }
            $start . $texts . $end
        }se or die "item $number has no text";
    });
}
change('Group14_Potion.json', sub {
    change_text(97, en => 'Increases the chance of critical damage by 20%', de => 'Erhöht die Chance auf kritischen Schaden um 20%', 'zh-CN' => '幸运一击率提升 20%');
    change_text(98, en => 'Increases the chance of excellent damage by 20%', de => 'Erhöht die Chance auf exzellenten Schaden um 20%', 'zh-CN' => '卓越一击率提升 20%');
    change_item(14, sub {
        s/("description": .*?"en": ")[^"]*/$1Raises the level of an item by 1, up to +15/s;
        s/("description": .*?"zh-CN": ")[^"]*/$1装备等级提高 1 级，一颗一颗最高砸到 +15/s;
    });
    change_item(16, sub {
        s/("description": .*?"en": ")[^"]*/$1Raises the additional option of an item by 1 level, up to +28/s;
        s/("description": .*?"zh-CN": ")[^"]*/$1装备追加属性提高一级，最高砸到追 28/s;
    });
    for my $jewel (
        [200, 3_000_000, 'Jewel of Ancients', 'Juwel der Antike', '套装宝石',
            'Makes a normal item a part of an ancient set, or changes it to its other set. Not for excellent items',
            'Macht einen normalen Gegenstand zum Teil eines antiken Sets oder wechselt zu seinem anderen Set. Nicht für exzellente Gegenstände',
            '砸在普通装备上，变成远古套装的一件；有两套可选的，再砸一颗换成另一套；卓越装备不能用'],
        [161, 2_500_000, 'Jewel of Excellence', 'Juwel der Exzellenz', '卓越宝石',
            'Makes a normal item excellent, with 1 to 3 random options, or 3 to 6 on rings and pendants',
            'Macht einen normalen Gegenstand exzellent, mit 1 bis 3 zufälligen Optionen, bei Schmuck 3 bis 6',
            '砸在普通装备上，变成卓越，随机得到 1 到 3 条属性，戒指和项链 3 到 6 条'],
        [160, 1_000_000, 'Jewel of Renewal', 'Juwel der Erneuerung', '刷新卓越属性',
            'Replaces the excellent options of an item by 1 to 3 random ones, or 3 to 6 on rings and pendants. On a set item, raises its own bonus to the higher value',
            'Ersetzt die exzellenten Optionen durch 1 bis 3 zufällige, bei Schmuck durch 3 bis 6. Bei einem Setgegenstand erhöht es dessen eigenen Bonus auf den höheren Wert',
            '砸在卓越装备上，卓越属性重新随机，得到 1 到 3 条，戒指和项链 3 到 6 条；砸在套装上，这一件自己的属性一定升到高的那一档'],
    ) {
        my ($number, $price, @text) = @$jewel;
        my $body = sprintf <<'ITEM', @text, $price;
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
        write_item($number, $body);
    }
    change_price(13, 500_000);
    change_price(14, 750_000);
    change_price(16, 1_000_000);
    change_price(22, 2_000_000);
    change_price(31, 3_000_000);
    for my $number (41 .. 44) { change_price($number, 18_600) }
    for my $number (72 .. 82, 97, 98, 140) { change_price($number, 100_000) }   # scrolls and elixirs
});
# Lets the merchants take the item back.
sub allow_selling {
    for my $number (@_) { change_item($number, sub { s{\n      "sellable": false,}{} }) }
}

# The server knows no price for the seeds and spheres of the sockets, it calculates them from the level.
change('Group12_Wing.json', sub {
    change_price(15, 500_000);
    allow_selling(130 .. 135);
    for my $number (130 .. 135) { change_price($number, 500_000) }   # the small wings and capes
    for my $number (60 .. 65) { calculate_price($number, 150) }
    calculate_price(70, 102); calculate_price(71, 122); calculate_price(72, 132);
    # The client has the pictures of the spheres (4) and (5), but no names. They get the rest of the entry from the sphere (3).
    my ($sphere) = m{\n      "number": 72,\n(.*?)\n    \}}s or die "no sphere (3)";
    for my $new ([73, '(4)', '四', 2_800_000], [74, '(5)', '五', 3_400_000]) {
        my ($number, $sign, $chinese, $price) = @$new;
        (my $entry = $sphere) =~ s/\(Tri\)/$sign/g;
        $entry =~ s/（三）/（$chinese）/;
        write_item($number, $entry);
        change_price($number, $price);
    }
    for my $number (100 .. 129) { calculate_price($number, int(($number - 100) / 6)) }
    for my $number (112 .. 129) { change_price($number, (int(($number - 112) / 6) + 1) * 1_000_000) }   # the ones of the shop
});
# The scrolls of the rage fighter, and Power Wave.
my %scrolls = (10 => 1_100, 30 => 175_000, 31 => 345_000, 32 => 265_000, 33 => 345_000, 34 => 345_000, 35 => 265_000, 36 => 60_000);
change('Group15_Etc.json', sub { for my $number (sort keys %scrolls) { change_price($number, $scrolls{$number}) } });
# Eternal Wing, the last set of the summoner. The server has other levels, on which the price depends, and another durability.
my %eternal = ('07_Helm' => [110, 80], '08_Armor' => [113, 84], '09_Pants' => [102, 82], '10_Gloves' => [82, 80], '11_Boots' => [90, 85]);
for my $part (sort keys %eternal) {
    my ($level, $durability) = @{$eternal{$part}};
    change("Group$part.json", sub { change_field(44, 'level', $level); change_field(44, 'durability', $durability) });
}
# The inherited sets are like the armor which looks the same, with a fixed price. The client treats everything with the tag
# "luckyItem" as rented: it has no price and takes no jewels.
my %inherited = (62 => 6, 63 => 11, 64 => 7, 65 => 39, 66 => 26, 67 => 1, 68 => 14, 69 => 3, 70 => 40, 71 => 15, 72 => 60);
for my $part ('07_Helm', '08_Armor', '09_Pants', '10_Gloves', '11_Boots') {
    change("Group$part.json", sub {
        for my $number (sort keys %inherited) {
            next if $part eq '07_Helm' && $number == 71 || $part eq '10_Gloves' && $number == 72;   # the game has none
            my ($durability) = m{\n      "number": $inherited{$number},\n(?:(?!\n    \}).)*?\n      "durability": (\d+)}s or die "item $inherited{$number} has no durability";
            change_item($number, sub {
                s{\n      "tags": \[\s*"luckyItem"\s*\],}{};
                s{\n      "(?:tradable|droppable|storable|personalShopSellable|repairable)": false,}{}g;
            });
            change_field($number, 'durability', $durability);
            change_price($number, $number <= 65 ? 1_000_000 : 3_000_000);
        }
    });
}
change('Group13_Helper.json', sub {
    change_text(62, en => 'Experience rate rises to {addOptionValue1}%', de => 'Erfahrungsrate steigt auf {addOptionValue1}%', 'zh-CN' => '经验值获得量提升到 {addOptionValue1}%');
    change_text(63, en => 'Item drop rate rises to {addOptionValue1}%', de => 'Droprate von Gegenständen steigt auf {addOptionValue1}%', 'zh-CN' => '物品掉落率提升到 {addOptionValue1}%');
    # The Master Seal of Ascension gives experience only, the line belongs to another seal.
    change_item(93, sub { s{,\n        \{\n          "text": "\@attackRateAndDefenseRateIncrease".*?\n        \}}{}s });
    allow_selling(20, 64, 65, 76, 80, 106, 107, 109 .. 115, 122, 123);
    change_price(15, 5_000_000);                                          # Fruits
    change_price(37, 15_000_000);                                         # Horn of Fenrir
    for my $number (43, 44, 93, 94) { change_price($number, 100_000) }    # the seals for more experience
    for my $number (62, 63) { change_price($number, 50_000) }             # the seals for half as much
    for my $number (64, 65, 107, 123) { change_price($number, 3_000_000) } # Demon, Spirit of Guardian, Lethal Wizard's Ring, Pet Skeleton
    for my $number (76, 80, 122) { change_price($number, 1_000_000) }     # Panda, and the rings of the Panda and the Skeleton
});
# The Seal of Wealth doubles the experience and gives half as many items more. Its icon had both numbers exchanged.
change('../Buffs/Buffs.json', sub { change_item(30, sub { s/150%(\\n[^"\n]*)200%/200%${1}150%/g }) });
# It looks like the Jewel of Creation, in another color.
change('Models/Group14_Potion.json', sub { write_item(200, <<'MODEL') });
      "model": "jewelOfCreation",
      "inventory": {
        "anchor": [0.5, 0.95],
        "offset": [0.005, 0.015]
      },
      "renderStyle": "socketSeed",
      "renderStyleValues": {"color": [0.3, 1, 0.6]}
MODEL

# The new sets: number, names, and the items by the place which the set has on them (the first or the second one). Then the
# bonuses: those from two parts on, with one part more for each group, and those of the complete set. A bonus is the number
# of its effect (see setEffects in .claude/skills/test-in-game/scripts/effects/compare.js) and its value.
my %armor = (attack => [], defense => []);
for my $number (17, 18, 19, 42, 27, 20, 61, 21, 22, 24, 28, 23) {   # 20 and 23 have no helm, so the gloves count for the attack. 61 has no gloves.
    my $no_helm = $number == 20 || $number == 23;
    push @{$armor{attack}}, map { [$_, $number] } $no_helm ? (8, 9, 10) : (7, 8, 9);
    push @{$armor{defense}}, map { [$_, $number] } $no_helm || $number == 61 ? 11 : (10, 11);
}
# A weapon of each class is the fourth part for the attack, with the last group of bonuses.
push @{$armor{attack}}, [0, 20], [5, 11], [4, 20], [5, 18], [0, 21], [2, 12], [0, 34];
my @complete = ([20, 10], [15, 15], [17, 15], [21, 5]);   # double damage, critical and excellent chance, ignored defense
my @sets = (
    [50, 'Assault', '强攻套装', [$armor{attack}, []], [[[19, 30]], [[20, 10]], [[19, 30]]], []],
    [51, 'Precision', '会心套装', [[], $armor{attack}], [[[15, 20], [16, 20]], [[17, 20], [18, 30]], [[19, 30]]], []],
    [52, 'Bulwark', '铁壁套装', [$armor{defense}, [[13, 8], [13, 12], [13, 13]]], [[[10, 100]], [[10, 150]]], []],
    [53, 'Vigor', '生机套装', [[], [@{$armor{defense}}, [13, 23], [13, 26], [13, 27]]], [[[11, 250]], [[3, 100], [21, 5]]], []],
    [54, 'Ares', '汉斯的暗黑斗神套装', whole(29, 7 .. 11), [[[11, 150]], [[19, 30]], [[10, 50]]], \@complete],
    [55, 'Hecate', '帕希的法魂玄灵套装', whole(30, 7 .. 11), [[[2, 40]], [[7, 10]], [[10, 50]]], \@complete],
    [56, 'Artemis', '安吉拉的紫灵套装', whole(31, 7 .. 11), [[[1, 40]], [[19, 30]], [[10, 50]]], \@complete],
    [57, 'Janus', '凯文的天魔斗神套装', whole(32, 8 .. 11), [[[0, 30], [2, 30]], [[10, 50]]], [[19, 30], @complete]],
    [58, 'Helios', '阿莱斯的宙斯套装', whole(33, 7 .. 11), [[[0, 30], [4, 30]], [[19, 30]], [[10, 60]]], \@complete],
    [59, 'Eos', '露茜的风影套装', whole(43, 7 .. 11), [[[2, 40]], [[7, 10]], [[10, 60]]], \@complete],
    [60, 'Talos', '贝加的凤魂套装', whole(73, 7 .. 9, 11), [[[3, 50]], [[10, 50]]], [[19, 30], @complete]],
);
sub whole { my ($number, @groups) = @_; return [[map { [$_, $number] } @groups], []] }

change_records('ItemSetType.bmd', 4, 0xE5F1, sub {
    my ($records) = @_;
    for my $set (@sets) {
        for my $place (0, 1) {
            for my $item (@{$set->[3][$place]}) {
                my $record = \$records->[$item->[0] * 512 + $item->[1]];
                my $current = ord substr $$record, $place, 1;
                die "item $item->[0]/$item->[1] belongs to the set $current" if $current && $current != 255 && $current != $set->[0];
                substr($$record, $place, 1) = chr $set->[0];
            }
        }
    }
});
my @names = map { m{([^/]+/ItemSetOption_\w+\.bmd)$}i } glob qq{"$folder/../Local/*/*.bmd"};
die "no ItemSetOption_*.bmd in $folder/../Local\n" if !@names;
for my $name (@names) {
    change_records($name, 110, 0xA2F1, sub {
        my ($records) = @_;
        for my $set (@sets) {
            my ($number, $english, $chinese, undef, $steps, $complete) = @$set;
            my @step = (255) x 12; my @stepValues = (255) x 12; my @full = (255) x 5; my @fullValues = (255) x 5;
            my $count = @$complete;
            for my $step (0 .. $#$steps) {
                for my $i (0 .. $#{$steps->[$step]}) { ($step[$step * 2 + $i], $stepValues[$step * 2 + $i]) = @{$steps->[$step][$i]}; $count++ }
            }
            ($full[$_], $fullValues[$_]) = @{$complete->[$_]} for 0 .. $#$complete;
            my $title = $name =~ /_chs/i ? $chinese : $english; utf8::encode($title);
            $records->[$number] = pack 'a64 C46', $title, @step, @stepValues, (255) x 4, $count, @full, @fullValues, (0) x 7;
        }
    });
}

# The bonus which each part of these sets has without the others: the key of 2026-12-30-single-part-bonus.sql, the sets,
# the attribute, the text, and the two values in percent.
my @part_bonuses = (
    ['double damage', [50], 'doubleDamageChance', 'doubleDamageRate', 1, 2, 'double damage', 'doppelter Schaden', '双倍伤害几率'],
    ['excellent', [51], 'excellentDamageChance', 'excellentDamageRate', 3, 5, 'excellent damage', 'exzellenter Schaden', '卓越一击率'],
    ['reflection', [52], 'damageReflection', 'reflectDamage', 3, 5, 'damage reflection', 'Schadensreflexion', '伤害反射'],
    ['recovery', [53], 'fullyRecoverHealthAfterHitChance', 'fullLifeRecovery', 1, 2, 'full life recovery', 'volle Lebenserholung', '恢复全部生命值'],
    ['ignore defense', [54 .. 60], 'defenseIgnoreChance', 'ignoreDefense', 1, 2, 'ignored defense', 'ignorierte Verteidigung', '无视防御'],
);
change('Tooltips/OptionTexts.json', sub {
    write_named('doubleDamageRate', '    "doubleDamageRate": {', <<'TEXT', qr/\n    \}(?=\n  \}\n\}\s*\z)/);
      "en": "Double Damage rate +{value}%",
      "de": "Rate für doppelten Schaden +{value}%",
      "zh-CN": "双倍伤害几率 +{value}%"
    }
TEXT
});
change('Options/Ancient.json', sub {
    for my $bonus (@part_bonuses) {
        my ($key, $numbers, $attribute, $text, $low, $high, @names) = @$bonus;
        (my $id = md5_hex("single part bonus definition $key")) =~ s/^(.{8})(.{4})(.{4})(.{4})/$1-$2-$3-$4-/;
        for my $number (@$numbers) {
            write_named("ancientBonusSet$number", qq(    {\n      "name": "ancientBonusSet$number",), sprintf(<<'BONUS', @names, $id, $attribute, $low, $high, $text), qr/\n    \}(?=\n  \]\n\}\s*\z)/);
      "type": "ancientBonus",
      "displayName": {
        "en": "Bonus of a set: %s",
        "de": "Bonus eines Sets: %s",
        "zh-CN": "套装单件属性：%s"
      },
      "openMu": {
        "id": "%s"
      },
      "options": [
        {
          "attribute": "%s",
          "percent": {
            "values": [
              %d,
              %d
            ]
          },
          "text": "%s"
        }
      ]
    }
BONUS
        }
    }
});

# Writes an entry with a name, after the others if it is not there yet. An entry ends with a line of four spaces and a bracket.
sub write_named {
    my ($name, $start, $body, $last) = @_;
    $body =~ s/\n\z//;
    return if s/\Q$start\E\n.*?\n    \}/$start\n$body/s;
    s/$last/\n    },\n$start\n$body/ or die "no place for $name";
}

# Changes the records of a file in Data/Local. Each one is encoded by itself, and a checksum follows them.
sub change_records {
    my ($name, $size, $key, $edit) = @_;
    my $file = "$folder/../Local/$name";
    open my $in, '<:raw', $file or die "$file: $!";
    my $before = do { local $/; <$in> }; close $in;
    my $mask = substr "\xFC\xCF\xAB" x $size, 0, $size;
    my $end = length($before) - 4;
    my @records = map { substr($before, $_ * $size, $size) ^ $mask } 0 .. $end / $size - 1;
    $edit->(\@records);
    my $after = join '', map { $_ ^ $mask } @records;
    my ($sum, $at) = ($key << 9, 0);
    for my $value (unpack 'V*', $after) {
        $sum = ($at + $key) % 2 == 0 ? $sum ^ $value : ($sum + $value) & 0xFFFFFFFF;
        $sum ^= (($key + $sum) & 0xFFFFFFFF) >> ($at % 8 + 1) if $at % 4 == 0;
        $at++;
    }
    $after .= pack 'V', $sum;
    return if $after eq $before;
    open my $out, '>:raw', $file or die "$file: $!"; print $out $after; close $out;
}

# Writes an entry with a number which the original data don't have. They come after the others.
sub write_item {
    my ($number, $body) = @_;
    $body =~ s/\n\z//;
    return if s/(\n    \{\n      "number": $number,\n).*?(\n    \})/$1$body$2/s;
    s/\n    \}\n  \]\n\}\s*\z/\n    \},\n    {\n      "number": $number,\n$body\n    }\n  ]\n}\n/ or die "no place for item $number";
}

# What Moss sells. The prices are the ones of the settings files.
my $excellent = ['Always excellent, with 1 to 3 random options. Good or poor item: that is luck',
    'Immer exzellent, mit 1 bis 3 zufälligen Optionen. Guter oder schlechter Gegenstand: das ist Glück', '必出卓越，随机 1 到 3 条属性；装备等级高低看运气'];
sub description {
    my @lines = map { sprintf qq~        {\n          "text": {\n            "en": "%s",\n            "de": "%s",\n            "zh-CN": "%s"\n          }\n        }~, @$_ } @_;
    return qq{      "description": [\n} . join(",\n", @lines) . "\n      ],\n";
}
change('Group13_Helper.json', sub {
    for my $weapon (
        [71, 1_000_000, 'A random sword, axe, mace, spear or fighter glove', 'Ein zufälliges Schwert, eine Axt, ein Streitkolben, ein Speer oder ein Kampfhandschuh', '随机一把剑、斧、锤、枪，或者格斗家的拳套'],
        [72, 1_000_000, 'A random staff of the wizards', 'Ein zufälliger Stab der Zauberer', '随机一把法师的法杖'],
        [73, 1_000_000, 'A random bow or crossbow', 'Ein zufälliger Bogen oder eine Armbrust', '随机一把弓或弩'],
        [74, 2_000_000, 'A random scepter of the lords', 'Ein zufälliges Zepter der Fürsten', '随机一把圣导师的权杖'],
        [75, 1_000_000, 'A random stick or book of the summoners', 'Ein zufälliger Stab oder ein Buch der Beschwörer', '随机一把召唤术士的短杖或魔书'],
    ) {
        my ($number, $price, @text) = @$weapon;
        my $description = description(\@text, $excellent);
        change_item($number, sub { s/      "description": \[\n.*?\n      \],\n/$description/s or die "item $number has no description" });
        change_price($number, $price);
    }
});

# The unknown armor: one for each part and class, as number 200 + 5 * class + part. The player knows for whom and for
# which part of the body it is, but not from which set. In the shop they stand in a row for each class.
my @parts = (
    # model, position in its cells, scale and height of the body
    ['Helm', 0.65, 0.002, -160, 'helm', 'r Helm', '头盔'],
    ['Armor', 0.85, 0.002, -100, 'armor', ' Rüstung', '铠甲'],
    ['Pant', 0.7, 0.0017, -50, 'pants', ' Hose', '护腿'],
    ['Glove', 0.7, 0.0019, -70, 'gloves', ' Handschuhe', '护手'],
    ['Boot', 0.7, 0.0017, -1, 'boots', ' Stiefel', '靴子'],
);
my @classes = (
    ['Male04', 'Wizard', 'Zauberer', '法师', 'darkWizard'],
    ['Male02', 'Knight', 'Ritter', '战士', 'darkKnight'],
    ['Elf05', 'Elf', 'Elfen', '弓箭手', 'fairyElf'],
    ['Male16', 'Gladiator', 'Gladiatoren', '魔剑士', 'magicGladiator'],
    ['Male27', 'Lord', 'Fürsten', '圣导师', 'darkLord'],
    ['Male41', 'Summoner', 'Beschwörer', '召唤术士', 'summoner'],
    ['Male61', 'Fighter', 'Kämpfer', '格斗家', 'rageFighter'],
);
# The unknown armor of Moss, and the one of the merchant of the ancient sets with the numbers from 235.
my $setStyle = qq~"socketSeed",\n      "renderStyleValues": {"color": [0.3, 1, 0.6]}~;
my @setLuck = ('Always a part of an ancient set, never excellent. Which set: that is luck', 'Immer ein Teil eines antiken Sets, nie exzellent. Welches Set: das ist Glück');
my @kinds = (
    [200, 1_000_000, 'Unknown', 'Unbekannte', '问号', '"goldenChrome"', $excellent],
    [235, 2_000_000, 'Ancient', 'Antike', '套装', $setStyle, [@setLuck, '必定是远古套装的一件，不带卓越属性；是哪一套看运气']],
);
my (@items, @models);
for my $kind (@kinds) { for my $c (0 .. $#classes) {
    my ($first, $price, $kindEn, $kindDe, $kindZh, $style, $luck) = @$kind;
    for my $p (0 .. $#parts) {
        my ($look, $en, $de, $zh, $class) = @{$classes[$c]};
        my ($model, $anchor, $scale, $height, $partEn, $partDe, $partZh) = @{$parts[$p]};
        next if $class eq 'magicGladiator' && $model eq 'Helm' || $class eq 'rageFighter' && $model eq 'Glove'; # the game has none
        my $number = $first + 5 * $c + $p;
        push @items, [$number, sprintf(<<'ITEM', "$kindEn $en \u$partEn", "$kindDe$partDe ($de)", "$zh$kindZh$partZh") . description(["Random $partEn of this class", "Für die Klasse, zufällig ausgewählt", "随机一件${zh}能穿的$partZh"], $luck) . sprintf(<<'ITEM', $price, $class)];
      "name": {
        "en": "%s",
        "de": "%s",
        "zh-CN": "%s"
      },
      "tags": [
        "gambleItem"
      ],
ITEM
      "tooltipLayout": "noClassOrDurabilityLines",
      "width": 1,
      "height": 2,
      "slot": "pet",
      "durability": 255,
      "buyPrice": %d,
      "repairable": false,
      "classRequirements": {
        "%s": 1
      }
ITEM
        my ($file, $offset, $rotation) = ("$model$look", 0, 270);
        # The armor of a fighter has another model for the bag, which is turned.
        ($file, $anchor, $offset, $rotation, $scale) = ('Armor_inventory60', 0.72, 0.03, 0, 0.0015) if $class eq 'rageFighter' && $model eq 'Armor';
        push @models, [$number, sprintf <<'MODEL', $file, $anchor, $offset, $rotation, $scale, $height, $height, $style];
      "file": "Data/Player/%s.bmd",
      "textureFolders": ["Player"],
      "inventory": {
        "anchor": [0.5, %s],
        "offset": [0, %s],
        "rotation": [%d, 0, 0],
        "scale": %s,
        "bodyHeight": %d
      },
      "ground": {
        "rotation": [270, 0, -45],
        "bodyHeight": %d
      },
      "renderStyle": %s
MODEL
    }
} }
# The unknown jewelry of the ancient sets: number 270 + 2 * class + part. No set of the summoner has a pendant.
for my $c (0 .. $#classes) { for my $p (0, 1) {
    my (undef, $en, $de, $zh, $class) = @{$classes[$c]};
    next if $class eq 'summoner' && $p == 1;
    my ($file, $rotation, $partEn, $partDe, $partZh) = @{([ 'Ring02', '', 'ring', 'r Ring', '戒指' ], [ 'Necklace01', qq~,\n        "rotation": [360, 0, 0]~, 'pendant', 'r Anhänger', '项链' ])[$p]};
    my $number = 270 + 2 * $c + $p;
    push @items, [$number, sprintf(<<'ITEM', "Ancient $en \u$partEn", "Antike$partDe ($de)", "${zh}套装$partZh") . description(["Random $partEn of a set for this class", "Aus einem zufälligen Set für die Klasse", "随机一件$partZh，它的套装${zh}能穿"], [@setLuck, '必定是远古套装的一件，不带卓越属性；是哪一套看运气']) . sprintf(<<'ITEM', $class)];
      "name": {
        "en": "%s",
        "de": "%s",
        "zh-CN": "%s"
      },
      "tags": [
        "gambleItem"
      ],
ITEM
      "tooltipLayout": "noClassOrDurabilityLines",
      "width": 1,
      "height": 1,
      "slot": "pet",
      "durability": 255,
      "buyPrice": 2000000,
      "repairable": false,
      "classRequirements": {
        "%s": 1
      }
ITEM
    push @models, [$number, sprintf <<'MODEL', $file, $rotation, $setStyle];
      "file": "Data/Item/%s.bmd",
      "textureFolders": ["Item"],
      "inventory": {
        "anchor": [0.5, 0.7]%s
      },
      "renderStyle": %s
MODEL
} }
change('Group13_Helper.json', sub { for my $entry (@items) { write_item(@$entry) } });
# The body height tells the client that a model is an armor. The changed client is needed to draw it at the right place.
change('Models/Group13_Helper.json', sub { for my $entry (@models) { write_item(@$entry) } });
