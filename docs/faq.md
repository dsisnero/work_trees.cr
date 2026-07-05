# FAQ

## What does wktrees do?

wktrees is a CLI for managing Git worktrees. Worktrees let you check out multiple branches simultaneously in separate directories, sharing a single `.git` repository. wktrees adds directory switching, hooks, commit generation, and an interactive picker on top of `git worktree`.

## How is this different from `git worktree`?

`git worktree add` creates a worktree but doesn't help you organize, navigate, or automate them. wktrees provides:

- **Directory switching** — `wktrees switch <branch>` changes your shell's working directory (via shell integration)
- **Path templates** — Configure where worktrees live (sibling dirs, `.worktrees/`, etc.)
- **Hooks** — Automate `npm install`, test runs, dev server startup
- **Interactive picker** — Browse and filter worktrees in a TUI
- **LLM commits** — AI-generated conventional commit messages
- **Status display** — See dirty/clean, ahead/behind, and CI status at a glance

## What files does wktrees create?

- Worktree directories at the configured path
- `.git/wt/` — Per-worktree state (logs, markers)
- `~/.config/worktrees/config.toml` — User configuration
- `.config/wt.toml` — Project hooks (team-shared, committed to git)
- `~/.config/worktrees/approvals.toml` — Hook pre-approvals

## What can wktrees delete?

- Worktree directories (via `wktrees remove`)
- Branches (via `wktrees remove`, unless `--no-delete-branch`)
- Stale directories at the worktree path (via `--clobber`)

wktrees never deletes the main worktree or uncommitted work without flags.

## Why isn't `wktrees switch` changing directories?

Shell integration is required. A child process can't change its parent's working directory, so wktrees writes the target path to a temp file and the shell wrapper reads it and runs `cd`.

```console
$ wktrees shell install    # Install shell integration
```

Or eval directly:

```sh
eval "$(wktrees shell init zsh)"   # Add to ~/.zshrc
```

Run `type wktrees` — it must say "shell function", not a binary path.

## Where are worktrees created?

The default template creates sibling directories:

```
{{ repo_path }}/../{{ repo }}.{{ branch | sanitize }}
```

For a repo at `~/code/myproject` and branch `feature/auth`, this creates `~/code/myproject.feature-auth`.

See [Configuration](config.md#worktree-path-template) to customize.

## How do I set up LLM commit messages?

Install an LLM CLI (`llm`, `claude`, `codex`, `aichat`), then configure:

```toml
[commit.generation]
command = "llm -m haiku"
```

See [LLM Commits](llm-commits.md) for detailed setup with each backend.

## Why do hooks ask for approval?

Project hooks run arbitrary commands from a repo you may have just cloned. The approval prompt is a security gate. Pre-approve with:

```console
$ wktrees config approvals add
```

Or bypass for one invocation with `--yes`:

```console
$ wktrees merge --yes
```

## How do I skip hooks?

```console
$ wktrees switch --create temp --no-hooks
```

## I moved my worktree directory. How do I fix it?

Use `wktrees step relocate`:

```console
$ wktrees step relocate <branch> <new-path>
```

## How do I copy gitignored files between worktrees?

```console
$ wktrees step copy-ignored
```

This copies `.env`, `node_modules/.cache`, and other gitignored files from the source worktree to the current one. Configure which files to copy in user config.
