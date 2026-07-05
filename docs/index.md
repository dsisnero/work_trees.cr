# wktrees Documentation

wktrees is a CLI for Git worktree management, designed for parallel AI agent workflows. It is a Crystal port of [worktrunk](https://github.com/max-sixty/worktrunk) (Rust, v0.51.0).

Worktrees let you check out multiple branches simultaneously in separate directories, sharing a single `.git` repository. wktrees adds directory switching, hooks, commit generation, and an interactive picker on top of `git worktree`.

## Getting started

```bash
# Install shell integration (required for directory switching)
wktrees shell install

# Switch to existing worktree or create one
wktrees switch feature-branch

# Create a new branch and worktree
wktrees switch --create new-feature

# Open interactive TUI picker
wktrees switch

# List all worktrees
wktrees list
```

## Commands

| Command | Description |
|---------|-------------|
| [`wktrees switch`](switch.md) | Switch to or create worktrees |
| [`wktrees list`](list.md) | List worktrees with status |
| [`wktrees merge`](merge.md) | Commit, squash, rebase, merge |
| [`wktrees remove`](remove.md) | Remove worktrees |
| [`wktrees config`](config.md) | Configure wktrees |
| [`wktrees hook`](hook.md) | Hook lifecycle and types |
| [`wktrees step`](step.md) | Single-step commands for scripting |

## Guides

| Guide | Description |
|-------|-------------|
| [Configuration](config.md) | User and project config, worktree path templates, shell integration |
| [Hooks](hook.md) | Automation at worktree lifecycle points |
| [FAQ](faq.md) | Common questions and troubleshooting |
| [LLM Commits](llm-commits.md) | AI-generated commit messages |
| [Tips & Patterns](tips.md) | Workflows and best practices |

## Developer docs

| Doc | Description |
|-----|-------------|
| [Architecture](architecture.md) | Source tree layout, design decisions |
| [Development](development.md) | Coding guidelines, workflow |
| [Testing](testing.md) | Test infrastructure |
