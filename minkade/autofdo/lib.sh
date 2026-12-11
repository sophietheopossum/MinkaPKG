# Sourced by collect, snapshot and save-binary: where AutoFDO keeps its files
# and the few things all three need to agree on.
#
# The state directory holds, for each build of minka that a profile can come
# from (named by its GNU build-id, which makepkg's strip keeps in the
# packaged binary):
#   bin/<build-id>/minka   the unstripped binary as built, which llvm-profgen
#                          needs: the packaged one has no line tables
#   bin/<build-id>/meta    toolkey=, commit=, saved= (epoch), date=, size=
#   raw/<build-id>.prof    every collection round for that build, merged
#   raw/<build-id>.rounds  one line per round: "<epoch> <samples>"
# and, for each compiler, the frozen profiles that builds use:
#   profiles/<toolkey>/minka-<sha256:12>.prof
#
# Nothing here writes outside it. AUTOFDO_STATE points the scripts at another
# directory, for testing.

state=${AUTOFDO_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/minka/autofdo}

# The tools' messages, parsed below, must not be translated.
export LC_ALL=C

note() {
    printf 'autofdo: %s\n' "$*" >&2
}

# Every rust package (a new version, or only a new pkgrel) changes the text
# of `rustc -vV`. Cargo hashes it into every crate's StableCrateId, so it
# renames every symbol, and a profile keyed by symbol names then matches
# about nothing. Profiles are kept per compiler, under the first 16 hex digits
# of its sha256. It is the rustc cargo runs: $RUSTC, else the one on PATH.
toolkey() {
    "${RUSTC:-rustc}" -vV | sha256sum | cut -c1-16
}

# build_id FILE: the GNU build-id note, or nothing (also for a process that
# has just exited). It reads only the notes, so it is quick even on minka with
# its line tables, and it works on /proc/<pid>/exe after an upgrade has
# deleted the file.
build_id() {
    readelf -n -- "$1" 2> /dev/null | sed -n 's/^ *Build ID: *\([0-9a-f]\{16,\}\)$/\1/p;T;q' || true
}

# The profile is only as private as this directory: it holds function names
# and how often they ran, and while a round converts, branch addresses.
ensure_state() {
    mkdir -p -m 700 "$state"
    chmod 700 "$state"
    mkdir -p "$state/bin" "$state/raw" "$state/profiles"
}

# The pid of the one compositor of this user, or nothing (none, or a nested
# one beside the session's, where there is no telling which to profile).
the_compositor() {
    local pids
    pids=$(pgrep -u "$(id -u)" -x -- "${AUTOFDO_PROC:-shoji_wm}") || return 0
    [ "$(printf '%s\n' "$pids" | wc -l)" -eq 1 ] && printf '%s\n' "$pids"
    return 0
}
