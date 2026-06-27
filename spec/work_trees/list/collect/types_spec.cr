require "../../../spec_helper"
require "../../../../src/work_trees/list/collect/types"

module WorkTrees::List::Collect
  describe TaskKind do
    it "has AheadBehind as a variant" do
      TaskKind::AheadBehind.should be_a(TaskKind)
    end

    it "identifies network tasks" do
      TaskKind::CiStatus.network?.should be_true
      TaskKind::UrlStatus.network?.should be_true
      TaskKind::SummaryGenerate.network?.should be_true
    end

    it "identifies non-network tasks" do
      TaskKind::AheadBehind.network?.should be_false
      TaskKind::BranchDiff.network?.should be_false
      TaskKind::WorkingTreeDiff.network?.should be_false
    end
  end

  describe ErrorCause do
    it "has Timeout and Other variants" do
      ErrorCause::Timeout.should be_a(ErrorCause)
      ErrorCause::Other.should be_a(ErrorCause)
    end
  end

  describe TaskResult do
    it "AheadBehindResult carries counts and item_idx" do
      counts = AheadBehind.new(ahead: 3, behind: 2)
      result = AheadBehindResult.new(1, counts, is_orphan: false)
      result.item_idx.should eq(1)
      result.counts.ahead.should eq(3)
      result.counts.behind.should eq(2)
      result.is_orphan?.should be_false
    end

    it "BranchDiffResult carries BranchDiffTotals" do
      diff = Git::LineDiff.new(added: 100, deleted: 50)
      totals = BranchDiffTotals.new(diff)
      result = BranchDiffResult.new(2, totals)
      result.item_idx.should eq(2)
      result.branch_diff.diff.added.should eq(100)
    end

    it "WorkingTreeDiffResult carries diff and status" do
      diff = Git::LineDiff.new(added: 5, deleted: 2)
      status = WorkingTreeStatus.new(modified: true)
      result = WorkingTreeDiffResult.new(0, diff, status, has_conflicts: false)
      result.item_idx.should eq(0)
      result.working_tree_status.modified?.should be_true
      result.has_conflicts?.should be_false
    end

    it "UpstreamResult carries UpstreamStatus" do
      upstream = UpstreamStatus.new(remote: "origin", ahead: 1, behind: 0)
      result = UpstreamResult.new(3, upstream)
      result.upstream.remote.should eq("origin")
    end

    it "CommittedTreesMatchResult carries bool" do
      result = CommittedTreesMatchResult.new(1, committed_trees_match: true)
      result.committed_trees_match?.should be_true
    end

    it "WorkingTreeConflictsResult carries optional bool" do
      result = WorkingTreeConflictsResult.new(2, has_working_tree_conflicts: nil)
      result.has_working_tree_conflicts.should be_nil
    end
  end

  describe TaskError do
    it "stores item index, kind, message, and cause" do
      error = TaskError.new(0, TaskKind::AheadBehind, "test error", ErrorCause::Other)
      error.item_idx.should eq(0)
      error.kind.should eq(TaskKind::AheadBehind)
      error.message.should eq("test error")
    end

    it "is_timeout is false for Other cause" do
      error = TaskError.new(0, TaskKind::AheadBehind, "test error", ErrorCause::Other)
      error.timeout?.should be_false
    end

    it "is_timeout is true for Timeout cause" do
      error = TaskError.new(0, TaskKind::AheadBehind, "timed out", ErrorCause::Timeout)
      error.timeout?.should be_true
    end

    it "identifies each TaskKind variant as network or not" do
      network = [TaskKind::CiStatus, TaskKind::UrlStatus, TaskKind::SummaryGenerate]
      all_kinds = TaskKind.values
      all_kinds.each do |kind|
        if network.includes?(kind)
          kind.network?.should be_true
        else
          kind.network?.should be_false
        end
      end
    end
  end
end
