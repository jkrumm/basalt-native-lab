# syntax=docker/dockerfile:1
# The step image of project.yaml `steps.core` (`make ci-core`). The factory builds it on the step host from this file alone
# (no build context) and caches it by content. Rust is not pinned here: rustup installs the toolchain rust-toolchain.toml names
# when the step runs, so that file is the only toolchain pin. cargo-nextest is pinned below.
FROM ubuntu:24.04

ARG NEXTEST=0.9.152

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl build-essential git make \
    && rm -rf /var/lib/apt/lists/*

# rustup-init, verified against the checksum rustup publishes beside it ("<sha256> *./rustup-init"). Its toolchain
# (stable) only builds cargo-nextest below; the run-time homes are /tmp, because the steps run as the host's uid.
RUN base=https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu \
    && curl --proto '=https' --tlsv1.2 -fsSL -o /tmp/rustup-init "$base/rustup-init" \
    && curl --proto '=https' --tlsv1.2 -fsSL -o /tmp/rustup-init.sha256 "$base/rustup-init.sha256" \
    && (cd /tmp && sha256sum -c rustup-init.sha256) \
    && chmod +x /tmp/rustup-init \
    && RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo /tmp/rustup-init -y --no-modify-path --profile minimal --default-toolchain stable \
    && rm -f /tmp/rustup-init /tmp/rustup-init.sha256

# cargo-nextest at the version the dev host runs (`cargo nextest --version`), installed to /usr/local/bin.
RUN RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo PATH=/opt/cargo/bin:$PATH \
    cargo install --locked --version "${NEXTEST}" cargo-nextest --root /usr/local

ENV RUSTUP_HOME=/tmp/rustup CARGO_HOME=/tmp/cargo PATH=/opt/cargo/bin:/usr/local/bin:/usr/bin:/bin
