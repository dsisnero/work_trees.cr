require "../../spec_helper"

describe WorkTrees::Git::BranchDeletionMode do
  it "has Keep variant" do
    WorkTrees::Git::BranchDeletionMode::Keep.should_not be_nil
  end

  it "has SafeDelete variant" do
    WorkTrees::Git::BranchDeletionMode::SafeDelete.should_not be_nil
  end

  it "has ForceDelete variant" do
    WorkTrees::Git::BranchDeletionMode::ForceDelete.should_not be_nil
  end

  # Ported from remove.rs::test_branch_deletion_mode_from_flags
  describe ".from_flags" do
    it "maps flags to modes (keep takes precedence over force)" do
      WorkTrees::Git::BranchDeletionMode.from_flags(false, false)
        .should eq(WorkTrees::Git::BranchDeletionMode::SafeDelete)
      WorkTrees::Git::BranchDeletionMode.from_flags(false, true)
        .should eq(WorkTrees::Git::BranchDeletionMode::ForceDelete)
      WorkTrees::Git::BranchDeletionMode.from_flags(true, false)
        .should eq(WorkTrees::Git::BranchDeletionMode::Keep)
      WorkTrees::Git::BranchDeletionMode.from_flags(true, true)
        .should eq(WorkTrees::Git::BranchDeletionMode::Keep)
    end
  end

  # Ported from remove.rs::test_branch_deletion_mode_helpers
  describe "helpers" do
    it "should_keep? is true only for Keep" do
      WorkTrees::Git::BranchDeletionMode::Keep.should_keep?.should be_true
      WorkTrees::Git::BranchDeletionMode::SafeDelete.should_keep?.should be_false
      WorkTrees::Git::BranchDeletionMode::ForceDelete.should_keep?.should be_false
    end

    it "force? is true only for ForceDelete" do
      WorkTrees::Git::BranchDeletionMode::ForceDelete.force?.should be_true
      WorkTrees::Git::BranchDeletionMode::SafeDelete.force?.should be_false
      WorkTrees::Git::BranchDeletionMode::Keep.force?.should be_false
    end
  end
end

# Ported from remove.rs::test_remove_options_default
describe WorkTrees::Git::RemoveOptions do
  it "defaults to no branch, SafeDelete, no target, no force" do
    opts = WorkTrees::Git::RemoveOptions.new
    opts.branch.should be_nil
    opts.deletion_mode.should eq(WorkTrees::Git::BranchDeletionMode::SafeDelete)
    opts.target_branch.should be_nil
    opts.force_worktree?.should be_false
  end
end

# Ported from remove.rs::test_branch_deletion_outcome_matching
describe WorkTrees::Git::BranchDeletionOutcome do
  it "deleted? is true for ForceDeleted and Integrated, false for NotDeleted" do
    WorkTrees::Git::BranchDeletionOutcome::NotDeleted.new.deleted?.should be_false
    WorkTrees::Git::BranchDeletionOutcome::ForceDeleted.new.deleted?.should be_true
    WorkTrees::Git::BranchDeletionOutcome::Integrated.new(
      WorkTrees::Git::Integration::Reason::SameCommit
    ).deleted?.should be_true
  end
end

describe WorkTrees::Git::Repository do
  describe "#remove_worktree" do
    it "is defined" do
      repo = WorkTrees::Git::Repository.current
      repo.responds_to?(:remove_worktree).should be_true
    end
  end

  describe "#delete_branch" do
    it "is defined" do
      repo = WorkTrees::Git::Repository.current
      repo.responds_to?(:delete_branch).should be_true
    end
  end

  describe "#stage_worktree_removal" do
    it "removes a tree containing a symlink loop without following it" do
      base = File.tempname("wktrees-rm")
      Dir.mkdir_p(base)
      begin
        common = File.join(base, ".git")
        Dir.mkdir_p(common)
        worktree = File.join(base, "feature")
        nested = File.join(worktree, "lib")
        Dir.mkdir_p(nested)
        File.write(File.join(worktree, "file.txt"), "data")
        # Self-referential symlink: lib/loop -> lib (would recurse forever
        # if followed, raising "Too many levels of symbolic links").
        File.symlink(nested, File.join(nested, "loop"))

        repo = WorkTrees::Git::Repository.new(base, common)
        repo.stage_worktree_removal(worktree, force: true)

        # Wait for the background cleanup fiber to finish.
        trash = File.join(common, "wt", "trash")
        100.times do
          break unless Dir.exists?(worktree) || (Dir.exists?(trash) && !Dir.children(trash).empty?)
          sleep 10.milliseconds
        end

        Dir.exists?(worktree).should be_false
        (Dir.exists?(trash) && !Dir.children(trash).empty?).should be_false
      ensure
        FileUtils.rm_rf(base) rescue nil
      end
    end
  end

  # Ported from remove.rs::test_generate_removing_path
  describe ".generate_removing_path" do
    it "joins trash dir with <name>-<timestamp>" do
      trash_dir = "/some/path/.git/wt/trash"
      path = "/foo/bar/feature-branch"
      removing = WorkTrees::Git::Repository.generate_removing_path(trash_dir, path)
      File.basename(removing).should start_with("feature-branch-")
      removing.should start_with(trash_dir)
    end
  end
end
