# The repo's binary modules built for GMod's Linux server (native_linux.py):
# Rust on Ubuntu 22.04, the server image's (the gmod plugin's docker/srcds), so a
# module links against no newer glibc than the server has.
# gcc-multilib and the i686 target build a 32-bit server's modules (gmsv_<name>_linux.dll).
# Raise IMAGE's tag in native_linux.py with every change to this file.
#
# Docker Hub refuses unauthenticated pulls from a shared address (a cloud
# session's: 429), so the base comes from Google's mirror of it. Built behind a
# cloud session's proxy (srcds_docker.Egress), which refuses plain http, apt
# asks by https and the proxy's CA comes as the secret proxy_ca, trusted for
# those steps alone and kept out of the image (readable by all: apt fetches as
# its own user, _apt). With no proxy apt asks as the image does: a fresh ubuntu
# has no CA bundle to ask by https with. The image is x86-64 whatever the host
# (native_linux.py's PLATFORM).
FROM mirror.gcr.io/library/ubuntu:22.04

RUN --mount=type=secret,id=proxy_ca,required=false,mode=0444 \
    if [ -s /run/secrets/proxy_ca ]; then \
        sed -i 's|http://|https://|g' /etc/apt/sources.list \
     && echo 'Acquire::https::CAInfo "/run/secrets/proxy_ca";' > /etc/apt/apt.conf.d/99proxy-ca; fi \
 && apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl gcc gcc-multilib libc6-dev \
 && rm -f /etc/apt/apt.conf.d/99proxy-ca \
 && rm -rf /var/lib/apt/lists/*

# rustup's toolchain, readable by the operator native_linux.py runs cargo as
ENV RUSTUP_HOME=/usr/local/rustup CARGO_HOME=/usr/local/cargo PATH=/usr/local/cargo/bin:$PATH
RUN --mount=type=secret,id=proxy_ca,required=false,mode=0444 \
    if [ -s /run/secrets/proxy_ca ]; then export CURL_CA_BUNDLE=/run/secrets/proxy_ca \
        RUSTUP_USE_CURL=1; fi \
 && curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --profile minimal --default-toolchain 1.97.0 --no-modify-path \
 && rustup target add i686-unknown-linux-gnu \
 && chmod -R a+rX /usr/local/rustup /usr/local/cargo
