#!/usr/bin/perl
# Creates the shops in Lorencia: 21 merchants around the start square, which sell every weapon, shield, armor and wing,
# sorted by level. Each class has up to 3 merchants; what several classes can wear is sold by the general merchants, so
# that nothing is sold twice. Everything has luck and the additional option of level 3 (+12), if the item can have it.
# 6 more merchants sell all skill books and stones, jewels, socket stones, potions, tickets and quest items, jewelry and pets.
# The last 3 sell the inherited sets (server/settings/2026-12-30-inherited-sets.sql), each part as a part of its set.
# The jewelry is also sold excellent. Its options are decided when it's bought (UnknownExcellentOptionsPlugIn), the client
# shows question marks until then.
#
#   perl make-shops.pl items.txt shops.sql [Monsters.json]
#   perl make-shops.pl Monsters.json     only changes the client, for a computer without the server
#
# items.txt comes from items.sql. The SQL file replaces the merchants of an earlier run, so both can be repeated.
# With the third argument, the merchants get their name and figure in the client, too, and the client knows Moss
# (server/settings/2026-12-28-unknown-excellent-items.sql), the merchant of the ancient sets (2026-12-28-unknown-set-items.sql)
# and Lahap (2026-12-29-merchants-further-apart.sql) in Lorencia. What the first two sell is in the settings.
use strict; use warnings; use utf8;
binmode STDOUT, ':utf8';

my ($itemsFile, $sqlFile, $clientFile) = @ARGV == 1 ? (undef, undef, @ARGV) : @ARGV;
my ($Columns, $Rows, $FirstNumber) = (8, 15, 800);

# The place: the open ground north and south of the start square, inside the safezone.
my ($Map, $Direction) = (0, 3);

my %family = (0=>'DW',2=>'DW',3=>'DW',4=>'DK',6=>'DK',7=>'DK',8=>'ELF',10=>'ELF',11=>'ELF',12=>'MG',13=>'MG',16=>'DL',17=>'DL',20=>'SUM',22=>'SUM',23=>'SUM',24=>'RF',25=>'RF');
# A figure is a merchant of the game, or for each shop the class, the number of an armor set and the weapons of a player figure.
# MODEL_SMITH hammers all the time, MODEL_ELF_WIZARD plays the harp and talks, so neither is used here.
my %shops = (
    DW  => { name => '法师装备',     en => 'Wizard equipment',    shops => 3, figure => 'MODEL_SCIENTIST' },
    DK  => { name => '战士装备',     en => 'Knight equipment',    shops => 3, figure => [["darkKnight", 1, "0:16"], ["darkKnight", 16, "0:17"], ["darkKnight", 21, "0:20"]] },
    ELF => { name => '弓箭手装备',   en => 'Elf equipment',       shops => 3, figure => [["fairyElf", 12, "4:15", "4:3"], ["fairyElf", 14, "4:15", "4:5"], ["fairyElf", 24, "4:15", "4:21"]] },
    ANY => { name => '通用装备',     en => 'General equipment',   shops => 3, figure => 'MODEL_ELF_MERCHANT' },
    MG  => { name => '魔剑士装备',   en => 'Gladiator equipment', shops => 2, figure => 'MODEL_SNOW_SMITH' },
    RF  => { name => '格斗家装备',   en => 'Fighter equipment',   shops => 1, figure => 'MODEL_SNOW_SMITH' },
    DL  => { name => '圣导师装备',   en => 'Lord equipment',      shops => 2, figure => 'MODEL_KARUTAN_NPC_VOLVO' },
    SUM => { name => '召唤术士装备', en => 'Summoner equipment',  shops => 2, figure => 'MODEL_ELBELAND_RHEA' },
    WNG => { name => '翅膀',         en => 'Wings',               shops => 2, figure => 'MODEL_ELBELAND_SILVIA' },
    SKL => { name => '技能书·技能石',   en => 'Skill books and stones', shops => 1, figure => 'MODEL_KARUTAN_NPC_REINA' },
    JWL => { name => '宝石·合成材料',   en => 'Jewels',                 shops => 1, figure => 'MODEL_ELBELAND_MARCE' },
    SOC => { name => '荧光宝石',         en => 'Socket stones',          shops => 1, figure => 'MODEL_SNOW_MERCHANT' },
    POT => { name => '药水·消耗品',     en => 'Potions and scrolls',    shops => 1, figure => 'MODEL_MERCHANT_FEMALE' },
    TIC => { name => '活动门票·任务物品', en => 'Tickets and quest items', shops => 1, figure => 'MODEL_KALIMA_SHOP' },
    ACC => { name => '首饰·宠物·坐骑', en => 'Jewelry and pets',       shops => 1, figure => 'MODEL_NPC_SERBIS' },
    # They wear what they sell. The first one has the four sets for level 1.
    INH => { name => '传承套装',       en => 'Inherited sets',         shops => 3, units => [4, 4, 3], figure => [["darkKnight", 62, "0:5"], ["fairyElf", 68, "4:15", "4:5"], ["darkLord", 66, "2:10"]] },
);
# What the merchants of goods sell, in this order: group:number, several numbers as a range, the levels after the +, and a !
# for an excellent item.
# Only things which do something on this server: consumables without a handler or an effect are left out.
my %goods = (
    SKL => '15:0-36 12:21-24 12:35 12:48 12:7-10 12:11+0-6 12:12-14 12:16-19 12:44-47',
    JWL => '14:13 14:14 12:15 14:16 14:22 14:31 14:161 14:160 14:200 14:41-44 12:30-31+0-2 12:141+0-2 12:136-140+0-2 12:142-143+0-2 13:14+0-1 13:52-53 13:31+0-1 13:32-36',
    SOC => '12:60-65+0-5 12:70-74 12:112-129+0-5',
    POT => '14:0-3+0-1 14:4-6 14:35-40 14:8 14:70-71 14:94 14:133 14:7+0-1 4:15+0-3 4:7+0-3 14:46-50 14:85-87 13:43-45 13:62-63 13:81-82 13:93-95 13:104-105 13:69-70 13:54-58 13:15+0-4 14:9-10 14:78-82 14:72-77 14:97-98 14:140',
    TIC => '14:19+1-7 13:46-48 13:61 13:66 13:121 13:125 13:18+1-8 13:51+1-6 13:29 14:28-29+1-7 14:101-109 14:23-24+0-1 14:25-26 14:65-68',
    ACC => '13:0-3 13:64-65 13:67 13:80 13:106 13:123 13:4-5+1 13:37 13:8-9 13:21-24 13:20 13:107 13:109-112 13:12-13 13:25-28 13:8-9! 13:21-24! 13:12-13! 13:25-28! 13:113-115 13:10+0-5 13:38-41 13:68 13:76 13:122',
);
# The Horn of Fenrir is also sold in its colors, by the number of the option: black (damage), blue (protection) and gold (illusion).
my ($FenrirNumber, @FenrirColors) = ('13 37', 1, 2, 4);
# The excellent items of the shops have the first excellent option, for the price.
my ($ExcellentType, $ExcellentNumber) = ('6487c498-58e0-48e5-b409-35d7598313fc', 1);
my %good;
for my $shop (keys %goods) {
    my $order = 0;
    for my $entry (split ' ', $goods{$shop}) {
        my ($group, $from, $to, $low, $high) = $entry =~ /^(\d+):(\d+)(?:-(\d+))?(?:\+(\d+)(?:-(\d+))?)?(!?)$/ or die "$shop: $entry";
        my $excellent = $6 ? 1 : 0; $low //= 0;
        push @{$good{"$group $_"}}, { shop => $shop, order => $order++, low => $low, high => $high // $low, excellent => $excellent } for $from .. $to // $from;
    }
}
# Shop, part, x and y. The merchants of a class stand together, with wide ways between the groups, so that a player can
# walk there without clicking a merchant.
# The order gives them their numbers: a new merchant goes to the end, or the game shows the names of the others wrong.
my @grid = (
    ['DW', 0, 137, 118],  ['DW', 1, 139, 118],  ['DW', 2, 141, 118],
    ['DK', 0, 137, 123],  ['DK', 1, 139, 123],  ['DK', 2, 141, 123],
    ['ELF', 0, 137, 132], ['ELF', 1, 139, 132], ['ELF', 2, 141, 132],
    ['ANY', 0, 149, 137], ['ANY', 1, 151, 137], ['ANY', 2, 153, 137],
    ['MG', 0, 151, 132],  ['MG', 1, 153, 132],
    ['RF', 0, 144, 114],
    ['DL', 0, 151, 123],  ['DL', 1, 153, 123],
    ['WNG', 0, 151, 114],
    ['SUM', 0, 151, 118], ['SUM', 1, 153, 118],
    ['WNG', 1, 153, 114],
    # Between these two stands Lahap, who splits the packed jewels.
    ['SKL', 0, 130, 137], ['JWL', 0, 134, 137], ['SOC', 0, 136, 137],
    ['POT', 0, 129, 142], ['TIC', 0, 131, 142], ['ACC', 0, 133, 142],
    ['INH', 0, 129, 114], ['INH', 1, 131, 114], ['INH', 2, 133, 114],
);
my %levels = (1 => [''], 2 => ['低级','高级'], 3 => ['低级','中级','高级']);

# Better items last longer (see ItemExtensions.GetMaximumDurabilityOfOnePiece). Without that a new one would look like a used one.
my ($AncientDurability, $ExcellentDurability) = (20, 15);
sub durability { my ($base, $more) = @_; return $base + $more > 255 ? 255 : $base + $more }

my %units;
open my $f, '<:utf8', $itemsFile // \'' or die "$itemsFile: $!";
while (<$f>) {
    s{\s+\z}{};
    my ($id, $group, $number, $name, $width, $height, $dropLevel, $level, $classes, $ammunition, $sockets, $skill, $durability, $maximumLevel, $luck, $option) = split /\|/;
    for my $good (@{$good{"$group $number"} || []}) {
        $good->{found} = 1;
        for my $itemLevel ($good->{low} .. ($good->{high} < $maximumLevel ? $good->{high} : $maximumLevel)) {
            for my $color (0, "$group $number" eq $FenrirNumber ? @FenrirColors : ()) {
                $units{$good->{shop}}{"$group $number+$itemLevel-$color-$good->{excellent}"} = { level => $good->{order} * 100 + $itemLevel + $color, items => [{ id => $id, group => $group, number => $number, name => $name, width => $width, height => $height, sockets => 0, skill => ($group == 13 ? $skill : "f"), durability => durability($durability, $good->{excellent} ? $ExcellentDurability : 0), level => $itemLevel, luck => $luck, option => $option, color => $color, excellent => $good->{excellent} }] };
            }
        }
    }
    next if $good{"$group $number"};
    next if $ammunition eq 't';
    next if $group > 13 || ($group == 13 && $number != 30);                   # nothing to wear
    next if $group == 12 && $number > 6 && $number < 36 || $group == 12 && $number > 50 && $number < 130 || $group == 12 && $number > 135;
    my %families = map { $family{$_} => 1 } split /,/, $classes;
    delete $families{MG} if keys %families > 1;   # finds the shared equipment at the other classes
    my @families = keys %families;
    my $isSet = $group >= 7 && $group <= 11;
    my $shop = $group >= 12 ? 'WNG' : $isSet && $number >= 62 && $number <= 72 ? 'INH' : @families == 1 ? $families[0] : 'ANY';
    my $unit = $units{$shop}{$isSet ? "set $number" : "$group $number"} ||= { items => [], level => 0 };
    my $sortLevel = $group >= 12 ? $level * 1000 + $number : $level >= 380 ? 380 : $dropLevel;
    $unit->{level} = $sortLevel if $sortLevel > $unit->{level};
    push @{$unit->{items}}, { id => $id, group => $group, number => $number, name => $name, width => $width, height => $height, sockets => $sockets, skill => $skill, durability => durability($durability, $shop eq 'INH' ? $AncientDurability : 0), level => 0, luck => $luck, option => $option };
}
for my $name ($itemsFile ? sort grep { !$good{$_}[0]{found} } keys %good : ()) { print "unknown item: $name\n" }

sub player_figure {
    my ($class, $set, @weapons) = @_;
    my @parts = ((map { my ($name, $group) = @$_; qq{        "$name": { "group": $group, "number": $set }} } ["helm", 7], ["armor", 8], ["pants", 9], ["gloves", 10], ["boots", 11]),
        qq{        "weapons": [} . join(", ", map { my ($group, $number) = split /:/; qq{{ "group": $group, "number": $number }} } @weapons) . "]");
    return qq~      "model": "player",\n      "class": "$class",\n      "scale": "character",\n      "equipment": {\n~ . join(",\n", @parts) . "\n      },\n";
}

sub place {
    my @items = @_; my (@used, @placed);
    ITEM: for my $item (@items) {
        for my $row (0 .. $Rows - $item->{height}) {
            COLUMN: for my $column (0 .. $Columns - $item->{width}) {
                for my $y ($row .. $row + $item->{height} - 1) { for my $x ($column .. $column + $item->{width} - 1) { next COLUMN if $used[$y * $Columns + $x] } }
                for my $y ($row .. $row + $item->{height} - 1) { for my $x ($column .. $column + $item->{width} - 1) { $used[$y * $Columns + $x] = 1 } }
                push @placed, { item => $item, slot => $row * $Columns + $column };
                next ITEM;
            }
        }
        return;
    }
    return \@placed;
}

sub pack_units {
    my @items = map { @{$_->{items}} } @_;
    return if cells(@_) > $Columns * $Rows;
    return place(@items) || place(sort { $b->{height} <=> $a->{height} || $b->{width} <=> $a->{width} } @items);
}

sub cells { my $sum = 0; $sum += $_->{width} * $_->{height} for map { @{$_->{items}} } @_; return $sum }

# Splits the units, which are sorted by level, into shops which are filled as evenly as possible.
sub split_units {
    my ($shops, @units) = @_;
    if ($shops == 1) { my $placed = pack_units(@units); return $placed ? [$placed] : undef }
    my $wanted = cells(@units) / $shops;
    my @cuts = sort { abs(cells(@units[0 .. $a - 1]) - $wanted) <=> abs(cells(@units[0 .. $b - 1]) - $wanted) } 1 .. $#units;
    for my $cut (@cuts) {
        my $first = pack_units(@units[0 .. $cut - 1]) or next;
        my $rest = split_units($shops - 1, @units[$cut .. $#units]) or next;
        return [$first, @$rest];
    }
    return;
}

my %filled;
for my $key ($itemsFile ? sort keys %shops : ()) {
    my @units = sort { $a->{level} <=> $b->{level} || $a->{items}[0]{group} <=> $b->{items}[0]{group} || $a->{items}[0]{number} <=> $b->{items}[0]{number} } values %{$units{$key}};
    for (@units) { $_->{items} = [sort { $a->{group} <=> $b->{group} } @{$_->{items}}] }
    my @left;
    if (my $counts = $shops{$key}{units}) { $filled{$key} = [map { pack_units(splice @units, 0, $_) || die "$shops{$key}{name}: no place" } @$counts] }
    until ($filled{$key} ||= split_units($shops{$key}{shops}, @units)) { push @left, shift @units }
    print "$shops{$key}{name}: ", scalar(map { @$_ } @{$filled{$key}}), " pieces in $shops{$key}{shops} shops (", join(', ', map { my $n = 0; $n += $_->{item}{width} * $_->{item}{height} for @$_; $n } @{$filled{$key}}), " of 120 cells)\n";
    print "  no place for: ", join(', ', map { my $u = $_; map { $_->{name} } @{$u->{items}} } @left), "\n" if @left;
}

open my $sql, '>:utf8', $sqlFile // \my $unused or die "$sqlFile: $!";
my $merchants = "(select \"Id\" from config.\"MonsterDefinition\" where \"Number\" between $FirstNumber and " . ($FirstNumber + 99) . ")";
print $sql <<"SQL";
\\set ON_ERROR_STOP on
begin;
create temp table old_stores on commit drop as select "MerchantStoreId" id from config."MonsterDefinition" where "Id" in $merchants;
delete from config."MonsterSpawnArea" where "MonsterDefinitionId" in $merchants;
delete from config."MonsterDefinition" where "Id" in $merchants;
delete from data."Item" where "ItemStorageId" in (select id from old_stores);
delete from data."ItemStorage" where "Id" in (select id from old_stores);
SQL
my (@client, $index);
for my $entry (@grid) {
    my ($key, $part, $x, $y) = @$entry; my $shop = $shops{$key}; my $n = $index++ || 0; my $number = $FirstNumber + $n;
    my $level = $levels{$shop->{shops}}[$part];
    my $name = $shop->{name} . ($level ? "·$level" : ''); my $english = $shop->{en} . ($level ? ' ' . ($part + 1) : '');
    my ($store, $merchant, $spawn) = map { sprintf '%08x-%04x-0000-0000-000000000000', $_, $number } 0x1000, 0x600, 0x602;
    print $sql qq{insert into data."ItemStorage" ("Id","Money") values ('$store',0);\n};
    print $sql qq{insert into config."MonsterDefinition" select (jsonb_populate_record(m, jsonb_build_object('Id','$merchant','MerchantStoreId','$store','Number',$number,'Designation','$english||zh-CN=$name'))).* from config."MonsterDefinition" m where m."Number"=251;\n};
    print $sql qq{insert into config."MonsterSpawnArea" select (jsonb_populate_record(s, jsonb_build_object('Id','$spawn','MonsterDefinitionId','$merchant','X1',$x,'X2',$x,'Y1',$y,'Y2',$y,'Direction',$Direction))).* from config."MonsterSpawnArea" s join config."MonsterDefinition" d on d."Id"=s."MonsterDefinitionId" join config."GameMapDefinition" g on g."Id"=s."GameMapId" where d."Number"=251 and g."Number"=$Map;\n};
    my @placed = @{$filled{$key}[$part] || []};
    my $item_id = sub { sprintf '%08x-%04x-%04x-0000-000000000000', 0x1100, $number, $_[0]{slot} };
    print $sql qq{insert into data."Item" ("Id","ItemStorageId","DefinitionId","ItemSlot","Durability","Level","HasSkill","SocketCount","PetExperience") values\n}
        . join(",\n", map { my $i = $_->{item}; "('" . $item_id->($_) . "','$store','$i->{id}',$_->{slot},$i->{durability},$i->{level}," . ($i->{skill} eq 't' ? 'true' : 'false') . ",$i->{sockets},0)" } @placed) . ";\n";
    # The additional option of level 3 is +12, or +15 for the defense rate of shields. The database has luck with level 0.
    my @options = map { my $place = $_; my $item = $_->{item}; map { [$item_id->($place), $item->{$_->[0]}, $_->[1]] } grep { $item->{$_->[0]} } ['luck', 0], ['option', 3] } @placed;
    print $sql qq{insert into data."ItemOptionLink" ("Id","ItemId","ItemOptionId","Level","Index") values\n} . join(",\n", map { "(gen_random_uuid(),'$_->[0]','$_->[1]',$_->[2],0)" } @options) . ";\n" if @options;
    print $sql qq{insert into data."ItemItemOfItemSet" ("ItemId","ItemOfItemSetId") select i."Id",s."Id" from data."Item" i join config."ItemOfItemSet" s on s."ItemDefinitionId"=i."DefinitionId" and s."AncientSetDiscriminator">0 where i."ItemStorageId"='$store';\n} if $key eq 'INH';
    for my $place (grep { $_->{item}{color} } @placed) {
        my $definitions = qq{select "ItemOptionDefinitionId" from config."ItemDefinitionItemOptionDefinition" where "ItemDefinitionId"='$place->{item}{id}'};
        print $sql qq{insert into data."ItemOptionLink" ("Id","ItemId","ItemOptionId","Level","Index") select gen_random_uuid(),'} . $item_id->($place) . qq{',"Id",0,0 from config."IncreasableItemOption" where "Number"=$place->{item}{color} and "ItemOptionDefinitionId" in ($definitions);\n};
    }
    if (my @excellent = map { "'" . $item_id->($_) . "'" } grep { $_->{item}{excellent} } @placed) {
        print $sql qq{insert into data."ItemOptionLink" ("Id","ItemId","ItemOptionId","Level","Index") select gen_random_uuid(),i."Id",o."Id",0,0 from data."Item" i join config."ItemDefinitionItemOptionDefinition" d on d."ItemDefinitionId"=i."DefinitionId" join config."IncreasableItemOption" o on o."ItemOptionDefinitionId"=d."ItemOptionDefinitionId" where o."OptionTypeId"='$ExcellentType' and o."Number"=$ExcellentNumber and i."Id" in (} . join(',', @excellent) . qq{);\n};
    }
    my $figure = ref $shop->{figure} ? player_figure(@{$shop->{figure}[$part]}) : qq{      "model": "$shop->{figure}",\n};
    push @client, <<"JSON";
    {
      "name": {
        "en": "$english",
        "zh-CN": "$name"
      },
      "kind": "npc",
$figure      "repairShop": true,
      "numbers": [
        {
          "number": $number,
          "maps": [
            $Map
          ]
        }
      ]
    }
JSON
}
# The merchants take back all jewelry, pets and small wings which they sell, see 2026-12-29-sell-worn-shop-goods.sql. In a
# new installation that file finds no goods yet, because the shops come after the settings. The client has the same rule in
# client-items.pl.
print $sql <<'SQL';
update config."ItemDefinition" d set "IsSellableToNpc"=true
where not d."IsSellableToNpc" and d."ItemSlotId" is not null and exists (
  select from data."Item" i join config."MonsterDefinition" m on m."MerchantStoreId"=i."ItemStorageId"
  where i."DefinitionId"=d."Id");
SQL
print $sql "commit;\n";
close $sql;
push @client, <<"JSON";
    {
      "name": {
        "en": "Ancient sets",
        "zh-CN": "远古套装"
      },
      "kind": "npc",
      "model": "MODEL_DUEL_NPC_TITUS",
      "numbers": [
        {
          "number": 799,
          "maps": [
            0
          ]
        }
      ]
    }
JSON

if ($clientFile) {
    open my $in, '<:raw:utf8', $clientFile or die "$clientFile: $!";
    my $text = do { local $/; <$in> }; close $in;
    my $newLine = $text =~ /\r\n/ ? "\r\n" : "\n"; $text =~ s/\r\n/\n/g;
    my $first = "    {\n      \"name\": {\n        \"en\": \"$shops{DW}{en} 1\"";
    my $start = index $text, $first;
    if ($start >= 0) { $text = substr($text, 0, $start) . substr($text, index($text, "\n  ]", $start) + 1); $text =~ s/,\n(?=  \])/\n/ }
    my $monsters = index $text, "\n  \"monsters\": ["; die 'no list of monsters' if $monsters < 0;
    my $end = index $text, "\n  ]", $monsters; die 'no end of the list' if $end < 0;
    my $list = join ",\n", map { s/\n\z//r } @client;
    substr($text, $end, 0) = ",\n$list";
    # In the original game, Moss is only in Elbeland, and Lahap isn't in Lorencia.
    $text =~ s/("number": 492,\s*"maps": \[\s*)(?=51\b)/${1}0,\n            /;
    $text =~ s/("number": 256,\s*"maps": \[\s*)(?=2\b)/${1}0,\n            /;
    $text =~ s/\n/$newLine/g;
    open my $out, '>:raw:utf8', $clientFile or die "$clientFile: $!"; print $out $text; close $out;
}
