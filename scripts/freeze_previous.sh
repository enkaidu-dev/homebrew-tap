#!/usr/bin/env bash
# Usage: scripts/freeze_previous.sh [--keep-older]
#
# Run on a release branch, before editing Formula/enkaidu.rb for the new version.
# Freezes the released formula so users can roll back to it:
#   Formula/enkaidu@<version>.rb  new; class EnkaiduAT<digits>, no bottle block,
#                                 keg_only :versioned_formula
#   Formula/enkaidu@<older>.rb    deleted, unless --keep-older is given
# Formula/enkaidu.rb gains conflicts_with "enkaidu@<version>" (an older one is replaced);
# test-bot needs it to unlink the frozen formula before building the current one.
# Changes are left uncommitted. Refuses to run
# on main, when the frozen file already exists, or when Formula/enkaidu.rb has
# uncommitted edits.

set -euo pipefail

die() {
  echo "error: ${*}" >&2
  exit 1
}

keep_older=0
case "${1:-}" in
  "") ;;
  --keep-older) keep_older=1 ;;
  *) die "usage: scripts/freeze_previous.sh [--keep-older]" ;;
esac

cd "$(dirname "${0}")/.."
main=Formula/enkaidu.rb
[[ -f "${main}" ]] || die "${main} not found"

# rewrite SRC DEST CLASS CONFLICT
#   Always: drop any conflicts_with line (and the blank line after it).
#   CLASS given (frozen copy): drop the bottle block and the blank line after it,
#     insert keg_only :versioned_formula and a blank line before the first
#     depends_on, rename "class Enkaidu" to CLASS.
#   CONFLICT given (current formula): insert it and a blank line before "def install".
rewrite() {
  awk -v cls="${3}" -v conf="${4}" '
    skipblank && $0 == "" { skipblank = 0; next }
    { skipblank = 0 }
    cls != "" && /^  bottle do$/ { inbottle = 1 }
    inbottle { if ($0 == "  end") { inbottle = 0; skipblank = 1 }; next }
    /^  conflicts_with / { skipblank = 1; next }
    cls != "" && /^  depends_on / && !placed {
      print "  keg_only :versioned_formula"
      print ""
      placed = 1
    }
    conf != "" && /^  def install$/ { print conf; print "" }
    cls != "" && /^class Enkaidu < Formula$/ { print "class " cls " < Formula"; next }
    { print }
  ' "${1}" >"${2}"
}

branch=$(git rev-parse --abbrev-ref HEAD)
[[ "${branch}" != main ]] || die "on main; create a release branch first (git switch -c release/X.Y.Z)"

ver=$(sed -nE 's#^[[:space:]]*url "https://github.com/enkaidu-dev/enkaidu/archive/refs/tags/([0-9][0-9.]*)\.tar\.gz".*#\1#p' "${main}" | head -n 1)
[[ -n "${ver}" ]] || die "no versioned url found in ${main}"

frozen="Formula/enkaidu@${ver}.rb"
[[ ! -e "${frozen}" ]] || die "${frozen} already exists; nothing to do"
git diff --quiet HEAD -- "${main}" || die "${main} has uncommitted edits; run this before bumping the version"

cls="EnkaiduAT$(printf %s "${ver}" | tr -d .)"
tmp_frozen=$(mktemp "${TMPDIR:-/tmp}/freeze.XXXXXX")
tmp_main=$(mktemp "${TMPDIR:-/tmp}/freeze.XXXXXX")
trap 'rm -f "${tmp_frozen}" "${tmp_main}"' EXIT

conflict="  conflicts_with \"enkaidu@${ver}\", because: \"both install the enkaidu executable\""
rewrite "${main}" "${tmp_frozen}" "${cls}" ""
rewrite "${main}" "${tmp_main}" "" "${conflict}"

count_keg=$(grep -c '^  keg_only :versioned_formula$' "${tmp_frozen}" || true)
count_conf=$(grep -c '^  conflicts_with ' "${tmp_main}" || true)

grep -q "^class ${cls} < Formula\$" "${tmp_frozen}" || die "class rename failed"
grep -q '^  bottle do$' "${tmp_frozen}" && die "bottle block not removed"
grep -q '^  conflicts_with ' "${tmp_frozen}" && die "conflicts_with left in the frozen copy"
[[ "${count_keg}" -eq 1 ]] || die "keg_only not inserted exactly once"
[[ "${count_conf}" -eq 1 ]] || die "conflicts_with not inserted exactly once in ${main}"
grep -q '^  bottle do$' "${tmp_main}" || die "bottle block lost from ${main}"

cp "${tmp_frozen}" "${frozen}"
cp "${tmp_main}" "${main}"
echo "created ${frozen} (class ${cls})"
echo "updated ${main}: conflicts_with \"enkaidu@${ver}\""

[[ "${keep_older}" -eq 1 ]] || find Formula -maxdepth 1 -name 'enkaidu@*.rb' ! -path "${frozen}" -print -delete | sed 's/^/removed /'

echo "next: set the new url and sha256 in ${main}, then commit"
