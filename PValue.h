#pragma once
// Tail probabilities used to decide whether a test result is a failure.
//
// All functions return log2 of the probability that a truly random hash would
// give a result at least as bad as the observed one. They are one-sided where
// only bad results matter, and never overstate how improbable a result is, so
// a reported failure is a real failure. The failure bound takes the total
// number of tests a full run makes into account (multiple comparisons).
//
// This is MIT licensed code written from the textbook definitions.

#include <math.h>
#include <stdint.h>
#include <stdio.h>

#ifndef M_LN2
#define M_LN2 0.693147180559945309417232121458
#endif

// A test fails if a random hash would be expected to do this badly less than
// once in 2^PVALUE_FAIL_BITS tests. A full run has a few thousand tests.
#define PVALUE_FAIL_BITS 20
// Probabilities below this are not distinguished, to stay clear of underflow.
#define PVALUE_MIN_LOG2 (-1000.0)

static inline double PValueClamp ( double log2p )
{
  if (!(log2p < 0.0)) return 0.0;               // also catches NaN
  return log2p < PVALUE_MIN_LOG2 ? PVALUE_MIN_LOG2 : log2p;
}

// -log2(p) rounded down, as a non-negative integer.
static inline int PBits ( double log2p )
{
  return (int)(-PValueClamp(log2p));
}

// Adds the cost of having looked at the best of `ntests` independent results.
static inline double PValueCorrect ( double log2p, double ntests )
{
  return PValueClamp(log2p + (ntests > 1.0 ? log2(ntests) : 0.0));
}

// P(X >= k) for X ~ Poisson(lambda): the probability of seeing at least k
// collisions when lambda are expected. Summed exactly in the log domain.
static inline double Log2PoissonTail ( double lambda, double k )
{
  if (k < 1.0) return 0.0;
  if (lambda <= 1e-300) return PVALUE_MIN_LOG2;
  if (k <= lambda) return 0.0;                  // at or below the mean
  const double lt0 = -lambda + k * log(lambda) - lgamma(k + 1.0);
  double sum = 1.0, rel = 1.0, i = k;
  for (int it = 0; it < 4000000; it++) {
    rel *= lambda / (i + 1.0);
    sum += rel;
    i += 1.0;
    if (rel < sum * 1e-17) break;
  }
  return PValueClamp((lt0 + log(sum)) / M_LN2);
}

// P(|X - n/2| >= |k - n/2|) for X ~ Binomial(n, 1/2): the probability that a
// bit which flips with probability 1/2 in n trials was seen k times.
static inline double Log2BinomialBias ( double n, double k )
{
  const double d = fabs(k - n / 2.0);
  const double m = ceil(n / 2.0 + d);           // upper tail start
  if (m <= n / 2.0 + 0.5) return 0.0;
  if (m > n) return PValueClamp(1.0 - n);
  const double lt0 = lgamma(n + 1.0) - lgamma(m + 1.0) - lgamma(n - m + 1.0) - n * M_LN2;
  double sum = 1.0, rel = 1.0, i = m;
  while (i < n) {
    rel *= (n - i) / (i + 1.0);
    sum += rel;
    i += 1.0;
    if (rel < sum * 1e-17) break;
  }
  return PValueClamp((lt0 + log(sum)) / M_LN2 + 1.0);   // two-sided
}

// P(X >= x) for X ~ chi-square(k): Chernoff bound, an upper bound of the true
// tail, so it never overstates how improbable the result is.
static inline double Log2ChiSquareTail ( double x, double k )
{
  if (!(x > k) || k < 1.0) return 0.0;
  const double r = x / k;
  return PValueClamp(-(k / 2.0) * (r - 1.0 - log(r)) / M_LN2);
}

// Prints the probability of a result, when it is remarkable.
static inline void PrintP ( double log2p )
{
  const int bits = PBits(log2p);
  if (bits >= 4) printf(" (p=2^-%d)", bits);
}
