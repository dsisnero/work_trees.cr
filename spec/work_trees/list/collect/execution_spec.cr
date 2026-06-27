require "../../../spec_helper"
require "../../../../src/work_trees/list/collect/execution"

private def make_wt_item
  wt = WorkTrees::List::WorktreeData.new(path: "/tmp/wt")
  WorkTrees::List::ListItem.new(branch: "feat", head: "abc123", kind: WorkTrees::List::ItemKind::Worktree, worktree_data: wt)
end

module WorkTrees::List::Collect
  describe "COMMIT_TASKS" do
    it "includes tasks that need a valid commit SHA" do
      tasks = COMMIT_TASKS
      tasks.should contain(TaskKind::AheadBehind)
      tasks.should contain(TaskKind::CommittedTreesMatch)
      tasks.should contain(TaskKind::HasFileChanges)
      tasks.should contain(TaskKind::IsAncestor)
      tasks.should contain(TaskKind::BranchDiff)
      tasks.should contain(TaskKind::MergeTreeConflicts)
      tasks.should contain(TaskKind::WouldMergeAdd)
      tasks.should contain(TaskKind::CiStatus)
      tasks.should contain(TaskKind::Upstream)
    end

    it "excludes tasks that don't need a commit SHA" do
      COMMIT_TASKS.should_not contain(TaskKind::WorkingTreeDiff)
      COMMIT_TASKS.should_not contain(TaskKind::WorkingTreeConflicts)
    end
  end

  describe Execution do
    describe ".seed_unborn_main_state" do
      it "sets main_state to IsMain for main worktree" do
        item = make_wt_item
        item.worktree_data.not_nil!.main = true
        Execution.seed_unborn_main_state(pointerof(item))
        item.status_symbols.main_state.should be_a(MainState::IsMain)
      end

      it "sets main_state to None for non-main branch" do
        item = make_wt_item
        Execution.seed_unborn_main_state(pointerof(item))
        item.status_symbols.main_state.should be_a(MainState::None)
      end
    end

    describe ".seed_prunable_item" do
      it "sets all status symbols to defaults" do
        item = make_wt_item
        Execution.seed_prunable_item(pointerof(item))
        item.status_symbols.working_tree.should_not be_nil
        item.status_symbols.operation_state.should eq(OperationState::None)
        item.status_symbols.worktree_state.should eq(WorktreeState::Prunable)
        item.status_symbols.main_state.should be_a(MainState::None)
        item.status_symbols.upstream_divergence.should eq(Divergence::None)
        item.status_symbols.user_marker.should eq("")
      end
    end
  end

  describe ExpectedResults do
    it "starts with count 0" do
      er = ExpectedResults.new
      er.count.should eq(0)
    end

    it "tracks expected results per item" do
      er = ExpectedResults.new
      er.expect(0, TaskKind::AheadBehind)
      er.expect(0, TaskKind::Upstream)
      er.expect(1, TaskKind::CiStatus)

      er.count.should eq(3)
      er.results_for(0).should eq([TaskKind::AheadBehind, TaskKind::Upstream])
      er.results_for(1).should eq([TaskKind::CiStatus])
    end

    it "results_for returns empty for unknown item" do
      er = ExpectedResults.new
      er.results_for(42).should be_empty
    end
  end

  describe Execution do
    describe ".seed_skipped_task_defaults" do
      it "seeds is_orphan=false for AheadBehind" do
        item = make_wt_item
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::AheadBehind)
        item.is_orphan.should eq(false)
      end

      it "seeds upstream default for Upstream" do
        item = make_wt_item
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::Upstream)
        item.upstream.should_not be_nil
        item.upstream.not_nil!.remote.should be_nil
      end

      it "seeds conservative has_file_changes=true" do
        item = make_wt_item
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::HasFileChanges)
        item.has_file_changes.should eq(true)
      end

      it "seeds conservative is_ancestor=false" do
        item = make_wt_item
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::IsAncestor)
        item.is_ancestor.should eq(false)
      end

      it "seeds merge_tree_conflicts=false" do
        item = make_wt_item
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::MergeTreeConflicts)
        item.has_merge_tree_conflicts.should eq(false)
      end

      it "seeds user_marker=None" do
        item = make_wt_item
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::UserMarker)
        item.user_marker.should eq("")
      end

      it "no-ops for non-status columns (BranchDiff, CiStatus, UrlStatus, SummaryGenerate)" do
        item = make_wt_item
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::BranchDiff)
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::CiStatus)
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::UrlStatus)
        Execution.seed_skipped_task_defaults(pointerof(item), TaskKind::SummaryGenerate)
        # No changes to status fields
        item.is_ancestor.should be_nil
        item.has_merge_tree_conflicts.should be_nil
      end
    end
  end
end
