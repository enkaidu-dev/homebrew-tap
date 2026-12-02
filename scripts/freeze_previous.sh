#!/usr/bin/env bash
# Usage: scripts/freeze_previous.sh [--keep-older]
#
# Run on a release branch, before editing Formula/enkaidu.rb for the new version.
# Freezes the released formula so users can roll back to it:
#   Formula/enkaidu@<version>.rb  new; class EnkaiduAT<digits>, no bottle block,
#                                 conflicts_with "enkaidu"
#   Formula/enkaidu.rb            gets conflicts_with "enkaidu@<version>"
#   Formula/enkaidu@<older>.rb    deleted, unless --keep-older is given
# Changes are left uncommitted. Refuses to run on main, when the frozen file
# already exists, or when Formula/enkaidu.rb has uncommitted edits.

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

# rewrite SRC DEST CONFLICT STRIP_BOTTLE CLASS
#   1. Drop the bottle block when STRIP_BOTTLE is 1.
#   2. Drop any existing conflicts_with line (and the blank line after it).
#   3. Insert conflicts_with CONFLICT, then a blank line, before "def install".
#   4. Rename "class Enkaidu" to CLASS when CLASS is not empty.
rewrite() {
  awk -v conflict="${3}" -v strip="${4}" -v cls="${5}" '
    skipblank && $0 == "" { skipblank = 0; next }
    { skipblank = 0 }
    strip == 1 && /^  bottle do$/ { inbottle = 1 }
    inbottle { if ($0 == "  end") { inbottle = 0; skipblank = 1 }; next }
    /^  conflicts_with / { skipblank = 1; next }
    /^  def install$/ {
      print "  conflicts_with \"" conflict "\", because: \"both install an enkaidu binary\""
      print ""
    }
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

rewrite "${main}" "${tmp_frozen}" enkaidu 1 "${cls}"
rewrite "${main}" "${tmp_main}" "enkaidu@${ver}" 0 ""

count_frozen=$(grep -c '^  conflicts_with ' "${tmp_frozen}" || true)
count_main=$(grep -c '^  conflicts_with ' "${tmp_main}" || true)

grep -q "^class ${cls} < Formula\$" "${tmp_frozen}" || die "class rename failed"
grep -q '^  bottle do$' "${tmp_frozen}" && die "bottle block not removed"
grep -qF '  conflicts_with "enkaidu", because:' "${tmp_frozen}" || die "conflicts_with missing in frozen copy"
grep -qF "  conflicts_with \"enkaidu@${ver}\", because:" "${tmp_main}" || die "conflicts_with missing in ${main}"
[[ "${count_frozen}" -eq 1 ]] || die "unexpected conflicts_with count in frozen copy"
[[ "${count_main}" -eq 1 ]] || die "unexpected conflicts_with count in ${main}"

cp "${tmp_frozen}" "${frozen}"
cat "${tmp_main}" >"${main}"
echo "created ${frozen} (class ${cls})"
echo "updated ${main}: conflicts_with \"enkaidu@${ver}\""

[[ "${keep_older}" -eq 1 ]] || find Formula -maxdepth 1 -name 'enkaidu@*.rb' ! -path "${frozen}" -print -delete | sed 's/^/removed /'

echo "next: set the new url and sha256 in ${main}, then commit"
