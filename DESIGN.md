# Design notes

How this tap builds and publishes bottles, why the rollback works the way it
does, and what to watch. The release checklist is in [README.md](README.md).

## Two repositories, two stores

| | `enkaidu-dev/enkaidu` | `enkaidu-dev/homebrew-tap` (this repo) |
|---|---|---|
| Holds | Source code and release tags | Formulae, workflows, bottles |
| Used by | The formula's `url`, a tag tarball | The `root_url` in each bottle block: GitHub Releases named `enkaidu-<version>` |
| Created by | You | `brew pr-pull` |

Deleting or moving a tag in the app repo breaks the `sha256` of every formula
that points at it.

A bottle asset is named `<formula>-<version>.<tag>.bottle.tar.gz`, for example
`enkaidu-0.9.17.arm64_linux.bottle.tar.gz`. Assets stay attached to their release
after newer versions ship, so old bottles remain downloadable.

## The pipeline

**`tests.yml`** runs on pull requests. `brew test-bot --only-tap-syntax` runs
style, readall and audit. `--only-formulae` builds every added or modified
formula from source on each runner and uploads the bottles as an artifact. The
matrix is `ubuntu-latest` (x86_64 Linux), `ubuntu-24.04-arm` (arm64 Linux) and
`macos-latest` (arm64 macOS). macOS Intel is not built: those builds were slow
and failed often.

**`publish.yml`** runs when a PR is labelled `pr-pull`. `brew pr-pull` takes the
artifacts, uploads the bottles to GitHub Releases on this repo, writes the
`bottle do ... end` block into each formula, and pushes to `main`. The PR branch
is then deleted.

Do not write bottle blocks by hand. When bumping the version, leave the old block
in place; `pr-pull` replaces it.

## Which bottle a user gets

- **Linux:** the tag names the architecture only (`x86_64_linux`, `arm64_linux`).
  One bottle per architecture serves every distribution Homebrew supports, because
  Homebrew on Linux uses its own libraries apart from glibc.
- **macOS:** the tag names the OS release, for example `arm64_tahoe`. The bottle
  block holds only `arm64_tahoe` today because `macos-latest` runs macOS 26. A
  bottle built on Sequoia has been seen poured on Tahoe, so Homebrew does use an
  older bottle on a newer macOS, but its documentation does not describe this. The
  reverse, a bottle built on a newer macOS than the user's, is expected not to be
  used, which means a source build.
- **macOS Intel:** no bottle, so a source build.

## Rollback: frozen formulae

The aim: when release X misbehaves, a user returns to the previous release P with
one command. At each release the current formula is copied to `enkaidu@P.rb`, and
only that one frozen copy is kept (`scripts/freeze_previous.sh`).

Three choices shape it:

1. **The frozen formula needs its own bottles.** The formula name is part of the
   bottle's file name, and the tarball's top folder is `enkaidu/0.9.17/`, which a
   formula called `enkaidu@0.9.17` cannot use. So the copy has its bottle block
   removed, and CI builds new bottles for it in the release PR.
2. **It is keg-only.** `brew style` rejects `conflicts_with` in a versioned
   formula (`FormulaAudit/Conflicts`) and asks for `keg_only :versioned_formula`.
   This applies in every tap. The separate audit that requires `keg_only` is
   limited to homebrew-core, but the style rule is not, and an earlier version of
   this design that used `conflicts_with` failed CI on it. The cost: after
   installing the frozen formula the user must run `brew link --force`.
3. **`enkaidu.rb` names the frozen formula** with `conflicts_with "enkaidu@P"`.
   Homebrew links a keg-only versioned formula automatically when it is installed
   on request and no sibling is installed (`auto_link_versioned_keg_only?` in
   `formula_installer.rb`). In CI the frozen formula is installed first, on a clean
   runner, so it is linked; installing `enkaidu` then fails with "Could not
   symlink bin/enkaidu ... belongs to enkaidu@P". test-bot unlinks everything in
   the tested formula's `conflicts` list before building it, so declaring the
   conflict on the current formula fixes this. The style rule against
   `conflicts_with` applies only to versioned formulae, so `enkaidu.rb` may carry it.
   Newer Homebrew also unlinks related versioned formulae by itself when linking
   (`Homebrew::Unlink.unlink_link_overwrite_formulae`), which would make the line
   redundant; the CI run that failed did not do this. Which release added it is
   unchecked.

Limits:

- The rollback is the old **source**, built again today with current dependencies.
  It is not the identical binary that shipped. It cures breakage caused by new
  Enkaidu code, not breakage caused by a changed library.
- Only one previous release is kept. Older bottles remain on the Releases page and
  older formulae in git history, but installing them is manual.
- Release PRs build two formulae per runner, so they take roughly twice as long.

## Watch-list

- **`macos-latest` is a rolling alias.** It moved to macOS 26 in June 2026. When
  it moves again, new bottles carry the new OS name and users on the previous
  macOS lose the prebuilt binary. To keep both, add a pinned runner for the older
  macOS next to `macos-latest` (confirm the label in GitHub's runner-images
  documentation first). GitHub announced an Xcode 27 image running macOS 27, on
  arm64 only, in October 2026.
- **Renamed or new libraries.** `brew linkage --test` fails when the binary links
  a library that is not declared. Moving from `openssl@3` to `openssl@4` caused it
  once; expect it again at the next major version.
- **A dependency without a bottle** on a runner stops that runner's bottle from
  being built. This is what makes macOS Intel fragile.
- **The `install` recipe** works around the app's `shards` post-install step
  (`mime_map` code generation is run by hand). Revisit it if the app's build
  changes.

## Open items

Delete this section once confirmed. The frozen-formula path has not yet run in CI.
The first release that uses it should confirm:

1. `brew pr-pull` publishes bottles for `enkaidu@P`. Homebrew's documentation does
   not say how an `@` in a formula name appears in the bottle URL and asset name.
2. With `conflicts_with "enkaidu@P"` in `enkaidu.rb`, test-bot builds both formulae
   on all three runners. This is derived from Homebrew's source, not yet run.
3. `brew audit` accepts `keg_only :versioned_formula` in this tap (`brew style` already does).
4. The commands in the README's "Rolling back" section work on macOS and on Linux.

If the first of these fails, release without the frozen formula (see the README's
troubleshooting table) and fix it separately.
