require "../../../spec_helper"
require "../../../../src/work_trees/list/collect/tasks"
require "file_utils"

module WorkTrees::List::Collect
  describe TaskContext do
    it "stores repo, branch_ref, item_idx and optional fields" do
      ctx = TaskContext.new(
        repo: WorkTrees::Git::Repository.at(Dir.current),
        branch_ref: "refs/heads/feature",
        item_idx: 0,
      )
      ctx.item_idx.should eq(0)
      ctx.branch_ref.should eq("refs/heads/feature")
      ctx.item_url.should be_nil
      ctx.llm_command.should be_nil
      ctx.default_branch.should be_nil
      ctx.include_untracked_in_working_diff?.should be_false
    end

    it "can carry optional LLM command and URL" do
      ctx = TaskContext.new(
        repo: WorkTrees::Git::Repository.at(Dir.current),
        branch_ref: "refs/heads/main",
        item_idx: 1,
        item_url: "http://localhost:8080",
        llm_command: "claude",
        default_branch: "main",
      )
      ctx.item_url.should eq("http://localhost:8080")
      ctx.llm_command.should eq("claude")
      ctx.default_branch.should eq("main")
    end
  end

  describe ".first_line" do
    it "returns first non-empty line" do
      Task.first_line("line1\nline2\nline3").should eq("line1")
    end

    it "skips empty leading lines" do
      Task.first_line("\n\nline2\nline3").should eq("line2")
    end

    it "returns single line unchanged" do
      Task.first_line("single line").should eq("single line")
    end

    it "returns empty string unchanged" do
      Task.first_line("").should eq("")
    end
  end

  describe ".detect_active_git_operation" do
    it "returns None when no operation in progress" do
      tmp = File.tempname("git")
      begin
        Dir.mkdir(tmp)
        result = Task.detect_active_git_operation(tmp)
        result.should eq(ActiveGitOperation::None)
      ensure
        FileUtils.rm_rf(tmp)
      end
    end

    it "returns Rebase when rebase-merge dir exists" do
      tmp = File.tempname("git")
      begin
        Dir.mkdir(tmp)
        Dir.mkdir(File.join(tmp, "rebase-merge"))
        result = Task.detect_active_git_operation(tmp)
        result.should eq(ActiveGitOperation::Rebase)
      ensure
        FileUtils.rm_rf(tmp)
      end
    end

    it "returns Rebase when rebase-apply dir exists" do
      tmp = File.tempname("git")
      begin
        Dir.mkdir(tmp)
        Dir.mkdir(File.join(tmp, "rebase-apply"))
        result = Task.detect_active_git_operation(tmp)
        result.should eq(ActiveGitOperation::Rebase)
      ensure
        FileUtils.rm_rf(tmp)
      end
    end

    it "returns Merge when MERGE_HEAD exists" do
      tmp = File.tempname("git")
      begin
        Dir.mkdir(tmp)
        File.write(File.join(tmp, "MERGE_HEAD"), "abc123\n")
        result = Task.detect_active_git_operation(tmp)
        result.should eq(ActiveGitOperation::Merge)
      ensure
        FileUtils.rm_rf(tmp)
      end
    end

    it "returns Rebase over Merge when both exist" do
      tmp = File.tempname("git")
      begin
        Dir.mkdir(tmp)
        Dir.mkdir(File.join(tmp, "rebase-merge"))
        File.write(File.join(tmp, "MERGE_HEAD"), "abc123\n")
        result = Task.detect_active_git_operation(tmp)
        result.should eq(ActiveGitOperation::Rebase)
      ensure
        FileUtils.rm_rf(tmp)
      end
    end
  end

  describe ".has_unmerged_entries" do
    it "detects U codes" do
      Task.has_unmerged_entries?("UU src/main.rs").should be_true
      Task.has_unmerged_entries?("AU src/main.rs").should be_true
      Task.has_unmerged_entries?("UA src/main.rs").should be_true
      Task.has_unmerged_entries?("DU src/main.rs").should be_true
      Task.has_unmerged_entries?("UD src/main.rs").should be_true
    end

    it "detects AA and DD" do
      Task.has_unmerged_entries?("AA src/main.rs").should be_true
      Task.has_unmerged_entries?("DD src/main.rs").should be_true
    end

    it "detects mixed status with unmerged" do
      Task.has_unmerged_entries?("M  src/lib.rs\nAA src/main.rs").should be_true
      Task.has_unmerged_entries?("?? untracked.txt\nDD deleted.rs").should be_true
    end

    it "returns false for normal status" do
      Task.has_unmerged_entries?("M  src/main.rs").should be_false
      Task.has_unmerged_entries?("A  src/new.rs").should be_false
      Task.has_unmerged_entries?("D  src/old.rs").should be_false
      Task.has_unmerged_entries?("?? untracked.txt").should be_false
      Task.has_unmerged_entries?("").should be_false
    end
  end

  describe ".parse_working_tree_status" do
    it "parses staged, modified, untracked, conflicts" do
      output = "M  staged.txt\n M modified.txt\n?? untracked.txt\nUU conflict.txt"
      status, dirty, conflicts = Task.parse_working_tree_status(output)
      status.staged?.should be_true
      status.modified?.should be_true
      status.untracked?.should be_true
      dirty.should be_true
      conflicts.should be_true
    end

    it "returns all false for empty output" do
      status, dirty, conflicts = Task.parse_working_tree_status("")
      status.staged?.should be_false
      status.modified?.should be_false
      status.untracked?.should be_false
      dirty.should be_false
      conflicts.should be_false
    end

    it "detects renamed status" do
      output = "R  old.txt -> new.txt"
      status, dirty, _ = Task.parse_working_tree_status(output)
      status.renamed?.should be_true
      dirty.should be_true
    end
  end

  describe ".parse_port_from_url" do
    it "parses port from http URL" do
      Task.parse_port_from_url("http://localhost:12345").should eq(12345)
    end

    it "parses port from https URL" do
      Task.parse_port_from_url("https://example.com:8080/path").should eq(8080)
    end

    it "returns nil when no port" do
      Task.parse_port_from_url("http://localhost").should be_nil
    end

    it "returns nil for malformed URL" do
      Task.parse_port_from_url("not-a-url").should be_nil
    end
  end

  describe Task::GitOperation do
    it "has KIND = GitOperation" do
      Task::GitOperation::KIND.should eq(TaskKind::GitOperation)
    end
  end

  describe Task::UserMarker do
    it "has KIND = UserMarker" do
      Task::UserMarker::KIND.should eq(TaskKind::UserMarker)
    end
  end

  describe "Task module" do
    it "defines KIND constant pattern" do
      # Task modules should have a KIND constant
      Task::KIND_NAMES.has_key?(TaskKind::AheadBehind).should be_true
      Task::KIND_NAMES.has_key?(TaskKind::CiStatus).should be_true
    end
  end
end
