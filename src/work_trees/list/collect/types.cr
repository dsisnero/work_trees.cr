# Collect task types — Crystal port of worktrunk/src/commands/list/collect/types.rs
#
# TaskKind, TaskError, ErrorCause — used by the collection system
# to track background task results for progressive rendering.

require "../model"
require "../../git/diff"

module WorkTrees
  module List
    module Collect
      # Kind of background task (used for tracking expected vs received results).
      # Ported from upstream TaskKind enum discriminants.
      enum TaskKind
        AheadBehind
        CommittedTreesMatch
        HasFileChanges
        WouldMergeAdd
        IsAncestor
        BranchDiff
        WorkingTreeDiff
        MergeTreeConflicts
        WorkingTreeConflicts
        GitOperation
        UserMarker
        Upstream
        CiStatus
        UrlStatus
        SummaryGenerate

        # Whether this task requires network access.
        # Network tasks are sorted to run last to avoid blocking local tasks.
        def network? : Bool
          ci_status? || url_status? || summary_generate?
        end
      end

      # Cause of a task error.
      enum ErrorCause
        Timeout
        Other
      end

      # Task result — sent as each background operation completes.
      # These enable progressive rendering by updating the UI as data arrives.
      abstract struct TaskResult
        abstract def item_idx : Int32
      end

      struct AheadBehindResult < TaskResult
        getter item_idx : Int32
        getter counts : AheadBehind
        getter? is_orphan : Bool

        def initialize(@item_idx : Int32, @counts : AheadBehind, @is_orphan : Bool = false)
        end
      end

      struct BranchDiffResult < TaskResult
        getter item_idx : Int32
        getter branch_diff : BranchDiffTotals

        def initialize(@item_idx : Int32, @branch_diff : BranchDiffTotals)
        end
      end

      struct WorkingTreeDiffResult < TaskResult
        getter item_idx : Int32
        getter working_tree_diff : Git::LineDiff
        getter working_tree_status : WorkingTreeStatus
        getter? has_conflicts : Bool

        def initialize(
          @item_idx : Int32,
          @working_tree_diff : Git::LineDiff,
          @working_tree_status : WorkingTreeStatus,
          @has_conflicts : Bool,
        )
        end
      end

      struct UpstreamResult < TaskResult
        getter item_idx : Int32
        getter upstream : UpstreamStatus

        def initialize(@item_idx : Int32, @upstream : UpstreamStatus)
        end
      end

      struct GitOperationResult < TaskResult
        getter item_idx : Int32
        getter git_operation : ActiveGitOperation

        def initialize(@item_idx : Int32, @git_operation : ActiveGitOperation)
        end
      end

      struct UserMarkerResult < TaskResult
        getter item_idx : Int32
        getter user_marker : String?

        def initialize(@item_idx : Int32, @user_marker : String?)
        end
      end

      struct CommittedTreesMatchResult < TaskResult
        getter item_idx : Int32
        getter? committed_trees_match : Bool

        def initialize(@item_idx : Int32, @committed_trees_match : Bool)
        end
      end

      struct HasFileChangesResult < TaskResult
        getter item_idx : Int32
        getter? has_file_changes : Bool

        def initialize(@item_idx : Int32, @has_file_changes : Bool)
        end
      end

      struct WouldMergeAddResult < TaskResult
        getter item_idx : Int32
        getter? would_merge_add : Bool
        getter? is_patch_id_match : Bool

        def initialize(@item_idx : Int32, @would_merge_add : Bool, @is_patch_id_match : Bool)
        end
      end

      struct IsAncestorResult < TaskResult
        getter item_idx : Int32
        getter? is_ancestor : Bool

        def initialize(@item_idx : Int32, @is_ancestor : Bool)
        end
      end

      struct MergeTreeConflictsResult < TaskResult
        getter item_idx : Int32
        getter? has_merge_tree_conflicts : Bool

        def initialize(@item_idx : Int32, @has_merge_tree_conflicts : Bool)
        end
      end

      struct WorkingTreeConflictsResult < TaskResult
        getter item_idx : Int32
        getter has_working_tree_conflicts : Bool?

        def initialize(@item_idx : Int32, @has_working_tree_conflicts : Bool?)
        end
      end

      struct UrlStatusResult < TaskResult
        getter item_idx : Int32
        getter url : String?
        getter? active : Bool?

        def initialize(@item_idx : Int32, @url : String?, @active : Bool?)
        end
      end

      struct CiStatusResult < TaskResult
        getter item_idx : Int32
        getter status : String?

        def initialize(@item_idx : Int32, @status : String?)
        end
      end

      struct SummaryGenerateResult < TaskResult
        getter item_idx : Int32
        getter summary : String?

        def initialize(@item_idx : Int32, @summary : String?)
        end
      end

      # Error during task execution.
      # Tasks return this instead of swallowing errors. The drain layer
      # collects errors for display after rendering.
      struct TaskError
        getter item_idx : Int32
        getter kind : TaskKind
        getter message : String
        getter cause : ErrorCause

        def initialize(
          @item_idx : Int32,
          @kind : TaskKind,
          @message : String,
          @cause : ErrorCause,
        )
        end

        # Whether this error was caused by a timeout.
        def timeout? : Bool
          @cause.timeout?
        end
      end
    end
  end
end
