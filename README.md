# devshell

[![AI:W WRITE][ai-w]][0rwx][^ai]

My dev shell for every project, with my git hooks, packaged as a Nix flake. A
project takes it as an input instead of spelling the setup out, and gets:

- a dev shell with interactive bash, the commands behind the hooks below, prek
  and treefmt, plus its own tools, which installs the hooks `prek.toml` asks for
  on entering;
- `nix fmt` and a formatting check in `nix flake check`, through treefmt-nix:
  mdformat, nixfmt, taplo, and shfmt for `.envrc`.

## Use

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    devshell = {
      url = "github:fdnt7/devshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { self, nixpkgs, devshell }:
    devshell.lib.mkOutputs { inherit self nixpkgs; } (pkgs: {
      packages = [ pkgs.cargo pkgs.rustc ];
    });
}
```

The function's result may also set `treefmt`, a treefmt-nix module added to the
defaults, and anything `mkShell` takes, such as `env`. Pass `systems` beside
`self` and `nixpkgs` for more than `x86_64-linux`.

Pick the hooks in `prek.toml`:

```toml
default_install_hook_types = ["pre-commit", "commit-msg"]
default_stages = ["pre-commit"]

# Their commands come from the dev shell.
[[repos]]
repo = "https://github.com/fdnt7/devshell"
rev = "<commit>"
hooks = [
  { id = "ai-disclosure" },
  { id = "ascii-only" },
  { id = "cog-verify" },
  { id = "commit-msg-length" },
  { id = "treefmt" },
  { id = "typos" },
  { id = "typos-commit-msg" },
]
```

Add `.envrc` (`use flake`), and `typos.toml`, `ascii-only.toml` or
`ai-disclosure.toml` when the project needs exceptions. Then, once:
`direnv allow`.

Entering the shell runs `prek install`, which installs the git hooks, or
refreshes them after a flake update: they run prek by its store path, which goes
stale. A git hook the project had of its own is kept as `<hook>.legacy`, and
still runs.

The flake input decides which version of the commands runs, and `rev` only which
hooks are listed. `nix flake update devshell` brings in changes made here;
`prek autoupdate` is needed only when a hook is added, renamed, or runs another
command.

## Hooks

| Hook                | Stage      | What it checks                                                                      |
| ------------------- | ---------- | ----------------------------------------------------------------------------------- |
| `ai-disclosure`     | commit-msg | An `Assisted-by` trailer per AI tool used, or a declaration that none was           |
| `ascii-only`        | pre-commit | No non-ASCII characters, except those an allowlist opts in                          |
| `cog-verify`        | commit-msg | A Conventional Commits message, by `cog.toml` if there is one                       |
| `commit-msg-length` | commit-msg | A subject of at most 50 characters, a blank line after it, and a body wrapped at 72 |
| `treefmt`           | pre-commit | No file that the repository's treefmt would change, or neither formats nor excludes |
| `typos`             | pre-commit | No spelling mistakes, by `typos.toml`, reported but not fixed                       |
| `typos-commit-msg`  | commit-msg | The same, for the commit message                                                    |

### `ai-disclosure`

AI use is disclosed the way [nixpkgs asks for it][nixpkgs-ai]: one trailer per
tool, with the tool and the model, at the end of the message. nixpkgs' policy
also sets the scope, such as autocompletion of boilerplate not counting.

```
Assisted-by: Claude Code (Claude Opus 5.5)
```

Like nixpkgs, a commit that used no AI needs no trailer; unlike it, the hook
won't let one go by unnoticed. It refuses a commit without `Assisted-by` until
its author declares that no AI was used, either way:

- ending the message with `Assisted-by: none`, which stays in the history;
- committing with `ASSISTED_BY=none` in the environment, such as
  `ASSISTED_BY=none git commit`.

It's an honour system: nobody can forget to disclose, and declaring none falsely
breaks the policy. From the commit that adds the hook on, then, a commit without
a trailer declares that no AI was used, and before it, says nothing either way.
A project adopting the hook should say so, naming that commit, as this
repository does.[^ai]

A declaration of none counts only from outside an agent. Inside one, the hook
asks for a trailer naming a tool, even for an empty commit or a clean merge. It
knows an agent by a variable it sets in its shell; only Claude Code's,
`CLAUDECODE` and `AI_AGENT`, are built in, and other agents count as people
until their variables are added to `agent-env`, below. Anything run in an
agent's shell carries them, including a command you type through Claude Code's
`!`: commit from your own terminal to declare none.

A project where AI writes none of the work can declare it in public, with a
badge in its README: [0rwx] for `AI:0` or `AI:R`, or [brainmade], which 0rwx
files under `AI:R`. Each committer then declares once instead of per commit: the
first commit without a trailer is refused, and committing it with
`ASSISTED_BY=none` agrees to the badge, after which a commit of theirs without a
trailer declares no AI. The agreement is kept in the clone's git config, under
`ai-disclosure.agreed`, as the committer's email and the badge, so another
person, or a changed badge, is asked again. `Assisted-by: none` still declares
for a single commit, without agreeing.

A trailer naming a tool, or a commit from an agent, contradicts the badge and
fails until one of them changes.

The hook reads the README being committed, at the repository root, and knows a
badge by its image's URL where an image is embedded, in Markdown, HTML or
reStructuredText; a mention in prose doesn't count. 0rwx's images count wherever
they're hosted, by their file names such as `AI-0-light.svg`. brainmade's plain
names count only from `brainmade.org`, or as its shields.io badge. A shields.io
badge counts for 0rwx when its text names a level in 0rwx's words: `AI` and the
level as label and message, such as `AI-ZER0` or `AI-READ`, a code such as
`AI:0`, or the level's label, such as `HAND MADE`. A badge for `AI:W` or `AI:X`
beside them cancels the declaration.

Commits bringing no new content need no declaration:

- a merge that git resolved by itself; resolving conflicts, or editing the
  result, does need one;
- a change to the message alone, such as `git commit --amend` or a reword in
  `git rebase -i`, as long as it keeps HEAD's `Assisted-by` trailers. A new
  empty commit after an AI-assisted one is told apart from this only by
  declaring none.

`git rebase`, `git cherry-pick` and `git revert` don't run the hook; the commits
they copy keep their trailers. That includes conflicts resolved along the way:
an AI resolving them goes unasked, so amend its trailer in by hand.

The hook judges the commit being made, from the index and the merge in progress,
so it can't be run over commits that already exist, such as in CI: each would
look like a change to the message alone.

`Co-authored-by` stays for people. One that credits a known agent fails, since
agents often add themselves there by default, and forges then show the agent as
an author of every commit. Agents are told apart by email, not name, since a
person can be named Claude. The hook knows Claude Code, Cursor, GitHub Copilot
and any GitHub App bot (`[bot]@users.noreply.github.com`).

Add agents with an `ai-disclosure.toml` at the repository root: emails, each
matched case-insensitively anywhere in a `Co-authored-by` trailer, and variables
set in an agent's shell:

```toml
agent-emails = ["agent@example.com"]
agent-env = ["SOME_AGENT"]
```

To keep it elsewhere, pass its path:

```toml
hooks = [{ id = "ai-disclosure", args = ["--config", "path/to/ai-disclosure.toml"] }]
```

### `ascii-only`

Opt characters in with an `ascii-only.toml` at the repository root, pasting each
one as it is:

```toml
allowed = [
  "•", # bullet: in a tool's output quoted somewhere
  "\u00A0", # a character that does not show can be an escape
]
```

Each entry must be a single non-ASCII character. The config itself is exempt
from the check. To keep it elsewhere, pass its path:

```toml
hooks = [{ id = "ascii-only", args = ["--config", "path/to/ascii-only.toml"] }]
```

### `cog-verify`

cocogitto reads its configuration, such as extra commit types, from `cog.toml`,
so this flake packages it as nixpkgs has it. cocogitto has no official hook to
use instead.

### `commit-msg-length`

A body line may run past 72 characters when it can't be wrapped:

- a single word, such as a URL or a store path
- a trailer in the last paragraph, such as `Refs: <url>`

Comments and anything below the scissors line of `git commit --verbose` are not
checked, since git strips them.

### `treefmt`

The command is the repository's own treefmt wrapper, which [treefmt-nix] builds
from the default formatters in `lib/treefmt.nix` and the repository's own
additions. treefmt has no official hook to use instead.

A staged file that no formatter matches fails the hook too, so each new kind of
file gets a formatter, or an exclude that says it is left alone on purpose, in
the `treefmt` module:

```nix
{
  settings.global.excludes = [ "*.awk" ];
}
```

treefmt-nix already excludes some files, such as lock files and `.gitignore`.

### `typos`

typos reads all its configuration from `typos.toml`, so this flake packages it
as nixpkgs has it. The official hooks install typos with Python, Docker or Cargo
and fix mistakes in place; this one uses the typos on `PATH` and only reports
them. It checks the whole repository rather than the staged files, so the
excludes in `typos.toml` apply.

### `typos-commit-msg`

The same typos, on the message git passes the hook. That file sits under
`.git/`, so typos still finds the repository's `typos.toml`, but only its
`[default]` rules apply: the message has no file type. Commit messages tend to
quote hashes, which typos reads as words; ignore them there, for example:

```toml
[default]
extend-ignore-re = [
  # Short and full commit hashes, like "ba2846c"
  '\b[0-9a-f]{7,40}\b',
]
```

[^ai]: Commits disclose AI use from [`aea4f3d`][aea4f3d] on, by
    [ai-disclosure](#ai-disclosure); earlier ones don't say.

[0rwx]: https://0rwx.com/
[aea4f3d]: https://github.com/fdnt7/devshell/commit/aea4f3dc22af9b11921446ef8ffa4549c1e97f13
[ai-w]: https://img.shields.io/badge/AI-WRITE-grey?style=flat&logoSize=auto&labelColor=13171f
[brainmade]: https://brainmade.org/
[nixpkgs-ai]: https://github.com/NixOS/nixpkgs/blob/master/CONTRIBUTING.md#automationai-policy
[treefmt-nix]: https://github.com/numtide/treefmt-nix
