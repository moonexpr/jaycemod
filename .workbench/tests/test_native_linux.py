"""native_linux.py: the repo's binary modules built for GMod's Linux server,
in a container on the server image's Ubuntu, where the server's root links
them from (gmod.toml). Nothing here runs docker: each command is checked as data."""
import subprocess
from pathlib import Path

import native_linux
from native_linux import DOCKERFILE_DIR, IMAGE, LINUX_NATIVE_BINARIES, LINUX_TARGET, REPO, build_command, crates, \
    declared_features, ensure_image, features_by_crate
from srcds_docker import CONTAINER_CA, Egress


def test_every_win64_module_has_a_linux64_build_named_as_gmod_requires_it():
    from project import Project

    def module(name, suffix):
        return name.removeprefix("gmsv_").removesuffix(suffix)
    native = Project.load(REPO).native
    assert {module(name, "_win64.dll") for name in native["win64"]} <= \
        {module(name, "_linux64.dll") for name in native["linux64"]}
    for name, path in native["linux64"].items():
        assert name.endswith("_linux64.dll") and path.suffix == ".so" and LINUX_TARGET in path.parts, name


def test_every_crate_server_root_links_a_linux_build_of_is_built():
    assert crates() == [REPO / "native/ws_profile", REPO / "addons/foundation/native",
                        REPO / "addons/nextsoldier/native"]


def test_each_build_lands_where_server_root_links_it_from():
    for crate in crates():
        outputs = [path for path in LINUX_NATIVE_BINARIES.values() if path.is_relative_to(crate)]
        assert outputs, crate
        for output in outputs:
            assert output.parent == crate / "target" / LINUX_TARGET / "release", output


def test_a_workspace_with_several_modules_is_built_once_for_all_of_them():
    # NextBot2's engine and NextSoldier's kinds: two binaries, one workspace (nextbot2-split-plan.md)
    nextsoldier = REPO / "addons/nextsoldier/native"
    outputs = {path.name for path in LINUX_NATIVE_BINARIES.values() if path.is_relative_to(nextsoldier)}
    assert outputs == {"libnextbot2.so", "libnextsoldier.so"}
    assert crates().count(nextsoldier) == 1


def test_the_profilers_library_is_named_for_its_crate():
    # cargo names a cdylib lib<name>.so after [package] name
    manifest = (REPO / "native/ws_profile/Cargo.toml").read_text()
    assert 'name = "wsprofile"' in manifest
    assert LINUX_NATIVE_BINARIES["gmsv_wsprofile_linux64.dll"].name == "libwsprofile.so"


def test_a_crate_is_built_for_linux_in_the_image_with_the_repo_at_its_own_path():
    crate = REPO / "addons/foundation/native"
    command = build_command(crate, 501, 20)
    assert command[:3] == ["docker", "run", "--rm"]
    assert command[command.index("-v") + 1] == f"{REPO}:{REPO}", "nextsoldier's crate reads foundation's by path"
    assert command[command.index("-w") + 1] == str(crate)
    assert command[command.index(IMAGE) + 1:] == ["cargo", "build", "--release", "--workspace", "--target",
                                                  LINUX_TARGET], "every binary of a workspace"


def test_the_build_writes_as_the_operator_and_keeps_cargos_downloads_in_artifacts():
    command = build_command(REPO / "native/ws_profile", 501, 20)
    assert command[command.index("--user") + 1] == "501:20"
    assert f"CARGO_HOME={REPO / '.workbench/artifacts/docker/cargo'}" in command


def test_the_image_is_built_only_when_docker_lacks_it():
    calls = []

    def run(command, **kwargs):
        calls.append(command)
        return subprocess.CompletedProcess(command, 1 if command[1:3] == ["image", "inspect"] else 0)

    ensure_image(run)
    assert calls == [["docker", "image", "inspect", IMAGE], ["docker", "build", "-t", IMAGE, str(DOCKERFILE_DIR)]]


def test_the_dockerfile_is_where_the_image_is_built_from():
    assert (DOCKERFILE_DIR / "Dockerfile").is_file()


def test_the_builder_runs_the_server_images_ubuntu():
    builder = (DOCKERFILE_DIR / "Dockerfile").read_text()
    import gmod_plugin
    server = (gmod_plugin.PLUGIN / "docker/srcds/Dockerfile").read_text()
    assert "FROM mirror.gcr.io/library/ubuntu:22.04" in builder and "steamcmd/steamcmd:ubuntu-22" in server, \
        "a module built on a newer glibc than the server's may not load there"


# Behind a session proxy (a cloud session) ------------------------------------------------
# Docker Hub refuses a cloud session's pulls (429), and the proxy listens on the host's
# loopback and re-signs TLS: the build and the run take srcds_docker's Egress, as the server does.

CLOUD = Egress("http://127.0.0.1:3128", Path("/root/ca.crt"))


def test_the_builder_comes_from_the_mirror_and_trusts_the_proxys_ca_only_while_it_builds():
    builder = (DOCKERFILE_DIR / "Dockerfile").read_text()
    assert "FROM ubuntu" not in builder, "Docker Hub answers a cloud session 429"
    assert builder.count("id=proxy_ca") >= 2, "apt's step and rustup's"


def test_behind_a_proxy_the_image_is_built_through_it():
    calls = []

    def run(command, **kwargs):
        calls.append(command)
        return subprocess.CompletedProcess(command, 1 if command[1:3] == ["image", "inspect"] else 0)

    ensure_image(run, CLOUD)
    assert calls[1] == ["docker", "build", "-t", IMAGE] + CLOUD.build_args() + [str(DOCKERFILE_DIR)]


# a fresh crate's crates.io dependency fetched and built in IMAGE with these options alone, in a
# cloud session: cargo's curl trusts the CA by the SSL_CERT_FILE they set
def test_behind_a_proxy_cargo_fetches_through_it_trusting_its_ca():
    command = build_command(REPO / "native/ws_profile", 0, 0, CLOUD)
    for arg in CLOUD.run_args():
        assert arg in command
    assert f"SSL_CERT_FILE={CONTAINER_CA}" in command
    assert command.index(IMAGE) > max(command.index(arg) for arg in CLOUD.run_args()), "docker's options, not cargo's"


def test_with_no_proxy_the_build_takes_nothing_of_it():
    command = build_command(REPO / "native/ws_profile", 0, 0)
    assert "--network" not in command and not any(arg.startswith("SSL_CERT_FILE") for arg in command)


# Features (--features): a build for the live smoke runs, never shipped ---------------------------
# A feature goes to each crate whose root package declares it, and to no other: cargo refuses a
# --workspace build a feature its root package lacks ("does not contain this feature").

NEXTSOLDIER = REPO / "addons/nextsoldier/native"


def test_a_crate_declares_the_features_its_root_manifest_lists():
    assert "probe" in declared_features(NEXTSOLDIER), "EventProbe, nextbot2-linux-plan.md's slice 1"
    assert "probe" not in declared_features(REPO / "addons/foundation/native")


def test_a_feature_is_built_only_into_the_crates_that_declare_it():
    by_crate = features_by_crate(["probe"])
    assert by_crate[NEXTSOLDIER] == ["probe"]
    assert all(features == [] for crate, features in by_crate.items() if crate != NEXTSOLDIER)
    assert list(by_crate) == crates()


def test_a_feature_no_crate_declares_is_refused_naming_it():
    try:
        features_by_crate(["probe", "nonesuch"])
    except ValueError as refused:
        assert "nonesuch" in str(refused) and "probe" not in str(refused)
    else:
        raise AssertionError("a feature no crate declares was built into none")


def test_with_features_cargo_is_given_them_after_its_target():
    command = build_command(NEXTSOLDIER, 0, 0, features=["probe"])
    assert command[command.index(IMAGE) + 1:] == ["cargo", "build", "--release", "--workspace", "--target",
                                                  LINUX_TARGET, "--features", "probe"]


def test_with_no_features_cargo_is_given_no_features_option():
    assert "--features" not in build_command(NEXTSOLDIER, 0, 0)
    assert "--features" not in build_command(NEXTSOLDIER, 0, 0, features=[])
