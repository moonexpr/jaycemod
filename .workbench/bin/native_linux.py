#!/usr/bin/env python3
"""Build the repo's binary modules for GMod's Linux server (srcds.py --runtime docker).

  native_linux.py        build every crate a Linux server links a build of (gmod.toml's [native]: its _linux64.dll
                         modules, and _linux.dll, a 32-bit server's)

Each crate is built in a container (DOCKERFILE_DIR, made the first time it is
missing) on Ubuntu 22.04, the server image's: a module linked against a newer
glibc than the server's may not load there. The repo is mounted at its own
path (NextSoldier's crate reads foundation's by a relative path), the build
runs as the operator, and cargo keeps its downloads in .workbench/artifacts.
The output lands in each crate's target/<its platform's target>/release/,
where the server's root links it from (.workbench/gmod.toml's [native], its _linux64.dll modules).
No root links a linux32 build yet: the plugin runs the x86-64 server alone.
"""
from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path
from typing import Callable, List, Tuple

import gmod_plugin  # noqa: F401  (the gmod plugin's tools on sys.path)
from project import Project
from srcds_docker import Egress

REPO = Path(__file__).resolve().parents[2]
# each Linux platform of gmod.toml's [native] (its modules' suffixes) and the Rust target that builds for it
TARGETS = {"linux64": "x86_64-unknown-linux-gnu", "linux32": "i686-unknown-linux-gnu"}
LINUX_TARGET = TARGETS["linux64"]
NATIVE = Project.load(REPO).native
# the modules the server links, built for Linux: name in its lua/bin -> the build's output
LINUX_NATIVE_BINARIES = NATIVE.get("linux64", {})
DOCKERFILE_DIR = REPO / ".workbench" / "docker" / "native-linux"
IMAGE = "sandcastle-native-linux:4"  # its tag goes up with every change to the Dockerfile
# the builder is x86-64 whatever the host: an arm64 one (the operator's Mac) would else build and run an
# arm64 image, whose gcc links no x86 module
PLATFORM = "linux/amd64"
CARGO_HOME = REPO / ".workbench" / "artifacts" / "docker" / "cargo"


def crates() -> List[Path]:
    """The crates whose linux64 builds the server links, in the config's order, each once: each
    output is <crate>/target/<target>/release/lib<name>.so, and a workspace building several
    (NextBot2's engine and NextSoldier's kinds) is one crate folder."""
    found = [path.parents[3] for path in LINUX_NATIVE_BINARIES.values() if LINUX_TARGET in path.parts]
    return list(dict.fromkeys(found))


def builds() -> List[Tuple[Path, str]]:
    """Every (crate, target) a Linux platform links a build of, the platforms in TARGETS' order
    and each pair once."""
    found = [(path.parents[3], target) for platform, target in TARGETS.items()
             for path in NATIVE.get(platform, {}).values() if target in path.parts]
    return list(dict.fromkeys(found))


def build_command(crate: Path, uid: int, gid: int, egress: Egress = Egress(),
                  target: str = LINUX_TARGET) -> List[str]:
    """cargo's build of crate for target in IMAGE; behind a proxy (egress) through it, trusting its CA
    (cargo's curl reads the SSL_CERT_FILE egress sets)."""
    return ["docker", "run", "--rm", "--platform", PLATFORM, "--user", f"{uid}:{gid}", "-e", f"CARGO_HOME={CARGO_HOME}"] \
        + egress.run_args() + ["-v", f"{REPO}:{REPO}", "-w", str(crate), IMAGE,
                               "cargo", "build", "--release", "--workspace", "--target", target]


Run = Callable[..., subprocess.CompletedProcess]


def ensure_image(run: Run = subprocess.run, egress: Egress = Egress()) -> None:
    """Builds IMAGE from DOCKERFILE_DIR when docker does not have it, through egress's proxy."""
    inspected = run(["docker", "image", "inspect", IMAGE], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if inspected.returncode != 0:
        run(["docker", "build", "--platform", PLATFORM, "-t", IMAGE] + egress.build_args() + [str(DOCKERFILE_DIR)], check=True)


def main() -> int:
    egress = Egress.of_host()
    ensure_image(egress=egress)
    CARGO_HOME.mkdir(parents=True, exist_ok=True)
    for crate, target in builds():
        print(f"native_linux: {crate.relative_to(REPO)} ({target})", flush=True)
        subprocess.run(build_command(crate, os.getuid(), os.getgid(), egress, target), check=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as e:
        print(f"native_linux: {' '.join(e.cmd[:2])} ... failed ({e.returncode})", file=sys.stderr)
        sys.exit(1)
