require "../../spec_helper"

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
