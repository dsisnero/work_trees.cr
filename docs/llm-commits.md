# LLM Commits

wktrees can generate conventional commit messages using an LLM. The LLM reads staged changes (diff) and outputs a commit message following the [Conventional Commits](https://www.conventionalcommits.org/) format.

## Supported backends

Any CLI that reads stdin and writes to stdout works:

| Backend | Command |
|---------|---------|
| [llm](https://github.com/simonw/llm) | `llm -m haiku` |
| [Claude Code](https://claude.ai) | `claude -p --model=haiku` |
| [OpenCode](https://github.com/anomalyco/opencode) | `codex` |
| [aichat](https://github.com/sigoden/aichat) | `aichat` |

## Setup

1. Install your preferred LLM CLI tool.

2. Add to `~/.config/worktrees/config.toml`:

```toml
[commit.generation]
command = "llm -m haiku"
```

3. Stage your changes and run:

```console
$ wktrees step commit
```

## How it works

1. `wktrees step commit` collects staged changes via `git diff --staged`
2. Passes the diff and a prompt to the configured LLM command via stdin
3. The LLM reads the diff and outputs a conventional commit message
4. wktrees creates the commit with the generated message

## Prompt

The default prompt asks the LLM to produce a commit message in conventional commit format (`type(scope): description`), with body explaining what changed. Customize the prompt with environment variables or by wrapping the command in a script.

## Testing your setup

```console
$ wktrees step commit --show-prompt    # View the prompt that would be sent
$ wktrees step commit --dry-run        # Generate message without committing
```

## Manual messages

Skip the LLM and provide a message directly:

```console
$ wktrees step commit --message "fix: resolve login timeout bug"
```
