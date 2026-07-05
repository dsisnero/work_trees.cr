# wktrees remove

Remove a worktree and optionally delete its branch.

## Examples

```console
$ wktrees remove feature-branch       # Remove worktree and delete branch
$ wktrees remove --no-delete-branch   # Remove worktree, keep branch
$ wktrees remove -f                   # Force remove dirty worktree
$ wktrees remove -D                   # Force delete branch (even if unmerged)
```

## Safety

- Cannot remove the current worktree (switch away first)
- Warns if the branch is not merged into the default branch
- Uses `--force` (`-f`) to remove worktrees with uncommitted changes
- Uses `--force-delete` (`-D`) to delete unmerged branches

## Hooks

- `pre-remove` hooks run before removal (blocking)
- `post-remove` hooks run after removal (background)

See [Hooks](hook.md) for hook configuration.

## See also

- [`wktrees list`](list.md) — View all worktrees
- [`wktrees switch`](switch.md) — Create and switch worktrees
