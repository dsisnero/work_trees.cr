require "../../spec_helper"
require "../../../src/work_trees/list/summary_metrics"

module WorkTrees::List
  describe SummaryMetrics do
    describe ".default" do
      it "starts with all zeros" do
        m = SummaryMetrics.new
        m.worktrees.should eq(0)
        m.local_branches.should eq(0)
        m.remote_branches.should eq(0)
        m.dirty_worktrees.should eq(0)
        m.ahead_items.should eq(0)
      end
    end

    describe ".from_items" do
      it "counts worktrees" do
        wt1 = WorktreeData.new(path: "/tmp/a")
        wt2 = WorktreeData.new(path: "/tmp/b")
        items = [
          ListItem.new(branch: "main", worktree_data: wt1, kind: ItemKind::Worktree),
          ListItem.new(branch: "feat", worktree_data: wt2, kind: ItemKind::Worktree),
        ]
        m = SummaryMetrics.from_items(items)
        m.worktrees.should eq(2)
      end

      it "counts branch-only items as branches" do
        wt = WorktreeData.new(path: "/tmp/main")
        items = [
          ListItem.new(branch: "main", worktree_data: wt, kind: ItemKind::Worktree),
          ListItem.new_branch("abc", "standalone"),
        ]
        m = SummaryMetrics.from_items(items)
        m.worktrees.should eq(1)
        m.local_branches.should be > 0
      end
    end

    describe "#summary_parts" do
      it "formats single worktree" do
        m = SummaryMetrics.new(worktrees: 1)
        parts = m.summary_parts(false, 0)
        parts.should contain("1 worktree")
      end

      it "formats multiple worktrees" do
        m = SummaryMetrics.new(worktrees: 3)
        parts = m.summary_parts(false, 0)
        parts.should contain("3 worktrees")
      end

      it "includes branches when requested" do
        m = SummaryMetrics.new(worktrees: 2, local_branches: 5, remote_branches: 10)
        parts = m.summary_parts(true, 0)
        parts.should contain("2 worktrees")
        parts.should contain("5 branches")
        parts.should contain("10 remote branches")
      end

      it "reports dirty worktrees" do
        m = SummaryMetrics.new(worktrees: 3, dirty_worktrees: 2)
        parts = m.summary_parts(false, 0)
        parts.any? { |p| p.includes?("dirty") }.should be_true
      end

      it "reports ahead items" do
        m = SummaryMetrics.new(worktrees: 2, ahead_items: 1)
        parts = m.summary_parts(false, 0)
        parts.any? { |p| p.includes?("ahead") }.should be_true
      end
    end
  end
end
