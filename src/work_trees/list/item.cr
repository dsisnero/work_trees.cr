# List item types — Crystal port of worktrunk/src/commands/list/model/item.rs
#
# Core data structures: WorktreeData, ItemKind, ListItem with integration
# signals and status gates. Uses model.cr for tier/state logic.

require "json"
require "./model"
require "../git/integration"

module WorkTrees
  module List
    # Type-specific data for worktrees
    struct WorktreeData
      include JSON::Serializable

      property path : String
      property? detached : Bool = false

      @[JSON::Field(key: "locked")]
      property locked_reason : String? = nil

      @[JSON::Field(key: "prunable")]
      property prunable_reason : String? = nil

      @[JSON::Field(ignore: true)]
      property working_tree_diff : Git::LineDiff? = nil

      @[JSON::Field(ignore: true)]
      property working_tree_status : WorkingTreeStatus? = nil

      @[JSON::Field(ignore: true)]
      property has_conflicts : Bool? = nil

      @[JSON::Field(ignore: true)]
      property has_working_tree_conflicts : Bool? = nil

      @[JSON::Field(ignore: true)]
      property git_operation : ActiveGitOperation? = nil

      property? main : Bool = false
      property? current : Bool = false
      property? previous : Bool = false

      @[JSON::Field(key: "branch_worktree_mismatch")]
      property? branch_worktree_mismatch : Bool = false

      @[JSON::Field(key: "working_diff_display")]
      property working_diff_display : String? = nil

      def initialize(
        @path : String,
        @detached : Bool = false,
        @locked_reason : String? = nil,
        @prunable_reason : String? = nil,
        @main : Bool = false,
        @current : Bool = false,
        @previous : Bool = false,
        @branch_worktree_mismatch : Bool = false,
      )
      end

      def prunable? : Bool
        !@prunable_reason.nil?
      end
    end

    # Discriminator: worktree vs branch-only
    enum ItemKind
      Worktree
      Branch
    end

    # Display fields for JSON output (pre-formatted ANSI strings)
    struct DisplayFields
      include JSON::Serializable

      @[JSON::Field(key: "commits_display")]
      property commits_display : String? = nil

      @[JSON::Field(key: "branch_diff_display")]
      property branch_diff_display : String? = nil

      @[JSON::Field(key: "upstream_display")]
      property upstream_display : String? = nil

      @[JSON::Field(key: "ci_status_display")]
      property ci_status_display : String? = nil

      @[JSON::Field(key: "status_display")]
      property status_display : String? = nil

      @[JSON::Field(key: "statusline")]
      property statusline : String? = nil

      def initialize(
        @commits_display : String? = nil,
        @branch_diff_display : String? = nil,
        @upstream_display : String? = nil,
        @ci_status_display : String? = nil,
        @status_display : String? = nil,
        @statusline : String? = nil,
      )
      end
    end

    # Unified item for worktrees and branches.
    struct ListItem
      include JSON::Serializable

      # --- Identity fields ---
      @[JSON::Field(key: "head_sha")]
      property head : String

      @[JSON::Field(ignore: true)]
      property short_sha : String = ""

      property branch : String

      # --- Computed fields (nil = not yet loaded) ---
      @[JSON::Field(key: "counts", ignore: true)]
      property counts : AheadBehind? = nil

      @[JSON::Field(key: "branch_diff", ignore: true)]
      property branch_diff : BranchDiffTotals? = nil

      @[JSON::Field(ignore: true)]
      property committed_trees_match : Bool? = nil

      @[JSON::Field(ignore: true)]
      property has_file_changes : Bool? = nil

      @[JSON::Field(ignore: true)]
      property would_merge_add : Bool? = nil

      @[JSON::Field(ignore: true)]
      property is_patch_id_match : Bool? = nil

      @[JSON::Field(ignore: true)]
      property is_ancestor : Bool? = nil

      @[JSON::Field(ignore: true)]
      property is_orphan : Bool? = nil

      @[JSON::Field(key: "upstream", ignore: true)]
      property upstream : UpstreamStatus? = nil

      @[JSON::Field(key: "pr_status")]
      property pr_status : String? = nil

      @[JSON::Field(key: "url")]
      property url : String? = nil

      @[JSON::Field(key: "url_active")]
      property url_active : Bool? = nil

      @[JSON::Field(key: "summary")]
      property summary : String? = nil

      @[JSON::Field(ignore: true)]
      property has_merge_tree_conflicts : Bool? = nil

      @[JSON::Field(ignore: true)]
      property user_marker : String? = nil

      @[JSON::Field(ignore: true)]
      getter status_symbols : StatusSymbols = StatusSymbols.new

      @[JSON::Field(key: "display", ignore: true)]
      property display : DisplayFields = DisplayFields.new

      @[JSON::Field(key: "kind")]
      property kind : ItemKind = ItemKind::Branch

      @[JSON::Field(key: "worktree_data")]
      property worktree_data : WorktreeData? = nil

      # --- Legacy compat ---
      @[JSON::Field(key: "worktree_path")]
      getter worktree_path : String? { @worktree_data.try(&.path) }

      @[JSON::Field(key: "current")]
      getter? current : Bool { @worktree_data.try(&.current?) || false }

      def initialize(
        @branch : String,
        @head : String = "",
        @kind : ItemKind = ItemKind::Branch,
        @worktree_data : WorktreeData? = nil,
      )
      end

      def display_name : String
        @branch
      end

      def branch_name : String
        @branch
      end

      def main? : Bool
        @worktree_data.try(&.main?) || false
      end

      # -- Status gate helpers --------------------------------------------------

      def refresh_status_symbols(default_branch : String? = nil) : Nil
        # Gate 2: metadata worktree state
        if @status_symbols.worktree_state.nil?
          @status_symbols.worktree_state = metadata_worktree_state
        end

        # Gate 1: working tree flags
        if @status_symbols.working_tree.nil?
          @status_symbols.working_tree = try_gate_working_tree
        end

        # Gate 2 seq: operation state
        if @status_symbols.operation_state.nil?
          @status_symbols.operation_state = try_gate_operation_state
        end

        # Gate 3: main state
        @status_symbols.main_state ||= try_gate_main_state(default_branch)

        # Gate 4: upstream divergence
        if @status_symbols.upstream_divergence.nil? && (up = @upstream)
          @status_symbols.upstream_divergence = if up.active?
                                                  Divergence.from_counts_with_remote(up.ahead, up.behind)
                                                else
                                                  Divergence::None
                                                end
        end

        # Gate 5: user marker
        if @status_symbols.user_marker.nil? && @user_marker
          @status_symbols.user_marker = @user_marker
        end
      end

      def potentially_removable? : Bool?
        ms = @status_symbols.main_state
        return nil unless ms
        ms.is_a?(MainState::Empty) || ms.is_a?(MainState::Integrated)
      end

      def should_dim? : Bool
        potentially_removable? == true
      end

      # -- Statusline formatting -------------------------------------------------

      def format_statusline : String
        format_statusline_with_options(true)
      end

      def format_statusline_with_options(include_links : Bool) : String
        segs = format_statusline_segments(include_links)
        StatuslineSegment.join(segs)
      end

      def format_statusline_segments(include_links : Bool) : Array(StatuslineSegment)
        segs = [] of StatuslineSegment
        segs << StatuslineSegment.new(branch_name, ColumnKind::Branch.priority.to_i32)

        compact = @status_symbols.format_compact
        unless compact.empty?
          segs << StatuslineSegment.new(compact, ColumnKind::Status.priority.to_i32)
        end

        if counts = @counts
          if counts.ahead != 0 || counts.behind != 0
            segs << StatuslineSegment.new("↑#{counts.ahead} ↓#{counts.behind}", ColumnKind::AheadBehind.priority.to_i32)
          end
        end

        segs
      end

      def finalize_display : Nil
        @display = DisplayFields.new
        @display.statusline = format_statusline
      end

      # -- Private gate helpers --------------------------------------------------

      private def metadata_worktree_state : WorktreeState
        if wt = @worktree_data
          if wt.branch_worktree_mismatch?
            WorktreeState::BranchWorktreeMismatch
          elsif wt.prunable?
            WorktreeState::Prunable
          elsif wt.locked_reason
            WorktreeState::Locked
          else
            WorktreeState::None
          end
        else
          WorktreeState::Branch
        end
      end

      private def try_gate_working_tree : WorkingTreeStatus?
        if wt = @worktree_data
          wt.working_tree_status
        else
          WorkingTreeStatus.new
        end
      end

      private def try_gate_operation_state : OperationState?
        if wt = @worktree_data
          if wt.has_conflicts == true
            return OperationState::Conflicts
          end
          return nil unless op = wt.git_operation
          case op
          in .rebase? then OperationState::Rebase
          in .merge?  then OperationState::Merge
          in .none?   then OperationState::None
          end
        else
          OperationState::None
        end
      end

      # ameba:disable Metrics/CyclomaticComplexity
      private def try_gate_main_state(default_branch : String?) : MainState?
        is_main = @worktree_data.try(&.main?) || false

        tier, state = WorkTrees::List.tier_is_main(is_main)
        return state if tier.fired? && state

        tier, state = WorkTrees::List.tier_orphan(@is_orphan)
        return state if tier.fired? && state

        wt_conflicts = if wt = @worktree_data
                         case wt.has_working_tree_conflicts
                         when nil  then WorkingTreeConflictProbe::NotRun
                         when true then WorkingTreeConflictProbe::Conflicts
                         else           WorkingTreeConflictProbe::NoConflicts
                         end
                       else
                         WorkingTreeConflictProbe::Clean
                       end
        tier, state = WorkTrees::List.tier_would_conflict(@has_merge_tree_conflicts, wt_conflicts)
        return state if tier.fired? && state
        return nil if tier.wait?

        return nil unless counts = @counts

        is_clean = if wt = @worktree_data
                     diff = wt.working_tree_diff
                     status = wt.working_tree_status
                     return nil unless diff && status
                     diff.empty? && !status.untracked?
                   else
                     true
                   end

        tier, state = WorkTrees::List.tier_integration_or_counts(counts, is_clean, nil)
        return state if tier.fired?
        nil
      end

      def self.new_branch(head : String, branch : String) : ListItem
        new(branch: branch, head: head, kind: ItemKind::Branch)
      end

      # Ported from upstream build_worktree_item: creates a ListItem from
      # core worktree data with all computed fields set to nil.
      def self.build_worktree(head : String, branch : String, worktree_data : WorktreeData? = nil) : ListItem
        kind = worktree_data ? ItemKind::Worktree : ItemKind::Branch
        item = new(branch: branch, head: head, kind: kind, worktree_data: worktree_data)
        # All computed fields default to nil (already the default)
        item
      end
    end
  end
end
