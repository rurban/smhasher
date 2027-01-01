#pragma once

#include "umash.h"

namespace {

struct umash_params make_umash_params()
{
	struct umash_params ret;

	umash_params_derive(&ret, 0, NULL);
	return ret;
}
  
static struct umash_params umash_params = make_umash_params();

//void umash_init()
//{
//  umash_params = make_umash_params();
//}

void umash_seed_init(size_t seed)
{
  umash_params_derive (&umash_params, (uint64_t)seed, NULL);
}

void umash(const void *blob, int len, uint32_t seed, void *out)
{
	uint64_t hash;

	hash = umash_full(&umash_params, seed, 0, blob, len);
	memcpy(out, &hash, sizeof(hash));
	return;
}

// 128-bit seed: seed[0] is the per-call seed, seed[1] is the seed from which
// the umash parameters are derived. The 32-bit entry points use their seed
// for both, so a 128-bit seed { s, s } gives the same result. Separate
// parameters are used so the 32-bit entry points are not affected by it.
static const struct umash_params *wide_params(uint64_t bits)
{
	static struct umash_params params;
	static uint64_t cached = 0;
	static bool valid = false;

	if (!valid || cached != bits) {
		umash_params_derive(&params, bits, NULL);
		cached = bits;
		valid = true;
	}
	return &params;
}

void umash_wide64(const void *blob, int len, const uint64_t *seed, void *out)
{
	uint64_t hash = umash_full(wide_params(seed[1]), seed[0], 0, blob, len);
	memcpy(out, &hash, sizeof(hash));
}

void umash_wide128(const void *blob, int len, const uint64_t *seed, void *out)
{
	struct umash_fp hash = umash_fprint(wide_params(seed[1]), seed[0], blob, len);
	memcpy(out, &hash, sizeof(hash));
}

void umash32(const void *blob, int len, uint32_t seed, void *out)
{
	uint32_t hash;

	hash = umash_full(&umash_params, seed, 0, blob, len);
	memcpy(out, &hash, sizeof(hash));
	return;
}

void umash32_hi(const void *blob, int len, uint32_t seed, void *out)
{
	uint32_t hash;

	hash = umash_full(&umash_params, seed, 0, blob, len) >> 32;
	memcpy(out, &hash, sizeof(hash));
	return;
}

void umash128(const void *blob, int len, uint32_t seed, void *out)
{
	struct umash_fp hash;

	hash = umash_fprint(&umash_params, seed, blob, len);
	memcpy(out, &hash, sizeof(hash));
	return;
}
}  // namespace
