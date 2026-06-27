require "../../../spec_helper"
require "../../../../src/work_trees/list/collect/collect_options"

module WorkTrees::List::Collect
  describe CollectOptions do
    it "defaults all fields" do
      opts = CollectOptions.new
      opts.skip_tasks.should be_empty
      opts.url_template.should be_nil
      opts.llm_command.should be_nil
      opts.default_branch.should be_nil
      opts.integration_targets.should be_nil
      opts.snapshot.should be_nil
      opts.include_untracked_in_working_diff?.should be_false
    end

    it "can be configured with skip_tasks" do
      opts = CollectOptions.new(skip_tasks: Set{TaskKind::BranchDiff, TaskKind::CiStatus})
      opts.skip_tasks.includes?(TaskKind::BranchDiff).should be_true
      opts.skip_tasks.includes?(TaskKind::CiStatus).should be_true
    end

    it "can carry URL template and LLM command" do
      opts = CollectOptions.new(
        url_template: "http://localhost:{{ branch | hash_port }}",
        llm_command: "claude",
        default_branch: "main",
      )
      opts.url_template.should eq("http://localhost:{{ branch | hash_port }}")
      opts.llm_command.should eq("claude")
      opts.default_branch.should eq("main")
    end
  end

  describe ".collect_sync" do
    it "fills items with task results" do
      wt = WorktreeData.new(path: "/tmp/wt")
      item = ListItem.new(branch: "feat", head: "abc123", kind: ItemKind::Worktree, worktree_data: wt)
      items = [item]

      repo = Git::Repository.at(Dir.current)
      options = CollectOptions.new(
        skip_tasks: Set{
          TaskKind::CiStatus, TaskKind::UrlStatus, TaskKind::SummaryGenerate,
          TaskKind::BranchDiff, TaskKind::WouldMergeAdd,
        },
      )

      Collect.collect_sync(repo, items, options, "main")

      items[0].counts.should_not be_nil
      items[0].upstream.should_not be_nil
      items[0].is_orphan.should eq(false)
      items[0].has_file_changes.should eq(true) # conservative default
    end

    it "skips tasks in skip_tasks set" do
      item = ListItem.new_branch("abc123", "feat")
      items = [item]

      repo = Git::Repository.at(Dir.current)
      options = CollectOptions.new(
        skip_tasks: Set{TaskKind::AheadBehind, TaskKind::Upstream},
      )

      Collect.collect_sync(repo, items, options, "main")

      # Skipped tasks seed conservative defaults
      items[0].is_orphan.should eq(false) # seeded
      items[0].counts.should be_nil       # AheadBehind skipped, not seeded (per design)
    end
  end

  describe ".collect_async" do
    it "spawns task fibers and drains results through channel" do
      item = ListItem.new_branch("abc123", "feat")
      items = [item]

      repo = Git::Repository.at(Dir.current)
      options = CollectOptions.new(
        skip_tasks: Set{
          TaskKind::CiStatus, TaskKind::UrlStatus, TaskKind::SummaryGenerate,
          TaskKind::BranchDiff, TaskKind::WouldMergeAdd, TaskKind::GitOperation,
          TaskKind::WorkingTreeDiff, TaskKind::WorkingTreeConflicts,
          TaskKind::MergeTreeConflicts, TaskKind::CommittedTreesMatch,
        },
      )

      Collect.collect_async(repo, items, options, "main")
      items[0].counts.should_not be_nil
      items[0].upstream.should_not be_nil
      items[0].is_orphan.should eq(false)       # seeded by AheadBehind
      items[0].has_file_changes.should eq(true) # conservative default
    end

    it "handles empty item list" do
      repo = Git::Repository.at(Dir.current)
      items = [] of ListItem
      options = CollectOptions.new
      Collect.collect_async(repo, items, options, nil)
    end
  end

  describe "worktree_branch_set" do
    it "extracts branch names from worktree info" do
      wts = [
        {path: "/tmp/main", branch: "main"},
        {path: "/tmp/feat", branch: "feature"},
        {path: "/tmp/detached", branch: nil},
      ]
      result = worktree_branch_set(wts)
      result.size.should eq(2)
      result.includes?("main").should be_true
      result.includes?("feature").should be_true
    end

    it "returns empty for all nil branches" do
      wts = [{path: "/tmp/a", branch: nil}]
      result = worktree_branch_set(wts)
      result.empty?.should be_true
    end
  end
end
