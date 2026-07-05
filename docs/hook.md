# wktrees hook

Shell commands that run at key points in the worktree lifecycle. Hooks automate dependency installs, builds, tests, and notifications.

## Hook types

| Hook | When | Blocking | Typical use |
|------|------|----------|-------------|
| `pre-start` | Before worktree creation | Yes | Install dependencies, validate environment |
| `post-start` | After worktree creation | No | Start dev servers, notify |
| `pre-switch` | Before switching worktrees | No | Save editor state |
| `post-switch` | After switching worktrees | No | Reload terminal, sync state |
| `pre-commit` | Before commit (via `wktrees step commit`) | Yes | Lint, type-check |
| `pre-merge` | Before merge (via `wktrees merge`) | Yes | Run tests |
| `post-merge` | After merge completes | No | Deploy, cleanup |
| `pre-remove` | Before worktree removal | Yes | Stop services, cleanup |
| `post-remove` | After worktree removal | No | Notify, archive logs |
| `post-create` | After `--create` branch creation | No | Scaffold files |

## Configuration

Hooks are defined in `.config/wt.toml` (project config) or `~/.config/worktrees/config.toml` (user config).

**Single command:**

```toml
pre-start = "npm install"
```

**Named hook:**

```toml
[pre-start]
deps = "npm install"
migrate = "npm run db:migrate"
```

**Multiple named hooks run concurrently** within a hook type (e.g., all `pre-start` hooks run in parallel). Sequential hooks must be chained: `"npm install && npm run build"`.

## Template variables

Hooks have access to template variables, same syntax as `worktree-path`:

| Variable | Available in | Description |
|----------|-------------|-------------|
| `{{ branch }}` | All hooks | Branch name |
| `{{ worktree_path }}` | All hooks | Absolute path to the worktree |
| `{{ repo_path }}` | All hooks | Absolute path to the repository root |
| `{{ repo }}` | All hooks | Repository directory name |
| `{{ base }}` | pre-merge, post-merge | Base/target branch name |

## Example project config

```toml
# .config/wt.toml

# Install dependencies when creating worktrees
[pre-start]
install = "npm install"
build = "npm run build"

# Tests must pass before merging
[pre-merge]
test = "npm test"
lint = "npm run lint"

# Cleanup on worktree removal
[pre-remove]
stop-server = "npm run dev:stop"

# Notify on worktree creation
[post-start]
notify = "echo 'Worktree {{ branch }} ready at {{ worktree_path }}'"
```

## Hook approvals

Project hooks prompt for approval on first run to prevent untrusted `wt.toml` files from executing commands silently:

```console
$ wktrees switch --create feature
  Project .config has pre-start hooks that need approval.
  Hook type: pre-start
  Allow and remember? [y/N]
```

Pre-approve hooks with:

```console
$ wktrees config approvals add
```

In CI/CD or trusted environments, bypass approvals with `--yes`:

```console
$ wktrees merge --yes
```

## Running hooks manually

```console
$ wktrees hook run pre-merge      # Run pre-merge hooks
$ wktrees hook show               # Display configured hooks
```

## See also

- [Configuration](config.md) — User and project config setup
- [`wktrees switch`](switch.md) — Hook execution during switch
- [`wktrees merge`](merge.md) — Hook execution during merge
