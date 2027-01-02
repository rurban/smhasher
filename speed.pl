#!/usr/bin/perl -s
use strict;
use vars '$h';
use File::Copy 'mv';
my $ln = @ARGV ? $ARGV[0] : "log.speed";
use constant MAX_HASH_STDDEV => 150;

my $html = "doc/table.html";
if ($h) {
  die "$h.html not found $!" unless -e "$h.html";
  $html = "$h.html";
  my $b = $h; $b =~ s{^doc/}{};
  $ln = "log.speed-$b" unless @ARGV;
}

open(my $l, "<", $ln) or die "open $ln $!";
my ($n,$bulk,$small,$hash,$qual,@redo);
while (<$l>) {
  if (/^--- Testing ([\w_-]+)[\s\n]/) {
    if ($n) {
      fixupmd($n,$bulk,$small,$hash,$qual);
    }
    $n = $1; $bulk = $small = $hash = undef;
    $qual = /\bPOOR\s*$/ ? "poor" : "good";
  } elsif (/^Average.+ - +([\d\.]+) MiB\/sec/) {
    $bulk = sprintf("%12.2f",$1);;
  } elsif (/^Average +(\d.*)cycles\/hash/) {
    $small = sprintf("%8.2f",$1);
  } elsif (/^Running fast HashMapTest: +(\d\S+) cycles\/op \((\d.+) stdv\)/) {
    $hash = sprintf("%6.2f (%.0f)", $1, $2);
    $hash .= " " if $2 < 10.0;
    if ($2 > MAX_HASH_STDDEV) {
      $hash = "-";
      push @redo, $n;
    }
  } elsif (/^Running fast HashMapTest: SKIP/) {
    $hash = "too slow   ";
  }
}
fixupmd($n,$bulk,$small,$hash,$qual) if $n;
warn "need to redo: ",join(" ",@redo),"\n" if @redo;

# A hash which is not yet in the tables gets a new row, at a rough position: after
# the row with the closest bulk speed. The quality and size cells stay empty, they
# are filled by testquality.pl.
sub nearest {
  my ($bulk, @rows) = @_;    # rows: [index, bulk speed]
  my ($best, $bd);
  for my $r (@rows) {
    next unless $r->[1] > 0;
    my $d = abs(log($r->[1]) - log($bulk));
    ($best, $bd) = ($r->[0], $d) if !defined $bd or $d < $bd;
  }
  return $best;
}

sub addmd {
  my ($n,$bulk,$small,$hash) = @_;
  return unless defined $bulk and defined $small;
  (my $b = $bulk) =~ s/^\s+//;
  $hash = "-" unless defined $hash;
  $hash =~ s/^\s+//; $hash =~ s/\s+$//;
  open(my $I, "<", "README.md") or die "open README.md $!";
  my @l = <$I>;
  close $I;
  my @rows;
  for my $i (0 .. $#l) {
    push @rows, [$i, $1] if $l[$i] =~ /^\| \[[\w-]+\]\(doc\/[\w-]+\.txt\)\s*\|\s+(\d[\d.]+)\s*\|/;
  }
  my $at = nearest($b, @rows);
  return unless defined $at;
  my $row = sprintf("| %-45s | %12s | %8s | %-10s |%5s | %-30s |\n",
                    "[$n](doc/$n.txt)", $b, $small, $hash, "", "");
  splice @l, $at + 1, 0, $row;
  open(my $O, ">", "README.md.new") or die "open README.md.new $!";
  print $O @l;
  close $O;
  mv ("README.md.new", "README.md");
  warn "$n added to README.md\n";
}

sub addhtml {
  my ($n,$bulk,$small,$hash,$qual) = @_;
  return unless defined $bulk and defined $small;
  (my $b = $bulk) =~ s/^\s+//;
  (my $s = $small) =~ s/^\s+//;
  $hash = "-" unless defined $hash;
  $hash =~ s/^\s+//; $hash =~ s/\s+$//;
  open(my $I, "<", $html) or die "open $html $!";
  local $/; my $t = <$I>;
  close $I;
  my @rows;
  while ($t =~ m{<a href="[\w-]+\.txt">[\w-]+</a></td>\n<td align="right">(\d[\d.]+)</td>}g) {
    push @rows, [pos($t), $1];
  }
  my $at = nearest($b, @rows);
  return unless defined $at;
  my $end = index($t, "</tr>\n", $at) + length("</tr>\n");
  my $row = qq{<tr class="$qual">\n<td align="left"><a href="$n.txt">$n</a></td>\n}
          . qq{<td align="right">$b</td>\n<td align="right">$s</td>\n}
          . qq{<td align="right">$hash</td>\n<td align="right"></td>\n<td align="left"></td>\n</tr>\n};
  substr($t, $end, 0) = $row;
  open(my $O, ">", "$html.new") or die "open $html.new $!";
  print $O $t;
  close $O;
  mv ("$html.new", $html);
  warn "$n added to $html\n";
}

sub fixupmd {
  my ($n,$bulk,$small,$hash,$qual) = @_;
  open(my $I, "<", "README.md") or die "open README.md $!";
  open(my $O, ">", "README.md.new") or die "open README.md.new $!";
  my $found;
  while (<$I>) {
    # search for $n in README.md
    if (/^\| \[$n\]/) {
      # get old values, update line
      m/$n\.txt\)\s*\| (\s+\d[\d\.]+)\s*\| (\s+\d[\d\.]+)\s+\|\s+(\d[\d\.]+ \(\d+\)|skipped|too slow|-)\s*\|/;
      $bulk  = $1 unless defined $bulk;
      $small = $2 unless defined $small;
      $hash  = $3 unless defined $hash;
      $hash  = "   -    " unless $hash;
      my $spc = " " x (34-(2*length($n)));
      s/$n\.txt\)\s*\|\s+\d[\d\.]+\s*\|\s+\d[\d\.]+\s+\|\s+(\d[\d\.]+ \(\d+\)|skipped|too slow|-)\s*\|/$n.txt)$spc| $bulk | $small | $hash|/;
      $found++;
    }
    print $O $_;
  }
  close $I;
  close $O;
  if ($found) {
    mv ("README.md.new", "README.md") unless $h;
  } else {
    unlink "README.md.new";
    addmd($n,$bulk,$small,$hash) unless $h;
  }
  fixuphtml ($n,$bulk,$small,$hash,$qual);
}

sub fixuphtml {
  my ($n,$bulk,$small,$hash,$qual) = @_;
  open(my $I, "<", $html) or die "open $html $!";
  open(my $O, ">", "$html.new") or die "open $html.new $!";
  my $found;
  while (<$I>) {
    # search for $n in doc/table.html FIXME
    if (/<a href="$n\.txt">$n/) {
      # get old values, update line
      print $O $_;

      $_ = <$I>;
      if (defined $bulk) {
        $bulk =~ s/^\s+//;
        s{<td align="right">(.*?)</td>}{<td align="right">$bulk</td>};
      }
      print $O $_;

      $_ = <$I>;
      if (defined $small) {
        $small =~ s/^\s+//;
        s{<td align="right">(.*?)</td>}{<td align="right">$small</td>};
      }
      print $O $_;

      $_ = <$I>;
      if (defined $hash) {
        $hash =~ s/^\s+//;
        $hash =~ s/\s+$//;
        s{<td align="right">(.+?)</td>}{<td align="right">$hash</td>};
      }
      print $O $_;
      $_ = <$I>;
      $found++;
    }
    print $O $_;
  }
  close $I;
  close $O;
  if ($found) {
    mv ("$html.new", $html);
  } else {
    unlink "$html.new";
    addhtml($n,$bulk,$small,$hash,$qual);
  }
}
