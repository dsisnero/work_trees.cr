# Collect options — Crystal port of worktrunk/src/commands/list/collect/mod.rs
#
# CollectOptions (task/column control), collect_async (Worker Pool pattern),
# collect_sync (sequential), worktree_branch_set helper.

require "wait_group"
require "./types"
require "./tasks"
require "./execution"
require "./results"
require "../item"
require "../../git/integration"

module WorkTrees
  module List
    module Collect
      # Options controlling which tasks run and how data feeds into the table.
      struct CollectOptions
        # Tasks to skip (not compute). Empty set = compute everything.
        property skip_tasks : Set(TaskKind)

        # URL template from project config (expanded per-item post-skeleton).
        property url_template : String? = nil

        # LLM command for summary generation.
        property llm_command : String? = nil

        # Default branch resolved for this invocation.
        property default_branch : String? = nil

        # Integration targets (primary + optional secondary).
        property integration_targets : Git::IntegrationTargets? = nil

        # Captured ref state snapshot.
        property snapshot : Git::RefSnapshot? = nil

        # Whether WorkingTreeDiffTask should include untracked files.
        property? include_untracked_in_working_diff : Bool = false

        def initialize(
          @skip_tasks : Set(TaskKind) = Set(TaskKind).new,
          @url_template : String? = nil,
          @llm_command : String? = nil,
          @default_branch : String? = nil,
          @include_untracked_in_working_diff : Bool = false,
        )
        end
      end

      # Extract the set of branch names from a list of worktree-like tuples.
      # Concurrent collection — Worker Pool pattern with fibers + channels.
      #
      # Spawns task fibers that compute results concurrently and send
      # them through a Channel. Drains results with drain_results.
      def self.collect_async(
        repo : Git::Repository,
        items : Array(ListItem),
        options : CollectOptions,
        default_branch : String?,
      ) : Nil
        return if items.empty?

        # Worker Pool: Channel for results
        ch = Channel(TaskResult).new(capacity: items.size * 8)

        # All task kinds in priority order
        all_kinds = [
          TaskKind::AheadBehind, TaskKind::CommittedTreesMatch,
          TaskKind::HasFileChanges, TaskKind::IsAncestor,
          TaskKind::Upstream, TaskKind::WorkingTreeDiff,
          TaskKind::GitOperation, TaskKind::UserMarker,
          TaskKind::WorkingTreeConflicts, TaskKind::BranchDiff,
          TaskKind::MergeTreeConflicts, TaskKind::WouldMergeAdd,
          TaskKind::CiStatus, TaskKind::UrlStatus, TaskKind::SummaryGenerate,
        ]

        # Seed skipped tasks and spawn fibers for active ones
        # WaitGroup: tracks all spawned fibers
        wg = WaitGroup.new

        items.each_with_index do |item, item_idx|
          is_branch = item.worktree_data.nil?

          all_kinds.each do |kind|
            is_worktree_task = kind.working_tree_diff? || kind.git_operation? ||
                               kind.working_tree_conflicts?
            will_skip = options.skip_tasks.includes?(kind) ||
                        (is_worktree_task && is_branch) ||
                        (options.llm_command.nil? && kind.summary_generate?)

            if will_skip
              temp = items[item_idx]
              Execution.seed_skipped_task_defaults(pointerof(temp), kind)
              items[item_idx] = temp
              next
            end

            ctx = TaskContext.new(
              repo: repo,
              branch_ref: item.branch,
              item_idx: item_idx,
              default_branch: default_branch,
              worktree_path: item.worktree_data.try(&.path),
              llm_command: options.llm_command,
            )

            wg.add(1)
            spawn do
              if result = Execution.dispatch_task(kind, ctx)
                ch.send(result)
              end
              wg.done
            end
          end
        end

        # Close channel when all fibers complete (WaitGroup pattern)
        spawn do
          wg.wait
          ch.close
        end

        errors = [] of String
        Results.drain_results(ch, items, errors, nil, default_branch)

        # Refresh status symbols for all items
        items.each do |item|
          item.refresh_status_symbols(default_branch)
        end
      end

      # Sequential collection — runs all tasks synchronously for each item.
      # Useful for buffered mode or tests. Uses the existing task compute stubs.
      def self.collect_sync(
        repo : Git::Repository,
        items : Array(ListItem),
        options : CollectOptions,
        default_branch : String?,
      ) : Nil
        # All task kinds in priority order (matching upstream)
        all_kinds = [
          TaskKind::AheadBehind, TaskKind::CommittedTreesMatch,
          TaskKind::HasFileChanges, TaskKind::IsAncestor,
          TaskKind::Upstream, TaskKind::WorkingTreeDiff,
          TaskKind::GitOperation, TaskKind::UserMarker,
          TaskKind::WorkingTreeConflicts, TaskKind::BranchDiff,
          TaskKind::MergeTreeConflicts, TaskKind::CiStatus,
          TaskKind::WouldMergeAdd, TaskKind::SummaryGenerate,
        ]

        items.each_with_index do |item, item_idx|
          ctx = TaskContext.new(
            repo: repo,
            branch_ref: item.branch,
            item_idx: item_idx,
            default_branch: default_branch,
            worktree_path: item.worktree_data.try(&.path),
            llm_command: options.llm_command,
            item_url: options.url_template.try { |template|
              template.gsub("{{ branch | hash_port }}", "12345")
                .gsub("{{ branch }}", item.branch)
            },
          )

          all_kinds.each do |kind|
            is_worktree_task = kind.working_tree_diff? || kind.git_operation? ||
                               kind.working_tree_conflicts?
            has_worktree = !item.worktree_data.nil?

            will_skip = options.skip_tasks.includes?(kind)
            will_skip ||= (is_worktree_task && !has_worktree)
            will_skip ||= (options.llm_command.nil? && kind.summary_generate?)

            if will_skip
              temp = items[item_idx]
              Execution.seed_skipped_task_defaults(pointerof(temp), kind)
              items[item_idx] = temp
              next
            end

            if result = Execution.dispatch_task(kind, ctx)
              apply_item_result(items, item_idx, result)
            end
          end

          items[item_idx].refresh_status_symbols(default_branch)
        end
      end

      # Apply a task result to an item at the given index.
      # ameba:disable Metrics/CyclomaticComplexity
      private def self.apply_item_result(items : Array(ListItem), idx : Int32, result : TaskResult) : Nil
        return unless idx < items.size
        item = items[idx]

        case result
        when AheadBehindResult
          item.counts = result.counts
          item.is_orphan = result.is_orphan?
        when UpstreamResult
          item.upstream = result.upstream
        when WorkingTreeDiffResult
          if wt = item.worktree_data
            wt.working_tree_diff = result.working_tree_diff
            wt.working_tree_status = result.working_tree_status
            wt.has_conflicts = result.has_conflicts?
            item.worktree_data = wt
          end
        when CommittedTreesMatchResult
          item.committed_trees_match = result.committed_trees_match?
        when HasFileChangesResult
          item.has_file_changes = result.has_file_changes?
        when IsAncestorResult
          item.is_ancestor = result.is_ancestor?
        when MergeTreeConflictsResult
          item.has_merge_tree_conflicts = result.has_merge_tree_conflicts?
        when WorkingTreeConflictsResult
          if wt = item.worktree_data
            wt.has_working_tree_conflicts = result.has_working_tree_conflicts
            item.worktree_data = wt
          end
        when GitOperationResult
          if wt = item.worktree_data
            wt.git_operation = result.git_operation
            item.worktree_data = wt
          end
        when UserMarkerResult
          item.user_marker = result.user_marker
        when UrlStatusResult
          item.url = result.url
          item.url_active = result.active?
        when CiStatusResult
          item.pr_status = result.status
        when SummaryGenerateResult
          item.summary = result.summary
        when WouldMergeAddResult
          item.would_merge_add = result.would_merge_add?
          item.is_patch_id_match = result.is_patch_id_match?
        when BranchDiffResult
          item.branch_diff = result.branch_diff
        end

        items[idx] = item
      end

      def self.worktree_branch_set(
        worktrees : Array({path: String, branch: String?}),
      ) : Set(String)
        set = Set(String).new
        worktrees.each do |worktree|
          if branch = worktree[:branch]
            set << branch
          end
        end
        set
      end
    end
  end
end
