# wktrees step

Individual workflow steps that can be composed into scripts or CI pipelines. The building blocks of `wktrees merge`.

## Steps

| Step | Description |
|------|-------------|
| `commit` | Generate and create a conventional commit (uses LLM if configured) |
| `diff` | Show changes against the default branch |
| `squash` | Squash commits on current branch |
| `rebase` | Rebase current branch onto target |
| `push` | Push current branch to remote |
| `for-each` | Run a command on every worktree |
| `eval` | Evaluate template expressions |
| `prune` | Prune stale worktree metadata |
| `copy-ignored` | Copy gitignored files between worktrees |
| `promote` | Exchange branches between two worktrees |
| `relocate` | Move a worktree to a new path |
| `tether` | Attach/detach worktree from its tracking branch |
| `statusline` | Print a single-line status for shell prompts |

## Examples

```console
$ wktrees step commit                              # Generate conventional commit
$ wktrees step commit --message "fix: resolve bug" # Custom message
$ wktrees step commit --all                        # Stage all changes first
$ wktrees step diff                                # Show diff vs default branch
$ wktrees step squash                              # Squash branch commits
$ wktrees step rebase                              # Rebase onto default branch
$ wktrees step push                                # Push to remote
$ wktrees step for-each 'npm test'                 # Run tests in every worktree
$ wktrees step copy-ignored                        # Copy .env files etc.
$ wktrees step statusline                          # Shell prompt status
```

## Template variables

The `for-each` and `eval` steps support template variables:

| Variable | Description |
|----------|-------------|
| `{{ branch }}` | Branch name |
| `{{ worktree_path }}` | Absolute worktree path |
| `{{ repo_path }}` | Repository root path |
| `{{ repo }}` | Repository directory name |

## Commit message generation

`wktrees step commit` can use an LLM to generate conventional commit messages. Configure in `~/.config/worktrees/config.toml`:

```toml
[commit.generation]
command = "llm -m haiku"
```

See [LLM Commits](llm-commits.md) for setup with Claude Code, llm, or other backends.

## See also

- [`wktrees merge`](merge.md) — Full merge pipeline using these steps
- [Configuration](config.md) — LLM commit setup
- [Hooks](hook.md) — Pre-commit hook integration
