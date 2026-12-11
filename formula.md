# GCC-Lite formula

How `gcc-<version>.tar.7z` in this repo is made, so it can be redone for a new GCC release.

GCC-Lite is a cut-down GCC source tree for working on basilisk68k. It keeps:

- C and C++, including `-fanalyzer` and LTO.
- The sanitizers (`libsanitizer`), `libstdc++`, `libgcc`, `libatomic` and `libbacktrace`.
- Two CPU backends: `i386` (x86 and x86_64) and `m68k`. Linux is the only platform.

The tree is not patched. Files are only removed. The current archive is GCC 16.2.0: 183 MB unpacked (374 MB before trimming) and 24.2 MB as `.tar.7z`.

## 1. Get the source

Download `gcc-<version>.tar.xz` from https://gcc.gnu.org/ (or a mirror) and extract it. The 16.2.0 input was the user's own `gcc-16.2.0.tar.7z`, which already lacked `gcc/testsuite`, `libstdc++-v3/testsuite` and `gcc/ada`. The script below removes those too, so an upstream tarball gives the same result.

## 2. Trim

Run this from the top of the extracted tree (the directory that holds `configure`). It is safe to run on a tree that is already partly trimmed.

```sh
#!/bin/sh
# GCC-Lite trim script. Run from the top of the GCC source tree.
set -e
test -f gcc/BASE-VER || { echo "run from the top of the GCC tree" >&2; exit 1; }

# Delete every subdirectory of $1 except the names given after it.
prune() {
  dir=$1; shift
  for sub in "$dir"/*/; do
    name=$(basename "$sub")
    case " $* " in *" $name "*) ;; *) rm -rf "$sub" ;; esac
  done
}

# Top level: runtimes for other languages and libraries not needed for C/C++ and sanitizers.
rm -rf libada gnattools libga68 libgcobol libgm2 libobjc libphobos gotools \
       libgfortran libffi libgomp libitm libvtv libssp libquadmath libcc1 \
       libgrust maintainer-scripts MD5SUMS

# Test suites. The build needs stubs for these two (see "Build" below).
rm -rf gcc/testsuite libstdc++-v3/testsuite

# Front ends. Keep c, cp, lto, and also d, rust and jit: gcc/Makefile always generates
# their target hook headers into build directories that only exist if the front-end
# directory (with its config-lang.in) is present. They are not built unless enabled.
rm -rf gcc/ada gcc/algol68 gcc/cobol gcc/fortran gcc/go gcc/m2 gcc/objc gcc/objcp

# ChangeLogs.
find . -name 'ChangeLog*' -type f -delete

# Manuals and man pages for removed languages. objc.texi stays: gcc.texi includes it.
rm -f gcc/doc/ga68* gcc/doc/gccgo* gcc/doc/gdc* gcc/doc/gfortran* gcc/doc/gm2* \
      gcc/doc/gnat* gcc/doc/m2.info

# libstdc++ manual. Its configure needs doc/Makefile.in and doc/xsl/customization.xsl.in.
find libstdc++-v3/doc -mindepth 1 ! -name Makefile.in ! -name Makefile.am \
     ! -path '*/xsl' ! -name customization.xsl.in -delete

# contrib: keep only the scripts the build and Makefiles call.
for f in contrib/* contrib/.[!.]*; do
  [ -e "$f" ] || continue
  case $(basename "$f") in
    texi2pod.pl|paranoia.cc|make_sunver.pl|dg-extract-results.sh|relpath.sh|\
    compare-debug|compare-lto|test_summary|warn_summary) ;;
    *) rm -rf "$f" ;;
  esac
done

# CPU backends and OS support: keep x86 (i386) and m68k, Linux (plus newlib for bare-metal m68k).
prune gcc/config i386 m68k
prune gcc/common/config i386 m68k
prune libgcc/config i386 m68k libbid
prune libatomic/config x86 linux posix
prune libatomic/config/linux
prune libstdc++-v3/config/cpu generic i386 i486 m68k
prune libstdc++-v3/config/os generic gnu-linux newlib
prune libstdc++-v3/config/abi/post i386-linux-gnu i486-linux-gnu m68k-linux-gnu x86_64-linux-gnu
```

Before trusting the script on a new release, check these. Each was found by a failed build:

- `grep -n '"d/\|"rust/\|"jit/\|"objc/' gcc/genhooks.cc gcc/gengtype.cc`: any new front end that `genhooks.cc` includes must be kept whole, like `d`, `rust` and `jit`.
- `grep -rhoE 'contrib/[A-Za-z0-9_.-]+' --include='Makefile*' --include='configure*' --include='*.am' --include='*.in' . | sort -u`: any new `contrib` file that the build uses must go in the keep list. Ignore matches inside `zlib/` (zlib's own contrib).
- `grep -o 'ac_config_files="[^"]*"' libstdc++-v3/configure`: every listed file needs its `.in` source.
- Look for new top-level `lib*` directories and new front ends in `gcc/*/config-lang.in`, and decide whether they belong.

## 3. Build (to verify)

Host packages (Ubuntu 24.04): `g++-14 bison p7zip-full libgmp-dev libmpfr-dev libmpc-dev libisl-dev`.

Build from a copy of the trimmed tree, so the test-suite stubs don't go into the archive:

```sh
cp -a gcc-<version> src-test
mkdir -p src-test/gcc/testsuite/selftests src-test/libstdc++-v3/testsuite
printf '# Stub: the libstdc++ testsuite is missing from this source tree.\n.DEFAULT:\n\t@true\n' \
  > src-test/libstdc++-v3/testsuite/Makefile.in
mkdir build && cd build
CC=gcc-14 CXX=g++-14 ../src-test/configure --prefix=/opt/gcc-<version> \
  --enable-languages=c,c++ --enable-libsanitizer --disable-multilib \
  --disable-bootstrap --disable-nls --disable-libgomp --disable-libitm \
  --disable-libvtv --disable-libssp --disable-libquadmath
make -j$(nproc) && make install
```

- Without `gcc/testsuite/selftests` the build stops with `No rule to make target '.../gcc/testsuite/selftests'`.
- Without the libstdc++ stub, its configure aborts and the build fails later.
- A plain `make` works; no target list is needed.

On 2 cores the build takes about an hour. The build directory peaks at about 4.3 GB and the install is about 1.9 GB. Delete the build directory and `src-test` as soon as you are done: the sandbox crashes if the disk fills up.

## 4. Verify

With the new compiler (run programs with `LD_LIBRARY_PATH=<prefix>/lib64` so they use its `libasan` and `libubsan`):

- `g++ -std=c++23 -fsanitize=address,undefined` on a small heap overflow: ASan reports `heap-buffer-overflow`.
- `gcc -fsanitize=undefined` on `INT_MAX + 1`: UBSan reports a signed integer overflow.
- `gcc -fanalyzer` on a double `free`: `-Wanalyzer-double-free`.
- `g++ -flto -O2` links and runs.
- basilisk68k: a release build with `-DENABLE_STANDALONE_GUI=ON -DENABLE_WERROR=ON` and a Debug ASan/UBSan build (`-DENABLE_JIT_COMPILER=OFF`, `-fsanitize=address,undefined` in the C, C++ and linker flags) both give 0 warnings. SDL3 is needed (`PKG_CONFIG_PATH` to its `lib/pkgconfig`).
- m68k: configure with `--target=m68k-linux-gnu --enable-languages=c,c++ --disable-multilib --disable-bootstrap --disable-nls` and run `make all-gcc`. In `build/gcc`, `./xgcc -B. -O2 -S -m68040` on C code and `./xg++ -B. -O2 -S -nostdinc++` on C++ code produce m68k assembly. The runtime libraries need m68k binutils, so they are not built.

All of these passed for 16.2.0.

## 5. Package

```sh
tar --owner=0 --group=0 --sort=name -cf gcc-<version>.tar gcc-<version>
7z a -t7z -mx=9 gcc-<version>.tar.7z gcc-<version>.tar
rm gcc-<version>.tar
7z t gcc-<version>.tar.7z
```

Unpack with `7z x gcc-<version>.tar.7z -so | tar -x`.

## Licence

GCC is free software under the GNU GPL version 3 or later. `LICENSE` is GCC's `COPYING3` and `COPYING.RUNTIME` is the GCC Runtime Library Exception, copied unchanged from the source tree. The archive keeps all of GCC's own licence files (`COPYING`, `COPYING.LIB`, `COPYING3`, `COPYING3.LIB`, `COPYING.RUNTIME`) and the per-file notices, because some parts (for example `libiberty`) are under the GPL v2 or LGPL.
