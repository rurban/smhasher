#!/usr/bin/perl
# Merge keyset sections of partial SMHasher runs into the full logs.
#
#   ./mergesections.pl [-t SeedSparse,SeedZeroes] partnew/*.txt
#
# Each argument is the output of `SMHasher --test=<tests> <hash>`. Its
# "[[[ Keyset 'X' Tests ]]]" sections replace the same section in doc/<hash>.txt,
# or are inserted after the nearest earlier section of the canonical order if the
# log does not have them yet. Unlike fixupdoctests.pl this adds missing sections.
use strict;
use warnings;
use File::Basename 'basename';
use Getopt::Long;

my $tests = 'SeedSparse,SeedZeroes';
GetOptions('t=s' => \$tests) or die "usage: $0 [-t test,test] file...\n";
my @want = split /,/, $tests;

# the order in which SMHasher prints its keyset sections
my @order = qw(Sparse Permutation Window Cyclic TwoBytes Text Zeroes Seed SeedSparse
               SeedZeroes PerlinNoise);
my %rank = map { $order[$_] => $_ } 0..$#order;
# a section ends at the next section, run header or the final vcode summary
my $boundary = qr/^(?:\[\[\[ |--- Testing |Input vcode 0x)/;

sub blocks {    # [start,end) line ranges of the keyset sections, by name
  my ($l) = @_;
  my (%b, $cur);
  for my $i (0..$#$l) {
    if ($l->[$i] =~ $boundary) {
      $b{$cur}[1] = $i if defined $cur;
      $cur = undef;
    }
    if ($l->[$i] =~ /^\[\[\[ Keyset '(.+?)' Tests/ && !exists $b{$1}) {   # first run only
      $b{$1} = [$i, scalar @$l];
      $cur = $1;
    }
  }
  return %b;
}

my $rc = 0;
for my $fn (@ARGV) {
  (my $n = basename($fn)) =~ s/\.txt$//;
  open(my $in, '<', $fn) or do { warn "$fn: $!\n"; $rc = 1; next };
  my @new = <$in>;
  close $in;
  unless (grep { /^Input vcode 0x/ } @new) {
    warn "$fn: incomplete run, skipped\n";
    $rc = 1;
    next;
  }
  my %nb = blocks(\@new);
  my $doc = "doc/$n.txt";
  open(my $d, '<', $doc) or do { warn "$doc: $!\n"; $rc = 1; next };
  my @doc = <$d>;
  close $d;

  my @done;
  for my $t (@want) {
    unless ($nb{$t}) { warn "$fn: no section $t\n"; $rc = 1; next }
    my @text = @new[$nb{$t}[0] .. $nb{$t}[1] - 1];
    my %db = blocks(\@doc);
    if ($db{$t}) {                     # replace
      splice @doc, $db{$t}[0], $db{$t}[1] - $db{$t}[0], @text;
    } else {                           # insert after the last earlier section
      my $pos;
      for my $o (grep { $rank{$_} < $rank{$t} } keys %rank) {
        $pos = $db{$o}[1] if $db{$o} && (!defined $pos || $db{$o}[1] > $pos);
      }
      unless (defined $pos) {          # before the first later section
        ($pos) = sort { $a <=> $b } map { $db{$_}[0] } grep { $rank{$_} > $rank{$t} } keys %db;
      }
      unless (defined $pos) {          # before the final summary
        ($pos) = grep { $doc[$_] =~ /^Input vcode 0x/ } 0..$#doc;
      }
      unless (defined $pos) { warn "$doc: no place for $t\n"; $rc = 1; next }
      $doc[$pos - 1] .= "\n" if $pos > 0 && $pos <= @doc && $doc[$pos - 1] !~ /\n\z/;
      splice @doc, $pos, 0, @text;
    }
    push @done, $t;
  }
  next unless @done;
  open(my $o, '>', "$doc.new") or die "$doc.new: $!";
  print $o @doc;
  close $o;
  rename "$doc.new", $doc or die "rename $doc: $!";
  print "$doc: merged ", join(",", @done), "\n";
}
exit $rc;
