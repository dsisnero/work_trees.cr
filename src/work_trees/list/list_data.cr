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

      # Build ListData from a repository, optionally with branches and full detail.
      def self.from_repo(repo : Git::Repository, full : Bool, *, branches : Bool = false) : ListData?
        worktrees = repo.list_worktrees
        return nil if worktrees.empty? && !branches

        items = [] of ListItem
        seen_branches = Set(String).new

        current_wt = repo.current_worktree
        current_path = File.real_path(current_wt.path) rescue nil
        primary_path = worktrees.first?.try { |wt| File.real_path(wt.path) rescue nil }

        worktrees.each_with_index do |worktree, idx|
          wt_real = File.real_path(worktree.path) rescue nil
          is_current = current_path != nil && wt_real != nil && current_path == wt_real
          is_main = primary_path != nil && wt_real != nil && primary_path == wt_real
          wt_data = WorktreeData.new(
            path: worktree.path,
            main: is_main,
            current: is_current,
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
          if branch = worktree.branch
            seen_branches << branch
          end
          items << item
        end

        # Include standalone branches (no worktree) if requested
        if branches
          result = Cmd.new("git")
            .args(["for-each-ref", "--format=%(refname:short)%00%(objectname:short)", "refs/heads/"])
            .current_dir(repo.discovery_path)
            .run
          if result.success?
            result.stdout.split('\n').each do |line|
              next if line.strip.empty?
              parts = line.split('\0')
              branch_name = parts[0]?
              head_sha = parts[1]? || ""
              next unless branch_name
              next if seen_branches.includes?(branch_name)
              seen_branches << branch_name
              items << ListItem.new_branch(head_sha, branch_name)
            end
          end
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
