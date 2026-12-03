#!/usr/bin/env python3
"""Cross-builds Valve's vbsp.exe (x64) from the public Source SDK 2013 on Linux, with clang-cl
and the CRT and Windows SDK cargo-xwin downloads, from the Visual Studio projects Valve's own
VPC writes (vpc /hl2mp /win64 /define:SOURCESDK +vbsp +tier1 +mathlib +fgdlib).

    python3 build_vbsp.py SDK_SRC OUT

SDK_SRC is a checkout's src/ (github.com/ValveSoftware/source-sdk-2013), after the vpc run;
OUT gets the objects, the libraries and vbsp.exe. The prebuilt libraries (tier0, vstdlib,
tier2, vtf, bitmap, lzma) are the SDK's own lib/; the DLLs vbsp loads at run time
(tier0, vstdlib, filesystem_stdio, vphysics) come from a game of the same engine branch.
"""
import os
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

XWIN = Path.home() / ".cache/cargo-xwin/xwin"
PROJECTS = ["tier1/tier1_win64.vcxproj", "mathlib/mathlib_win64.vcxproj",
            "fgdlib/fgdlib_win64.vcxproj", "utils/vbsp/vbsp_win64.vcxproj"]
RELEASE = "'$(Configuration)|$(Platform)'=='Release|x64'"


def release_block(text):
    start = text.find(f'<ItemDefinitionGroup Condition="{RELEASE}"')
    return text[start:text.find("</ItemDefinitionGroup>", start)]


def tag(block, name):
    found = re.search(rf"<{name}>(.*?)</{name}>", block, re.S)
    return found.group(1) if found else ""


def sources(text):
    """The project's .cpp/.c files, but those excluded from Release|x64."""
    files = []
    for item in re.finditer(r'<ClCompile Include="([^"]+)"\s*(/>|>(.*?)</ClCompile>)', text, re.S):
        body = item.group(3) or ""
        excluded = re.search(rf"<ExcludedFromBuild Condition=\"{re.escape(RELEASE)}\">true", body)
        if not excluded and item.group(1).lower().endswith((".cpp", ".c", ".cc")):
            files.append(item.group(1).replace("\\", "/"))
    return files


def compile_one(args):
    command, obj = args
    done = subprocess.run(command, capture_output=True, text=True)
    return obj, done.returncode, done.stdout + done.stderr


def build(sdk, out, project):
    path = sdk / project
    text = path.read_text(encoding="utf-8", errors="replace")
    block = release_block(text)
    folder = path.parent
    name = path.stem.replace("_win64", "")
    defines = [d for d in tag(block, "PreprocessorDefinitions").split(";") if d and "%(" not in d]
    includes = [d for d in tag(block, "AdditionalIncludeDirectories").split(";") if d and "%(" not in d]
    objdir = out / "obj" / name
    objdir.mkdir(parents=True, exist_ok=True)
    base = [os.environ.get("CLANG_CL", "clang-cl-18"), "--target=x86_64-pc-windows-msvc", "/c", "/O2", "/MT", "/GR", "/Zc:wchar_t",
            "/w", "-fms-compatibility", "-fms-extensions", "-Wno-everything", "/std:c++17",
            "-Wno-register", "-D_HAS_EXCEPTIONS=0", "-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH",
            f"/imsvc{XWIN}/crt/include", f"/imsvc{XWIN}/sdk/include/ucrt",
            f"/imsvc{XWIN}/sdk/include/um", f"/imsvc{XWIN}/sdk/include/shared"]
    base += [f"/D{d}" for d in defines]
    base += [f"/I{(folder / i.replace(chr(92), '/')).resolve()}" for i in includes]
    jobs = []
    for source in sources(text):
        src = resolve(folder, source)
        if src is None:
            sys.exit(f"{name}: no {source}")
        src = src.resolve()
        obj = objdir / (src.stem + "_" + str(abs(hash(str(src))) % 10000) + ".obj")
        jobs.append((base + [str(src), f"/Fo{obj}"], obj))
    failed = []
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        for obj, code, log in pool.map(compile_one, jobs):
            if code != 0:
                failed.append((obj, log))
    for obj, log in failed[:5]:
        print(f"FAILED {obj.name}\n{log[:1500]}")
    if failed:
        sys.exit(f"{name}: {len(failed)} of {len(jobs)} failed")
    objs = [str(o) for _, o in jobs]
    if name == "vbsp":
        return objs
    lib = out / f"{name}.lib"
    subprocess.run(["llvm-lib", f"/out:{lib}"] + objs, check=True)
    print(f"{name}: {len(jobs)} files -> {lib}")
    return []


# Where MSVC's dialect and clang-cl's part: each (file, text, replacement), applied once.
PATCHES = [
    # clang refuses a member function called on a __restrict `this`; RESTRICT is a hint only
    ("public/tier0/platform.h", "\t#define RESTRICT __restrict\n\t#define RESTRICT_FUNC __declspec(restrict)",
     "\t#ifdef __clang__\n\t#define RESTRICT\n\t#else\n\t#define RESTRICT __restrict\n\t#endif\n"
     "\t#define RESTRICT_FUNC __declspec(restrict)"),
    # clang's __m128 is a vector, not MSVC's union: read its lanes as POSIX does
    ("public/mathlib/ssemath.h", "#ifndef POSIX\n\treturn a.m128_",
     "#if !defined( POSIX ) && !defined( __clang__ )\n\treturn a.m128_"),
    # MSVC takes a string literal for a void *; clang wants the cast written
    ("utils/vbsp/vbsp.cpp", 'AddBufferToPak( GetPakFile(), "stale.txt", "stale",',
     'AddBufferToPak( GetPakFile(), "stale.txt", (void *)"stale",'),
]


def patch(sdk):
    for name, old, new in PATCHES:
        path = sdk / name
        text = path.read_text(encoding="utf-8", errors="replace")
        if new not in text:
            if old not in text:
                sys.exit(f"{name}: the text to patch is not there")
            path.write_text(text.replace(old, new), encoding="utf-8")


INCLUDE = re.compile(r'^\s*#\s*include\s*["<]([^">]+)[">]', re.M)
ROOTS = ["public", "public/tier0", "public/tier1", "common", "utils/common", "utils/vmpi", "fgdlib",
         "public/fgdlib", "mathlib", "tier1", "utils/vbsp"]


def resolve(base, include):
    """The real path `include` names under base, its components matched without case; or None."""
    here = base
    for part in include.replace("\\", "/").split("/"):
        if part == "..":
            here = here.parent
            continue
        if part in ("", "."):
            continue
        exact = here / part
        if exact.exists():
            here = exact
            continue
        try:
            match = next((c for c in here.iterdir() if c.name.lower() == part.lower()), None)
        except (NotADirectoryError, FileNotFoundError):
            return None
        if match is None:
            return None
        here = match
    return here


def case_links(sdk):
    """Windows finds a header whatever its case; this tree's includes rely on it. For each
    include naming a file only in another case, a symlink of the case written beside it."""
    made = 0
    for folder in ("public", "common", "tier1", "mathlib", "fgdlib", "utils/vbsp", "utils/common"):
        for source in (sdk / folder).rglob("*"):
            if source.suffix.lower() not in (".h", ".cpp", ".c", ".inl"):
                continue
            text = source.read_text(encoding="utf-8", errors="replace")
            for include in INCLUDE.findall(text):
                include = include.replace("\\", "/")
                bases = [source.parent] + [sdk / r for r in ROOTS]
                if any((b / include).exists() for b in bases):
                    continue
                for base in bases:
                    real = resolve(base, include)
                    if real is None:
                        continue
                    want = base / include
                    # link the first component whose case differs
                    parts, here = include.split("/"), base
                    for part in parts:
                        nxt = here / part
                        if not nxt.exists():
                            target = resolve(here, part)
                            if target is not None:
                                nxt.symlink_to(target.name)
                                made += 1
                        here = here / part
                    break
    return made


def main():
    sdk, out = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    patch(sdk)
    print(f"case links: {case_links(sdk)}")
    objs = []
    for project in PROJECTS:
        objs += build(sdk, out, project)
    public = sdk / "lib/public/x64"
    libs = [public / f"{n}.lib" for n in ("tier0", "vstdlib", "tier2", "vtf", "bitmap")]
    libs += [sdk / "lib/common/x64/2015/release/lzma.lib"]
    libs += [out / f"{n}.lib" for n in ("tier1", "mathlib", "fgdlib")]
    system = "shell32 user32 advapi32 gdi32 comdlg32 ole32 ws2_32 winmm".split()
    exe = out / "vbsp.exe"
    command = ["lld-link", "/subsystem:console", "/machine:x64", f"/out:{exe}",
               f"/libpath:{XWIN}/crt/lib/x86_64", f"/libpath:{XWIN}/sdk/lib/um/x86_64",
               f"/libpath:{XWIN}/sdk/lib/ucrt/x86_64", "/ignore:4221", "/nodefaultlib:libcmtd"]
    command += objs + [str(l) for l in libs] + [f"{s}.lib" for s in system]
    done = subprocess.run(command, capture_output=True, text=True)
    print(done.stdout[-4000:], done.stderr[-4000:])
    if done.returncode != 0:
        sys.exit("link failed")
    print(exe)


if __name__ == "__main__":
    main()
