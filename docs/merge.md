# wktrees merge

Integrate changes from a worktree branch back to the default branch.

Merges the current branch into the default branch unless `--reverse` flips the direction.

## Steps

`wktrees merge` runs a pipeline of steps, each configurable or skippable:

1. **commit** — Auto-commit uncommitted changes (uses LLM if configured)
2. **diff** — Show the diff to be merged
3. **squash** — Optionally squash commits into one
4. **rebase** — Rebase onto the target branch
5. **switch** — Switch to the target worktree
6. **merge** — Fast-forward merge into the target
7. **push** — Optionally push to remote

## Examples

```console
$ wktrees merge                    # Merge current branch to default
$ wktrees merge --reverse          # Merge default into current branch
$ wktrees merge --no-push          # Skip push step
$ wktrees merge --no-squash        # Skip squash step
$ wktrees merge --message "fix: resolve login timeout"
```

## Hooks

- `pre-merge` hooks run before merge starts (blocking)
- `post-merge` hooks run after merge completes (background)

See [Hooks](hook.md) for hook configuration.

## See also

- [`wktrees switch`](switch.md) — Create and switch worktrees
- [`wktrees step`](step.md) — Run individual merge steps
- [Hooks](hook.md) — Pre/post merge hook configuration
