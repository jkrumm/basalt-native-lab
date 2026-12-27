#!/usr/bin/env bash
# arms.sh <verb> [args]: the arms delivery knows, read from arms/*/arm*.toml (arms/README.md).
#   files                 every arm file
#   ids [platform]        arm ids, one per line (platform: macos | ios; default all)
#   macos                 the Mac arm ids
#   ios                   the iPhone arm ids
#   select-ios [id...]    the named iPhone arms (commas or spaces), or all of them; an unknown or non-iPhone id fails
#   pick <platform> [id...]  of the named arms the ones on that platform (all of the platform when none is named); an
#                         unknown id fails. Empty output with ids given means "none of them": the caller skips that part
#   select [id...]        the named Mac arms (commas or spaces), or all of them; an unknown or non-Mac id fails
#   file <id>             the arm's file
#   field <id> <key>      a top-level string of the arm's file
#   dir <id>              the arm directory below arms/ (tauri/cef for arms/tauri/cef/arm.toml)
#   app <id>              absolute path of the built .app (arm.toml app_path)
#   bundle <id>           the arm's bundle id (arm.toml bundle_id)
#   key <id>              the id as it travels in a zip name and installed.json: '-' becomes '_' (the installer reads
#                         app-<arm>-<version>.zip and cuts the arm at the first '-')
#   version <id>          0.1.N, N = commits that touched arms/<dir> (its first path segment), core or tokens, up to LAB_REV
#   sha                   short sha of LAB_REV (default HEAD: the LabSha stamp)
#   rev                   full sha of LAB_REV (default HEAD); a run exports it so the version and sha it reads stay put while it builds
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

die() { echo "arms: $*" >&2; exit 1; }

arm_files() {
  local f
  for f in "$root"/arms/*/arm*.toml "$root"/arms/*/*/arm*.toml; do
    [[ -f "$f" ]] && printf '%s\n' "$f"
  done
}

toml_get() { # <file> <key>: a top-level "key = \"value\"", comments dropped
  awk -v k="$2" '
    /^\[/ { exit }
    $0 ~ "^" k "[ \t]*=" { sub(/^[^=]*=[ \t]*/, ""); sub(/[ \t]*#.*$/, ""); gsub(/^"|"$/, ""); print; exit }
  ' "$1"
}

file_of() { # <id>
  local f
  while IFS= read -r f; do
    if [[ "$(toml_get "$f" id)" == "$1" ]]; then
      printf '%s\n' "$f"
      return
    fi
  done < <(arm_files)
  die "no arm with id $1 in arms/*/arm*.toml"
}

ids() { # [platform]
  local f
  while IFS= read -r f; do
    if [[ -z "${1:-}" || "$(toml_get "$f" platform)" == "$1" ]]; then
      toml_get "$f" id
    fi
  done < <(arm_files)
}

verb="${1:-}"
[[ $# -gt 0 ]] && shift
case "$verb" in
  files) arm_files ;;
  ids) ids "${1:-}" ;;
  macos) ids macos ;;
  ios) ids ios ;;
  pick)
    plat="${1:?platform}"
    shift
    want=()
    for a in "$@"; do
      for id in ${a//,/ }; do want+=("$id"); done
    done
    if [[ ${#want[@]} -eq 0 ]]; then
      ids "$plat"
      exit 0
    fi
    for id in "${want[@]}"; do
      f="$(file_of "$id")" || exit 1
      if [[ "$(toml_get "$f" platform)" == "$plat" ]]; then printf '%s\n' "$id"; fi
    done
    exit 0
    ;;
  select-ios)
    want=()
    for a in "$@"; do
      for id in ${a//,/ }; do want+=("$id"); done
    done
    if [[ ${#want[@]} -eq 0 ]]; then
      ids ios
      exit 0
    fi
    iphones="$(ids ios)"
    for id in "${want[@]}"; do
      grep -Fxq -- "$id" <<<"$iphones" || die "$id is not an iPhone arm (iPhone arms: $(tr '\n' ' ' <<<"$iphones"))"
      printf '%s\n' "$id"
    done
    ;;
  select)
    want=()
    for a in "$@"; do
      for id in ${a//,/ }; do want+=("$id"); done
    done
    if [[ ${#want[@]} -eq 0 ]]; then
      ids macos
      exit 0
    fi
    macos="$(ids macos)"
    for id in "${want[@]}"; do
      grep -Fxq -- "$id" <<<"$macos" || die "$id is not a Mac arm (Mac arms: $(tr '\n' ' ' <<<"$macos"))"
      printf '%s\n' "$id"
    done
    ;;
  file) file_of "${1:?id}" ;;
  field)
    f="$(file_of "${1:?id}")" || exit 1
    toml_get "$f" "${2:?key}"
    ;;
  dir) f="$(file_of "${1:?id}")"; d="$(dirname "$f")"; printf '%s\n' "${d#"$root"/arms/}" ;;
  app)
    path="$(toml_get "$(file_of "${1:?id}")" app_path)"
    [[ -n "$path" ]] || die "arm $1 has no app_path"
    printf '%s/%s\n' "$root" "$path"
    ;;
  bundle)
    b="$(toml_get "$(file_of "${1:?id}")" bundle_id)"
    [[ -n "$b" ]] || die "arm $1 has no bundle_id"
    printf '%s\n' "$b"
    ;;
  key) file_of "${1:?id}" >/dev/null; printf '%s\n' "${1//-/_}" ;;
  version)
    dir="$("$0" dir "${1:?id}")"
    dir="${dir%%/*}"  # an arm directory below another (arms/tauri/cef) counts the commits of arms/tauri
    printf '0.1.%s\n' "$(git -C "$root" rev-list --count "${LAB_REV:-HEAD}" -- "arms/$dir" core tokens)"
    ;;
  sha) git -C "$root" rev-parse --short "${LAB_REV:-HEAD}" ;;
  rev) git -C "$root" rev-parse "${LAB_REV:-HEAD}" ;;
  *) echo "usage: arms.sh files|ids|macos|ios|select|select-ios|pick|file|field|dir|app|bundle|key|version|sha|rev" >&2; exit 2 ;;
esac
