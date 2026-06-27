require "../../spec_helper"
require "../../../src/work_trees/list/render"

module WorkTrees::List
  describe Render do
    describe "DiffColumnConfig" do
      describe ".exceeds_width" do
        it "returns false when value fits within digit limit" do
          Render.exceeds_width(5, 2).should be_false
          Render.exceeds_width(99, 2).should be_false
          Render.exceeds_width(0, 2).should be_false
        end

        it "returns true when value exceeds digit limit" do
          Render.exceeds_width(100, 2).should be_true
          Render.exceeds_width(999, 2).should be_true
        end

        it "returns true for any positive value when digits is 0" do
          Render.exceeds_width(1, 0).should be_true
          Render.exceeds_width(0, 0).should be_false
        end
      end

      describe ".should_render" do
        it "returns true when value is positive regardless of always_show_zeros" do
          Render.should_render(5, false).should be_true
          Render.should_render(5, true).should be_true
        end

        it "returns false when value is 0 and always_show_zeros is false" do
          Render.should_render(0, false).should be_false
        end

        it "returns true when value is 0 and always_show_zeros is true" do
          Render.should_render(0, true).should be_true
        end
      end

      describe ".format_overflow" do
        it "returns raw number for values under 100 with Signs variant" do
          val, compact = Render.format_overflow(5, DiffVariant::Signs)
          val.should eq("5")
          compact.should be_false
        end

        it "returns raw number for 100-999 with Signs variant" do
          val, compact = Render.format_overflow(648, DiffVariant::Signs)
          val.should eq("648")
          compact.should be_false
        end

        it "returns C notation for 100-999 with Arrows variant" do
          val, compact = Render.format_overflow(648, DiffVariant::Arrows)
          val.should eq("6C")
          compact.should be_true
        end

        it "returns K notation for 1000-9999" do
          val, compact = Render.format_overflow(2500, DiffVariant::Signs)
          val.should eq("2K")
          compact.should be_true
        end

        it "returns infinity for 10000+" do
          val, compact = Render.format_overflow(15000, DiffVariant::Signs)
          val.should eq("∞")
          compact.should be_true
        end

        it "returns C notation for Arrows variant at 100-999 range" do
          val, _ = Render.format_overflow(100, DiffVariant::Arrows)
          val.should eq("1C")
        end

        it "returns K for all variants at 1000+" do
          val, _ = Render.format_overflow(1000, DiffVariant::Arrows)
          val.should eq("1K")
          val2, _ = Render.format_overflow(1000, DiffVariant::UpstreamArrows)
          val2.should eq("1K")
        end
      end

      describe "render_segment" do
        it "produces fixed-width output for positive + negative values" do
          config = Layout.diff_display_config(ColumnKind::WorkingDiff).not_nil!
          diff_config = DiffColumnConfig.new(
            positive_digits: 3, negative_digits: 3, total_width: 9, display: config,
          )
          line = diff_config.render_segment(positive: 200, negative: 30)
          line.to_s.size.should be >= 9
        end

        it "handles single-side (positive only)" do
          config = Layout.diff_display_config(ColumnKind::WorkingDiff).not_nil!
          diff_config = DiffColumnConfig.new(
            positive_digits: 3, negative_digits: 3, total_width: 9, display: config,
          )
          line = diff_config.render_segment(positive: 50, negative: 0)
          result = line.to_s
          result.should contain("+50")
        end

        it "handles single-side (negative only)" do
          config = Layout.diff_display_config(ColumnKind::WorkingDiff).not_nil!
          diff_config = DiffColumnConfig.new(
            positive_digits: 3, negative_digits: 3, total_width: 9, display: config,
          )
          line = diff_config.render_segment(positive: 0, negative: 30)
          result = line.to_s
          result.should contain("-30")
        end

        it "returns blank spaces when both are zero and always_show_zeros is false" do
          config = Layout.diff_display_config(ColumnKind::WorkingDiff).not_nil!
          diff_config = DiffColumnConfig.new(
            positive_digits: 3, negative_digits: 3, total_width: 9, display: config,
          )
          line = diff_config.render_segment(positive: 0, negative: 0)
          line.to_s.strip.should eq("")
        end

        it "renders zeros when always_show_zeros is true" do
          config = DiffDisplayConfig.new(
            DiffVariant::Signs, Styling::ADDITION, Styling::DELETION,
            always_show_zeros: true,
          )
          diff_config = DiffColumnConfig.new(
            positive_digits: 3, negative_digits: 3, total_width: 9, display: config,
          )
          line = diff_config.render_segment(positive: 0, negative: 0)
          result = line.to_s
          result.should contain("+0")
          result.should contain("-0")
        end

        it "pads to total width" do
          config = Layout.diff_display_config(ColumnKind::AheadBehind).not_nil!
          diff_config = DiffColumnConfig.new(
            positive_digits: 2, negative_digits: 2, total_width: 7, display: config,
          )
          line = diff_config.render_segment(positive: 5, negative: 3)
          line.to_s.size.should be >= 7
        end
      end
    end
  end
end
