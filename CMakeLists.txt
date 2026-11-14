cmake_minimum_required(VERSION 3.5)
cmake_policy(SET CMP0003 NEW)
# Honor link flags in try_compile() source-file signature.
cmake_policy(SET CMP0056 NEW) # since 3.2
cmake_policy(SET CMP0065 NEW) # since 3.4. ENABLE_EXPORTS.
if(POLICY CMP0066) # honor per-config flags in try_compile() source-file
                   # signature.
  cmake_policy(SET CMP0066 NEW) # since 3.7
endif()

project(SMHasher C CXX ASM)

include(CheckCCompilerFlag)
include(CheckCXXCompilerFlag)
# Check if the same compile family is used for both C and CXX
if(NOT (CMAKE_C_COMPILER_ID STREQUAL CMAKE_CXX_COMPILER_ID))
  message(WARNING "CMAKE_C_COMPILER_ID (${CMAKE_C_COMPILER_ID}) is different "
                  "from CMAKE_CXX_COMPILER_ID (${CMAKE_CXX_COMPILER_ID}). "
                  "The final binary may be unusable.")
endif()

if(CMAKE_MAJOR_VERSION GREATER 2)
  include(TestBigEndian)
  test_big_endian(IS_BIG_ENDIAN)
  if(IS_BIG_ENDIAN)
    add_definitions(-DBIG_ENDIAN)
  endif()
endif()

if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE
      "Release"
      CACHE STRING "Choose the type of build, options are: Debug Release
  RelWithDebInfo MinSizeRel Asan." FORCE)
endif(NOT CMAKE_BUILD_TYPE)
set(CMAKE_C_FLAGS_DEBUG "${CMAKE_C_FLAGS_DEBUG} -DDEBUG")
set(CMAKE_CXX_FLAGS_DEBUG "${CMAKE_CXX_FLAGS_DEBUG} -DDEBUG")
set(CMAKE_C_FLAGS_RELEASE "${CMAKE_C_FLAGS_RELEASE} -DNDEBUG")
set(CMAKE_CXX_FLAGS_RELEASE "${CMAKE_CXX_FLAGS_RELEASE} -DNDEBUG")

option(GITHUB_ACTIONS "If compiled via github actions" OFF)
if (GITHUB_ACTIONS)
  add_definitions(-DGITHUB_ACTIONS)
endif()

include(CheckTypeSize)
check_type_size(__int64 __INT64)
check_type_size(int64_t INT64_T)
check_type_size(__uint128_t __UINT128_T)

message(STATUS "CMAKE_SYSTEM_PROCESSOR: ${CMAKE_SYSTEM_PROCESSOR}")
if ((CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64")
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "i386")
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "i586")
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "i686")
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "amd64") # freebsd
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "AMD64") # windows
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "x86"))
  set(PROCESSOR_FAMILY "Intel")
elseif ((CMAKE_SYSTEM_PROCESSOR STREQUAL "arm")
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "aarch64")
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "arm64"))
  set(PROCESSOR_FAMILY "Arm")
endif()

if ((CMAKE_SYSTEM_PROCESSOR STREQUAL "aarch64")   # GNU and others
    OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "arm64")) # macOS
  set(SYSTEM_PROCESSOR_IS_AARCH64 TRUE)
else()
  set(SYSTEM_PROCESSOR_IS_AARCH64 FALSE)
endif()

# Probe the same compiler target and flags used by the build, not the host's
# /proc/cpuinfo. Explicit target flags and cross-compilers must never be
# overridden by -march=native.
if(NOT MSVC AND (CMAKE_C_COMPILER_ID MATCHES "GNU|Clang|Intel"))
  foreach(_feature SSE2 SSE42 AES CLMUL SHA AVX AVX2 AVX512F AVX512VL AVX512IFMA)
    set(${_feature}_TRUE FALSE)
  endforeach()
  string(TOUPPER "${CMAKE_BUILD_TYPE}" _feature_config)
  get_directory_property(_feature_directory_flags DEFINITIONS)
  set(_feature_target_flags "${CMAKE_C_FLAGS} ${CMAKE_CXX_FLAGS} ${CMAKE_C_FLAGS_${_feature_config}} ${CMAKE_CXX_FLAGS_${_feature_config}} ${_feature_directory_flags}")
  if(NOT CMAKE_CROSSCOMPILING)
    if(NOT _feature_target_flags MATCHES "(^|[ \t])-m[^ \t]+")
      check_c_compiler_flag("-march=native" C_SUPPORTS_MARCH_NATIVE)
      check_cxx_compiler_flag("-march=native" CXX_SUPPORTS_MARCH_NATIVE)
      if(C_SUPPORTS_MARCH_NATIVE AND CXX_SUPPORTS_MARCH_NATIVE)
        set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} -march=native")
        set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -march=native")
      endif()
    endif()
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++11")
  endif()

  include(CheckCSourceCompiles)
  include(CheckCXXSourceCompiles)
  set(_feature_saved_required_flags "${CMAKE_REQUIRED_FLAGS}")
  set(CMAKE_REQUIRED_FLAGS "${CMAKE_REQUIRED_FLAGS} ${_feature_directory_flags}")
  function(probe_target_feature name expression)
    set(_source "#if !(${expression})\n#error target feature unavailable\n#endif\nint main(void) { return 0; }\n")
    unset(_feature_c CACHE)
    unset(_feature_cxx CACHE)
    check_c_source_compiles("${_source}" _feature_c)
    check_cxx_source_compiles("${_source}" _feature_cxx)
    if(_feature_c AND _feature_cxx)
      set(${name}_TRUE TRUE PARENT_SCOPE)
    else()
      set(${name}_TRUE FALSE PARENT_SCOPE)
    endif()
  endfunction()
  if(PROCESSOR_FAMILY STREQUAL "Intel")
    probe_target_feature(SSE2 "defined(__SSE2__)")
    probe_target_feature(SSE42 "defined(__SSE4_2__)")
    probe_target_feature(AES "defined(__AES__)")
    probe_target_feature(CLMUL "defined(__PCLMUL__)")
    probe_target_feature(SHA "defined(__SHA__)")
    probe_target_feature(AVX "defined(__AVX__)")
    probe_target_feature(AVX2 "defined(__AVX2__)")
    probe_target_feature(AVX512F "defined(__AVX512F__)")
    probe_target_feature(AVX512VL "defined(__AVX512VL__)")
    probe_target_feature(AVX512IFMA "defined(__AVX512IFMA__)")
  elseif(SYSTEM_PROCESSOR_IS_AARCH64)
    probe_target_feature(SSE2 "defined(__ARM_NEON) || defined(__ARM_NEON__)")
    probe_target_feature(SSE42 "(defined(__ARM_NEON) || defined(__ARM_NEON__)) && defined(__ARM_FEATURE_CRC32)")
    probe_target_feature(AES "defined(__ARM_FEATURE_AES)")
  endif()
  set(CMAKE_REQUIRED_FLAGS "${_feature_saved_required_flags}")
endif()

if(PROCESSOR_FAMILY STREQUAL "Arm" AND (SSE2_TRUE OR MSVC))
  add_definitions(-DHAVE_NEON)
endif()
if(PROCESSOR_FAMILY STREQUAL "Intel" AND CMAKE_SIZEOF_VOID_P EQUAL 8 AND NOT MSVC)
  if(CMAKE_SYSTEM_NAME MATCHES "Linux|FreeBSD")
    set(FALKHASH_OBJ falkhash-elf64.o)
  elseif(CMAKE_SYSTEM_NAME MATCHES "Darwin")
    set(FALKHASH_OBJ falkhash-macho64.o)
  endif()
endif()

# MSVC has no GCC-compatible feature macros; retain its platform-specific probes.
if(MSVC AND NOT CMAKE_CROSSCOMPILING)
  if(CMAKE_SYSTEM_NAME MATCHES "Windows")
    set(_vendor_id)
    set(_cpu_family)
    set(_cpu_model)
    get_filename_component(
      _vendor_id
      "[HKEY_LOCAL_MACHINE\\Hardware\\Description\\System\\CentralProcessor\\0;VendorIdentifier]"
      NAME
      CACHE)
    get_filename_component(
      _cpu_id
      "[HKEY_LOCAL_MACHINE\\Hardware\\Description\\System\\CentralProcessor\\0;Identifier]"
      NAME
      CACHE)
    mark_as_advanced(_vendor_id _cpu_id)
    string(REGEX REPLACE ".* Family ([0-9]+) .*" "\\1" _cpu_family "${_cpu_id}")
    string(REGEX REPLACE ".* Model ([0-9]+) .*" "\\1" _cpu_model "${_cpu_id}")
    if(_vendor_id STREQUAL "GenuineIntel")
      if(_cpu_family EQUAL 6)
        set(SSE2_TRUE TRUE)
        set(SSE42_TRUE TRUE)
        set(AES_TRUE TRUE)
        set(CLMUL_TRUE TRUE) # since westmore
        if(_cpu_model GREATER_EQUAL 92) # Goldmont, Goldmont Plus, Tremont
          set(SHA_TRUE TRUE)
        endif()
      elseif(_cpu_family EQUAL 15) # NetBurst
        set(SSE2_TRUE TRUE)
        set(SSE42_TRUE TRUE)
      endif()
    elseif(_vendor_id STREQUAL "AuthenticAMD")
      if(_cpu_family GREATER 14)
        set(SSE2_TRUE TRUE)
        set(SSE42_TRUE TRUE)
        set(AES_TRUE TRUE)
        set(CLMUL_TRUE TRUE)
        if(_cpu_family GREATER_EQUAL 23) # zen (ryzen,epyc,...) -march=znver1
          set(AVX2_TRUE TRUE)
          set(SHA_TRUE TRUE)
        endif()
      endif()
    endif()
  endif()
  if(MSVC)
    # MSVC has no -march=native: probe the host by compiling+running an AVX-512(F)
    # / AVX-512 IFMA intrinsic (with /arch:AVX512).  52hash needs IFMA; AVX512F
    # drives the /arch:AVX512 flag for Hashes.cpp (see below).
    include(CheckCXXSourceRuns)
    set(CMAKE_REQUIRED_FLAGS "/arch:AVX512")
    check_cxx_source_runs("
      #include <immintrin.h>
      int main() {
        __m512i a = _mm512_set1_epi64(1);
        __m512i b = _mm512_add_epi64(a, a);
        return (int)_mm_cvtsi128_si64(_mm512_castsi512_si128(b));
      }" AVX512F_TRUE)
    check_cxx_source_runs("
      #include <immintrin.h>
      int main() {
        __m512i a = _mm512_set1_epi64(1);
        __m512i b = _mm512_madd52lo_epu64(a, a, a);
        return (int)_mm_cvtsi128_si64(_mm512_castsi512_si128(b));
      }" AVX512IFMA_TRUE)
    set(CMAKE_REQUIRED_FLAGS "")
  endif()
endif()

if(PROCESSOR_FAMILY STREQUAL "Intel")
 if(CMAKE_COMPILER_IS_GNUCC)
  if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(CMAKE_ASM_FLAGS "${CFLAGS} -m64")
  elseif(CMAKE_SIZEOF_VOID_P EQUAL 4)
    set(CMAKE_ASM_FLAGS "${CFLAGS} -m32")
  endif()
 elseif((CMAKE_C_COMPILER_ID STREQUAL AppleClang) OR (CMAKE_C_COMPILER_ID
                                                     STREQUAL Clang))
  if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(CMAKE_ASM_FLAGS "${CFLAGS} -arch x86_64")
  elseif(CMAKE_SIZEOF_VOID_P EQUAL 4)
    set(CMAKE_ASM_FLAGS "${CFLAGS} -arch i386")
  endif()
 endif()
endif()

# AddressSanitize
set(CMAKE_C_FLAGS_ASAN
    "-fsanitize=address -fno-optimize-sibling-calls -fsanitize-address-use-after-scope -fno-omit-frame-pointer -g -O1 -DHAVE_ASAN"
    CACHE STRING "Flags used by the C compiler during AddressSanitizer builds."
          FORCE)
set(CMAKE_CXX_FLAGS_ASAN
    "-fsanitize=address -fno-optimize-sibling-calls -fsanitize-address-use-after-scope -fno-omit-frame-pointer -g -O1 -DHAVE_ASAN"
    CACHE STRING
          "Flags used by the C++ compiler during AddressSanitizer builds."
          FORCE)

if(CMAKE_COMPILER_IS_GNUCC
   OR (CMAKE_C_COMPILER_ID STREQUAL AppleClang)
   OR (CMAKE_C_COMPILER_ID STREQUAL Clang)
   OR (CMAKE_C_COMPILER_ID STREQUAL Intel))
  if(CLMUL_TRUE)
    set(CRC_PCLMUL_SRC crc32-pclmul_asm.S)
  endif()
  set(CMAKE_POSITION_INDEPENDENT_CODE TRUE)
  set(CMAKE_C_FLAGS_DEBUG "${CMAKE_C_FLAGS_DEBUG} -fno-omit-frame-pointer -fsanitize=address,undefined -DHAVE_ASAN -DHAVE_UBSAN")
  set(CMAKE_CXX_FLAGS_DEBUG
      "${CMAKE_CXX_FLAGS_DEBUG} -DDEBUG -fno-omit-frame-pointer -fsanitize=address,undefined -DHAVE_ASAN -DHAVE_UBSAN"
  )
  set(CMAKE_LINKER_FLAGS_DEBUG
      "${CMAKE_LINKER_FLAGS_DEBUG} -fno-omit-frame-pointer -fsanitize=address,undefined"
  )
  if(CMAKE_C_COMPILER_ID STREQUAL GNU)
    # gcc assumes 64-byte aligned locals with AVX-512 (e.g. -march=znver4), but
    # the ASan use-after-return fake stack frames are not: aligned zmm stores
    # into them fault (seen in blake3 on the AMD github runners).
    set(CMAKE_C_FLAGS_DEBUG "${CMAKE_C_FLAGS_DEBUG} --param asan-use-after-return=0")
    set(CMAKE_CXX_FLAGS_DEBUG "${CMAKE_CXX_FLAGS_DEBUG} --param asan-use-after-return=0")
  endif()
  # IF (SSE2_TRUE) set(CMAKE_C_FLAGS   "${CMAKE_C_FLAGS} -msse2")
  # set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -msse2") ENDIF (SSE2_TRUE) IF
  # (SSE42_TRUE) set(CMAKE_C_FLAGS   "${CMAKE_C_FLAGS} -msse4")
  # set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -msse4") ENDIF (SSE42_TRUE) IF
  # (AES_TRUE) set(CMAKE_C_FLAGS   "${CMAKE_C_FLAGS} -maes") set(CMAKE_CXX_FLAGS
  # "${CMAKE_CXX_FLAGS} -maes") ENDIF (AES_TRUE) IF (SHA_TRUE) set(CMAKE_C_FLAGS
  # "${CMAKE_C_FLAGS} -msha") set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -msha")
  # ENDIF (SHA_TRUE)
  if(NOT CMAKE_CROSSCOMPILING)
    include(CheckCXXCompilerFlag)
    set(SMHASHER_NATIVE_FLAG "")
    check_cxx_compiler_flag("-march=native" SMHASHER_HAS_MARCH_NATIVE)
    if(SMHASHER_HAS_MARCH_NATIVE)
      set(SMHASHER_NATIVE_FLAG "-march=native")
    else()
      # POWER/ppc64 (and some others) use -mcpu=native, not -march=native
      check_cxx_compiler_flag("-mcpu=native" SMHASHER_HAS_MCPU_NATIVE)
      if(SMHASHER_HAS_MCPU_NATIVE)
        set(SMHASHER_NATIVE_FLAG "-mcpu=native")
      endif()
    endif()
    set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} ${SMHASHER_NATIVE_FLAG}")
    set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -std=c++11 ${SMHASHER_NATIVE_FLAG}")
  endif()
  set_source_files_properties(blake3/blake3.c
                              PROPERTIES COMPILE_FLAGS "-std=c99")
elseif(MSVC)
  # using Visual Studio C++, already the default with VS17
  set(CMAKE_C_FLAGS "${CMAKE_C_FLAGS} /arch:SSE2")
  set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} /arch:SSE2")
else()
  message(WARNING "Unknown ${CMAKE_CXX_COMPILER_ID} compiler")
  # TODO: BSD and ARM8 crc detection TODO: 32bit filter
endif()

# Re-evaluate cached feature results when the compiler or target flags change.
foreach(_feature SSE2 SSE42 AES CLMUL SHA AVX2 AVX512F AVX512VL AVX512IFMA)
  unset(${_feature}_FOUND CACHE)
endforeach()
if(SSE2_TRUE)
  set(SSE2_FOUND
      true
      CACHE BOOL "SSE2 available")
else(SSE2_TRUE)
  set(SSE2_FOUND
      false
      CACHE BOOL "SSE2 not available")
  message(WARNING "SSE2 not available")
endif(SSE2_TRUE)
if(SSE42_TRUE)
  set(SSE42_FOUND
      true
      CACHE BOOL "SSE4.2 available")
else(SSE42_TRUE)
  set(SSE42_FOUND
      false
      CACHE BOOL "SSE4.2 not available")
  message(WARNING "SSE4.2 not available")
endif(SSE42_TRUE)
if(AES_TRUE)
  set(AES_FOUND
      true
      CACHE BOOL "AES-NI available")
  message(STATUS "AES-NI available")
else(AES_TRUE)
  set(AES_FOUND
      false
      CACHE BOOL "AES-NI not available")
  message(STATUS "AES-NI not available")
endif(AES_TRUE)
if(CLMUL_TRUE)
  set(CLMUL_FOUND
      true
      CACHE BOOL "CLMUL available")
  message(STATUS "CLMUL available")
else()
  set(CLMUL_FOUND
      false
      CACHE BOOL "CLMUL not available")
  message(STATUS "CLMUL not available")
endif()
if(SHA_TRUE)
  set(SHA_FOUND
      true
      CACHE BOOL "SHA-NI available")
  message(STATUS "SHA-NI available")
else(SHA_TRUE)
  set(SHA_FOUND
      false
      CACHE BOOL "SHA-NI not available")
  message(STATUS "SHA-NI not available")
endif(SHA_TRUE)
if(AVX2_TRUE)
  set(AVX2_FOUND
      true
      CACHE BOOL "AVX2 available")
  message(STATUS "AVX2 available")
else(AVX2_TRUE)
  set(AVX2_FOUND
      false
      CACHE BOOL "AVX2 not available")
  message(STATUS "AVX2 not available")
endif(AVX2_TRUE)
if(AVX512F_TRUE)
  set(AVX512F_FOUND
      true
      CACHE BOOL "AVX512F available")
  message(STATUS "AVX512F available")
else(AVX512F_TRUE)
  set(AVX512F_FOUND
      false
      CACHE BOOL "AVX512F not available")
  message(STATUS "AVX512F not available")
endif(AVX512F_TRUE)
if(AVX512VL_TRUE)
  set(AVX512VL_FOUND
      true
      CACHE BOOL "AVX512VL available")
  message(STATUS "AVX512VL available")
else(AVX512VL_TRUE)
  set(AVX512VL_FOUND
      false
      CACHE BOOL "AVX512VL not available")
  message(STATUS "AVX512VL not available")
endif(AVX512VL_TRUE)

if(AVX512IFMA_TRUE)
  set(AVX512IFMA_FOUND
      true
      CACHE BOOL "AVX512IFMA available")
else(AVX512IFMA_TRUE)
  set(AVX512IFMA_FOUND
      false
      CACHE BOOL "AVX512IFMA not available")
endif(AVX512IFMA_TRUE)


if(SSE2_FOUND)
  add_definitions(-DHAVE_SSE2)
endif()
if(SSE42_FOUND)
  add_definitions(-DHAVE_SSE42)
endif()
if(AES_FOUND)
  add_definitions(-DHAVE_AESNI)
endif()
if(SHA_FOUND)
  add_definitions(-DHAVE_SHANI)
endif()
if(CLMUL_FOUND)
  add_definitions(-DHAVE_CLMUL)
endif(CLMUL_FOUND)
if(HAVE___UINT128_T)
  add_definitions(-DHAVE_INT128)
endif()
if(HAVE_INT64_T)
  add_definitions(-DHAVE_INT64)
elseif(HAVE__INT64)
  add_definitions(-DHAVE_INT64)
endif()
if(CMAKE_SIZEOF_VOID_P EQUAL 4)
  add_definitions(-DHAVE_BIT32)
endif()

# probe for HAVE_ALIGNED_ACCESS_REQUIRED
if(NOT CMAKE_CROSSCOMPILING)
  include(CMakePushCheckState)
  include(CheckCXXSourceRuns)
  set(OLD_CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS}")
  cmake_push_check_state()
  if(CMAKE_COMPILER_IS_GNUCC
      OR (CMAKE_C_COMPILER_ID STREQUAL AppleClang)
      OR (CMAKE_C_COMPILER_ID STREQUAL Clang))
    if(CMAKE_BUILD_TYPE STREQUAL "Debug")
      set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS_DEBUG} -fno-sanitize-recover=undefined")
    else()
      set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -fno-sanitize-recover=undefined")
    endif()
  endif()
  check_cxx_source_runs(
    "
#include <cstdint>
#include <arpa/inet.h>
uint32_t load(char* p, size_t offset)
{
  return *reinterpret_cast<uint32_t*>(p + offset);
}
bool good(uint32_t lhs, uint32_t small_endian)
{
  uint32_t rhs;
  if (ntohl(0xdeadbeaf) == 0xdeadbeaf) {
    return lhs == ntohl(small_endian);
  } else {
    return lhs == small_endian;
  }
}
int main(int argc, char **argv)
{
  char a1[] = \"ABCDEFG\";
  uint32_t a2[] = {0x44434241,
                   0x45444342,
                   0x46454443,
                   0x47464544};
  for (size_t i = 0; i < 4; i++) {
    if (!good(load(a1, i), a2[i])) {
      return 1;
    }
  }
  return 0;
}"
    ALLOW_ALIGNED_ACCESS)
  cmake_pop_check_state()
  set(CMAKE_CXX_FLAGS "${OLD_CMAKE_CXX_FLAGS}")
  if(NOT ALLOW_ALIGNED_ACCESS)
    add_definitions(-DHAVE_ALIGNED_ACCESS_REQUIRED)
    message(STATUS "Set HAVE_ALIGNED_ACCESS_REQUIRED (ubsan or strict hardware, like arm, sparc)")
  else()
    message(STATUS "HAVE_ALIGNED_ACCESS_REQUIRED not required")
  endif()
else()
  add_definitions(-DHAVE_ALIGNED_ACCESS_REQUIRED)
  message(STATUS "Assuming aligned access is required, as on arm with -maligned-access or sparc")
endif(NOT CMAKE_CROSSCOMPILING)

if(AES_FOUND AND SSE42_FOUND AND FALKHASH_OBJ)
  set(SSE4_OBJ ${FALKHASH_OBJ})
  add_definitions(-DHAVE_FALKHASH)
endif()

find_package( Threads )
#set(CMAKE_THREAD_LIBS_INIT "-lpthread")

include(ProcessorCount)
ProcessorCount(NCPU)
if(NOT NCPU EQUAL 0)
  set(CTEST_BUILD_FLAGS -j${NCPU})
  set(ctest_test_args ${ctest_test_args} PARALLEL_LEVEL ${NCPU})
  add_definitions(-DNCPU=${NCPU})
endif()

function(add_source_file_definitions file definitions)
  get_source_file_property(defs ${file} COMPILE_DEFINITIONS)
  if("${defs}" STREQUAL "NOTFOUND")
    set(defs "")
  endif()
  set(defs "${defs};${definitions}")
  set_source_files_properties(${file} PROPERTIES COMPILE_DEFINITIONS "${defs}")
endfunction()

if(SSE2_FOUND)
  set(SSE2_SRC hasshe2.c)
endif()
if(SSE42_FOUND)
  # MSVC CL 14.16.27023 32bit crashes, 14.28.29910 works fine.
  if (MSVC AND (CMAKE_SIZEOF_VOID_P EQUAL 4) AND (MSVC_VERSION LESS 1928))
    add_definitions(-DHAVE_BROKEN_MSVC_CRC32C_HW)
  else()
    set(SSE4_SRC "crc32_hw.c")
  endif()
  # 64bit only:
  if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    # enable_language(ASM-NASM) set(CMAKE_ASM_FLAGS "-f elf64") # or
    # macho64/win64
    set(X86_64ONLY_SRC farmhash-c.c farmhash-c-test.cc clhash.c)
    if(NOT MSVC)
      list(APPEND X86_64ONLY_SRC metrohash/metrohash64crc.cpp
           metrohash/metrohash128crc.cpp)
    endif()
    if(NOT SYSTEM_PROCESSOR_IS_AARCH64 AND NOT MSVC)
      list(APPEND X86_64ONLY_SRC crc32_hw1.c)
    endif()
  else()
    message(STATUS "32bit only: CMAKE_SIZEOF_VOID_P=${CMAKE_SIZEOF_VOID_P}")
    add_definitions(-DHAVE_PTRSIZE_4)
  endif()
  if(SYSTEM_PROCESSOR_IS_AARCH64)
    set(SIPHASH_SRC siphash.c)
  else()
    set(SIPHASH_SRC siphash_ssse3.c)
  endif()
elseif(SSE2_FOUND AND NOT PROCESSOR_FAMILY STREQUAL "Arm")
  set(SIPHASH_SRC siphash_sse2.c)
else()
  set(SIPHASH_SRC siphash.c)
endif(SSE42_FOUND)

if(AES_FOUND AND (PROCESSOR_FAMILY STREQUAL "Intel"))
  set(T1HA_SRC
      t1ha/t1ha0.c t1ha/t1ha1.c t1ha/t1ha2.c t1ha/t1ha0_ia32aes_noavx.c)
  if(AVX_TRUE OR MSVC)
    list(APPEND T1HA_SRC t1ha/t1ha0_ia32aes_avx.c)
  endif()
  if(AVX2_TRUE OR MSVC)
    list(APPEND T1HA_SRC t1ha/t1ha0_ia32aes_avx2.c)
  endif()
  if(NOT AVX2_TRUE AND NOT MSVC)
    add_definitions(-DT1HA0_RUNTIME_SELECT=0)
  endif()
  if(MSVC)
    # ignoring unknown option '/arch:ia32'
    # set_source_files_properties(t1ha/t1ha0_ia32aes_noavx.c PROPERTIES
    # COMPILE_FLAGS "/arch:ia32")
    set_source_files_properties(t1ha/t1ha0_ia32aes_avx.c
                                PROPERTIES COMPILE_FLAGS "/arch:avx")
    set_source_files_properties(t1ha/t1ha0_ia32aes_avx2.c
      PROPERTIES COMPILE_FLAGS "/arch:avx2")
    set_source_files_properties(gxhash.c
      PROPERTIES COMPILE_FLAGS "/arch:avx2")
  else()
    set_source_files_properties(
      t1ha/t1ha0_ia32aes_noavx.c PROPERTIES COMPILE_FLAGS
                                            "-mno-avx2 -mno-avx -maes")
    set_source_files_properties(
      t1ha/t1ha0_ia32aes_avx.c PROPERTIES COMPILE_FLAGS "-mno-avx2 -mavx -maes")
    set_source_files_properties(t1ha/t1ha0_ia32aes_avx2.c
                                PROPERTIES COMPILE_FLAGS "-mavx -mavx2 -maes")
    set_source_files_properties(gxhash.c
                                PROPERTIES COMPILE_FLAGS "-mavx -mavx2 -maes")
  endif()
else()
  set(T1HA_SRC t1ha/t1ha0.c t1ha/t1ha1.c t1ha/t1ha2.c)
  add_definitions(-DT1HA0_AESNI_AVAILABLE=0)
endif(AES_FOUND AND (PROCESSOR_FAMILY STREQUAL "Intel"))

if(AES_FOUND AND (NOT PROCESSOR_FAMILY STREQUAL "Intel" OR AVX2_FOUND OR MSVC))
  set(GX_SRC gxhash.c)
  add_definitions(-DHAVE_GXHASH)
endif()
# lanehash: SSE2 / AVX2 / AVX-512 via -march=native, scalar otherwise;
# lanehash_aes: AES-NI/VAES via -march=native, T-table software AES otherwise
# TODO i686
if((CMAKE_SIZEOF_VOID_P GREATER 4) OR (CMAKE_SYSTEM_PROCESSOR STREQUAL "arm"))
  set(LANEHASH_SRC lanehash.c lanehash_aes.c)
endif()

if(SHA_FOUND)
  # todo: arm, power
  set(SHA_SRC SHA-Intrinsics/sha1-x86.c SHA-Intrinsics/sha256-x86.c)
endif(SHA_FOUND)

if(SSE42_FOUND AND (PROCESSOR_FAMILY STREQUAL "Intel") AND (CMAKE_SIZEOF_VOID_P EQUAL 8))
  set(SSE4_OBJ ${SSE4_OBJ} pearson_hash/pearson.c)
endif()

if(NOT MSVC)
  set(NOTMSVC_SRC seahash.c)
  set_source_files_properties(HashMapTest.cpp PROPERTIES COMPILE_FLAGS "-std=c++11")
  set_source_files_properties(SpeedTest.cpp PROPERTIES COMPILE_FLAGS "-std=c++11 -I${CMAKE_SOURCE_DIR}")
  set_source_files_properties(main.cpp PROPERTIES COMPILE_FLAGS "-std=c++0x")
  set_source_files_properties(bittest.cpp PROPERTIES COMPILE_FLAGS "-std=c++0x")
  set_source_files_properties(Hashes.cpp PROPERTIES COMPILE_FLAGS "-std=c++1y -I${CMAKE_SOURCE_DIR} -flax-vector-conversions -Wno-psabi")
  #
  add_source_file_definitions("DifferentialTest.cpp" "__STDC_FORMAT_MACROS")
  add_source_file_definitions("KeysetTest.cpp" "__STDC_FORMAT_MACROS")
  add_source_file_definitions("main.cpp" "__STDC_FORMAT_MACROS")
  #
  set_source_files_properties(asconhashv12/hash.c PROPERTIES COMPILE_FLAGS "-std=c99")
  # https://github.com/dgryski/trifles/tree/master/tsip
  set(TSIP_SRC tsip.c)
else(NOT MSVC)
  set_source_files_properties(SpeedTest.cpp PROPERTIES COMPILE_FLAGS "-I${CMAKE_SOURCE_DIR}")
  # nmhash32 wants "/std:c++latest"
  set_source_files_properties(Hashes.cpp PROPERTIES COMPILE_FLAGS "/std:c++latest -I${CMAKE_SOURCE_DIR}")
endif(NOT MSVC)

find_library(HIGHWAY highwayhash)
if(HIGHWAY
   AND (NOT(CMAKE_CROSSCOMPILING)))
  if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(HIGHWAY_SRC HighwayHash.cpp)
    set(HIGHWAY_LIB highwayhash)
    add_definitions(-DHAVE_HIGHWAYHASH)
  endif()
endif()

# rust staticlib: https://github.com/tkaitchuck/aHash/ smhasher/ahash-cbindings/install.sh
find_library(AHASH_C ahash_c
             HINTS /usr/local/lib)
if(AHASH_C
   AND (NOT(CMAKE_CROSSCOMPILING)))
  if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(AHASH_C_LIB ahash_c)
    add_definitions(-DHAVE_AHASH_C)
  endif()
endif()

if(SSE42_FOUND AND (CMAKE_SIZEOF_VOID_P EQUAL 8))
  find_library(BLAKE3 blake3)
  # if (BLAKE3)
  #   set(BLAKE3_LIB ${BLAKE3})
  #   add_definitions(-DHAVE_BLAKE3)
  # endif()
endif()

# --- Tachyon ---
# Runtime CPUID dispatch: AVX-512+VAES -> AES-NI -> portable
set(TACHYON_SRC
    tachyon/tachyon_dispatcher.c
    tachyon/tachyon_portable.c
)
unset(TACHYON_ACCEL_SUPPORTED CACHE)
unset(TACHYON_ACCEL_SUPPORTED)
if(PROCESSOR_FAMILY STREQUAL "Intel" AND NOT MSVC)
  check_c_compiler_flag("-mavx512f -mavx512bw -mvaes -mvpclmulqdq -maes -msse4.1 -mpclmul" TACHYON_ACCEL_SUPPORTED)
endif()
if(TACHYON_ACCEL_SUPPORTED)
  list(APPEND TACHYON_SRC
      tachyon/tachyon_aesni.c
      tachyon/tachyon_avx512.c
  )
  set_source_files_properties(tachyon/tachyon_avx512.c
      PROPERTIES COMPILE_FLAGS "-mavx512f -mavx512bw -mvaes -mvpclmulqdq -maes -msse4.1 -mpclmul")
  set_source_files_properties(tachyon/tachyon_aesni.c
      PROPERTIES COMPILE_FLAGS "-maes -msse4.1 -mpclmul")
else()
  set_source_files_properties(tachyon/tachyon_dispatcher.c PROPERTIES COMPILE_DEFINITIONS FORCE_PORTABLE)
endif()


set(BLAKE3_SRC blake3/blake3.c blake3/blake3_dispatch.c
               blake3/blake3_portable.c)
if(SSE42_FOUND)
  if(SYSTEM_PROCESSOR_IS_AARCH64)
    set(BLAKE3_SRC ${BLAKE3_SRC} blake3/blake3_neon.c)
  else()
    set(BLAKE3_SRC ${BLAKE3_SRC} blake3/blake3_sse41.c)
    set_source_files_properties(blake3/blake3_sse41.c
      PROPERTIES COMPILE_FLAGS "-DBLAKE3_USE_SSE41")
    add_source_file_definitions(blake3/blake3_dispatch.c BLAKE3_USE_SSE41)
  endif()
endif()
if(AVX2_FOUND)
  add_definitions(-DHAVE_AVX2)
  set(BLAKE3_SRC ${BLAKE3_SRC} blake3/blake3_avx2.c)
  set_source_files_properties(
    blake3/blake3_avx2.c PROPERTIES COMPILE_FLAGS
                                    "-DBLAKE3_USE_SSE41 -DBLAKE3_USE_AVX2 -mavx2")
endif()
if(AVX512F_FOUND AND AVX512VL_FOUND)
  add_definitions(-DHAVE_AVX512)
  set(BLAKE3_SRC ${BLAKE3_SRC} blake3/blake3_avx512.c)
  set_source_files_properties(
    blake3/blake3_avx512.c
    PROPERTIES COMPILE_FLAGS
               "-DBLAKE3_USE_SSE41 -DBLAKE3_USE_AVX2 -DBLAKE3_USE_AVX512 -mavx512f -mavx512vl")
endif()
# MSVC: /arch:AVX512 is added to Hashes.cpp (which includes 52hash.h) when the
# host supports AVX-512F, and the IFMA define enables 52hash's SIMD path when
# AVX-512 IFMA is available.  Scoped to Hashes.cpp, not the whole binary.
if(MSVC AND AVX512F_FOUND)
  get_source_file_property(_f52_flags Hashes.cpp COMPILE_FLAGS)
  set_source_files_properties(Hashes.cpp PROPERTIES COMPILE_FLAGS
    "${_f52_flags} /arch:AVX512")
endif()
if(MSVC AND AVX512IFMA_FOUND)
  get_source_file_property(_f52_flags Hashes.cpp COMPILE_FLAGS)
  set_source_files_properties(Hashes.cpp PROPERTIES COMPILE_FLAGS
    "${_f52_flags} /DF52_FORCE_AVX512IFMA")
endif()

if(SSE42_FOUND
   AND (CMAKE_SIZEOF_VOID_P EQUAL 8)
   AND (NOT MSVC))
  set(UMASH_SRC umash.c umash.hpp)
  add_definitions(-DHAVE_UMASH)
endif()

set(ASCON_SRC asconhashv12/hash.c)
set_source_files_properties(
    ${ASCON_SRC}
    PROPERTIES COMPILE_FLAGS "-Iasconhashv12 -DASCON_INLINE_MODE")

if(PROCESSOR_FAMILY STREQUAL "Intel" AND NOT (CMAKE_BUILD_TYPE STREQUAL "Debug"))
  # PMP breaks Debug build
  if(NOT (CMAKE_BUILD_TYPE STREQUAL "Asan"))
    set(PMPML_SRC PMP_Multilinear.cpp PMP_Multilinear_64.cpp
                  PMP_Multilinear_test.cpp)
  endif()
endif()
if(CMAKE_CROSSCOMPILING)
  unset(PMPML_SRC)
  set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -DCROSSCOMPILING")
endif()
# PMP_Multilinear uses x86-only intrinsics and inline asm; build it on x86 only
if(NOT (CMAKE_SYSTEM_PROCESSOR MATCHES "x86_64|amd64|AMD64|i[3-6]86|x86|arm"))
  unset(PMPML_SRC)
endif()
if(SYSTEM_PROCESSOR_IS_AARCH64)
  #HAVE_SSE42
  unset(PMPML_SRC)
endif()

if(CMAKE_SIZEOF_VOID_P EQUAL 8)
  if(NOT WIN32)
    add_definitions(-DHAVE_KHASHV)
    set(KHASHV_SRC k-hashv/khashv.h)
  endif()
else()
  # ChainHash's 32bit supports no hw-intrinsics (SSE/AVX/NEON/...)
  add_definitions(-DCHAINHASH_PORTABLE -DCHAINHASH128_PORTABLE)
endif()

# IF(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/BeagleHashes_test.c") set(BEAGLE_SRC
# BeagleHashes_test.c) set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS}
# -DHAVE_BEAGLE_HASHES") ENDIF() IF(EXISTS
# "${CMAKE_CURRENT_SOURCE_DIR}/funny_hash.h") set(CMAKE_CXX_FLAGS
# "${CMAKE_CXX_FLAGS} -DHAVE_FUNNY_HASH") ENDIF() IF(EXISTS
# "${CMAKE_CURRENT_SOURCE_DIR}/fanom_hash.h") set(CMAKE_CXX_FLAGS
# "${CMAKE_CXX_FLAGS} -DHAVE_FANOM_HASH") ENDIF()

if((CMAKE_MAJOR_VERSION EQUAL 3 AND CMAKE_MINOR_VERSION GREATER_EQUAL 9)
   AND (CMAKE_BUILD_TYPE STREQUAL "Release"))
  cmake_policy(SET CMP0069 NEW)
  include(CheckIPOSupported)
  check_ipo_supported(RESULT ipo_supported OUTPUT error)
endif()

# main.cpp registers PMP_Multilinear only when its sources were compiled
if(PMPML_SRC)
  add_definitions(-DHAVE_PMPML)
endif()

add_library(
  SMHasherSupport STATIC
  AvalancheTest.cpp
  Bitslice.cpp
  Bitvec.cpp
  chaskey.c
  CityTest.cpp
  City.cpp
  crc.cpp
  DifferentialTest.cpp
  HashMapTest.cpp
  Hashes.cpp
  ChainHash.cpp
  ${HIGHWAY_SRC}
  ${SSE2_SRC}
  ${SSE4_SRC}
  KeysetTest.cpp
  lookup3.cpp
  md5.cpp
  MurmurHash1.cpp
  MurmurHash2.cpp
  MurmurHash3.cpp
  Platform.cpp
  Random.cpp
  sha1.cpp
  ${SIPHASH_SRC}
  SpeedTest.cpp
  Spooky.cpp
  SpookyTest.cpp
  SpookyV2.cpp
  SpookyTestV2.cpp
  Stats.cpp
  SuperFastHash.cpp
  Types.cpp
  PMurHash.c
  tifuhash.cpp
  floppsyhash.cpp
  fasthash.cpp
  beamsplitter.cpp
  discohash_512.cpp
  xxhash.c
  metrohash/metrohash64.cpp
  metrohash/metrohash128.cpp
  cmetrohash64.c
  opt_cmetrohash64_1.c
  farmhash.cc
  FarmTest.cc
  ${SSE4_OBJ}
  # ${FHTW_OBJ}
  ${T1HA_SRC}
  ${SHA_SRC}
  ${GX_SRC}
  ${LANEHASH_SRC}
  mum.cc
  mum_v3.cc
  jody_hash32.c
  jody_hash64.c
  ${TSIP_SRC}
  # ${BEAGLE_SRC}
  ${NOTMSVC_SRC}
  ${X86_64ONLY_SRC}
  ${CRC_PCLMUL_SRC}
  blake2b.c
  blake2s.c
  rmd128.c
  rmd160.c
  rmd256.c
  sha2/sha224.c
  sha2/sha256.c
  sha2/sha512_224.c
  sha2/sha512_256.c
  sha3.c
  ${PMPML_SRC}
  vmac.cpp
  rijndael-alg-fst.c
  ${BLAKE3_SRC}
  ${TACHYON_SRC}
  pengyhash.c
  pearson_hash/pearsonb.c
  edonr.c
  # wyhash_condom.c
  ${ASCON_SRC}
  ${UMASH_SRC}
  ${KHASHV_SRC}
  xmsx.c
  crc64.c
  crcspeed.c
  crccombine.c
  rainbow_test.cpp
  rainstorm_test.cpp
  )

add_executable(SMHasher main.cpp)

if(ipo_supported)
  message(STATUS "IPO / LTO enabled")
  set_property(TARGET SMHasherSupport PROPERTY INTERPROCEDURAL_OPTIMIZATION
                                               True)
  set_property(TARGET SMHasher PROPERTY INTERPROCEDURAL_OPTIMIZATION True)
  set(CMAKE_CXX_FLAGS "${CMAKE_CXX_FLAGS} -DLTO")
  # set_source_files_properties(main.cpp PROPERTIES COMPILE_FLAGS "-DLTO")
else()
  message(STATUS "IPO / LTO not supported: <${error}>")
endif()

target_link_libraries(SMHasher SMHasherSupport
                      ${HIGHWAY_LIB} ${BLAKE3_LIB} ${AHASH_C_LIB}
                      ${CMAKE_THREAD_LIBS_INIT})

add_executable(CollisionSolverProbe EXCLUDE_FROM_ALL collision_solver_probe.cpp)
target_link_libraries(CollisionSolverProbe SMHasherSupport
                      ${HIGHWAY_LIB} ${BLAKE3_LIB} ${AHASH_C_LIB}
                      ${CMAKE_THREAD_LIBS_INIT})

add_executable(CollisionProverVerify EXCLUDE_FROM_ALL collision_prover_verify.cpp)
target_link_libraries(CollisionProverVerify SMHasherSupport
                      ${HIGHWAY_LIB} ${BLAKE3_LIB} ${AHASH_C_LIB}
                      ${CMAKE_THREAD_LIBS_INIT})

SET(exectargets ${exectargets} SMHasher)
# add_executable( bittest bittest.cpp )
#
# target_link_libraries( bittest SMHasherSupport ${CMAKE_THREAD_LIBS_INIT} )

set(QEMU_TESTING FALSE)
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  file(TIMESTAMP "/proc/sys/fs/binfmt_misc/qemu-${CMAKE_SYSTEM_PROCESSOR}" QEMU_TIMESTAMP)
  if(QEMU_TIMESTAMP) # file exists
    file(READ "/proc/sys/fs/binfmt_misc/qemu-${CMAKE_SYSTEM_PROCESSOR}" QEMU_BINFMT)
    if(QEMU_BINFMT MATCHES "^enabled\n")
      set(QEMU_TESTING TRUE)
    endif()
  endif()
endif()

if(NOT (CMAKE_CROSSCOMPILING) OR QEMU_TESTING)
  enable_testing()
  add_executable(CollisionAttackTest collision_attack_test.cpp)
  add_test(CollisionAttackRegression CollisionAttackTest)
  add_executable(VHashPortabilityTest vhash_portability_test.cpp)
  target_link_libraries(VHashPortabilityTest SMHasherSupport ${CMAKE_THREAD_LIBS_INIT})
  add_test(VHashPortability VHashPortabilityTest)
  find_program(PYTHON3_EXECUTABLE NAMES python3 python)
  # the collision prover self test runs only on fast (Release) native linux x86_64
  if(PYTHON3_EXECUTABLE AND NOT CMAKE_CROSSCOMPILING
     AND CMAKE_SYSTEM_NAME STREQUAL "Linux"
     AND CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64"
     AND CMAKE_SIZEOF_VOID_P EQUAL 8
     AND CMAKE_BUILD_TYPE STREQUAL "Release")
    # builds the native oracle of collision_prover.py on demand, then runs the quick self test
    add_test(NAME CollisionProverBuild
             COMMAND ${CMAKE_COMMAND} --build ${CMAKE_BINARY_DIR} --target CollisionProverVerify)
    add_test(NAME CollisionProverSelfTest
             COMMAND ${PYTHON3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/collision_prover.py --selftest
             WORKING_DIRECTORY ${CMAKE_SOURCE_DIR})
    set_tests_properties(CollisionProverSelfTest PROPERTIES DEPENDS CollisionProverBuild
                         ENVIRONMENT "SMHASHER_PROVER_VERIFY=${CMAKE_BINARY_DIR}/CollisionProverVerify")
  endif()
  add_executable(PopcountTest popcount_test.cpp)
  target_link_libraries(PopcountTest SMHasherSupport ${CMAKE_THREAD_LIBS_INIT})
  add_test(Popcount PopcountTest)
  add_executable(TabulationPortabilityTest tabulation_portability_test.cpp)
  add_test(TabulationPortability TabulationPortabilityTest)
  add_executable(CryptoEndianTest crypto_endian_test.cpp)
  target_link_libraries(CryptoEndianTest SMHasherSupport ${CMAKE_THREAD_LIBS_INIT})
  add_test(CryptoEndian CryptoEndianTest)
  add_executable(FNV128PortabilityTest fnv128_portability_test.cpp)
  target_link_libraries(FNV128PortabilityTest SMHasherSupport ${CMAKE_THREAD_LIBS_INIT})
  add_test(FNV128Portability FNV128PortabilityTest)
  add_executable(SuperFastPortabilityTest superfast_portability_test.cpp SuperFastHash.cpp)
  add_test(SuperFastPortability SuperFastPortabilityTest)
  if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    add_executable(SuperFastUnsignedTest superfast_portability_test.cpp SuperFastHash.cpp)
    target_compile_options(SuperFastUnsignedTest PRIVATE -funsigned-char)
    add_test(SuperFastUnsigned SuperFastUnsignedTest)
  endif()
  if(NOT CMAKE_CROSSCOMPILING AND PROCESSOR_FAMILY STREQUAL "Intel" AND
     CMAKE_SIZEOF_VOID_P EQUAL 8 AND NOT MSVC)
    check_c_compiler_flag("-march=x86-64 -msse4.2 -maes -mpclmul -mno-avx" FEATURE_TEST_C_FLAGS_SUPPORTED)
    check_cxx_compiler_flag("-march=x86-64 -msse4.2 -maes -mpclmul -mno-avx" FEATURE_TEST_CXX_FLAGS_SUPPORTED)
    if(FEATURE_TEST_C_FLAGS_SUPPORTED AND FEATURE_TEST_CXX_FLAGS_SUPPORTED)
      add_test(NAME CompilerFeatureDetection
        COMMAND ${CMAKE_COMMAND}
          "-DSOURCE_DIR=${CMAKE_SOURCE_DIR}"
          "-DTEST_BINARY_DIR=${CMAKE_BINARY_DIR}/feature-probe-test"
          "-DTEST_C_COMPILER=${CMAKE_C_COMPILER}"
          "-DTEST_CXX_COMPILER=${CMAKE_CXX_COMPILER}"
          -P "${CMAKE_SOURCE_DIR}/compiler_feature_test.cmake")
    endif()
  endif()
  if(AES_FOUND AND UNIX AND PROCESSOR_FAMILY STREQUAL "Arm")
    add_executable(GxhashPartialTest gxhash_partial_test.c)
    target_link_libraries(GxhashPartialTest SMHasherSupport ${CMAKE_THREAD_LIBS_INIT})
    add_test(GxhashPartial GxhashPartialTest)
  endif()
  add_test(List SMHasher --list)
  add_test(VerifyAll SMHasher --test=VerifyAll --verbose)
  add_test(Sanity SMHasher --test=Sanity)
  add_test(Speed SMHasher --test=Speed)
  add_test(Cyclic SMHasher --test=Cyclic)
  add_test(Zeroes SMHasher --test=Zeroes)
  add_test(Seed SMHasher --test=Seed)
endif()

add_custom_target(
  TAGS
  COMMAND etags --language=c++ *.cpp *.cc *.h
  DEPENDS ${SRCS}
  WORKING_DIRECTORY ${CMAKE_SOURCE_DIR})

INSTALL(DIRECTORY ${PROJECT_SOURCE_DIR}/
  DESTINATION include
  FILES_MATCHING PATTERN "*.h")
INSTALL(TARGETS SMHasherSupport
        LIBRARY DESTINATION lib
        ARCHIVE DESTINATION lib)
INSTALL(TARGETS SMHasher RUNTIME DESTINATION bin)
