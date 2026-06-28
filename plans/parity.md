# wktrees — Crystal Port Parity Plan

**Upstream:** https://github.com/max-sixty/worktrunk (Rust, v0.51.0)
**Pinned:** `8c6ed7e3f68efb3bac43c420d136f5360ff24d54` (`vendor/worktrunk`)
**Status:** 160+ commits, 1194 specs, 0 failures, all gates green.

**Binary:** `wktrees` (shard: `wktrees`, module: `WorkTrees`)
**Shards:** toml, lipgloss, bubbles (→ bubbletea.cr transitively)
**Skills:** `skills/wktrees/`, `skills/wt-switch-create/`, `plugins/wktrees/`

---

## Phase 0: Foundation ✅ (Complete)

### 0.1 Project Scaffolding ✅
- [x] Git submodule, shard.yml (ameba + toml.cr + lipgloss + bubbles), Makefile, ameba config
- [x] docs/, README/AGENTS, skills/, plugins/wktrees/
- [x] plans/inventory/ parity manifests, plans/interactive_picker.md, scripts/ tooling

### 0.2 Core Types & Errors ✅
- [x] 35 GitError classes, CommandError, WorktrunkError, RefType
- [x] Repository, WorkingTree, Cmd builder, WorktreeInfo
- [x] BranchDeletionMode (Keep/SafeDelete/ForceDelete)
- [x] BranchResolver (^ @ - pr:N mr:N shortcuts)
- [x] Output formatting via lipgloss: Styling module (symbols, messages, gutter, format_toml, fix_dim, truncate, StyledLine)
- [x] Tracing via Trace module: wt-trace records, Span timing, command tracing
- [x] Trace::Span on CLI.run, config.load_default, Template.expand, Cmd.run

### 0.3 Template Engine ✅
- [x] 9 filters — codename parity verified (SHA-256, all 6 upstream vectors)
- [x] Template.expand with {{ var }}, {{ var | filter }}, {{ var | filter(args) }}
- [x] {{ vars.key }} dotted-key lookup (per-branch state from git config)
- [x] Shell wrappers: bash, zsh, fish, nushell, powershell
- [x] TemplateVars builder (from vendor template_vars.rs)
- [ ] ShellArgs alias args handling (intentional divergence)

### 0.4 Config System ✅
- [x] TOML parsing, UserConfig + ProjectConfig with merge
- [x] config show/create/state + project config
- [x] Full sections: [list], [merge], [commit], [remove], [switch]
- [x] [commit.generation] for LLM, [aliases], 10 hook types
- [x] Env var overrides (WORKTRUNK_*)
- [x] Deprecation detection + migrate_content + check_and_migrate
- [x] Approvals system (TOML persistence, legacy fallback, atomic saves, batch ops)
- [x] ProjectForgeConfig (platform/hostname with ci_platform detection)
- [ ] Config plugins → deferred

### 0.5 Git Operations ✅
- [x] git command execution, worktree list/create/remove, branch delete
- [x] diff, staging, commit, rebase, merge, prune
- [x] pr:N/mr:N resolution (gh/glab CLI)
- [x] LineDiff + DiffStats (parse_numstat_line, parse_shortstat, format_summary)
- [x] Integration detection (4 levels: SameCommit, Ancestor, TreeMatch, NoDiff)
- [x] RefSnapshot + ShaCache (branch inventory, immutable ref capture, SHA-keyed cache)
- [x] GitRemoteUrl (HTTPS/SSH/git@ parsing, forge detection, nested GitLab groups)
- [x] Recovery module (backup paths, staged fallback, cleanup results)
- [x] `Git::Parse` module ported from `git/parse.rs` with all 25 upstream unit tests:
      `parse_porcelain_z` / `parse_untracked_files` — NUL-separated `git status
      --porcelain -z` parsing with rename/copy old-path handling and spaces-in-path
      support; `default_branch_from_local` / `default_branch_from_remote` — parse the
      default branch from the short `<remote>/HEAD` symref and from `ls-remote --symref`
      output (upstream's `Result` parse-errors map to `nil` → caller falls back).
      FOLLOW-UP: rewire consumers — list-status untracked detection (line-based
      `--porcelain` in `cli.cr`), relocate/copy-ignored overlap detection (upstream
      `repository_ext.rs`), and `Repository#default_branch` (inline) — to use these

---

## Phase 1: Core Commands ✅ (Complete)

### 1.1 `wktrees switch` ✅
- [x] --create, --base, --execute, --path-template
- [x] Path template expansion + ~ expansion
- [x] Switch to existing + branch → path lookup
- [x] Shortcuts: ^ (default), @ (current), - (previous via git config)
- [x] Pre/post-start hooks, pre/post-switch hooks
- [x] cd directive file + --execute directive protocol
- [x] pr:N/mr:N resolution (gh/glab CLI) + fetch + checkout + fork handling
- [x] Interactive picker: Phase A+B+D-start done (bubbletea TUI with list+viewport, 5 preview modes, Enter select, is_current marker, TTY fallback)
- [ ] Interactive picker: Phase D finish (alt-c create, alt-r remove, persistent cache) → see plans/interactive_picker.md

### 1.2 `wktrees list` ✅
- [x] Table rendering: Branch, Worktree, HEAD
- [x] --full: Status, HEAD±, main↕, Remote, Commit columns
- [x] Current worktree marker (@), --format=json output
- [x] CI status (GitHub/GitLab/Azure/Gitea via platform detection)
- [x] Progressive rendering (skeleton rows + incremental update)
- [x] Statusline subcommand (wktrees step statusline)
- [x] Column layout (proportional width allocation, lipgloss StyleTable)
- [x] List render module (compact numbers K/C/∞, diff display, placeholder symbols)
- [x] ListItem model (JSON::Serializable), JsonOutput types, DisplayFields, ListData.statusline
- [x] `MainState` is now a tagged union (`abstract struct` + variants) faithful to
      upstream `MainState::Integrated(IntegrationReason)`: `Integrated` carries a
      `Git::Integration::Reason` and `MainState#integration_reason` returns it (ported
      `test_main_state_integration_reason`). Symbols / `styled` / `as_json_str` /
      `from_integration_and_counts` behavior preserved; the duplicate
      `List::IntegrationReason` enum was removed (now uses the canonical
      `Git::Integration::Reason`). `build_main_state` threads the reason, and
      `wt list --format=json` emits `integration_reason` (kebab-case via `Reason#json_str`)
- [x] `MainState.integration_for(repo, branch, target)` computes the integrated
      state via `Repository#integration_reason`, so the `wt list` status column now
      honours the upstream/local effective-target OR (a branch merged only into the
      target's upstream is shown integrated). `build_main_state` consumes it; harness-
      tested (integrated / not-integrated / upstream-only-merged)

### 1.3 `wktrees remove` ✅
- [x] --force, --force-delete, --no-delete-branch
- [x] Pre/post-remove hooks, SafeDelete/ForceDelete/Keep modes
- [x] Current worktree guard
- [x] Background removal staging (trash rename + background cleanup)
- [x] `stage_worktree_removal` faithful to upstream: renames to trash, prunes, and
      returns the staged path (nil on rename failure); callers own the fallback and
      `spawn { repo.cleanup_staged(staged, force) }` for background deletion
- [x] `rm_rf` matches Rust `std::fs::remove_dir_all` — unlinks symlinks instead of
      descending. Regression guard: relative `loop -> .` self-loop, verified RED
      (reproduces "Too many levels of symbolic links" without the fix)
- [x] `prune_worktrees` now swallows `CmdError` (was rescuing the unrelated
      `CommandError`, so prune failures escaped `stage_worktree_removal`)
- [x] remove.rs unit parity ported with specs: `BranchDeletionMode.from_flags` /
      `should_keep?` / `force?`, `RemoveOptions` defaults, `BranchDeletionOutcome`,
      `Repository.generate_removing_path` (5 upstream unit tests)
- [x] Test harness for isolated git repos (`TestRepo`, hermetic — host hooks neutralized);
      `Integration.reason` now resolves refs in the repo dir, not the process cwd
- [x] `delete_branch_if_safe` + `BranchDeletionResult` ported (force / integrated /
      not-integrated, harness-tested), now threading `integration_reason` so
      `integration_target` reflects the effective (upstream-substituted) target
- [x] `Repository#integration_reason` effective-target logic ported: local/upstream
      divergence target-selection (no upstream → local; local behind upstream →
      check upstream; upstream behind local → local; diverged → local then upstream),
      with `ancestor_by_sha?` / `branch_upstream` / `snapshot_resolve` helpers.
      `RefSnapshot` is an optional fast-path; everything falls back to direct git
      (no production `capture_refs` yet). Harness-tested incl. the upstream-behind
      substitution case.
- [x] `Integration.reason` now matches upstream's 6-level `check_integration`
      priority: SameCommit → Ancestor → NoAddedChanges → TreesMatch →
      MergeAddsNothing (merge-tree probe) → PatchIdMatch (patch-id squash
      fallback when merge-tree conflicts, capped at 500 commits). `MergeProbeResult`
      + `merge_probe` + `would_merge_add_to_target` + `squash_merged_via_patch_id?`
      ported; upstream `patch_id_cap_tests` ported via fast-import. Remaining
      divergence is perf-only (D8: no SHA-keyed probe cache; patch-id via captured
      stdin instead of an OS pipe)
- [x] `Repository#integration_targets` + `IntegrationTargets` ported: resolves the
      primary (and, when diverged, secondary) target for `wt list`'s status column,
      mirroring `integration_reason`'s local/upstream selection (no upstream / equal
      → local; local behind upstream → upstream; upstream behind local → local;
      diverged → local + upstream). Optional `RefSnapshot` with direct-git fallback;
      `rescue CmdError → nil` mirrors upstream's `.ok()?`. Harness-tested (no-upstream
      / behind / diverged). The `wt list` column now honours the upstream/local OR
      via `integration_reason` (see `MainState.integration_for`); `integration_targets`
      itself (the explicit primary/secondary struct) remains available for a future
      collect-task port but is not yet directly consumed
- [x] `remove_worktree_with_cleanup` + `RemovalOutput` ported: fsmonitor-stop (best
      effort) → fast-path trash staging (fallback `git worktree remove`) → optional
      `delete_branch_if_safe`; `branch_result` captures the deletion result-or-error
      (faithful to `Option<Result<…>>`), caller owns `staged_path` cleanup. Library
      function with TestRepo specs; CLI `remove` still inlines the flow (rewiring is
      a follow-up)
- [x] Recovery from partial operations (backup paths, staged fallback, CleanupResult)

---

## Phase 2: Advanced Commands ✅ (Complete)

### 2.1 `wktrees merge` ✅
- [x] 5-step pipeline: auto-commit → squash → rebase → FF merge → cleanup
- [x] --no-commit, --no-squash, --no-rebase, --no-remove, --no-ff
- [x] Pre/post-merge hooks, post-merge cleanup with cd directive

### 2.2 `wktrees step` ✅
- [x] 12 subcommands: commit, diff, squash, rebase, push, for-each, eval, prune, copy-ignored, promote, relocate, tether, statusline
- [x] `copy-ignored`: behavioral parity (git-ls-files discovery, `.worktreeinclude` filtering, built-in + configured excludes, nested-worktree guard, `--force`/`--from`/`--to`/`--dry-run`, symlink preservation); perf divergences documented (D6)

### 2.3 `wktrees hook` ✅
- [x] hook show — display configured hooks (user + project)
- [x] hook run <type> — manually trigger hooks
- [x] Hook source filtering (user:/project: prefix)
- [x] Hook execution pipeline (concurrent via WaitGroup+Channel, sequential with break)
- [ ] hook run-pipeline internal stdin protocol → deferred

### 2.4 `wktrees config` ✅
- [x] config show, create, create --project
- [x] config state vars (set/get/list/clear)
- [x] [aliases] parsed and dispatched
- [x] config shell {install,uninstall}, shell completions
- [x] `post-create` deprecation: detection (8 tests), fatal on project config, warn+skip on user config, config-show inline rendering, fold into pre-start when both present
- [x] config show --full (resolved config with defaults)
- [x] config update (deprecation migration)
- [x] config approvals (persistence, legacy fallback, batch, atomic saves)
- [x] config plugins → Tier 2 custom subcommand dispatch + plans/plugins.md

---

## Phase 3: Shell & Integration ✅ (Complete)

### 3.1 Shell Integration ✅
- [x] Shell detection, config path discovery, wrappers (bash/zsh/fish/nu/ps)
- [x] cd directive + --execute directive protocols
- [x] shell install/uninstall/completions
- [x] Invocation module (binary_name, is_git_subcommand?, explicit_path detection)

### 3.2 LLM Integration ✅
- [x] Commit message generation (pipe diff → external LLM)
- [x] Branch-derived conventional commit fallback
- [x] Branch summary generation (LLM diff → subject+body summary)
- [x] [commit.generation] command config, template-append
- [x] LLM helpers: prepare_diff (truncation), shell_wrap_command (metacharacter detection)

### 3.3 Completions ✅
- [x] bash: compgen-based, zsh: compdef, fish: complete
- [x] Dynamic step subcommand completions (bash step_subs variable)

### 3.4 Interactive Picker ✅ (Complete)
- [x] Phase A: PickerItem, PreviewMode, Model (Tea::Model + Bubbles::List + Bubbles::Viewport)
- [x] Phase B: 5 preview modes (WorkingTree, Log, BranchDiff, UpstreamDiff, Summary) with async loading
- [x] Phase C: progressive loading, relative timestamps, keyboard legend
- [x] Phase D start: Enter select with selected_branch, is_current marker, TTY guard with fallback
- [x] Phase D finish: alt-c create, alt-r remove, persistent SHA-keyed disk cache (PreviewCache module)

---

## Phase 4: Polish & Extras ✅ (Complete)

- [x] Parallel processing (WaitGroup)
- [x] Caching (RefSnapshot, ShaCache)
- [x] Markdown help rendering (headings, bold, inline code, fences, lists, HTML skip)
- [x] Adversarial parity verification (all 3 drift checks pass)
- [x] Path utilities (sanitize_for_filename, format_path_for_display, expand_home)
- [x] Display utilities (format_relative_time_short, truncate_to_width)
- [x] Command log (JSONL audit logging with rotation)
- [ ] Upstream test suite fully ported → deferred

---

## Phase 5: Remaining Features (Prioritized) ✅

### 5.1 ✅ Deprecation Migration Completion — `src/work_trees/config/deprecation.cr`
Detect deprecated patterns, migrate content, check_and_migrate, compute_migrated_content.

### 5.2 ✅ Git URL Parsing — `src/work_trees/git/url.cr`
Parse HTTPS/SSH/git@ URLs, nested GitLab groups, forge detection, parse_owner_repo.

### 5.3 ✅ Column Layout — `src/work_trees/cli.cr`
Proportional column width allocation, lipgloss StyleTable rendering, narrow terminal support.

### 5.4 ✅ Full LLM Integration — `src/work_trees/cli.cr`
Diff truncation (max_chars, max_files, max_lines), shell metacharacter wrapping, summary generation.

### 5.5 ✅ Output Subsystem — `src/work_trees/output.cr`
Global verbosity (0/1/2), stdout vs stderr routing, -v/-vv CLI parsing, command_output gutter.

### 5.6 ✅ Multi-Platform CI Status — `src/work_trees/ci_status.cr`
CiPlatform detection, CiStatus symbols, per-platform fetchers (gh/glab/az/tea), wired into list.

### 5.7 ✅ Full Approvals System — `src/work_trees/config/approvals.cr`
TOML persistence, legacy fallback, batch operations, atomic saves, each_project iteration.

### 5.8 ✅ List Item Model — `src/work_trees/list/item.cr`
ListItem, DisplayFields, ListData with JSON::Serializable, statusline formatting.

### 5.9 ✅ Path Utilities — `src/work_trees/path_util.cr`
sanitize_for_filename, format_path_for_display with Path.home, expand_home.

### 5.10 ✅ Interactive Picker (Phase D complete)
alt-c create, alt-r remove, persistent SHA-keyed disk cache (PreviewCache module with SHA-256(branch + mode + head_sha) keys). Cache wired into load_preview for instant revisit. → see plans/interactive_picker.md

### 5.11 ✅ List Column Layout Algorithm — `src/work_trees/list/layout.cr`
Responsive column width calculation, priority-based allocation, DiffVariant#symbols, ColumnKind helpers (has_data?, diff_display_config, format_diff_plain, ideal), fit_header, try_allocate, estimate_url_width, build_estimated_widths, allocate_columns_with_priority, calculate_layout_from_basics, calculate_layout_with_width. 42 upstream-parity specs (covering unit tests for allocation, data flags, URL estimation, diff formatting, and integration tests for column ordering/gap rules/narrow terminal behavior).

### 5.12 ✅ Priority Management — `src/work_trees/priority.cr`
FOREGROUND_ENV_VAR, BACKGROUND_HOOK_VALUE, background_hook_value?, in_background_hook?, command wrapping (taskpolicy/nice/ionice), lower_current_process. 12 Crystal specs.

### 5.13 ✅ List Item Model Expansion — `src/work_trees/list/item.cr` + `model.cr`
Full upstream model: WorktreeData (path, detached, locked/prunable, working tree diff/status, conflicts, git_operation, current/previous/main markers), ItemKind (Worktree/Branch), DisplayFields (commits/branch_diff/upstream/CI/statusline), ListItem with integration signals (counts, upstream, is_orphan, is_ancestor, committed_trees_match, has_file_changes, would_merge_add, is_patch_id_match, has_merge_tree_conflicts, user_marker, url, summary). Status gate logic: refresh_status_symbols (5 independent gates), try_gate_main_state (tiers 1-4 via model.cr helpers), potentially_removable?, should_dim?. ActiveUpstream + CommitDetails structs in model.cr. 49 Crystal specs including per-gate and fully-seeded resolution tests.

### 5.14 ✅ Collect Pipeline Infrastructure — `src/work_trees/list/collect/`
- `types.cr` — TaskKind (15 variants with network? helper), TaskError (item_idx, kind, message, cause, timeout?), ErrorCause, TaskResult (abstract struct with 13 concrete types). 22 Crystal specs.
- `execution.cr` — COMMIT_TASKS (9 commit-dependent tasks), ExpectedResults (per-item tracking for timeout diags), seed_skipped_task_defaults (conservative defaults for skipped tasks). 12 Crystal specs.
- `tasks.cr` — TaskContext (repo, branch_ref, item_idx, URL, LLM, default branch, integration targets, snapshot), Task module (KIND_NAMES hash), first_line, parse_port_from_url. 11 Crystal specs.
- `drain_messages.cr` — format_stall_footer (single/multi pending), format_drain_timeout_diag (blocked tasks breakdown), handle_drain_timeout. DrainOutcome enum, MissingResult struct. 7 Crystal specs.

### 5.15 ✅ Utility Modules
- `pager.cr` — parse_pager_value (nil for empty/cat), compute_less_flags (-FRX append). 7 Crystal specs.
- `diagnostic.cr` — format_config_section (file read + truncate at 4KB), truncate_log (keep last ~50KB at line boundary), strip_ansi_codes (via Lipgloss::Text). 8 Crystal specs.

### 5.16 ✅ CI Status Enhancements — `src/work_trees/ci_status.cr`
`PrStatus` (ci_status, source, is_stale, url, indicator), `CiSource` (PullRequest/Branch), `CiBranchName` (full_name, remote?, name, from_ref), `GitHubCheck` (status, conclusion, state), `aggregate_github_checks` (CheckRun/StatusContext → CiStatus), `retriable_error?` (rate limit/network/timeout detection), `CiStatusTask.compute` (gh run list --json). 46 Crystal specs including per-gate tests and CI aggregation.

### 5.17 ✅ Collect Pipeline Completion — `src/work_trees/list/collect/`
14 of 15 tasks with real git operations: AheadBehind, CommittedTreesMatch, HasFileChanges, WouldMergeAdd, IsAncestor, BranchDiff, WorkingTreeDiff, MergeTreeConflicts, WorkingTreeConflicts, GitOperation, UserMarker, Upstream, CiStatus, UrlStatus. Only SummaryGenerate deferred (LLM). `collect_async` (Worker Pool + WaitGroup + Channel), `drain_results` (Select Timeout), `collect_sync` (sequential), `ListData.from_repo` (bridge to CLI with --branches support).

### 5.18 ✅ CLI Integration — `src/work_trees/cli.cr`
`wt list` compact mode uses `lipgloss::StyleTable::Table` with hidden borders and terminal-width-aware column sizing. `--full`/`--json` modes trigger full collect pipeline. `--branches` flag for standalone branch inclusion. `SummaryMetrics` (worktree/branch/dirty/ahead counters, summary_parts). `format_command_label` (hook label formatting). 4 Crystal specs.

### 5.19 ❌ Upstream Test Suite (deferred)
2028 upstream tests not yet ported to Crystal specs.

---

## What Needs to Be Done (from inventory)

Inventory status: 44 ported, 1672 missing, 1596 partial, 391 skipped.
Most "missing" entries are inventory drift (code exists, inventory stale).
The following are **truly not yet ported**:

| Module | Lines | Status | Priority |
|--------|-------|--------|----------|
| `collect/tasks.rs` (16 task impls) | 893 | ✅ 14/15 real | High — 14 tasks with git ops, 1 deferred (SummaryGenerate) |
| `collect/mod.rs` (orchestration) | 2098 | ✅ Partial | High — collect_sync/async, ListData.from_repo, CollectOptions |
| `collect/results.rs` (drain_results) | 860 | ✅ Ported | Medium — drain_results with Channel+select/timeout |
| `ci_status/mod.rs` + backends | 2577 | ✅ Partial | PrStatus, CiSource, CiBranchName, GitHubCheck, retriable_error?, aggregate_github_checks |
| `command_log.rs` → `command_log.cr` | 138 | [ ] Inventory drift | Low — code ported, inventory stale |
| `help.rs` | 884 | [ ] Not started | Low — CLI help system |
| `shell_exec.rs` → `cmd.cr` | 1962 | [ ] Partial | Low — Crystal Cmd already handles most |
| `log_files.rs` | 138 | [ ] Not started | Low — debug log file management |
| `copy.rs` | 264 | [ ] Not started | Low — reflink copy (Crystal has FileUtils) |
| `signal_forwarder.rs` | 177 | [ ] Not started | Low — Unix signal handling |
| `progress.rs` (TTY spinner) | 394 | [ ] Skip | TUI — use `bubbles::Spinner` per AGENTS.md |
| `render.rs` / `progressive_table.rs` | 2049 | [ ] Skip | TUI — use `lipgloss::StyleTable::Table` per AGENTS.md |
| `config/*.rs` (deprecation, user, project) | ~500 | [ ] Inventory drift | Low — many items marked missing but implemented |
| Config plugins | — | Deferred | Tier 2, documented in plans/plugins.md |
| Upstream test suite | 2028 | Deferred | Gradual porting |

## Next Priorities (ordered)

1. [ ] **Wire `wt list` compact mode** to use `ListItem` from collect pipeline (currently uses raw WorktreeInfo for fast path). The `--full`/`--json` modes already use the pipeline.
2. [ ] **Fix inventory drift** — update `rust_port_inventory.tsv` for command_log, config/*, md_help, path_util, output, git/url. Many Crystal implementations are marked `missing`.
3. [ ] **Port `help.rs`** (884 lines) — CLI help system with pager integration. Depends on existing `pager.cr`.
4. [ ] **Port `log_files.rs`** (138 lines) — `-vv` debug log file management (trace.log, output.log sinks).
5. [ ] **Port `copy.rs`** (264 lines) — reflink file copy with progress. Used by `step copy-ignored`.

## Divergences

| ID | Area | Decision |
|----|------|----------|
| D1 | Template Engine | `Template.expand` (regex-based) instead of minijinja + askama |
| D2 | CLI Framework | Crystal `OptionParser` instead of clap |
| D3 | Concurrency | Crystal fibers + WaitGroup instead of rayon thread pool |
| D4 | TUI Picker | Integrated bubbletea TUI with Bubbles::List instead of shelling out to fzf/skim |
| D5 | CLI Name | Binary renamed to `wktrees` (shorter to type); module namespace is `WorkTrees` |
| D6 | Copy-ignored perf | Plain recursive copy; no COW/reflink, thread pool, TTY spinner, or priority lowering |
| D7 | Project hooks model | Flat `Hash(name→command)` per section; no ordered append/duplicate-name support; upstream's `HooksConfig` fold semantics simplified: post-create folds into pre-start, pre-start wins on collision |
| D8 | Integration check perf | `Integration.reason` ports all 6 upstream levels (incl. MergeAddsNothing + PatchIdMatch). Remaining gaps are perf-only: no SHA-keyed merge-probe cache, and patch-id is computed by capturing the diff and feeding it to `git patch-id` via stdin rather than an OS pipe (behaviourally identical) |
| D9 | ColumnKind layout methods | `has_data?`, `diff_display_config`, `format_diff_plain`, `ideal` exposed as module functions (`Layout.has_data?` etc.) because Crystal enums can't have methods added outside their definition file. Same behavior, different call syntax. |

---

## Truly Remaining (Deferred)

These require major infrastructure, external tools, or are intentionally skipped:

| Item | Reason |
|------|--------|
| Config plugins (Claude/Codex/OpenCode) | Tier 2 custom subcommand dispatch implemented; plugin architecture documented in plans/plugins.md |
| hook run-pipeline stdin protocol | Internal protocol for background pipelines |
| ShellArgs alias args handling | Different template engine architecture (D1) |
| Inventory drift (1672 still marked missing) | Many modules ported but inventory stale; see "What Needs to Be Done" |

---

## Implementation Notes

- **2026-06-27 (session 2)**: Pipeline integration + CI + CLI rendering — 10+ commits, 26+ new specs (1168→1194).
  - **CiStatusTask**: GitHub CI via `gh run list --json status,conclusion` wired into collect pipeline (14/15 tasks real).
  - **CI enhancements**: PrStatus, CiSource, CiBranchName, GitHubCheck, aggregate_github_checks, retriable_error?.
  - **CLI rendering**: `wt list` uses `lipgloss::StyleTable::Table` with terminal-width-aware sizing. `--full`/`--json` trigger collect pipeline. `--branches` flag for standalone branches.
  - **SummaryMetrics**: worktree/branch/dirty/ahead counters with summary_parts footer formatting.
  - **ListData.from_repo**: standalone branch inclusion via `git for-each-ref`, dedup against worktree branches.
  - **format_command_label**: hook label formatting from commands/mod.rs.
- **2026-06-27 (session 1)**: Collect pipeline completion — 17 commits, 211+ new specs (957→1168).
  - **collect infrastructure**: TaskKind/Error/Result types, COMMIT_TASKS, ExpectedResults, seed_skipped_task_defaults, seed_unborn_main_state, seed_prunable_item, dispatch_task, WorkItem, BranchSpawn, TaskContext, Task modules with KIND constants.
  - **13 real task implementations**: AheadBehind (merge-base + rev-list), CommittedTreesMatch (rev-parse tree), HasFileChanges (diff --quiet), WouldMergeAdd (merge-tree), IsAncestor (merge-base --is-ancestor), BranchDiff (diff --numstat), WorkingTreeDiff (status --porcelain), MergeTreeConflicts (merge-tree), WorkingTreeConflicts (stash create + merge-tree), GitOperation (file detection), UserMarker (git config), Upstream (git config + rev-list), UrlStatus (TCP connect).
  - **Concurrency**: Worker Pool + WaitGroup (collect_async), Select Timeout (drain_results), sequential mode (collect_sync), drain messages (stall footer/timeout diag).
  - **CiStatus**: PrStatus, CiSource, CiBranchName types.
  - **Utilities**: priority.rs (12), pager.rs (7), diagnostic.rs (8), utils.rs (5).
  - **2 deferred tasks**: CiStatusTask (needs gh/glab/az/tea), SummaryGenerateTask (needs LLM).
- **2026-06-26 (session)**: Major porting session — 14 commits, 290+ new specs.
- **2026-06-26**: List column layout parity: 42 specs, D9 for enum limitations.
- **2026-05-18**: Codename filter SHA-256 parity verified (all 6 upstream vectors).
- **2026-05-18**: Crystal enum limitation → class hierarchy for GitError (35 variants).
- **2026-05-18**: Struct → Class for WorktreeInfo (needed reference semantics).
- **2026-05-18**: `OptionParser.unknown_args` puts branch names in `before` (not `after`).
- **2026-05-29**: 801 specs (+126 since 2026-05-25).
- **2026-06-24**: Post-create deprecation parity: `find_post_create_deprecation` detection (8 upstream tests ported), fatal project-config rejection, user-config warning+skip, config-show inline rendering, and [post-create]→[pre-start] fold when both present (3 additional specs). Upstream: v0.51.0 deprecation.rs + hooks.rs merge.
- **2026-06-24**: Copy-ignored behavioral parity: `CopyIgnoredConfig`/`StepConfig` with `merged_with` dedup-append (6 specs), `resolve` with built-in→project→user ordering, `parse_step_config` config parsing (4 specs), git-ls-files discovery + `.worktreeinclude` filtering + built-in-exclude + nested-worktree guards + configured exclude matching (simplified gitignore matcher), recursive copy with `--force`/symlink preservation (5 specs + 1 live-git integration spec). Perf machinery (COW/reflink, thread pool, TTY spinner, priority lowering) documented as D6.
