#!/usr/bin/env bash
# Usage: scripts/freeze_previous.sh [--keep-older]
#
# Run on a release branch, before editing Formula/enkaidu.rb for the new version.
# Freezes the released formula so users can roll back to it:
#   Formula/enkaidu@<version>.rb  new; class EnkaiduAT<digits>, no bottle block,
#                                 conflicts_with "enkaidu"
#   Formula/enkaidu@<older>.rb    deleted, unless --keep-older is given
#   Formula/enkaidu.rb            conflicts_with "enkaidu@<version>" added or replaced
#   style_exceptions/versioned_formulae_conflicts_allowlist.json
#                                 lists the remaining frozen formulae; without it
#                                 brew style rejects conflicts_with in them
# brew audit requires each side of a conflict to declare it, hence both lines.
# Changes are left uncommitted. Refuses to run on main, when the frozen file
# already exists, or when Formula/enkaidu.rb has uncommitted edits.

set -euo pipefail

die()
{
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
#   1. Drop any conflicts_with line (and the blank line after it).
#   2. Insert CONFLICT and a blank line before "def install".
#   3. If CLASS is given (the frozen copy): drop the bottle block and the blank
#      line after it, and rename "class Enkaidu" to CLASS.
rewrite()
{
  awk -v cls="${3}" -v conf="${4}" '
    skipblank && $0 == "" { skipblank = 0; next }
    { skipblank = 0 }
    cls != "" && /^  bottle do$/ { inbottle = 1 }
    inbottle { if ($0 == "  end") { inbottle = 0; skipblank = 1 }; next }
    /^  conflicts_with / { skipblank = 1; next }
    /^  def install$/ { print conf; print "" }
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

reason='because: "both install the enkaidu executable"'
rewrite "${main}" "${tmp_frozen}" "${cls}" "  conflicts_with \"enkaidu\", ${reason}"
rewrite "${main}" "${tmp_main}" "" "  conflicts_with \"enkaidu@${ver}\", ${reason}"

count_frozen=$(grep -c '^  conflicts_with "enkaidu", ' "${tmp_frozen}" || true)
count_main=$(grep -c '^  conflicts_with "enkaidu@' "${tmp_main}" || true)

grep -q "^class ${cls} < Formula\$" "${tmp_frozen}" || die "class rename failed"
grep -q '^  bottle do$' "${tmp_frozen}" && die "bottle block not removed"
grep -q '^  bottle do$' "${tmp_main}" || die "bottle block lost from ${main}"
[[ "${count_frozen}" -eq 1 ]] || die "conflicts_with not inserted exactly once in the frozen copy"
[[ "${count_main}" -eq 1 ]] || die "conflicts_with not inserted exactly once in ${main}"

cp "${tmp_frozen}" "${frozen}"
cp "${tmp_main}" "${main}"
echo "created ${frozen} (class ${cls})"
echo "updated ${main}: conflicts_with \"enkaidu@${ver}\""

[[ "${keep_older}" -eq 1 ]] || find Formula -maxdepth 1 -name 'enkaidu@*.rb' ! -path "${frozen}" -print -delete | sed 's/^/removed /'

allow=style_exceptions/versioned_formulae_conflicts_allowlist.json
mkdir -p style_exceptions
names=$(find Formula -maxdepth 1 -name 'enkaidu@*.rb' -exec basename {} .rb \; | sort | sed 's/.*/"&"/' | paste -sd, -)
printf '[%s]\n' "${names}" >"${allow}"
echo "updated ${allow}: [${names}]"

echo "next: set the new url and sha256 in ${main}, then commit"
