# Result processing and draining — Crystal port of
# worktrunk/src/commands/list/collect/results.rs
#
# Uses Crystal concurrency: Channel + select + timeout via
# Worker Pool and Select Timeout patterns.

require "./types"
require "../item"

module WorkTrees
  module List
    module Collect
      module Results
        extend self

        DRAIN_TIMEOUT_SECS = 120

        # Drain task results from the channel and apply them to items.
        #
        # Worker Pool pattern: receives from channel, applies to items.
        # Select Timeout pattern: uses select/when/timeout for deadline.
        def drain_results(
          rx : Channel(TaskResult),
          items : Array(ListItem),
          errors : Array(String),
          deadline : Time::Instant?,
          default_branch : String? = nil,
        ) : Nil
          received_count = 0

          loop do
            if dl = deadline
              remaining = dl - Time.instant
              break if remaining <= Time::Span.zero
              select
              when result = rx.receive?
                if result
                  apply_result(items, result, default_branch)
                  received_count += 1
                else
                  break
                end
              when timeout(remaining)
                break
              end
            else
              result = rx.receive?
              if result
                apply_result(items, result, default_branch)
                received_count += 1
              else
                break
              end
            end
          end
        end

        # Apply a single task result to the appropriate ListItem.
        # ameba:disable Metrics/CyclomaticComplexity
        private def apply_result(
          items : Array(ListItem),
          result : TaskResult,
          _default_branch : String?,
        ) : Nil
          idx = result.item_idx
          return unless idx < items.size
          item = items[idx]

          case result
          when AheadBehindResult
            item.counts = result.counts
            item.is_orphan = result.is_orphan?
          when UpstreamResult
            item.upstream = result.upstream
          when BranchDiffResult
            item.branch_diff = result.branch_diff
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
          when WouldMergeAddResult
            item.would_merge_add = result.would_merge_add?
            item.is_patch_id_match = result.is_patch_id_match?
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
          end

          items[idx] = item
        end
      end
    end
  end
end
