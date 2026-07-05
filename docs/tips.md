# Tips & Patterns

## Agent workflows

wktrees was designed for parallel AI agent workflows. Each agent gets its own worktree:

```console
$ wktrees switch --create feature-a -x claude -- 'Implement user registration'
$ wktrees switch --create feature-b -x claude -- 'Add email verification'
```

The `-x` flag hands off control to an AI agent after switching directories.

## Running commands across worktrees

Run a command on every worktree:

```console
$ wktrees step for-each 'npm install'
$ wktrees step for-each 'git fetch origin'
```

## Shell prompt integration

Add worktree status to your shell prompt with `wktrees step statusline`:

```sh
# ~/.zshrc / ~/.bashrc
export PROMPT_COMMAND='PS1="$(wktrees step statusline 2>/dev/null)"'
```

## Copying environment files

When creating a new worktree, copy `.env` and other gitignored files from an existing worktree:

```console
$ wktrees step copy-ignored
```

Configure which files to copy in user config:

```toml
[copy-ignored]
patterns = [".env", ".env.*", "node_modules/.cache"]
```

## Development server auto-start

Start a dev server automatically when switching to a worktree:

```toml
# .config/wt.toml
[post-switch]
dev-server = "npm run dev"
```

## CI integration

Run hooks in CI without approval prompts:

```console
$ wktrees merge --yes --no-push
```

## Multiple repos

wktrees associates worktrees with their parent repo via git's worktree metadata. Run `wktrees list` from any worktree to see all worktrees for that repo.

## Dotfile seeding

New worktrees only contain committed files. Use `pre-start` hooks to copy project-local configuration (linter settings, editor config, CI workflows):

```toml
# .config/wt.toml
[pre-start]
dotfiles = "./scripts/wktrees_copy_dotfiles.sh"
```

## Stale worktree cleanup

Staged removal runs cleanup in the background:

```console
$ wktrees remove old-feature
◎ Removing worktree for old-feature @ ~/code/myproject.old-feature
✓ Staged removal for worktree
  (cleanup runs in background)
```
