#!/usr/bin/env python3
"""Build the repo's binary modules for GMod's Linux server (srcds.py --runtime docker).

  native_linux.py                   build every crate the server links a linux64 build of (gmod.toml's [native.linux64])
  native_linux.py --features probe  the same, each crate whose root package declares a feature named built with it
                                    (probe: NextBot2's EventProbe, for the live smoke runs; never shipped)

Each crate is built in a container (DOCKERFILE_DIR, made the first time it is
missing) on Ubuntu 22.04, the server image's: a module linked against a newer
glibc than the server's may not load there. The repo is mounted at its own
path (NextSoldier's crate reads foundation's by a relative path), the build
runs as the operator, and cargo keeps its downloads in .workbench/artifacts.
The output lands in each crate's target/x86_64-unknown-linux-gnu/release/,
where the server's root links it from (.workbench/gmod.toml's [native.linux64]).
"""
from __future__ import annotations

import argparse
import os
import subprocess
import tomllib
import sys
from pathlib import Path
from typing import Callable, Dict, List, Sequence, Set

import gmod_plugin  # noqa: F401  (the gmod plugin's tools on sys.path)
from project import Project
from srcds_docker import Egress

REPO = Path(__file__).resolve().parents[2]
LINUX_TARGET = "x86_64-unknown-linux-gnu"
# the modules the server links, built for Linux: name in its lua/bin -> the build's output
LINUX_NATIVE_BINARIES = Project.load(REPO).native.get("linux64", {})
DOCKERFILE_DIR = REPO / ".workbench" / "docker" / "native-linux"
IMAGE = "sandcastle-native-linux:2"  # its tag goes up with every change to the Dockerfile
CARGO_HOME = REPO / ".workbench" / "artifacts" / "docker" / "cargo"


def crates() -> List[Path]:
    """The crates whose linux64 builds the server links, in the config's order, each once: each
    output is <crate>/target/<target>/release/lib<name>.so, and a workspace building several
    (NextBot2's engine and NextSoldier's kinds) is one crate folder."""
    found = [path.parents[3] for path in LINUX_NATIVE_BINARIES.values() if LINUX_TARGET in path.parts]
    return list(dict.fromkeys(found))


def declared_features(crate: Path) -> Set[str]:
    """The features crate's root package declares ([features] of its Cargo.toml)."""
    with open(crate / "Cargo.toml", "rb") as manifest:
        return set(tomllib.load(manifest).get("features", {}))


def features_by_crate(features: Sequence[str]) -> Dict[Path, List[str]]:
    """Each crate built, in crates()' order, with the features asked for that its root package
    declares (cargo refuses a workspace build one it lacks). A feature no crate declares is a
    mistake, refused naming it, rather than built into none."""
    declared = {crate: declared_features(crate) for crate in crates()}
    unknown = [feature for feature in features if not any(feature in names for names in declared.values())]
    if unknown:
        raise ValueError(f"no crate declares the feature(s) {', '.join(unknown)}")
    return {crate: [feature for feature in features if feature in names] for crate, names in declared.items()}


def build_command(crate: Path, uid: int, gid: int, egress: Egress = Egress(),
                  features: Sequence[str] = ()) -> List[str]:
    """cargo's build of crate in IMAGE, with features if any; behind a proxy (egress) through it,
    trusting its CA (cargo's curl reads the SSL_CERT_FILE egress sets)."""
    wanted = ["--features", ",".join(features)] if features else []
    return ["docker", "run", "--rm", "--user", f"{uid}:{gid}", "-e", f"CARGO_HOME={CARGO_HOME}"] \
        + egress.run_args() + ["-v", f"{REPO}:{REPO}", "-w", str(crate), IMAGE,
                               "cargo", "build", "--release", "--workspace", "--target", LINUX_TARGET] + wanted


Run = Callable[..., subprocess.CompletedProcess]


def ensure_image(run: Run = subprocess.run, egress: Egress = Egress()) -> None:
    """Builds IMAGE from DOCKERFILE_DIR when docker does not have it, through egress's proxy."""
    inspected = run(["docker", "image", "inspect", IMAGE], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if inspected.returncode != 0:
        run(["docker", "build", "-t", IMAGE] + egress.build_args() + [str(DOCKERFILE_DIR)], check=True)


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Build the binary modules for GMod's Linux server.")
    parser.add_argument("--features", default="",
                        help="comma-separated cargo features, each built into the crates that declare it")
    args = parser.parse_args(argv)
    try:
        by_crate = features_by_crate([feature for feature in args.features.split(",") if feature])
    except ValueError as refused:
        parser.error(str(refused))
    egress = Egress.of_host()
    ensure_image(egress=egress)
    CARGO_HOME.mkdir(parents=True, exist_ok=True)
    for crate, features in by_crate.items():
        shown = f" (features: {', '.join(features)})" if features else ""
        print(f"native_linux: {crate.relative_to(REPO)}{shown}", flush=True)
        subprocess.run(build_command(crate, os.getuid(), os.getgid(), egress, features), check=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except subprocess.CalledProcessError as e:
        print(f"native_linux: {' '.join(e.cmd[:2])} ... failed ({e.returncode})", file=sys.stderr)
        sys.exit(1)
