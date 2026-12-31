// FxHash byte hashing, adapted from fxhash 0.2.1 on crates.io.
// This adaptation uses the SMHasher seed as the initial state; seed zero
// matches FxHasher32/FxHasher64's default state.
//
// Copyright (c) The Rust Project Contributors
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

#pragma once
#include <stdint.h>
#include <stddef.h>
#include <string.h>

// Words are loaded as little-endian, the byte order of the Rust crate on x86.
static inline uint32_t fx_load32(const uint8_t *p)
{
  return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static inline uint64_t fx_load64(const uint8_t *p)
{
  return (uint64_t)fx_load32(p) | ((uint64_t)fx_load32(p + 4) << 32);
}

static inline uint32_t fxhash32(const void *key, size_t len, uint32_t hash)
{
  const uint8_t *p = (const uint8_t *)key;
  while (len >= 4) {
    const uint32_t word = fx_load32(p);
    hash = ((hash << 5) | (hash >> 27)) ^ word;
    hash *= UINT32_C(0x27220a95);
    p += 4; len -= 4;
  }
  while (len--) {
    hash = (((hash << 5) | (hash >> 27)) ^ *p++) * UINT32_C(0x27220a95);
  }
  return hash;
}

static inline uint64_t fxhash64(const void *key, size_t len, uint64_t hash)
{
  const uint8_t *p = (const uint8_t *)key;
  while (len >= 8) {
    const uint64_t word = fx_load64(p);
    hash = (((hash << 5) | (hash >> 59)) ^ word) * UINT64_C(0x517cc1b727220a95);
    p += 8; len -= 8;
  }
  if (len >= 4) {
    const uint32_t word = fx_load32(p);
    hash = (((hash << 5) | (hash >> 59)) ^ word) * UINT64_C(0x517cc1b727220a95);
    p += 4; len -= 4;
  }
  while (len--) {
    hash = (((hash << 5) | (hash >> 59)) ^ *p++) * UINT64_C(0x517cc1b727220a95);
  }
  return hash;
}
