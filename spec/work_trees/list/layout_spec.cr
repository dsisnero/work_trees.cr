require "../../spec_helper"
require "../../../src/work_trees/list/layout"

module WorkTrees::List
  describe Layout do
    describe ".fit_header" do
      it "returns data width when data is wider than header" do
        Layout.fit_header("Age", 10).should eq(10)
      end

      it "returns header width when header is wider than data" do
        Layout.fit_header("Branch", 3).should eq(6)
      end

      it "returns header width when data is empty" do
        Layout.fit_header("Status", 0).should eq(6)
      end

      it "returns equal width when header and data widths match" do
        Layout.fit_header("Path", 4).should eq(4)
      end
    end

    describe ".try_allocate" do
      it "allocates ideal width for first column without spacing" do
        remaining = 100
        allocated = Layout.try_allocate(pointerof(remaining), 20, nil, 2, true)
        allocated.should eq(20)
        remaining.should eq(80)
      end

      it "subtracts spacing for subsequent columns" do
        remaining = 80
        allocated = Layout.try_allocate(pointerof(remaining), 15, nil, 2, false)
        allocated.should eq(15)
        remaining.should eq(63)
      end

      it "returns 0 for zero ideal_width" do
        remaining = 50
        allocated = Layout.try_allocate(pointerof(remaining), 0, nil, 2, false)
        allocated.should eq(0)
        remaining.should eq(50)
      end

      it "returns 0 when insufficient space and no min_width" do
        remaining = 10
        allocated = Layout.try_allocate(pointerof(remaining), 20, nil, 2, false)
        allocated.should eq(0)
        remaining.should eq(10)
      end

      it "allocates ideal when it fits with min_width" do
        remaining = 30
        allocated = Layout.try_allocate(pointerof(remaining), 20, 6, 2, false)
        allocated.should eq(20)
        remaining.should eq(8)
      end

      it "allocates whatever fits when ideal doesn't fit but min does" do
        remaining = 15
        allocated = Layout.try_allocate(pointerof(remaining), 20, 6, 2, false)
        allocated.should eq(13)
        remaining.should eq(0)
      end

      it "returns 0 when neither ideal nor min fits" do
        remaining = 5
        allocated = Layout.try_allocate(pointerof(remaining), 20, 6, 2, false)
        allocated.should eq(0)
        remaining.should eq(5)
      end

      it "allocates all remaining for first column with min_width" do
        remaining = 10
        allocated = Layout.try_allocate(pointerof(remaining), 20, 6, 2, true)
        allocated.should eq(10)
        remaining.should eq(0)
      end
    end

    describe "DiffVariant#symbols" do
      it "returns plus/minus for Signs" do
        sym = DiffVariant::Signs.symbols
        sym[:positive].should eq("+")
        sym[:negative].should eq("-")
      end

      it "returns up/down arrows for Arrows" do
        sym = DiffVariant::Arrows.symbols
        sym[:positive].should eq("↑")
        sym[:negative].should eq("↓")
      end

      it "returns double-struck arrows for UpstreamArrows" do
        sym = DiffVariant::UpstreamArrows.symbols
        sym[:positive].should eq("⇡")
        sym[:negative].should eq("⇣")
      end
    end

    describe "ColumnDataFlags" do
      it "instantiates with all defaults false" do
        flags = ColumnDataFlags.new
        flags.status?.should be_false
        flags.working_diff?.should be_false
        flags.ahead_behind?.should be_false
        flags.branch_diff?.should be_false
        flags.upstream?.should be_false
        flags.url?.should be_false
        flags.ci_status?.should be_false
        flags.path?.should be_false
      end
    end

    describe "Layout.has_data?" do
      all_true = ColumnDataFlags.new
      all_true.status = true
      all_true.working_diff = true
      all_true.ahead_behind = true
      all_true.branch_diff = true
      all_true.upstream = true
      all_true.url = true
      all_true.ci_status = true
      all_true.path = true
      all_false = ColumnDataFlags.new

      it "returns true for always-data columns even with all false flags" do
        Layout.has_data?(ColumnKind::Gutter, all_false).should be_true
        Layout.has_data?(ColumnKind::Branch, all_false).should be_true
        Layout.has_data?(ColumnKind::Time, all_false).should be_true
        Layout.has_data?(ColumnKind::Commit, all_false).should be_true
        Layout.has_data?(ColumnKind::Summary, all_false).should be_true
        Layout.has_data?(ColumnKind::Message, all_false).should be_true
      end

      it "returns true for flag-dependent columns with all_true" do
        Layout.has_data?(ColumnKind::Status, all_true).should be_true
        Layout.has_data?(ColumnKind::WorkingDiff, all_true).should be_true
        Layout.has_data?(ColumnKind::AheadBehind, all_true).should be_true
        Layout.has_data?(ColumnKind::BranchDiff, all_true).should be_true
        Layout.has_data?(ColumnKind::Upstream, all_true).should be_true
        Layout.has_data?(ColumnKind::Url, all_true).should be_true
        Layout.has_data?(ColumnKind::CiStatus, all_true).should be_true
        Layout.has_data?(ColumnKind::Path, all_true).should be_true
      end

      it "returns false for flag-dependent columns with all_false" do
        Layout.has_data?(ColumnKind::Status, all_false).should be_false
        Layout.has_data?(ColumnKind::WorkingDiff, all_false).should be_false
        Layout.has_data?(ColumnKind::AheadBehind, all_false).should be_false
        Layout.has_data?(ColumnKind::BranchDiff, all_false).should be_false
        Layout.has_data?(ColumnKind::Upstream, all_false).should be_false
        Layout.has_data?(ColumnKind::Url, all_false).should be_false
        Layout.has_data?(ColumnKind::CiStatus, all_false).should be_false
        Layout.has_data?(ColumnKind::Path, all_false).should be_false
      end
    end

    describe "Layout.diff_display_config" do
      it "returns config for WorkingDiff with Signs variant" do
        config = Layout.diff_display_config(ColumnKind::WorkingDiff)
        config.should_not be_nil
        config.not_nil!.variant.should eq(DiffVariant::Signs)
      end

      it "returns config for BranchDiff with Signs variant" do
        config = Layout.diff_display_config(ColumnKind::BranchDiff)
        config.should_not be_nil
        config.not_nil!.variant.should eq(DiffVariant::Signs)
      end

      it "returns config for AheadBehind with Arrows variant" do
        config = Layout.diff_display_config(ColumnKind::AheadBehind)
        config.should_not be_nil
        config.not_nil!.variant.should eq(DiffVariant::Arrows)
      end

      it "returns config for Upstream with UpstreamArrows variant" do
        config = Layout.diff_display_config(ColumnKind::Upstream)
        config.should_not be_nil
        config.not_nil!.variant.should eq(DiffVariant::UpstreamArrows)
      end

      it "returns nil for non-diff columns" do
        Layout.diff_display_config(ColumnKind::Branch).should be_nil
        Layout.diff_display_config(ColumnKind::Status).should be_nil
        Layout.diff_display_config(ColumnKind::Path).should be_nil
        Layout.diff_display_config(ColumnKind::Time).should be_nil
        Layout.diff_display_config(ColumnKind::Message).should be_nil
        Layout.diff_display_config(ColumnKind::Commit).should be_nil
        Layout.diff_display_config(ColumnKind::CiStatus).should be_nil
      end
    end

    describe "estimate_url_width" do
      it "returns 0 when no template" do
        Layout.estimate_url_width(nil, false).should eq(0)
        Layout.estimate_url_width(nil, true).should eq(0)
      end

      it "estimates full URL when no hyperlinks with hash_port" do
        template = "http://localhost:{{ branch | hash_port }}"
        Layout.estimate_url_width(template, false).should eq(22)
      end

      it "returns compact port display with hyperlinks and hash_port" do
        template = "http://localhost:{{ branch | hash_port }}"
        Layout.estimate_url_width(template, true).should eq(6)
      end

      it "estimates full URL for branch variable template" do
        template = "http://localhost/{{ branch }}"
        Layout.estimate_url_width(template, false).should eq(27)
        Layout.estimate_url_width(template, true).should eq(27)
      end

      it "estimates from static template" do
        template = "http://localhost:3000"
        Layout.estimate_url_width(template, false).should eq(21)
        Layout.estimate_url_width(template, true).should eq(6)
      end

      it "estimates from port pattern template" do
        template = "http://localhost:{{ port }}"
        Layout.estimate_url_width(template, false).should eq(template.size)
        Layout.estimate_url_width(template, true).should eq(6)
      end
    end

    describe "build_estimated_widths" do
      it "pre-allocates 3-digit widths for line diffs (Signs variant)" do
        metadata = Layout.build_estimated_widths(20, Set(String).new, true, 0)
        widths = metadata.widths

        widths.working_diff.total.should eq(9)
        widths.working_diff.positive_digits.should eq(3)
        widths.working_diff.negative_digits.should eq(3)

        widths.branch_diff.total.should eq(9)
        widths.branch_diff.positive_digits.should eq(3)
        widths.branch_diff.negative_digits.should eq(3)
      end

      it "pre-allocates 2-digit widths for arrow diffs (Arrows variant)" do
        metadata = Layout.build_estimated_widths(20, Set(String).new, true, 0)
        widths = metadata.widths

        widths.ahead_behind.total.should eq(7)
        widths.ahead_behind.positive_digits.should eq(2)
        widths.ahead_behind.negative_digits.should eq(2)

        widths.upstream.total.should eq(7)
        widths.upstream.positive_digits.should eq(2)
        widths.upstream.negative_digits.should eq(2)
      end

      it "sets data flags to true by default except gated columns" do
        skip = Set{"branch-diff", "ci-status"}
        metadata = Layout.build_estimated_widths(20, skip, true, 0)

        metadata.data_flags.status?.should be_true
        metadata.data_flags.working_diff?.should be_true
        metadata.data_flags.ahead_behind?.should be_true
        metadata.data_flags.upstream?.should be_true
        metadata.data_flags.branch_diff?.should be_false # skipped
        metadata.data_flags.ci_status?.should be_false   # skipped
        metadata.data_flags.path?.should be_true         # has mismatch
      end

      it "marks url as no-data when skipped" do
        skip = Set{"url-status"}
        metadata = Layout.build_estimated_widths(20, skip, false, 0)
        metadata.data_flags.url?.should be_false
      end
    end

    describe "calculate_layout_with_width" do
      it "produces gutter column first at position 0" do
        items = [{branch: "feature", worktree_path: "/test/wt", worktree_data: nil}]
        layout = Layout.calculate_layout_with_width(items, Set(String).new, 200, "/test", nil)
        layout.columns.should_not be_empty
        layout.columns.first.kind.should eq(ColumnKind::Gutter)
        layout.columns.first.start.should eq(0)
      end

      it "places columns with 2-space gap (0 after gutter)" do
        items = [{branch: "feature", worktree_path: "/test/wt", worktree_data: nil}]
        layout = Layout.calculate_layout_with_width(items, Set{"branch-diff", "ci-status"}, 200, "/test", nil)

        gutter = layout.columns.first
        gutter.kind.should eq(ColumnKind::Gutter)
        prev_end = gutter.start + gutter.width
        prev_kind = gutter.kind

        layout.columns.each_with_index do |col, i|
          next if i == 0
          expected_gap = prev_kind.gutter? ? 0 : 2
          col.start.should eq(prev_end + expected_gap)
          prev_end = col.start + col.width
          prev_kind = col.kind
        end
      end

      it "skips summary when SummaryGenerate task is skipped" do
        items = [{branch: "feature", worktree_path: "/test/wt", worktree_data: nil}]
        skip = Set{"branch-diff", "ci-status", "summary-generate"}
        layout = Layout.calculate_layout_with_width(items, skip, 200, "/test", nil)

        layout.columns.none? { |c| c.kind.summary? }.should be_true
        layout.max_summary_len.should eq(0)
      end

      it "shows summary in full mode" do
        items = [{branch: "feature", worktree_path: "/test/wt", worktree_data: nil}]
        layout = Layout.calculate_layout_with_width(items, Set(String).new, 200, "/test", nil)

        layout.columns.any? { |c| c.kind.summary? }.should be_true
        layout.max_summary_len.should be > 0
      end

      it "caps summary at MAX_SUMMARY (70)" do
        items = [{branch: "feature", worktree_path: "/test/wt", worktree_data: nil}]
        layout = Layout.calculate_layout_with_width(items, Set(String).new, 500, "/test", nil)

        summary = layout.columns.find { |c| c.kind.summary? }
        summary.should_not be_nil
        summary.not_nil!.width.should eq(70)
      end

      it "caps message at MAX_MESSAGE (100)" do
        items = [{branch: "feature", worktree_path: "/test/wt", worktree_data: nil}]
        layout = Layout.calculate_layout_with_width(items, Set(String).new, 500, "/test", nil)

        message = layout.columns.find { |c| c.kind.message? }
        message.should_not be_nil
        message.not_nil!.width.should eq(100)
      end

      it "drops summary and message at narrow width" do
        items = [{branch: "feature", worktree_path: "/test/wt", worktree_data: nil}]
        layout = Layout.calculate_layout_with_width(items, Set(String).new, 40, "/test", nil)

        layout.columns.none? { |c| c.kind.summary? }.should be_true
        layout.columns.none? { |c| c.kind.message? }.should be_true
      end

      it "never drops branch column even at narrow width" do
        items = [{branch: "feature/very-long-branch-name-that-exceeds-available-space", worktree_path: "/test/wt", worktree_data: nil}]
        skip = Set{"branch-diff", "ci-status", "summary-generate"}
        layout = Layout.calculate_layout_with_width(items, skip, 30, "/test", nil)

        branch = layout.columns.find { |c| c.kind.branch? }
        branch.should_not be_nil
        branch.not_nil!.width.should be >= 6
      end
    end
  end
end
