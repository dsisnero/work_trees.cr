require "../../../spec_helper"
require "../../../../src/work_trees/list/collect/drain_messages"

module WorkTrees::List::Collect
  describe DrainMessages do
    describe ".format_stall_footer" do
      it "formats single pending task" do
        result = DrainMessages.format_stall_footer(
          "Showing 3 worktrees", 5, 12, 1, TaskKind::CiStatus, "feat",
        )
        result.should contain("Showing 3 worktrees")
        result.should contain("5/12 loaded")
        result.should contain("no recent progress")
        result.should contain("waiting on ci-status for feat")
      end

      it "formats multiple pending tasks" do
        result = DrainMessages.format_stall_footer(
          "Showing 3 worktrees", 5, 12, 3, TaskKind::CiStatus, "feat",
        )
        result.should contain("waiting on 3 tasks")
        result.should contain("including ci-status")
      end
    end

    describe ".format_drain_timeout_diag" do
      it "formats timeout without blocked items" do
        result = DrainMessages.format_drain_timeout_diag(7, [] of MissingResult)
        result.should contain("Listing worktrees timed out after 120s")
        result.should contain("7 results received")
      end

      it "formats timeout with blocked items" do
        missing = [
          MissingResult.new(0, "feat", [TaskKind::CiStatus]),
          MissingResult.new(1, "main", [TaskKind::UrlStatus]),
        ]
        result = DrainMessages.format_drain_timeout_diag(5, missing)
        result.should contain("blocked tasks")
        result.should contain("feat: ci-status")
        result.should contain("main: url-status")
      end
    end

    describe "handle_drain_timeout" do
      it "emits warning and hint for timed out with no deadline" do
        captured = [] of String
        DrainMessages.handle_drain_timeout(7, [] of MissingResult, nil) do |line|
          captured << line
        end
        captured.size.should eq(2)
        captured[0].should contain("timed out")
        captured[1].should contain("re-run")
      end

      it "no-ops when drain completed normally" do
        captured = [] of String
        DrainMessages.handle_drain_timeout(nil, nil, nil) do |line|
          captured << line
        end
        captured.should be_empty
      end

      it "no-ops when deadline was explicit" do
        captured = [] of String
        DrainMessages.handle_drain_timeout(7, [] of MissingResult, 60) do |line|
          captured << line
        end
        captured.should be_empty
      end
    end
  end
end
