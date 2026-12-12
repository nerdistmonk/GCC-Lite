# Retro68 toolchain (prebuilt)

`retro68-m68k-64893d42a-linux-x86_64.tar.7z` is a built Retro68 toolchain for 68k Mac OS, for working on elinks68k. Building it from source takes about two hours on 2 cores; unpacking it takes seconds.

- Retro68 upstream `autc04/Retro68` commit `64893d42abe4d4b0ea0285786616a12d38d62843` (Dec 2026), submodule `multiversal` at `c834df79f5c1174b52b9133f1d88a57bcd6ff299`. Its GCC is 16.1.0 (Retro68's own patched GCC, not GCC-Lite's 16.2.0).
- 68k only (`--no-ppc`): the m68000, m68020, m68040 and soft-float multilibs. Host: x86_64 Linux, built on Ubuntu 24.04.
- 50 MB packed, 477 MB unpacked.

**It does not contain Apple's Universal Interfaces**, which are not redistributable. Install them from your own MPW disk image before use (see Use). Until then no interfaces are linked and nothing builds.

## Use

1. Host packages (Ubuntu 24.04): `libboost-filesystem1.83.0 libboost-program-options1.83.0 libboost-wave1.83.0 libboost-thread1.83.0 libmpfr6 libmpc3 libgmp10 zlib1g p7zip-full`.
2. Unpack anywhere: `7z x retro68-m68k-64893d42a-linux-x86_64.tar.7z -so | tar -x -C <dir>`. The toolchain is `<dir>/toolchain`.
3. Install the Universal Interfaces: `<dir>/toolchain/universal-setup/install-universal.sh <HFS disk image>`. The image must be a raw HFS volume with an `Interfaces&Libraries` folder (the user's `devkit` emulator disk has it at `:MPW-GM:MPW-GM:Interfaces&Libraries:`, Universal Interfaces 3.4). A Disk Copy (NDIF) image must be converted to raw HFS first. It takes about a minute. Expected messages, also given by Retro68's own build: 22 times `Cannot convert this file.` (MPW libraries with near-model globals, which Retro68 cannot convert) and once `ln: failed to create symbolic link './fenv.h': File exists` (newlib's `fenv.h` stays).
4. Build with CMake: `-DCMAKE_TOOLCHAIN_FILE=<dir>/toolchain/m68k-apple-macos/cmake/retro68.toolchain.cmake`. For elinks68k: `RETRO68=<dir>/toolchain cmake --preset macos-68k`.

The toolchain finds its own location, so it can be moved. `-DRETRO68_ROOT=<path>` still overrides it.

## How it was made

1. `git clone --depth 1 https://github.com/autc04/Retro68.git && cd Retro68 && git submodule update --init --depth 1`.
2. Host packages: `cmake ninja-build texinfo flex bison ruby libgmp-dev libmpfr-dev libmpc-dev libboost-dev libboost-wave-dev libboost-filesystem-dev libboost-thread-dev libboost-regex-dev libboost-program-options-dev libboost-test-dev zlib1g-dev hfsutils`.
3. The only source change: in `build-toolchain.bash`, add `--disable-libstdcxx-pch` to `target_configargs` (the 68K GCC block). Without it libstdc++ builds about 530 MB of precompiled headers per multilib, which are never installed.
4. Copy the Universal Interfaces into `Retro68/InterfacesAndLibraries` (the copy loop of `install-universal-interfaces.sh`, or `install-universal.sh`'s), then build in a sibling directory: `mkdir Retro68-build && cd Retro68-build && ../Retro68/build-toolchain.bash --no-ppc --universal --ninja`. `--skip-thirdparty` only skips GCC if `binutils-build` and `gcc-build` still exist; `--clean-after-build` deletes them. The build directory peaks at about 3.3 GB.
5. Strip the host programs (1.8 GB to 477 MB): `find bin libexec m68k-apple-macos/bin -type f -exec sh -c 'file -b "$1" | grep -q "ELF 64-bit.*x86-64" && strip --strip-unneeded "$1"' _ {} \;` in `toolchain/`. The m68k libraries are not touched.
6. Make the toolchain file relocatable: in `toolchain/m68k-apple-macos/cmake/retro68.toolchain.cmake`, replace the `set( RETRO68_ROOT "<build path>" CACHE ...)` line with
   ```cmake
   get_filename_component( _RETRO68_DEFAULT_ROOT "${CMAKE_CURRENT_LIST_DIR}/../.." ABSOLUTE )
   set( RETRO68_ROOT "${_RETRO68_DEFAULT_ROOT}" CACHE PATH "path to root of Retro68 Toolchain" )
   ```
7. Add `toolchain/universal-setup/`: `install-universal.sh` (in this repo, `retro68/install-universal.sh`) and Retro68's `interfaces-and-libraries.sh`, `prepare-headers.sh` and `prepare-rincludes.sh`, unchanged.
8. Remove Apple's files: `toolchain/universal-setup/interfaces-and-libraries.sh $PWD/toolchain --unlink true false false` (removes the links in `RIncludes`, `m68k-apple-macos/include` and `m68k-apple-macos/lib`), then `rm -rf toolchain/universal`. Check: `find toolchain -lname '*universal*'` prints nothing.
9. Pack: `tar -cf - --owner=0 --group=0 --sort=name toolchain | 7z a -si -mx=9 retro68-m68k-<commit>-linux-x86_64.tar.7z`, then `7z t` it.

## Verify

Done for this archive (sha256 `45365c93e5a8193464e87fb23c648a46967c94415bbe03260fab3f9aff94f138`):

- Unpacked to a different path (`/tmp/r68test`), Universal Interfaces 3.4 installed from the `devkit` image with `install-universal.sh`.
- elinks68k's `macos-68k` preset configures with the unpacked compiler (no reference to the build path), builds with 0 warnings, and gives the same object files as the original unstripped toolchain, except `vernum.c` (build time) and `config/conf.c` (the toolchain path, which ELinks keeps as its config directory).
- The app built with the original toolchain launched on System 7.6.1 (Basilisk68k, IIci ROM) and showed its window and menus.

## Licence

Retro68's own tools and libraries are under the GNU GPL version 3 or later (see `COPYING` in the Retro68 source). GCC and binutils are GPL v3 or later with the GCC Runtime Library Exception for the target libraries; newlib is under its own permissive licences. The corresponding source is upstream Retro68 at the commits above, plus the one-line change in step 3. Apple's Universal Interfaces are not included.
