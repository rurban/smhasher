#!/usr/bin/perl
# Count the bytes of the code of hash functions in the x86_64 Release build and put
# them into the size column of README.md and the doc/*.html tables.
#
#   ./objsize.pl [-n] [-b build/SMHasher] [hash ...]
#
#   -n  only print the sizes, do not change the tables
#   -b  the binary, default build/SMHasher. It must be a Release build for x86_64:
#       the size depends on the compiler and its optimization.
#
# Without hashes all registered hashes are measured. The size of a hash is the sum
# of the sizes of its registered test function (the first field of its entry in
# main.cpp) and of every function it calls directly (also by a tail jump), found
# in the disassembly, including the .cold parts of them. Library code (PLT calls,
# the C++ runtime, std::) and indirect calls are not counted. Hashes which
# dispatch at runtime (t1ha0, blake3, ...) count only what is reachable by direct
# calls. Inline code is in the size of its caller, as it is in the running
# program. The objdump and nm of binutils are needed.
use strict;
use warnings;
use File::Copy 'mv';
use Getopt::Std;

my %o;
getopts('nb:', \%o);
my $bin = $o{b} || "build/SMHasher";
die "$bin not found, build it first\n" unless -x $bin;
chomp(my $arch = `uname -m`);
die "only for x86_64 (this is $arch)\n" unless $arch eq 'x86_64';
my $cache = "$bin";
$cache =~ s{[^/]*$}{CMakeCache.txt};
if (-f $cache) {
  open my $c, '<', $cache or die "$cache: $!";
  my ($type) = map { /^CMAKE_BUILD_TYPE:\w+=(.*)/ ? $1 : () } <$c>;
  die "$bin is a '$type' build, a Release build is needed\n" if $type ne 'Release';
}

# hash name => its registered test function
my %func;
open my $m, '<', "main.cpp" or die "main.cpp: $!";
while (<$m>) {
  next if m{^\s*//};
  $func{$2} = $1 if /^\s*\{\s*([\w:]+)\s*,\s*\d+\s*,\s*[^,]+,\s*"([^"]+)"/;
}
close $m;
my @names = @ARGV ? @ARGV : sort keys %func;
for my $n (@names) { die "$n is not registered in main.cpp\n" unless $func{$n} }

# symbol sizes by address
my %size;
open my $nm, '-|', 'nm', '-S', '-C', '--defined-only', $bin or die "nm: $!";
while (<$nm>) {
  $size{hex $1} = hex $2 if /^([0-9a-f]+) ([0-9a-f]+) [tTwW] /;
}
close $nm;

# call graph by function start address, with the demangled names
my (%name, %callee, %addr);
my $cur;
open my $od, '-|', 'objdump', '-d', '-C', '--no-show-raw-insn', '-j', '.text', $bin
  or die "objdump: $!";
while (<$od>) {
  if (/^([0-9a-f]+) <(.+)>:$/) {
    $cur = hex $1;
    $name{$cur} = $2;
    (my $base = $2) =~ s/\(anonymous namespace\)::/ANON::/g;
    $base =~ s/^ANON:://;
    $base =~ s/\(.*//s;
    push @{$addr{$base}}, $cur;
  } elsif (defined $cur && /\t(?:call|jmp|j\w+)\s+([0-9a-f]+) <([^>]*)>/) {
    my ($t, $sym) = (hex $1, $2);
    next if $sym =~ /\@plt$/ or $sym =~ /\+0x[0-9a-f]+$/;
    $callee{$cur}{$t} = 1 if $t != $cur;
  }
}
close $od;

# the C++ runtime and the standard library are not part of a hash
sub library { $_[0] =~ /^(?:std::|__gnu_cxx::|operator (?:new|delete)|__cxa|_Unwind|__|_init|_fini|abort)/ }

sub measure {
  my ($n) = @_;
  my $f = $func{$n};
  my @start = @{$addr{$f} || []};
  return undef unless @start;
  my %seen;
  my @todo = @start;
  my $sum = 0;
  while (defined(my $a = shift @todo)) {
    next if $seen{$a}++;
    next if library($name{$a} // '');
    $sum += $size{$a} // 0;
    push @todo, keys %{$callee{$a} || {}};
  }
  return $sum;
}

my %res;
for my $n (@names) {
  my $s = measure($n);
  if (!defined $s) { warn "$n: function $func{$n} not found in $bin\n"; next }
  $res{$n} = $s;
  printf "%-20s %6d\n", $n, $s;
}
exit 0 if $o{n};

# README.md: | [name](doc/name.txt) | bulk | small | map | size | quality |
# doc/*.html: the fifth <td> of the row
my @files = ("README.md", glob("doc/*.html"));
for my $f (@files) {
  open my $i, '<', $f or die "$f: $!";
  local $/;
  my $t = <$i>;
  close $i;
  my $changed;
  for my $n (keys %res) {
    my $s = $res{$n};
    if ($f eq "README.md") {
      $changed++ if $t =~ s{^(\| \[\Q$n\E\]\(doc/\Q$n\E\.txt\)[^|\n]*\|[^|\n]*\|[^|\n]*\|[^|\n]*\|)[^|\n]*(\|)}{$1 . sprintf("%4d ", $s) . $2}me;
    } else {
      $changed++ if $t =~ s{(<a href="\Q$n\E\.txt">\Q$n\E</a></td>\n(?:<td align="right">[^\n]*</td>\n){3}<td align="right">)[^<\n]*(</td>)}{$1$s$2};
    }
  }
  next unless $changed;
  open my $out, '>', "$f.new" or die "$f.new: $!";
  print $out $t;
  close $out;
  mv("$f.new", $f);
}
