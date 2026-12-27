# syntax=docker/dockerfile:1
# The image of `make nsh-check`, for amd64 and arm64: arm-nsh.yml's hosted Linux job builds it from this file alone (no
# build context). project.yaml `steps.nsh` names it; the factory places the step on the mini or a step host. Rust is not pinned here: rustup installs the
# toolchain rust-toolchain.toml names when the check runs. The nsh CLI is downloaded by scripts/nsh.sh from arms/nsh/pin.toml.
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

# The factory runs a step as the host's user; on its own the image is nobody, never root.
USER nobody
