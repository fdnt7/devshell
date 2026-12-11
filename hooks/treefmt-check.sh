# Fail when the repository's treefmt would change one of the given
# files, or has no formatter for one it does not exclude, so each kind
# of file gets a formatter or an exclude that says it is left alone on
# purpose.
#
# Usage: treefmt-check <file>...

[ $# -gt 0 ] || exit 0

# treefmt only logs a file without a formatter, at the given level,
# which --quiet keeps; it fails by itself on a change or an error.
status=0
log=$(treefmt --no-cache --quiet --fail-on-change --on-unmatched error "$@" 2>&1) || status=$?
[ -z "$log" ] || printf '%s\n' "$log"

if printf '%s\n' "$log" | grep -q 'no formatter for path: '; then
  echo "no formatter for the files above; add one to treefmt.nix, or exclude them in settings.global.excludes"
  status=1
fi
exit "$status"
