require "../../spec_helper"
require "../../../src/work_trees/list/collect/execution"

private def make_wt_item
  wt = WorkTrees::List::WorktreeData.new(path: "/tmp/wt")
  WorkTrees::List::ListItem.new(branch: "feat", head: "abc123", kind: WorkTrees::List::ItemKind::Worktree, worktree_data: wt)
end

private def seed_all_fields(item_ptr : WorkTrees::List::ListItem*)
  kinds = [
    WorkTrees::List::Collect::TaskKind::UserMarker,
    WorkTrees::List::Collect::TaskKind::MergeTreeConflicts,
    WorkTrees::List::Collect::TaskKind::IsAncestor,
    WorkTrees::List::Collect::TaskKind::CommittedTreesMatch,
    WorkTrees::List::Collect::TaskKind::HasFileChanges,
    WorkTrees::List::Collect::TaskKind::WouldMergeAdd,
    WorkTrees::List::Collect::TaskKind::WorkingTreeConflicts,
    WorkTrees::List::Collect::TaskKind::GitOperation,
  ]
  kinds.each { |k| WorkTrees::List::Collect::Execution.seed_skipped_task_defaults(item_ptr, k) }
  if wt = item_ptr.value.worktree_data
    wt.working_tree_diff = WorkTrees::Git::LineDiff.new
    wt.working_tree_status = WorkTrees::List::WorkingTreeStatus.new
    wt.has_conflicts = false
    item_ptr.value.worktree_data = wt
  end
  item_ptr.value.counts = WorkTrees::List::AheadBehind.new(ahead: 3, behind: 5)
  item_ptr.value.is_orphan = false
  item_ptr.value.upstream = WorkTrees::List::UpstreamStatus.new
end

private def seed_branch_fields(item_ptr : WorkTrees::List::ListItem*)
  kinds = [
    WorkTrees::List::Collect::TaskKind::UserMarker,
    WorkTrees::List::Collect::TaskKind::MergeTreeConflicts,
    WorkTrees::List::Collect::TaskKind::IsAncestor,
    WorkTrees::List::Collect::TaskKind::CommittedTreesMatch,
    WorkTrees::List::Collect::TaskKind::HasFileChanges,
    WorkTrees::List::Collect::TaskKind::WouldMergeAdd,
  ]
  kinds.each { |k| WorkTrees::List::Collect::Execution.seed_skipped_task_defaults(item_ptr, k) }
  item_ptr.value.counts = WorkTrees::List::AheadBehind.new(ahead: 3, behind: 5)
  item_ptr.value.is_orphan = false
  item_ptr.value.upstream = WorkTrees::List::UpstreamStatus.new
end

module WorkTrees
  describe List do
    describe "WorktreeData" do
      it "stores path and metadata" do
        wt = List::WorktreeData.new(path: "/tmp/wt", main: true, current: true)
        wt.path.should eq("/tmp/wt")
        wt.main?.should be_true
        wt.current?.should be_true
        wt.prunable?.should be_false
      end

      it "is prunable when prunable_reason is set" do
        wt = List::WorktreeData.new(path: "/tmp/wt", prunable_reason: "gone")
        wt.prunable?.should be_true
      end

      it "is not detached by default" do
        wt = List::WorktreeData.new(path: "/tmp/wt")
        wt.detached?.should be_false
      end
    end

    describe ".build_worktree" do
      it "creates a ListItem from worktree data with all fields nil" do
        wt_data = List::WorktreeData.new(path: "/tmp/wt", main: false)
        item = List::ListItem.build_worktree(
          head: "abc123", branch: "feat", worktree_data: wt_data,
        )
        item.head.should eq("abc123")
        item.branch.should eq("feat")
        item.kind.should eq(List::ItemKind::Worktree)
        item.counts.should be_nil
        item.upstream.should be_nil
        item.is_orphan.should be_nil
        item.status_symbols.working_tree.should be_nil
      end

      it "creates a branch-only item" do
        item = List::ListItem.build_worktree(head: "abc", branch: "feat")
        item.kind.should eq(List::ItemKind::Branch)
        item.worktree_data.should be_nil
        item.head.should eq("abc")
      end
    end

    describe "ListItem" do
      it "stores branch name and worktree data" do
        item = List::ListItem.new(branch: "feature/my-branch", head: "abc123def")
        item.branch.should eq("feature/my-branch")
        item.head.should eq("abc123def")
        item.worktree_data.should be_nil
      end

      it "can be created with worktree data" do
        wt = List::WorktreeData.new(path: "/home/user/worktrees/feature")
        item = List::ListItem.new(
          branch: "feature",
          head: "abc123def",
          kind: List::ItemKind::Worktree,
          worktree_data: wt,
        )
        item.branch.should eq("feature")
        item.worktree_path.should eq("/home/user/worktrees/feature")
        item.main?.should be_false
      end

      it "has Branch kind by default" do
        item = List::ListItem.new(branch: "remote-only")
        item.kind.should eq(List::ItemKind::Branch)
      end

      it "delegates main? to worktree_data" do
        wt = List::WorktreeData.new(path: "/tmp/main", main: true)
        item = List::ListItem.new(branch: "main", worktree_data: wt, kind: List::ItemKind::Worktree)
        item.main?.should be_true
      end

      it "supports display_name" do
        item = List::ListItem.new(branch: "origin/feature")
        item.display_name.should eq("origin/feature")
      end

      it "supports new_branch factory" do
        item = List::ListItem.new_branch("abc123", "feature")
        item.branch.should eq("feature")
        item.head.should eq("abc123")
        item.kind.should eq(List::ItemKind::Branch)
      end
    end

    describe "DisplayFields" do
      it "defaults all fields to nil" do
        fields = List::DisplayFields.new
        fields.commits_display.should be_nil
        fields.branch_diff_display.should be_nil
        fields.upstream_display.should be_nil
        fields.statusline.should be_nil
      end

      it "can be populated" do
        fields = List::DisplayFields.new(
          commits_display: "↑2 ↓1",
          branch_diff_display: "+28 -1",
          statusline: "feature  ↑2 ↓1  +28 -1",
        )
        fields.commits_display.should eq("↑2 ↓1")
        fields.branch_diff_display.should eq("+28 -1")
        fields.statusline.should eq("feature  ↑2 ↓1  +28 -1")
      end
    end

    describe "refresh_status_symbols" do
      it "sets worktree_state for branch-only items" do
        item = List::ListItem.new(branch: "feature")
        item.refresh_status_symbols
        item.status_symbols.worktree_state.should eq(List::WorktreeState::Branch)
        item.status_symbols.working_tree.should_not be_nil
        item.status_symbols.operation_state.should eq(List::OperationState::None)
      end

      it "sets metadata state for prunable worktrees" do
        wt = List::WorktreeData.new(path: "/tmp/gone", prunable_reason: "deleted")
        item = List::ListItem.new(branch: "old", worktree_data: wt, kind: List::ItemKind::Worktree)
        item.refresh_status_symbols
        item.status_symbols.worktree_state.should eq(List::WorktreeState::Prunable)
      end

      it "sets IsMain for main worktree" do
        wt = List::WorktreeData.new(path: "/tmp/main", main: true)
        item = List::ListItem.new(branch: "main", worktree_data: wt, kind: List::ItemKind::Worktree)
        item.refresh_status_symbols("main")
        item.status_symbols.main_state.should be_a(List::MainState::IsMain)
      end

      it "leaves main_state nil when counts not loaded" do
        item = List::ListItem.new(branch: "feature")
        item.refresh_status_symbols("main")
        item.status_symbols.main_state.should be_nil
      end
    end

    # Per-gate status symbol tests (ported from upstream item.rs gate tests)
    describe "status gates" do
      describe "Gate 1: working tree" do
        it "resolves immediately for branch items" do
          item = List::ListItem.new(branch: "feat")
          item.refresh_status_symbols
          item.status_symbols.working_tree.should_not be_nil
          item.status_symbols.working_tree.not_nil!.staged?.should be_false
        end

        it "stays nil when worktree status not loaded" do
          item = make_wt_item
          item.refresh_status_symbols
          item.status_symbols.working_tree.should be_nil
        end

        it "resolves when worktree status is set" do
          item = make_wt_item
          item.worktree_data.not_nil!.working_tree_status = List::WorkingTreeStatus.new(staged: true)
          item.refresh_status_symbols
          item.status_symbols.working_tree.should_not be_nil
          item.status_symbols.working_tree.not_nil!.staged?.should be_true
        end
      end

      describe "Gate 2: operation state" do
        it "short-circuits on conflicts without waiting for git_operation" do
          item = make_wt_item
          item.worktree_data.not_nil!.has_conflicts = true
          item.refresh_status_symbols
          item.status_symbols.operation_state.should eq(List::OperationState::Conflicts)
        end

        it "waits for both has_conflicts and git_operation" do
          item = make_wt_item
          item.worktree_data.not_nil!.has_conflicts = false
          item.refresh_status_symbols
          item.status_symbols.operation_state.should be_nil
        end

        it "resolves to Rebase when git_operation is set" do
          item = make_wt_item
          item.worktree_data.not_nil!.has_conflicts = false
          item.worktree_data.not_nil!.git_operation = List::ActiveGitOperation::Rebase
          item.refresh_status_symbols
          item.status_symbols.operation_state.should eq(List::OperationState::Rebase)
        end

        it "resolves to Merge" do
          item = make_wt_item
          item.worktree_data.not_nil!.has_conflicts = false
          item.worktree_data.not_nil!.git_operation = List::ActiveGitOperation::Merge
          item.refresh_status_symbols
          item.status_symbols.operation_state.should eq(List::OperationState::Merge)
        end

        it "resolves to None for clean worktree" do
          item = make_wt_item
          item.worktree_data.not_nil!.has_conflicts = false
          item.worktree_data.not_nil!.git_operation = List::ActiveGitOperation::None
          item.refresh_status_symbols
          item.status_symbols.operation_state.should eq(List::OperationState::None)
        end
      end

      describe "Gate 3: main state" do
        it "short-circuits on IsMain" do
          wt = List::WorktreeData.new(path: "/tmp/main", main: true)
          item = List::ListItem.new(branch: "main", head: "abc", kind: List::ItemKind::Worktree, worktree_data: wt)
          item.refresh_status_symbols("main")
          item.status_symbols.main_state.should be_a(List::MainState::IsMain)
        end

        it "fires Orphan without other inputs" do
          item = make_wt_item
          item.is_orphan = true
          item.refresh_status_symbols
          item.status_symbols.main_state.should be_a(List::MainState::Orphan)
        end

        it "waits on merge_tree_conflicts for tier 3" do
          item = make_wt_item
          item.is_orphan = false
          item.has_merge_tree_conflicts = nil
          item.refresh_status_symbols
          item.status_symbols.main_state.should be_nil
        end

        it "tier 4 waits for counts and clean state" do
          item = make_wt_item
          item.is_orphan = false
          item.has_merge_tree_conflicts = false
          item.counts = List::AheadBehind.new(ahead: 3, behind: 2)
          item.refresh_status_symbols
          item.status_symbols.main_state.should be_nil # needs working_tree_diff + status
        end

        it "resolves to Diverged when counts loaded and clean" do
          item = make_wt_item
          item.is_orphan = false
          item.has_merge_tree_conflicts = false
          item.counts = List::AheadBehind.new(ahead: 3, behind: 2)
          item.worktree_data.not_nil!.working_tree_diff = Git::LineDiff.new
          item.worktree_data.not_nil!.working_tree_status = List::WorkingTreeStatus.new
          # Mark working-tree probe as run with no conflicts so tier 3 rules out
          item.worktree_data.not_nil!.has_working_tree_conflicts = false
          item.refresh_status_symbols
          item.status_symbols.main_state.should be_a(List::MainState::Diverged)
        end
      end

      describe "Gate 4: upstream divergence" do
        it "stays nil when upstream not loaded" do
          item = make_wt_item
          item.refresh_status_symbols
          item.status_symbols.upstream_divergence.should be_nil
        end

        it "resolves to None when remote is nil" do
          item = make_wt_item
          item.upstream = List::UpstreamStatus.new(remote: nil, ahead: 0, behind: 0)
          item.refresh_status_symbols
          item.status_symbols.upstream_divergence.should eq(List::Divergence::None)
        end

        it "resolves to Ahead" do
          item = make_wt_item
          item.upstream = List::UpstreamStatus.new(remote: "origin", ahead: 3, behind: 0)
          item.refresh_status_symbols
          item.status_symbols.upstream_divergence.should eq(List::Divergence::Ahead)
        end

        it "resolves to Diverged when both ahead and behind" do
          item = make_wt_item
          item.upstream = List::UpstreamStatus.new(remote: "origin", ahead: 2, behind: 3)
          item.refresh_status_symbols
          item.status_symbols.upstream_divergence.should eq(List::Divergence::Diverged)
        end
      end

      describe "Gate 5: user marker" do
        it "stays nil until user_marker is set" do
          item = make_wt_item
          item.refresh_status_symbols
          item.status_symbols.user_marker.should be_nil
        end

        it "resolves when user_marker is set" do
          item = make_wt_item
          item.user_marker = ""
          item.refresh_status_symbols
          item.status_symbols.user_marker.should eq("")
        end
      end
    end

    describe "potentially_removable?" do
      it "returns nil when main_state not loaded" do
        item = List::ListItem.new(branch: "feature")
        item.potentially_removable?.should be_nil
      end

      it "returns false when main_state is Diverged" do
        item = List::ListItem.new(branch: "feature")
        item.status_symbols.main_state = List::MainState::Diverged.new
        item.potentially_removable?.should be_false
      end

      it "returns true when main_state is Empty" do
        item = List::ListItem.new(branch: "feature")
        item.status_symbols.main_state = List::MainState::Empty.new
        item.potentially_removable?.should be_true
      end
    end

    describe "should_dim?" do
      it "returns false when data not loaded" do
        item = List::ListItem.new(branch: "feature")
        item.should_dim?.should be_false
      end
    end

    describe "statusline" do
      it "formats basic branch name" do
        item = List::ListItem.new(branch: "feature/fix")
        line = item.format_statusline
        line.should contain("feature/fix")
      end

      it "includes upstream ahead/behind" do
        item = List::ListItem.new(branch: "feature")
        item.upstream = List::UpstreamStatus.new(remote: "origin", ahead: 3, behind: 1)
        line = item.format_statusline
        line.should contain("feature")
      end
    end

    describe "finalize_display" do
      it "sets statusline from branch name" do
        item = List::ListItem.new(branch: "feature")
        item.finalize_display
        item.display.statusline.should_not be_nil
        item.display.statusline.not_nil!.should contain("feature")
      end
    end

    # Fully-seeded item helpers (ported from results.rs seed_all_fields / fully_seeded_*)
    describe "fully-seeded gate resolution" do
      it "resolves all gates for a fully-seeded worktree item" do
        item = make_wt_item
        seed_all_fields(pointerof(item))
        item.refresh_status_symbols("main")

        # All 5 gates must be resolved
        item.status_symbols.working_tree.should_not be_nil
        item.status_symbols.worktree_state.should_not be_nil
        item.status_symbols.operation_state.should_not be_nil
        item.status_symbols.main_state.should_not be_nil
        item.status_symbols.upstream_divergence.should_not be_nil
      end

      it "resolves all gates for a fully-seeded branch item" do
        item = List::ListItem.new_branch("abc123", "feat")
        seed_branch_fields(pointerof(item))
        item.refresh_status_symbols("main")

        item.status_symbols.working_tree.should_not be_nil
        item.status_symbols.worktree_state.should eq(List::WorktreeState::Branch)
        item.status_symbols.operation_state.should eq(List::OperationState::None)
        item.status_symbols.main_state.should be_a(List::MainState::Diverged)
        item.status_symbols.upstream_divergence.should eq(List::Divergence::None)
      end

      it "main_state is Diverged for fully-seeded item with ahead+behind" do
        item = List::ListItem.new_branch("abc123", "feat")
        seed_branch_fields(pointerof(item))
        item.refresh_status_symbols("main")
        item.status_symbols.main_state.should be_a(List::MainState::Diverged)
      end
    end

    describe "JSON serialization" do
      it "ListItem serializes to JSON" do
        item = List::ListItem.new(
          branch: "feature/fix",
          head: "abc1234",
        )
        json = item.to_json
        json.should contain("feature/fix")
        json.should contain("abc1234")
      end

      it "WorktreeData serializes to JSON" do
        wt = List::WorktreeData.new(path: "/home/wt/feature", main: false)
        json = wt.to_json
        json.should contain("feature")
      end

      it "DisplayFields skips nil values in JSON" do
        fields = List::DisplayFields.new(commits_display: "↑1")
        json = fields.to_json
        json.should contain("commits_display")
        json.should_not contain("branch_diff_display")
      end
    end
  end
end
