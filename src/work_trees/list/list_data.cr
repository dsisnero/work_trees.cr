# ListData — crystal port of worktrunk/src/commands/list/model/item.rs ListData
# and collect/mod.rs orchestration.
#
# Bridges the collect pipeline to the wt list command output.

require "./item"
require "./collect/collect_options"

module WorkTrees
  module List
    # Container for list command results.
    struct ListData
      include JSON::Serializable

      property items : Array(ListItem)

      def initialize(@items : Array(ListItem) = [] of ListItem)
      end

      # Build ListData from a repository, optionally with full detail.
      def self.from_repo(repo : Git::Repository, full : Bool) : ListData?
        worktrees = repo.list_worktrees
        return nil if worktrees.empty?

        items = [] of ListItem
        is_main = false
        is_current = false

        worktrees.each do |worktree|
          is_main = true if items.empty?
          wt_data = WorktreeData.new(
            path: worktree.path,
            main: is_main,
            current: false,
            detached: worktree.detached?,
            locked_reason: worktree.locked,
            prunable_reason: worktree.prunable,
          )
          item = ListItem.new(
            branch: worktree.branch || "(detached)",
            head: worktree.head,
            kind: ItemKind::Worktree,
            worktree_data: wt_data,
          )
          items << item
        end

        # Build skip list based on mode
        skip = Set(Collect::TaskKind).new
        unless full
          skip.add(Collect::TaskKind::BranchDiff)
          skip.add(Collect::TaskKind::CiStatus)
          skip.add(Collect::TaskKind::SummaryGenerate)
          skip.add(Collect::TaskKind::WouldMergeAdd)
          skip.add(Collect::TaskKind::WorkingTreeConflicts)
        end

        options = Collect::CollectOptions.new(skip_tasks: skip)
        default_branch = repo.default_branch rescue nil

        Collect.collect_sync(repo, items, options, default_branch)

        ListData.new(items: items)
      end
    end
  end
end
