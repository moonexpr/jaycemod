# The repo's binary modules built for GMod's Linux server (native_linux.py):
# Rust on Ubuntu 22.04, the server image's (the gmod plugin's docker/srcds), so a
# module links against no newer glibc than the server has.
# gcc-multilib and the i686 target build a 32-bit server's modules (gmsv_<name>_linux.dll).
# Raise IMAGE's tag in native_linux.py with every change to this file.
#
# Docker Hub refuses unauthenticated pulls from a shared address (a cloud
# session's: 429), so the base comes from Google's mirror of it. apt and rustup
# ask by https: a cloud session's proxy refuses plain http. Built behind such a
# proxy (srcds_docker.Egress), the proxy's CA comes as the secret proxy_ca,
# trusted for those steps alone and kept out of the image (readable by all: apt
# fetches as its own user, _apt).
FROM mirror.gcr.io/library/ubuntu:22.04

RUN --mount=type=secret,id=proxy_ca,required=false,mode=0444 \
    sed -i 's|http://|https://|g' /etc/apt/sources.list \
 && ca=/etc/ssl/certs/ca-certificates.crt \
 && if [ -s /run/secrets/proxy_ca ]; then ca=/run/secrets/proxy_ca; fi \
 && apt-get -o Acquire::https::CAInfo="$ca" update \
 && apt-get -o Acquire::https::CAInfo="$ca" install -y --no-install-recommends ca-certificates curl gcc gcc-multilib libc6-dev \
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
