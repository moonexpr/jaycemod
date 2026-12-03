# vbsp-build

**Question:** can a dev map be compiled with no Hammer, no Steam login and no Windows machine:
Valve's vbsp built from the public Source SDK 2013 on Linux and run under Wine?

`build_vbsp.py` cross-builds `vbsp.exe` (x64) with
clang-cl 18 and the CRT and Windows SDK cargo-xwin downloads; it runs under Wine beside TF2's
dedicated server's x64 runtime DLLs (`tier0`, `vstdlib`, `filesystem_stdio`, `vphysics`, the
same engine branch as the SDK) and writes a BSP 20 that GMod's server loads, its collision
traced. vvis and vrad are not built: an unvised, unlit map serves a server's tests.

## Run

1. The SDK: `git clone --depth 1 https://github.com/ValveSoftware/source-sdk-2013 SDK`, then in
   `SDK/src`: `./devtools/bin/vpc /hl2mp /win64 /define:SOURCESDK +vbsp +tier1 +mathlib +fgdlib
   /mksln vbsp_all` (Valve's VPC writes the Visual Studio projects the build reads).
2. The toolchain: clang-cl, llvm-lib and lld-link (LLVM 18), and `cargo install cargo-xwin` once
   with one `cargo xwin build` run, which downloads the CRT and SDK to `~/.cache/cargo-xwin/xwin`.
3. `python3 build_vbsp.py SDK/src results` builds `results/vbsp.exe`. It patches three spots
   where MSVC's dialect and clang's part (`PATCHES`) and links includes written in another
   case than their files (Windows finds them either way).
4. The runtime: TF2's dedicated server for Windows (SteamCMD, anonymous, app 232250; Source
   SDK Base 2013 is not anonymous). Copy `vbsp.exe` into its `bin/x64` and compile in the
   smoke run's Wine image (nextsoldier's `.workbench/bin/srcds-wine.Dockerfile`):

       docker run --rm -v TF2DS:/tf -v MAPS:/maps nextsoldier-srcds-wine bash -c \
         "cd /tf/bin/x64 && wine vbsp.exe -game 'Z:\tf\tf' 'Z:\maps\NAME.vmf'"

Results: `results/` (ignored by git): objects, libraries, `vbsp.exe`. Status: answered, yes
(2026-12-02); kept while the dev maps compile through it.
