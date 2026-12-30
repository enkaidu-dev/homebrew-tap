# `enkaidu-dev` Tap for Homebrew

> Enkaidu itself is [here](https://github.com/enkaidu-dev/enkaidu)

## How do I install Enkaidu?

### Direct

```sh
brew install enkaidu-dev/tap/enkaidu
```

### Tap first

```sh
brew tap enkaidu-dev/tap
```

And then

```sh
brew install enkaidu
```

### Bundle

Or, in a `brew bundle` `Brewfile`:

```ruby
tap "enkaidu-dev/tap"
brew "enkaidu"
```

### Prebuilt or built from source?

Most installs download a prebuilt binary (a Homebrew "bottle"). Others compile
Enkaidu on the spot, which pulls in Crystal and Node and takes a while.

| Platform | Install |
|---|---|
| Linux, x86_64 or arm64, any distribution Homebrew supports | Prebuilt |
| macOS on Apple Silicon, at the version `macos-latest` runs (macOS 26 Tahoe today) | Prebuilt |
| macOS on Apple Silicon, newer than that | Prebuilt, seen working (Homebrew poured the older bottle) |
| macOS on Apple Silicon, older than that | Built from source (expected) |
| macOS on Intel | Built from source |

[DESIGN.md](DESIGN.md) explains why.

## Rolling back to the previous release

The previous release stays installable as `enkaidu@<version>`. Only the most
recent previous release is kept.

```sh
brew update
brew uninstall enkaidu
brew install enkaidu-dev/tap/enkaidu@0.9.18
```

The version above is an example. To see which one exists, look in the tap's
[Formula folder](https://github.com/enkaidu-dev/homebrew-tap/tree/main/Formula)
or run `ls "$(brew --repository enkaidu-dev/tap)/Formula"`.

To go forward again:

```sh
brew uninstall enkaidu@0.9.18
brew install enkaidu-dev/tap/enkaidu
```

The two releases conflict (both install `enkaidu`), so Homebrew refuses to install
one while the other is installed; that is why the current release is uninstalled
first. `brew upgrade` does not switch you back to the current release; use the
steps above.

## Releasing a new version

Notes for the maintainer. **X** is the new version, **P** the version that is
released now. Example: releasing 0.9.19 while 0.9.18 is current, X = 0.9.19 and
P = 0.9.18.

Repository layout:

| Path | What it is |
|---|---|
| `Formula/enkaidu.rb` | The current release; carries `conflicts_with "enkaidu@P"` |
| `Formula/enkaidu@P.rb` | The frozen previous release (written by the script) |
| `style_exceptions/versioned_formulae_conflicts_allowlist.json` | Names the frozen formula so `brew style` allows its `conflicts_with` (written by the script) |
| `scripts/freeze_previous.sh` | Creates the frozen formula |
| `.github/workflows/tests.yml` | Builds and tests bottles on every PR |
| `.github/workflows/publish.yml` | Publishes the bottles; you run it by hand with the PR number |

### The flow

Blue border: you. Green border: automation. Amber hexagon: a decision.

```mermaid
flowchart TD
    tag(["Tag release X in enkaidu-dev/enkaidu"]):::you
    branch["Create branch release/X in this repo"]:::you
    freeze["Run scripts/freeze_previous.sh<br/>freezes the current release as enkaidu@P"]:::you
    bump["Edit Formula/enkaidu.rb:<br/>new url and sha256"]:::you
    pr["Push the branch and open a PR"]:::you
    ci["tests.yml builds every formula in the PR<br/>on ubuntu, ubuntu-arm and macos-latest"]:::auto
    green{{"All three runners green?"}}:::gate
    fix["Fix the cause and push again"]:::you
    run["Run the brew pr-pull workflow on main<br/>with the PR number"]:::you
    pub["publish.yml runs brew pr-pull:<br/>uploads bottles to GitHub Releases,<br/>writes bottle blocks, pushes to main"]:::auto
    ok{{"pr-pull succeeded?"}}:::gate
    retry["Fix the cause"]:::you
    done(["main has enkaidu X and enkaidu@P, both bottled"]):::auto

    tag --> branch --> freeze --> bump --> pr --> ci --> green
    green -- no --> fix --> ci
    green -- yes --> run --> pub --> ok
    ok -- no --> retry --> run
    ok -- yes --> done

    classDef you stroke:#2563eb,stroke-width:2px
    classDef auto stroke:#16a34a,stroke-width:2px
    classDef gate stroke:#d97706,stroke-width:3px
```

### Checklist

1. **Tag and publish X** in `enkaidu-dev/enkaidu`. The formula downloads that
   tag's tarball.

2. **Branch from an up-to-date `main`.** Never commit to `main`: the PR is what
   triggers the builds.

   ```sh
   git switch main && git pull
   git switch -c release/X
   ```

3. **Freeze the current release**, before touching `enkaidu.rb`:

   ```sh
   scripts/freeze_previous.sh
   git add Formula && git commit -m "Freeze enkaidu@P"
   ```

   The script also adds `conflicts_with "enkaidu@P"` to `enkaidu.rb` (replacing
   the previous release's line) and writes the style allowlist. CI needs both, see
   [DESIGN.md](DESIGN.md). It refuses to run on `main`, if `enkaidu@P.rb` already exists, or if `enkaidu.rb`
   has uncommitted edits. It deletes older `enkaidu@*.rb` files; pass
   `--keep-older` to keep them.

4. **Point `Formula/enkaidu.rb` at X.** Change the version in `url`, then paste
   the checksum printed by `ops sum` into `sha256`. Leave the `bottle do` block
   as it is: `pr-pull` rewrites it.

5. **Commit, push, open the PR** against `main`:

   ```sh
   git commit -am "Release X with bottle"
   git push -u origin release/X
   ```

6. **Wait for `tests.yml`.** All three jobs (`ubuntu-latest`,
   `ubuntu-24.04-arm`, `macos-latest`) must be green. Each builds both
   `enkaidu` and `enkaidu@P`, so expect roughly double the old build time.

7. **Publish**, and only after step 6. In GitHub: Actions, `brew pr-pull`,
   Run workflow, branch `main`, then enter the PR number. Optionally enter the PR's
   latest commit SHA, so that publishing stops if the PR has changed. Or:

   ```sh
   gh workflow run publish.yml -f pull_request=<number>
   ```

8. **Check the result.** The `brew pr-pull` run is green; after
   `git switch main && git pull` the bot's commits have added bottle blocks to
   both formulae; this repo's Releases page has a new release for each.

9. **Smoke-test** on a machine that has the tap:

   ```sh
   brew update && brew upgrade enkaidu && enkaidu --help
   brew uninstall enkaidu && brew install enkaidu-dev/tap/enkaidu@P && enkaidu --help
   brew uninstall enkaidu@P && brew install enkaidu-dev/tap/enkaidu
   ```

   Watch that each install downloads a bottle instead of compiling.

Before pushing changes to the script, check it the way CI does:

```sh
brew style --fix scripts/freeze_previous.sh
```

### What the freeze script does

```mermaid
flowchart TD
    start(["scripts/freeze_previous.sh"]):::you
    onmain{{"On the main branch?"}}:::gate
    read["Read version P from the url line<br/>of Formula/enkaidu.rb"]:::auto
    exists{{"Formula/enkaidu@P.rb already exists?"}}:::gate
    dirty{{"Formula/enkaidu.rb has uncommitted edits?"}}:::gate
    abort(["Stop with an error, change nothing"]):::stop
    copy["Write Formula/enkaidu@P.rb:<br/>class EnkaiduATP, no bottle block,<br/>conflicts_with enkaidu"]:::auto
    conf["Formula/enkaidu.rb:<br/>set conflicts_with enkaidu@P"]:::auto
    allow["Write the style_exceptions allowlist<br/>naming the frozen formula"]:::auto
    prune["Delete older Formula/enkaidu@*.rb<br/>unless --keep-older"]:::auto
    next(["You set the new url and sha256, then commit"]):::you

    start --> onmain
    onmain -- yes --> abort
    onmain -- no --> read --> exists
    exists -- yes --> abort
    exists -- no --> dirty
    dirty -- yes --> abort
    dirty -- no --> copy --> conf --> prune --> allow --> next

    classDef you stroke:#2563eb,stroke-width:2px
    classDef auto stroke:#16a34a,stroke-width:2px
    classDef gate stroke:#d97706,stroke-width:3px
    classDef stop stroke:#dc2626,stroke-width:2px
```

Before and after, for P = 0.9.18:

| | Before | After |
|---|---|---|
| `Formula/enkaidu.rb` | version 0.9.18, bottle block | same, plus `conflicts_with "enkaidu@0.9.18"` |
| `Formula/enkaidu@0.9.18.rb` | does not exist | class `EnkaiduAT0918`, no bottle block, `conflicts_with "enkaidu"` |
| `style_exceptions/...allowlist.json` | may not exist | `["enkaidu@0.9.18"]` |
| `Formula/enkaidu@<older>.rb` | may exist | deleted |

### When something goes wrong

| Symptom | Cause and fix |
|---|---|
| `pr-pull` fails, "no artifacts" | Run before CI finished. Wait for green, then run it again. |
| "GitHub restricts `pull_request_target`" | `publish.yml` on `main` is the old label-triggered version. It must use `workflow_dispatch`. |
| `has unbottled dependencies, so a bottle will not be built` | A `depends_on` formula has no bottle for that runner's OS and architecture. The log does not say which; check each with `brew info`. |
| `brew linkage --test` fails with "Indirect dependencies with linkage" | The binary links libraries that are not declared. Add a `depends_on` for each one listed (this is how `openssl@4` and `zlib-ng-compat` got there). It returns whenever Homebrew moves a library to a new major version. |
| Pushed to `main` by mistake | `git revert <sha>`, push, then redo it from a branch. |
| The frozen formula fails in CI or in `pr-pull` | Release without it: delete `Formula/enkaidu@P.rb`, push, and sort out the freeze afterwards. |
| The script refuses | It says why: on `main`, already frozen, or `enkaidu.rb` already edited. |
| `brew style` says versioned formulae should not use `conflicts_with` | `style_exceptions/versioned_formulae_conflicts_allowlist.json` is missing or does not list `enkaidu@P`. Rerun the script or add the name by hand. |
| `brew audit` says "Formula enkaidu@P should also have a conflict declared with enkaidu" (or the reverse) | Audit wants each side to declare the conflict. Both `conflicts_with` lines must be present: `enkaidu@P` names `enkaidu`, and `enkaidu` names `enkaidu@P`. |
| Install of `enkaidu` fails with "Could not symlink bin/enkaidu ... belongs to enkaidu@P" | `enkaidu.rb` lacks `conflicts_with "enkaidu@P"` (or names the wrong version). test-bot only unlinks the frozen formula if the current one declares the conflict. |
| `brew style` fails on `scripts/freeze_previous.sh` | The tap lints scripts with ShellCheck (all optional checks on) and `shfmt`. Use `[[ ]]` for tests, braces on every variable (`${x}`), a function's `{` on its own line, and a newline at end of file. `brew style --fix scripts/freeze_previous.sh` applies the formatting. The rules change as Homebrew updates. |

More background, and why the rollback is built this way: [DESIGN.md](DESIGN.md).
