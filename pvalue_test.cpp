#include "PValue.h"

static bool near(double got, double want, double tol)
{
  if (fabs(got - want) <= tol) return true;
  fprintf(stderr, "got %.6f, want %.6f\n", got, want);
  return false;
}

int main()
{
  bool ok = true;

  // Poisson(2): P(X >= 3) = 1 - 5 e^-2
  ok &= near(Log2PoissonTail(2.0, 3.0), log2(1.0 - 5.0 * exp(-2.0)), 1e-9);
  // P(X >= 1) = 1 - e^-lambda, which is about lambda for tiny lambda
  ok &= near(Log2PoissonTail(1e-9, 1.0), log2(1e-9), 1e-6);
  // at or below the mean nothing is remarkable
  ok &= near(Log2PoissonTail(100.0, 100.0), 0.0, 0.0);
  ok &= near(Log2PoissonTail(100.0, 3.0), 0.0, 0.0);
  // 73 observed where 4.9 are expected is hopeless for a random hash
  ok &= PBits(Log2PoissonTail(4.9, 73.0)) >= 100;
  // a typical excess is not
  ok &= PBits(Log2PoissonTail(4.9, 7.0)) < 4;
  // never overstate: a huge tail does not overflow
  ok &= PBits(Log2PoissonTail(1e6, 1e6 + 1e5)) == 1000;

  // Binomial(10, 1/2): P(|X - 5| >= 4) = 2 * 11 / 1024
  ok &= near(Log2BinomialBias(10.0, 9.0), log2(22.0 / 1024.0), 1e-9);
  ok &= near(Log2BinomialBias(10.0, 1.0), log2(22.0 / 1024.0), 1e-9);
  ok &= near(Log2BinomialBias(10.0, 5.0), 0.0, 0.0);
  // 300000 trials: 1% bias is 5.5 sigma, 0.2% is 1.1 sigma
  ok &= PBits(Log2BinomialBias(300000.0, 151500.0)) >= 24;
  ok &= PBits(Log2BinomialBias(300000.0, 150300.0)) < 2;

  // The chi-square bound is a bound: at least the true tail, 8.5e-4 for
  // chi2(10) >= 30, and still small.
  const double b = Log2ChiSquareTail(30.0, 10.0);
  ok &= b >= log2(8.5e-4) && b < -5.0;
  ok &= near(Log2ChiSquareTail(9.0, 10.0), 0.0, 0.0);

  // Correcting for more tests makes a result less remarkable.
  ok &= near(PValueCorrect(-30.0, 1024.0), -20.0, 1e-9);
  ok &= PBits(PValueCorrect(-30.0, 1.0)) == 30;
  ok &= near(PValueCorrect(-1.0, 1e6), 0.0, 0.0);

  return ok ? 0 : 1;
}
