# wktrees config

Manage user & project configuration. Includes shell integration, hooks, worktree path templates, and saved state.

## Quick start

Install shell integration (required for directory switching):

```console
$ wktrees shell install
```

Create user config file:

```console
$ wktrees config create
```

Create project config file (`.config/wt.toml`) for hooks:

```console
$ wktrees config create --project
```

Show current configuration:

```console
$ wktrees config show
```

## Configuration files

| File | Location | Contains | Committed & shared |
|------|----------|----------|--------------------|
| **User config** | `~/.config/worktrees/config.toml` | Worktree path template, LLM commit configs, command settings, user hooks, approved commands | No |
| **Project config** | `.config/wt.toml` | Project hooks, dev server URL | Yes |

**User config** — personal preferences:

```toml
# ~/.config/worktrees/config.toml
worktree-path = "{{ repo_path }}/../{{ repo }}.{{ branch | sanitize }}"

[commit.generation]
command = "llm -m haiku"
```

**Project config** — shared team settings:

```toml
# .config/wt.toml
[pre-start]
deps = "npm ci"

[pre-merge]
test = "npm test"
```

## Worktree path template

Controls where new worktrees are created. Defined in user config (`worktree-path`) and can be overridden per-project or with `--path-template`.

### Template variables

| Variable | Description | Example |
|----------|-------------|---------|
| `{{ repo_path }}` | Absolute path to the repository root | `/Users/me/code/myproject` |
| `{{ repo }}` | Repository directory name | `myproject` |
| `{{ branch }}` | Raw branch name | `feature/auth` |
| `{{ branch \| sanitize }}` | Filesystem-safe: `/` and `\` become `-` | `feature-auth` |

### Examples

For a repo at `~/code/myproject`, branch `feature/auth`:

**Default — sibling directory** (`~/code/myproject.feature-auth`):

```toml
worktree-path = "{{ repo_path }}/../{{ repo }}.{{ branch | sanitize }}"
```

**Inside the repository** (`~/code/myproject/.worktrees/feature-auth`):

```toml
worktree-path = "{{ repo_path }}/.worktrees/{{ branch | sanitize }}"
```

**With home directory** (`~/worktrees/myproject.feature-auth`):

```toml
worktree-path = "~/worktrees/{{ repo }}.{{ branch | sanitize }}"
```

**In a temp directory** (`/tmp/myproject.feature-auth`):

```toml
worktree-path = "/tmp/{{ repo }}.{{ branch | sanitize }}"
```

**Plain branch name** (`~/code/feature-auth`):

```toml
worktree-path = "{{ repo_path }}/../{{ branch | sanitize }}"
```

**Per-project override** in `.config/wt.toml`:

```toml
worktree-path = "~/projects/{{ repo }}.{{ branch | sanitize }}"
```

Project config overrides user config. Use `wktrees config show --full` to see the resolved template.

### Template filters

| Filter | Input | Output |
|--------|-------|--------|
| `branch \| sanitize` | `feature/auth` | `feature-auth` |

The `sanitize` filter replaces `/`, `\`, and other filesystem-unsafe characters with `-`.

## Shell integration

Shell integration wraps the `wktrees` binary to handle directory changes. A child process cannot change its parent's working directory, so wktrees writes the target path to a temp file and the shell wrapper reads it and runs `cd`.

Install with:

```console
$ wktrees shell install
```

Or eval directly in your shell config (`.zshrc`, `.bashrc`, `config.fish`):

```sh
eval "$(wktrees shell init zsh)"
```

Supported shells: `bash`, `zsh`, `fish`, `nushell`, `powershell`.

## Commit message generation

wktrees can generate conventional commit messages using an LLM:

```toml
[commit.generation]
command = "llm -m haiku"
```

Supported backends: `claude`, `codex`, `llm`, `aichat`, or any command that reads a diff on stdin and writes a commit message to stdout.

See [LLM Commits](llm-commits.md) for detailed setup.

## Hook approvals

Project hooks and project aliases prompt for approval on first run. Pre-approve commands to skip prompts:

```console
$ wktrees config approvals add
```

In CI/CD, use `--yes` / `-y` for one-shot bypass:

```console
$ wktrees merge --yes
```

## Saved state

wktrees stores per-repo state in git config under the `worktrees.*` namespace:

```console
$ wktrees config state show    # List all saved state
$ wktrees config state clear   # Clear all saved state
```

State includes previous branch (for `wktrees switch -`), cached default branch, and hook approval records.
