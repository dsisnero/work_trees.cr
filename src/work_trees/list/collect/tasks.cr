# Task infrastructure — Crystal port of worktrunk/src/commands/list/collect/tasks.rs
#
# TaskContext (cloned into spawned fibers), Task abstract module,
# and task implementations that compute TaskResults via git operations.

require "./types"
require "../model"
require "../../git/repository"

module WorkTrees
  module List
    module Collect
      # Context for task computation. Cloned and moved into spawned fibers.
      #
      # Contains all data needed by any task. The repo field shares its cache
      # across all clones since Repository is a reference type.
      struct TaskContext
        property repo : Git::Repository

        # The branch ref this task operates on. Contains full ref name, commit
        # SHA, and optional worktree path.
        property branch_ref : String

        property item_idx : Int32

        # Expanded URL from project config template
        property item_url : String? = nil

        # LLM command for summary generation
        property llm_command : String? = nil

        # Default branch resolved for this invocation. nil when unset or stale.
        property default_branch : String? = nil

        # Integration targets. nil when default branch unset or stale.
        property integration_targets : Git::IntegrationTargets? = nil

        # Captured ref state. nil when capture failed (degraded mode).
        property snapshot : Git::RefSnapshot? = nil

        # Optional worktree path (for tasks that need the git directory).
        property worktree_path : String? = nil

        # Whether WorkingTreeDiffTask should include untracked files.
        property? include_untracked_in_working_diff : Bool = false

        def initialize(
          @repo : Git::Repository,
          @branch_ref : String,
          @item_idx : Int32,
          @item_url : String? = nil,
          @llm_command : String? = nil,
          @default_branch : String? = nil,
          @worktree_path : String? = nil,
          @include_untracked_in_working_diff : Bool = false,
        )
        end
      end

      # Abstract task interface. Each task type has a KIND constant and a
      # compute method that returns a TaskResult or raises.
      module Task
        extend self

        # -- Task implementations (each module has KIND + compute) --------------

        module GitOperation
          KIND = TaskKind::GitOperation

          def self.compute(ctx : TaskContext)
            git_dir = ctx.worktree_path.try { |path| File.join(path, ".git") } || return raise "no worktree path"
            op = Task.detect_active_git_operation(git_dir)
            GitOperationResult.new(ctx.item_idx, op)
          end
        end

        module UserMarker
          KIND = TaskKind::UserMarker

          def self.compute(ctx : TaskContext)
            repo = ctx.repo
            branch = ctx.branch_ref
            result = Cmd.new("git")
              .args(["config", "--get", "worktrunk.branch.#{branch}.marker"])
              .current_dir(repo.discovery_path)
              .run
            marker = result.success? ? result.stdout.strip.presence : nil
            UserMarkerResult.new(ctx.item_idx, user_marker: marker)
          end
        end

        module AheadBehind
          KIND = TaskKind::AheadBehind

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo

            base = ctx.default_branch.not_nil!
            branch = ctx.branch_ref

            # Check orphan (no common ancestor)
            orphan_result = Cmd.new("git")
              .args(["merge-base", base, branch])
              .current_dir(repo.discovery_path)
              .run
            is_orphan = !orphan_result.success?

            if is_orphan
              return AheadBehindResult.new(ctx.item_idx, List::AheadBehind.new, is_orphan: true)
            end

            # Get ahead/behind counts
            result = Cmd.new("git")
              .args(["rev-list", "--left-right", "--count", "#{base}...#{branch}"])
              .current_dir(repo.discovery_path)
              .run

            if result.success?
              parts = result.stdout.strip.split('\t')
              ahead = parts[0]?.try(&.to_i?) || 0
              behind = parts[1]?.try(&.to_i?) || 0
              AheadBehindResult.new(ctx.item_idx, List::AheadBehind.new(ahead: ahead, behind: behind), is_orphan: false)
            else
              AheadBehindResult.new(ctx.item_idx, List::AheadBehind.new)
            end
          end
        end

        module CommittedTreesMatch
          KIND = TaskKind::CommittedTreesMatch

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo
            base = ctx.default_branch.not_nil!
            branch = ctx.branch_ref

            b_tree = tree_sha(repo, branch)
            t_tree = tree_sha(repo, base)
            match = b_tree && t_tree ? b_tree == t_tree : false
            CommittedTreesMatchResult.new(ctx.item_idx, committed_trees_match: match)
          end

          private def self.tree_sha(repo : Git::Repository, ref : String) : String?
            result = Cmd.new("git")
              .args(["rev-parse", "#{ref}^{tree}"])
              .current_dir(repo.discovery_path)
              .run
            result.success? ? result.stdout.strip.presence : nil
          end
        end

        module HasFileChanges
          KIND = TaskKind::HasFileChanges

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo
            base = ctx.default_branch.not_nil!
            branch = ctx.branch_ref

            result = Cmd.new("git")
              .args(["diff", "--quiet", "#{base}...#{branch}"])
              .current_dir(repo.discovery_path)
              .run
            has_changes = !result.success?
            HasFileChangesResult.new(ctx.item_idx, has_file_changes: has_changes)
          end
        end

        module WouldMergeAdd
          KIND = TaskKind::WouldMergeAdd

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo
            base = ctx.default_branch.not_nil!
            branch = ctx.branch_ref

            result = Cmd.new("git")
              .args(["merge-tree", "--write-tree", base, branch])
              .current_dir(repo.discovery_path)
              .run
            # Exit 0 = clean merge, exit 1 = conflicts. Parse merged tree SHA.
            if result.success?
              merged_tree = result.stdout.lines.first?.try(&.strip)
              t_tree = resolve_tree_sha(repo, base)
              would_add = merged_tree && t_tree ? merged_tree != t_tree : true
              WouldMergeAddResult.new(ctx.item_idx, would_merge_add: would_add, is_patch_id_match: false)
            else
              WouldMergeAddResult.new(ctx.item_idx, would_merge_add: true, is_patch_id_match: false)
            end
          end

          private def self.resolve_tree_sha(repo : Git::Repository, ref : String) : String?
            result = Cmd.new("git")
              .args(["rev-parse", "#{ref}^{tree}"])
              .current_dir(repo.discovery_path)
              .run
            result.success? ? result.stdout.strip.presence : nil
          end
        end

        module IsAncestor
          KIND = TaskKind::IsAncestor

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo
            base = ctx.default_branch.not_nil!
            branch = ctx.branch_ref

            result = Cmd.new("git")
              .args(["merge-base", "--is-ancestor", branch, base])
              .current_dir(repo.discovery_path)
              .run
            is_ancestor = result.success?
            IsAncestorResult.new(ctx.item_idx, is_ancestor: is_ancestor)
          end
        end

        module BranchDiff
          KIND = TaskKind::BranchDiff

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo
            base = ctx.default_branch.not_nil!
            branch = ctx.branch_ref

            result = Cmd.new("git")
              .args(["diff", "--numstat", "#{base}...#{branch}"])
              .current_dir(repo.discovery_path)
              .run
            return nil unless result.success?

            stdout = result.stdout
            if stdout.strip.empty?
              return BranchDiffResult.new(ctx.item_idx, List::BranchDiffTotals.new(Git::LineDiff.new))
            end

            # Sum across all files
            total_added = 0
            total_deleted = 0
            stdout.each_line do |line|
              if parsed = Git.parse_numstat_line(line)
                total_added += parsed[0]
                total_deleted += parsed[1]
              end
            end
            diff = Git::LineDiff.new(added: total_added, deleted: total_deleted)
            BranchDiffResult.new(ctx.item_idx, List::BranchDiffTotals.new(diff))
          end
        end

        module MergeTreeConflicts
          KIND = TaskKind::MergeTreeConflicts

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo
            base = ctx.default_branch.not_nil!
            branch = ctx.branch_ref

            result = Cmd.new("git")
              .args(["merge-tree", "--write-tree", base, branch])
              .current_dir(repo.discovery_path)
              .run
            # Exit 1 = conflicts, exit 0 = clean merge
            has_conflicts = result.exit_code != 0
            MergeTreeConflictsResult.new(ctx.item_idx, has_merge_tree_conflicts: has_conflicts)
          end
        end

        module WorkingTreeDiff
          KIND = TaskKind::WorkingTreeDiff

          def self.compute(ctx : TaskContext)
            # unchanged — real git status integration already implemented
            worktree_path = ctx.worktree_path || return nil
            output = Cmd.new("git")
              .args(["status", "--porcelain", "--no-optional-locks"])
              .current_dir(worktree_path)
              .run
            return nil unless output.success?
            status_output = output.stdout
            status, _dirty, has_conflicts = Task.parse_working_tree_status(status_output)

            diff = Git::LineDiff.new
            WorkingTreeDiffResult.new(ctx.item_idx, diff, status, has_conflicts: has_conflicts)
          end
        end

        module WorkingTreeConflicts
          KIND = TaskKind::WorkingTreeConflicts

          def self.compute(ctx : TaskContext)
            return nil unless ctx.default_branch
            repo = ctx.repo
            base = ctx.default_branch.not_nil!
            worktree_path = ctx.worktree_path || return nil

            # Check if worktree is clean — if so, use committed HEAD result
            status_out = Cmd.new("git")
              .args(["status", "--porcelain"])
              .current_dir(worktree_path)
              .run
            if status_out.success? && status_out.stdout.strip.empty?
              return WorkingTreeConflictsResult.new(ctx.item_idx, has_working_tree_conflicts: nil)
            end

            # Dirty worktree: use stash create for tree with uncommitted changes
            stash = Cmd.new("git")
              .args(["stash", "create"])
              .current_dir(worktree_path)
              .run
            return nil unless stash.success? && stash.stdout.strip.presence

            tree = stash.stdout.strip
            result = Cmd.new("git")
              .args(["merge-tree", "--write-tree", base, tree])
              .current_dir(repo.discovery_path)
              .run
            has_conflicts = !result.success?
            WorkingTreeConflictsResult.new(ctx.item_idx, has_working_tree_conflicts: has_conflicts)
          end
        end

        module Upstream
          KIND = TaskKind::Upstream

          def self.compute(ctx : TaskContext)
            repo = ctx.repo
            branch = ctx.branch_ref

            # Read upstream remote and branch from git config
            remote = read_git_config(repo, "branch.#{branch}.remote")
            merge = read_git_config(repo, "branch.#{branch}.merge")

            return UpstreamResult.new(ctx.item_idx, List::UpstreamStatus.new) unless remote

            if merge
              # Parse upstream branch name (strip refs/heads/ prefix)
              upstream = merge.sub("refs/heads/", "")
              ahead = 0
              behind = 0

              # Try rev-list for ahead/behind counts
              result = Cmd.new("git")
                .args(["rev-list", "--left-right", "--count", "#{branch}...#{remote}/#{upstream}"])
                .current_dir(repo.discovery_path)
                .run
              if result.success?
                parts = result.stdout.strip.split('\t')
                ahead = parts[0]?.try(&.to_i?) || 0
                behind = parts[1]?.try(&.to_i?) || 0
              end

              UpstreamResult.new(ctx.item_idx, List::UpstreamStatus.new(remote: remote, ahead: ahead, behind: behind))
            else
              UpstreamResult.new(ctx.item_idx, List::UpstreamStatus.new(remote: remote))
            end
          end

          private def self.read_git_config(repo : Git::Repository, key : String) : String?
            result = Cmd.new("git")
              .args(["config", "--get", key])
              .current_dir(repo.discovery_path)
              .run
            result.success? ? result.stdout.strip.presence : nil
          end
        end

        module CiStatus
          KIND = TaskKind::CiStatus

          def self.compute(ctx : TaskContext)
            branch = ctx.branch_ref
            result = Cmd.new("gh")
              .args(["run", "list", "--branch", branch, "--limit", "1",
                     "--json", "status,conclusion",
                     "--jq", ".[0].conclusion // .[0].status"])
              .current_dir(ctx.repo.discovery_path)
              .run
            return nil unless result.success? && !result.stdout.strip.empty?

            status_str = result.stdout.strip
            symbol = case status_str
                     when "success"   then WorkTrees::CiStatus::Success.symbol
                     when "failure"   then WorkTrees::CiStatus::Failure.symbol
                     when "cancelled" then WorkTrees::CiStatus::Failure.symbol
                     else                  WorkTrees::CiStatus::Pending.symbol
                     end
            CiStatusResult.new(ctx.item_idx, status: symbol)
          end
        end

        module UrlStatus
          KIND = TaskKind::UrlStatus

          def self.compute(ctx : TaskContext)
            url = ctx.item_url
            return UrlStatusResult.new(ctx.item_idx, url, active: nil) unless url

            port = Task.parse_port_from_url(url)
            if port
              begin
                socket = TCPSocket.new("localhost", port, connect_timeout: 2.seconds)
                socket.close
                UrlStatusResult.new(ctx.item_idx, url, active: true)
              rescue
                UrlStatusResult.new(ctx.item_idx, url, active: false)
              end
            else
              UrlStatusResult.new(ctx.item_idx, url, active: nil)
            end
          end
        end

        module SummaryGenerate
          KIND = TaskKind::SummaryGenerate

          def self.compute(ctx : TaskContext)
            SummaryGenerateResult.new(ctx.item_idx, summary: nil)
          end
        end

        # -- Utility functions --------------------------------------------------

        # Extract the first non-empty line from a string.
        def first_line(str : String) : String
          str.lines.find { |line| !line.strip.empty? } || str
        end

        # Detect if a rebase or merge is in progress by checking for
        # marker files/dirs in the worktree's git directory.
        def detect_active_git_operation(git_dir : String) : ActiveGitOperation
          if Dir.exists?(File.join(git_dir, "rebase-merge")) ||
             Dir.exists?(File.join(git_dir, "rebase-apply"))
            return ActiveGitOperation::Rebase
          end
          if File.exists?(File.join(git_dir, "MERGE_HEAD"))
            return ActiveGitOperation::Merge
          end
          ActiveGitOperation::None
        end

        # Check if git status porcelain output contains unmerged entries.
        def has_unmerged_entries?(status_output : String) : Bool
          status_output.lines.any? do |line|
            next false if line.size < 2
            xy = line[0..1]
            xy.includes?('U') || xy == "AA" || xy == "DD"
          end
        end

        # Parse git status --porcelain output into WorkingTreeStatus + flags.
        # Returns {status, is_dirty, has_conflicts}.
        # ameba:disable Metrics/CyclomaticComplexity
        def parse_working_tree_status(status_output : String) : Tuple(WorkingTreeStatus, Bool, Bool)
          has_staged = false
          has_modified = false
          has_untracked = false
          has_renamed = false
          has_deleted = false
          has_conflicts = false

          status_output.each_line do |line|
            next if line.size < 2
            index_status = line[0]
            worktree_status = line[1]

            if index_status == '?' && worktree_status == '?'
              has_untracked = true
            end

            if worktree_status == 'M' || worktree_status == 'A' || worktree_status == 'T'
              has_modified = true
            end

            if index_status == 'A' || index_status == 'M' || index_status == 'C' || index_status == 'T'
              has_staged = true
            end

            if index_status == 'R'
              has_renamed = true
            end

            if index_status == 'D' || worktree_status == 'D'
              has_deleted = true
            end

            xy = line[0..1]
            if xy.includes?('U') || xy == "AA" || xy == "DD"
              has_conflicts = true
            end
          end

          status = List::WorkingTreeStatus.new(
            staged: has_staged,
            modified: has_modified,
            untracked: has_untracked,
            renamed: has_renamed,
            deleted: has_deleted,
          )
          is_dirty = has_staged || has_modified || has_untracked || has_renamed || has_deleted

          {status, is_dirty, has_conflicts}
        end

        # Parse port number from a URL string.
        def parse_port_from_url(url : String) : Int32?
          stripped = url.starts_with?("https://") ? url[8..] : url.starts_with?("http://") ? url[7..] : nil
          return nil unless stripped
          host_port = stripped.split('/').first? || return nil
          parts = host_port.rpartition(':')
          return nil if parts[0].empty?
          port_str = parts[2]
          port_str.to_i?
        end

        # Maps TaskKind to kebab-case name (shared with drain_messages).
        KIND_NAMES = {
          TaskKind::AheadBehind          => "ahead-behind",
          TaskKind::CommittedTreesMatch  => "committed-trees-match",
          TaskKind::HasFileChanges       => "has-file-changes",
          TaskKind::WouldMergeAdd        => "would-merge-add",
          TaskKind::IsAncestor           => "is-ancestor",
          TaskKind::BranchDiff           => "branch-diff",
          TaskKind::WorkingTreeDiff      => "working-tree-diff",
          TaskKind::MergeTreeConflicts   => "merge-tree-conflicts",
          TaskKind::WorkingTreeConflicts => "working-tree-conflicts",
          TaskKind::GitOperation         => "git-operation",
          TaskKind::UserMarker           => "user-marker",
          TaskKind::Upstream             => "upstream",
          TaskKind::CiStatus             => "ci-status",
          TaskKind::UrlStatus            => "url-status",
          TaskKind::SummaryGenerate      => "summary-generate",
        }
      end
    end
  end
end
