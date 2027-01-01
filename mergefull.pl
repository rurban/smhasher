#!/usr/bin/perl
# Replace the keyset part of doc/<hash>.txt by a fresh run without speed tests.
#
#   ./mergefull.pl partfull/<hash>.txt ...
#
# Each argument is the log of `SMHasher --test=Sanity,Avalanche,... <hash>`. The
# old doc/<hash>.txt keeps its header, Sanity, Speed and Hashmap sections at the
# top and its Collision Solver/Prover sections and the seed scan at the end; what
# is in between (Avalanche up to the verification footer) is replaced. A log
# without a footer (the run died) and a hash without doc log are reported and
# skipped.
use strict;
use warnings;
use File::Basename 'basename';

my $keep = qr/^\[\[\[ (?:Sanity Tests|Speed Tests|'Hashmap' Speed Tests|VerifyAll Tests) \]\]\]/;
my $tail = qr/^\[\[\[ Collision (?:Solver|Prover) Tests \]\]\]/;

sub readlines { open my $f, '<', $_[0] or die "$_[0]: $!"; my @l = <$f>; close $f; @l }

# index of the first section which is not part of the head
sub body_start {
  my ($l) = @_;
  my $in_head = 0;
  for my $i (0 .. $#$l) {
    if ($l->[$i] =~ /^\[\[\[ /) {
      return $i unless $l->[$i] =~ $keep;
    }
  }
  return scalar @$l;
}

for my $new (@ARGV) {
  my $hash = basename($new, '.txt');
  my $doc  = "doc/$hash.txt";
  unless (-f $doc) { print "$hash: no $doc, skipped\n"; next }
  my @n = readlines($new);
  unless (grep { /^Verification value is .* Testing took / } @n) {
    print "$hash: run has no footer, skipped\n"; next;
  }
  my @o = readlines($doc);
  my $ob = body_start(\@o);
  my ($ot) = grep { $o[$_] =~ $tail } 0 .. $#o;
  $ot = scalar @o unless defined $ot;
  my $nb = body_start(\@n);
  my @out = (@o[0 .. $ob - 1], @n[$nb .. $#n]);
  push @out, "\n" if @out && $out[-1] =~ /\S/ && $ot < @o;
  push @out, @o[$ot .. $#o];
  open my $f, '>', $doc or die "$doc: $!";
  print $f @out;
  close $f;
}
