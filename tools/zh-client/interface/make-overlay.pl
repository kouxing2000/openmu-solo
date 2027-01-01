# Writes the overlay folder with the Chinese interface texts, which the build of the client reads (MU_LOCALIZATION_OVERLAY_DIR).
# perl make-overlay.pl <folder of the lists> <overlay folder>
# <Group>.own.tsv: key, Chinese; our own translation of the English texts. ⏎ is a line break. Texts are kept as they stand in the .resx files (&lt; &amp;).
use strict; use warnings; use utf8; binmode STDOUT, ':utf8'; my ($dir, $out) = @ARGV; mkdir $out;
for my $group (qw(Game Dialog Metadata)) {
    my (%text, @order);
    for my $kind (qw(own)) {
        my $file = "$dir/$group.$kind.tsv"; next if !-e $file; open my $f, '<:encoding(UTF-8)', $file or die "$file: $!";
        while (<$f>) { s/[\r\n]+$//; my @c = split /\t/, $_, -1; next if @c < 2; push @order, $c[0] if !exists $text{$c[0]}; ($text{$c[0]} = $c[-1]) =~ s{⏎}{\n}g }
    }
    next if !@order; open my $o, '>:raw:encoding(UTF-8)', \(my $new) or die $!;
    print $o qq{<?xml version="1.0" encoding="utf-8"?>\n<root>\n  <resheader name="resmimetype"><value>text/microsoft-resx</value></resheader>\n  <resheader name="version"><value>2.0</value></resheader>\n};
    print $o qq{  <resheader name="reader"><value>System.Resources.ResXResourceReader, System.Windows.Forms, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b77a5c561934e089</value></resheader>\n};
    print $o qq{  <resheader name="writer"><value>System.Resources.ResXResourceWriter, System.Windows.Forms, Version=4.0.0.0, Culture=neutral, PublicKeyToken=b77a5c561934e089</value></resheader>\n};
    for my $key (@order) { (my $name = $key) =~ s/"/&quot;/g; print $o qq{  <data name="$name" xml:space="preserve">\n    <value>$text{$key}</value>\n  </data>\n} }
    print $o "</root>\n"; close $o;
    # A file which stays the same isn't written: the build would take it for a new one and compile everything again.
    my $file = "$out/$group.zh-CN.resx"; my $old = ''; if (open my $f, '<:raw', $file) { local $/; $old = <$f>; close $f }
    if ($old ne $new) { open my $f, '>:raw', $file or die $!; print $f $new; close $f }
    print "$group: ", scalar @order, " texts\n";
}
