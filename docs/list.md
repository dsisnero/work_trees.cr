# wktrees list

List worktrees with status.

## Examples

```console
$ wktrees list                    # Basic list
$ wktrees list --full             # Full status with diffs and CI
$ wktrees list --branches         # Include branches without worktrees
$ wktrees list --format=json      # Machine-readable JSON output
```

## Status symbols

| Symbol | Meaning |
|--------|---------|
| `·` | Clean (no uncommitted changes) |
| `M` | Modified tracked files |
| `?` | Untracked files |
| `D` | Deleted tracked files |
| `^` | Default branch (upstream tracking) |
| `+` | Ahead of upstream |
| `↓` | Behind upstream |
| `⇡` | Unpushed commits |
| `⇣` | Unpulled commits |
| `✗` | Merge conflicts |

## See also

- [`wktrees switch`](switch.md) — Switch to a worktree
- [`wktrees remove`](remove.md) — Remove a worktree
