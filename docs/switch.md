# wktrees switch

Switch to a worktree; create if needed.

Worktrees are addressed by branch name; paths are computed from a configurable template. Unlike `git switch`, this navigates between worktrees rather than changing branches in place.

## Examples

```console
$ wktrees switch feature-auth           # Switch to worktree
$ wktrees switch -                      # Previous worktree (like cd -)
$ wktrees switch --create new-feature   # Create new branch and worktree
$ wktrees switch --create hotfix --base production
```

## Creating a branch

The `--create` flag creates a new branch from `--base` — the default branch unless specified. Without `--create`, the branch must already exist. Switching to a remote branch (e.g., `wktrees switch feature` when only `origin/feature` exists) creates a local tracking branch.

## Creating worktrees

If the branch already has a worktree, `wktrees switch` changes directories to it. Otherwise, it creates one:

1. Runs [pre-switch hooks](hook.md#hook-types), blocking until complete
2. Creates worktree at configured path
3. Switches to new directory
4. Runs [pre-start hooks](hook.md#hook-types), blocking until complete
5. Spawns [post-start](hook.md#hook-types) and [post-switch hooks](hook.md#hook-types) in the background

```console
$ wktrees switch feature                        # Existing branch → creates worktree
$ wktrees switch --create feature               # New branch and worktree
$ wktrees switch --create fix --base release    # New branch from release
$ wktrees switch --create temp --no-hooks       # Skip hooks
```

## Shortcuts

| Shortcut | Meaning |
|----------|---------|
| `^` | Default branch (`main`/`master`) |
| `@` | Current branch/worktree |
| `-` | Previous worktree (like `cd -`) |

```console
$ wktrees switch -                           # Back to previous
$ wktrees switch ^                           # Default branch worktree
$ wktrees switch --create fix --base=@       # Branch from current HEAD
```

## Interactive picker

When called without arguments, `wktrees switch` opens an interactive TUI picker (powered by Bubble Tea) to browse and select worktrees.

**Keybindings:**

| Key | Action |
|-----|--------|
| `↑`/`↓` or `j`/`k` | Navigate worktree list |
| `/` | Filter worktrees |
| `Enter` | Switch to selected worktree |
| `c` | Create new worktree from filter text |
| `q` or `Esc` | Quit |

## Path template override

Override the worktree path template for a single switch:

```console
$ wktrees switch --create temp --path-template "/tmp/{{ branch | sanitize }}"
```

## See also

- [`wktrees list`](list.md) — View all worktrees
- [`wktrees remove`](remove.md) — Delete worktrees when done
- [`wktrees merge`](merge.md) — Integrate changes back to the default branch
- [Configuration](config.md) — Worktree path template setup
