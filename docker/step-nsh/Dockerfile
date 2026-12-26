# syntax=docker/dockerfile:1
# The step image of project.yaml `steps.nsh` (`make nsh-check`), for amd64 and arm64. The factory builds it on the step host
# from this file alone (no build context) and caches it by content. Rust is not pinned here: rustup installs the toolchain
# rust-toolchain.toml names when the step runs. The nsh CLI is downloaded by scripts/nsh.sh from arms/nsh/pin.toml.
FROM ubuntu:24.04

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl build-essential git make clang pkg-config libgtk-4-dev \
    && rm -rf /var/lib/apt/lists/*

# rustup-init, verified against the checksum rustup publishes beside it ("<sha256> *./rustup-init"), with no toolchain of
# its own; the run-time homes are /tmp, because the steps run as the host's uid.
RUN base="https://static.rust-lang.org/rustup/dist/$(uname -m)-unknown-linux-gnu" \
    && curl --proto '=https' --tlsv1.2 -fsSL -o /tmp/rustup-init "$base/rustup-init" \
    && curl --proto '=https' --tlsv1.2 -fsSL -o /tmp/rustup-init.sha256 "$base/rustup-init.sha256" \
    && (cd /tmp && sha256sum -c rustup-init.sha256) \
    && chmod +x /tmp/rustup-init \
    && RUSTUP_HOME=/opt/rustup CARGO_HOME=/opt/cargo /tmp/rustup-init -y --no-modify-path --default-toolchain none \
    && rm -f /tmp/rustup-init /tmp/rustup-init.sha256

ENV RUSTUP_HOME=/tmp/rustup CARGO_HOME=/tmp/cargo BASALT_LAB_HOME=/tmp/BasaltLab PATH=/opt/cargo/bin:/usr/local/bin:/usr/bin:/bin

# One rustc at a time: nsh-base takes about 3 GiB and nsh-testing 1.7 GiB, and four jobs were killed at a step host's 4.8 GiB
# ceiling. NSH_JOBS is mk/nsh.mk's cap, CARGO_BUILD_JOBS the one of scripts/nsh.sh. A host with more memory overrides both.
ENV CARGO_BUILD_JOBS=1 NSH_JOBS=1

# The factory runs a step as the host's user; on its own the image is nobody, never root.
USER nobody
