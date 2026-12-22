# shellcheck shell=bash
# Sourced by every script that records with xctrace. Instruments writes a recording's scratch (instruments*.ktrace, about
# 15 GB) into the user's temp folder and ignores TMPDIR; it does follow DIRHELPER_USER_DIR_SUFFIX, which moves that folder
# to a subfolder. Each run gets a subfolder of its own, made here first (one the system makes cannot be removed), and the
# caller's exit trap drops it. Record and export as:
#   DIRHELPER_USER_DIR_SUFFIX="$XCT_NAME" TMPDIR="$XCT_TMP/" xctrace ...
XCT_PREFIX=basalt-lab-xctrace
# shellcheck disable=SC2034  # XCT_TMP is read by the sourcing script
XCT_NAME="" XCT_TMP=""

# The user's temp and cache folders; the suffix moves both.
xct_roots() {
  local tmp cache
  tmp="${XCTRACE_TMP_ROOT:-$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null || echo "${TMPDIR:-/tmp}")}"
  cache="${XCTRACE_CACHE_ROOT:-$(getconf DARWIN_USER_CACHE_DIR 2>/dev/null || echo "${TMPDIR:-/tmp}/cache")}"
  printf '%s\n' "${tmp%/}" "${cache%/}"
}

# Folders of an earlier run that was killed before its trap: over an hour old and held open by no process.
xct_sweep() {
  local lsof root dir
  lsof="$(command -v lsof || echo /usr/sbin/lsof)"
  [[ -x "$lsof" ]] || return 0
  while IFS= read -r root; do
    for dir in "$root/$XCT_PREFIX"-*; do
      [[ -d "$dir" && -n "$(find "$dir" -prune -mmin +60)" ]] || continue
      [[ -z "$("$lsof" -t +D "$dir" 2>/dev/null)" ]] || continue
      rm -rf "$dir"
    done
  done < <(xct_roots)
}

xct_new() { # sets XCT_NAME and XCT_TMP
  local root
  xct_sweep
  XCT_NAME="$XCT_PREFIX-$$-$RANDOM"
  XCT_TMP="$(xct_roots | head -n 1)/$XCT_NAME"
  while IFS= read -r root; do mkdir -p "$root/$XCT_NAME"; done < <(xct_roots)
}

xct_drop() {
  local root
  [[ -n "$XCT_NAME" ]] || return 0
  while IFS= read -r root; do rm -rf "${root:?}/$XCT_NAME"; done < <(xct_roots)
  XCT_NAME="" XCT_TMP=""
}
