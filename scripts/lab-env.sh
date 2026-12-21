# shellcheck shell=bash
# Sourced by the lab's scripts. Puts the Rust toolchain on PATH (rustup shims and `cargo install` binaries) and reads the
# host's env file, which lives outside git: it holds the path of the Apple lock this host shares across repos.
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:$PATH"
LAB_ENV_FILE="${LAB_ENV_FILE:-$HOME/.config/basalt-native-lab/env}"

# lab_env_get <KEY>: the last KEY=value line of the env file, read line by line and never sourced.
lab_env_get() {
  [[ -r "$LAB_ENV_FILE" ]] || return 1
  local v
  v="$(sed -n "s/^$1=//p" "$LAB_ENV_FILE" | tail -n 1)"
  [[ -n "$v" ]] && printf '%s\n' "$v"
}
