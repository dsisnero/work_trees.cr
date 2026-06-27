# Collect options — Crystal port of worktrunk/src/commands/list/collect/mod.rs
#
# CollectOptions (task/column control), worktree_branch_set helper.

require "./types"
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
