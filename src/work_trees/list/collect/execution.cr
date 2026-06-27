# Work item generation and execution — Crystal port of
# worktrunk/src/commands/list/collect/execution.rs
#
# COMMIT_TASKS, ExpectedResults, seed_skipped_task_defaults.

require "./types"
require "./tasks"
require "../item"
require "../model"

module WorkTrees
  module List
    module Collect
      # A unit of work for the thread pool. Each work item represents a
      # single task to be executed.
      struct WorkItem
        getter ctx : TaskContext
        getter kind : TaskKind

        def initialize(@ctx : TaskContext, @kind : TaskKind)
        end

        def execute : TaskResult
          Execution.dispatch_task(@kind, @ctx)
        end
      end

      # Identity of a branch item being spawned.
      struct BranchSpawn
        property name : String
        property commit_sha : String
        property item_idx : Int32
        property? is_remote : Bool = false

        def initialize(@name : String, @commit_sha : String, @item_idx : Int32, @is_remote : Bool = false)
        end
      end

      # Tasks that require a valid commit SHA. Skipped for unborn branches.
      COMMIT_TASKS = [
        TaskKind::AheadBehind,
        TaskKind::CommittedTreesMatch,
        TaskKind::HasFileChanges,
        TaskKind::IsAncestor,
        TaskKind::BranchDiff,
        TaskKind::MergeTreeConflicts,
        TaskKind::WouldMergeAdd,
        TaskKind::CiStatus,
        TaskKind::Upstream,
      ]

      # Tracks expected result types per item for timeout diagnostics.
      # Populated at spawn time so we know which results to expect.
      class ExpectedResults
        @inner : Array(Array(TaskKind))

        def initialize
          @inner = [] of Array(TaskKind)
        end

        def expect(item_idx : Int32, kind : TaskKind) : Nil
          while @inner.size <= item_idx
            @inner << [] of TaskKind
          end
          @inner[item_idx] << kind
        end

        def count : Int32
          @inner.sum(&.size)
        end

        def results_for(item_idx : Int32) : Array(TaskKind)
          @inner[item_idx]? || [] of TaskKind
        end
      end

      module Execution
        extend self

        # Pre-seed main_state on unborn items (no commits) so gate 3 resolves
        # without needing counts (which would leak {0,0} into JSON).
        def seed_unborn_main_state(item : ListItem*) : Nil
          is_main = item.value.worktree_data.try(&.main?) || false
          item.value.status_symbols.main_state = if is_main
                                                   MainState::IsMain.new
                                                 else
                                                   MainState::None.new
                                                 end
        end

        # Pre-seed every gate on a prunable worktree so the only visible
        # symbol is the metadata prunable marker.
        def seed_prunable_item(item : ListItem*) : Nil
          item.value.status_symbols.working_tree = WorkingTreeStatus.new
          item.value.status_symbols.operation_state = OperationState::None
          item.value.status_symbols.worktree_state = WorktreeState::Prunable
          item.value.status_symbols.main_state = MainState::None.new
          item.value.status_symbols.upstream_divergence = Divergence::None
          item.value.status_symbols.user_marker = ""
        end

        # Dispatch a task by kind, calling the appropriate Task.compute().
        # Raises "not implemented" for tasks without compute methods yet.
        # ameba:disable Metrics/CyclomaticComplexity
        def dispatch_task(kind : TaskKind, ctx : TaskContext) : TaskResult
          case kind
          when .ahead_behind?
            raise "Task compute not yet implemented: #{kind}"
          when .committed_trees_match?
            raise "Task compute not yet implemented: #{kind}"
          when .has_file_changes?
            raise "Task compute not yet implemented: #{kind}"
          when .would_merge_add?
            raise "Task compute not yet implemented: #{kind}"
          when .is_ancestor?
            raise "Task compute not yet implemented: #{kind}"
          when .branch_diff?
            raise "Task compute not yet implemented: #{kind}"
          when .working_tree_diff?
            raise "Task compute not yet implemented: #{kind}"
          when .merge_tree_conflicts?
            raise "Task compute not yet implemented: #{kind}"
          when .working_tree_conflicts?
            raise "Task compute not yet implemented: #{kind}"
          when .git_operation?
            raise "Task compute not yet implemented: #{kind}"
          when .user_marker?
            raise "Task compute not yet implemented: #{kind}"
          when .upstream?
            raise "Task compute not yet implemented: #{kind}"
          when .ci_status?
            raise "Task compute not yet implemented: #{kind}"
          when .url_status?
            raise "Task compute not yet implemented: #{kind}"
          when .summary_generate?
            raise "Task compute not yet implemented: #{kind}"
          end
        end

        # Seed conservative defaults for a task that will not run for an item.
        #
        # `refresh_status_symbols` keeps gates at nil while inputs are
        # unloaded. For tasks that will never run, seeding a default lets
        # the gate resolve instead of showing placeholder forever.
        # ameba:disable Metrics/CyclomaticComplexity
        def seed_skipped_task_defaults(item : ListItem*, kind : TaskKind) : Nil
          case kind
          when .branch_diff?, .ci_status?, .url_status?, .summary_generate?
            # Not consumed by refresh_status_symbols — columns handle their own
          when .ahead_behind?
            item.value.is_orphan = false
          when .upstream?
            item.value.upstream = UpstreamStatus.new
          when .committed_trees_match?
            item.value.committed_trees_match = false
          when .has_file_changes?
            item.value.has_file_changes = true
          when .would_merge_add?
            item.value.would_merge_add = true
            item.value.is_patch_id_match = false
          when .is_ancestor?
            item.value.is_ancestor = false
          when .merge_tree_conflicts?
            item.value.has_merge_tree_conflicts = false
          when .user_marker?
            item.value.user_marker = ""
          when .working_tree_diff?
            if wt = item.value.worktree_data
              wt.working_tree_diff = Git::LineDiff.new
              wt.working_tree_status = WorkingTreeStatus.new
              wt.has_conflicts = false
              item.value.worktree_data = wt
            end
          when .working_tree_conflicts?
            if wt = item.value.worktree_data
              wt.has_working_tree_conflicts = false
              item.value.worktree_data = wt
            end
          when .git_operation?
            if wt = item.value.worktree_data
              wt.git_operation = ActiveGitOperation::None
              item.value.worktree_data = wt
            end
          end
        end
      end
    end
  end
end
