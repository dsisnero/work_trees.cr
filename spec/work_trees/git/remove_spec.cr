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

  describe "#delete_branch_if_safe" do
    it "force-deletes the branch without an integration check" do
      TestRepo.with do |dir, repo|
        TestRepo.git(dir, "branch", "topic")
        result = repo.delete_branch_if_safe("topic", "main", force_delete: true)
        result.outcome.should be_a(WorkTrees::Git::BranchDeletionOutcome::ForceDeleted)
        result.outcome.deleted?.should be_true
        result.integration_target.should eq("main")
        TestRepo.git(dir, "branch", "--list", "topic").should be_empty
      end
    end

    it "deletes an integrated branch and reports the reason" do
      TestRepo.with do |dir, repo|
        TestRepo.git(dir, "branch", "topic")
        result = repo.delete_branch_if_safe("topic", "main", force_delete: false)
        result.outcome.should be_a(WorkTrees::Git::BranchDeletionOutcome::Integrated)
        result.outcome.as(WorkTrees::Git::BranchDeletionOutcome::Integrated).reason
          .should eq(WorkTrees::Git::Integration::Reason::SameCommit)
        result.integration_target.should eq("main")
        TestRepo.git(dir, "branch", "--list", "topic").should be_empty
      end
    end

    it "keeps an unintegrated branch" do
      TestRepo.with do |dir, repo|
        TestRepo.git(dir, "checkout", "-q", "-b", "topic")
        File.write(File.join(dir, "topic.txt"), "divergent")
        TestRepo.git(dir, "add", "topic.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "topic work")
        TestRepo.git(dir, "checkout", "-q", "main")
        result = repo.delete_branch_if_safe("topic", "main", force_delete: false)
        result.outcome.should be_a(WorkTrees::Git::BranchDeletionOutcome::NotDeleted)
        result.outcome.deleted?.should be_false
        result.integration_target.should eq("main")
        TestRepo.git(dir, "branch", "--list", "topic").should_not be_empty
      end
    end
  end

  describe "#remove_worktree_with_cleanup" do
    it "stages the worktree and deletes an integrated branch" do
      TestRepo.with do |dir, _repo|
        repo = WorkTrees::Git::Repository.new(dir, File.join(dir, ".git"))
        wt = File.join(dir, "feature-wt")
        TestRepo.git(dir, "worktree", "add", "-q", "-b", "feature", wt)

        output = repo.remove_worktree_with_cleanup(
          wt,
          WorkTrees::Git::RemoveOptions.new(branch: "feature", target_branch: "main")
        )

        output.staged_path.should_not be_nil
        Dir.exists?(wt).should be_false
        result = output.branch_result
        result.should be_a(WorkTrees::Git::BranchDeletionResult)
        result.as(WorkTrees::Git::BranchDeletionResult).outcome.deleted?.should be_true
        TestRepo.git(dir, "branch", "--list", "feature").should be_empty
      end
    end

    it "keeps the branch in Keep mode (branch_result nil)" do
      TestRepo.with do |dir, _repo|
        repo = WorkTrees::Git::Repository.new(dir, File.join(dir, ".git"))
        wt = File.join(dir, "feature-wt")
        TestRepo.git(dir, "worktree", "add", "-q", "-b", "feature", wt)

        output = repo.remove_worktree_with_cleanup(
          wt,
          WorkTrees::Git::RemoveOptions.new(
            branch: "feature",
            deletion_mode: WorkTrees::Git::BranchDeletionMode::Keep,
            target_branch: "main",
          )
        )

        output.staged_path.should_not be_nil
        output.branch_result.should be_nil
        TestRepo.git(dir, "branch", "--list", "feature").should_not be_empty
      end
    end

    it "keeps an unintegrated branch (NotDeleted)" do
      TestRepo.with do |dir, _repo|
        repo = WorkTrees::Git::Repository.new(dir, File.join(dir, ".git"))
        wt = File.join(dir, "feature-wt")
        TestRepo.git(dir, "worktree", "add", "-q", "-b", "feature", wt)
        File.write(File.join(wt, "topic.txt"), "divergent")
        TestRepo.git(wt, "add", "topic.txt")
        TestRepo.git(wt, "commit", "-q", "-m", "feature work")

        output = repo.remove_worktree_with_cleanup(
          wt,
          WorkTrees::Git::RemoveOptions.new(branch: "feature", target_branch: "main")
        )

        output.staged_path.should_not be_nil
        result = output.branch_result.as(WorkTrees::Git::BranchDeletionResult)
        result.outcome.should be_a(WorkTrees::Git::BranchDeletionOutcome::NotDeleted)
        TestRepo.git(dir, "branch", "--list", "feature").should_not be_empty
      end
    end
  end

  describe "#stage_worktree_removal" do
    it "renames the worktree into trash and returns the staged path" do
      base = File.tempname("wktrees-stage")
      Dir.mkdir_p(base)
      begin
        common = File.join(base, ".git")
        Dir.mkdir_p(common)
        worktree = File.join(base, "feature")
        Dir.mkdir_p(worktree)
        File.write(File.join(worktree, "file.txt"), "data")

        repo = WorkTrees::Git::Repository.new(base, common)
        staged = repo.stage_worktree_removal(worktree)

        staged.should_not be_nil
        staged = staged.not_nil!
        staged.should start_with(File.join(common, "wt", "trash"))
        File.basename(staged).should start_with("feature-")
        # Moved, not deleted — data is recoverable from trash.
        Dir.exists?(worktree).should be_false
        File.exists?(File.join(staged, "file.txt")).should be_true
      ensure
        FileUtils.rm_rf(base) rescue nil
      end
    end

    it "returns nil when the rename fails (missing source)" do
      base = File.tempname("wktrees-stage")
      Dir.mkdir_p(base)
      begin
        common = File.join(base, ".git")
        Dir.mkdir_p(common)
        repo = WorkTrees::Git::Repository.new(base, common)
        repo.stage_worktree_removal(File.join(base, "missing")).should be_nil
      ensure
        FileUtils.rm_rf(base) rescue nil
      end
    end
  end

  describe "#cleanup_staged" do
    it "force-removes a staged tree containing a symlink loop without following it" do
      base = File.tempname("wktrees-cleanup")
      Dir.mkdir_p(base)
      begin
        common = File.join(base, ".git")
        staged = File.join(common, "wt", "trash", "feature-123")
        nested = File.join(staged, "lib")
        Dir.mkdir_p(nested)
        File.write(File.join(staged, "file.txt"), "data")
        # Relative self-loop: lib/loop -> "." resolves to lib, so traversing
        # lib/loop/loop/... raises "Too many levels of symbolic links" if
        # followed. Survives renames because the target is relative.
        File.symlink(".", File.join(nested, "loop"))

        repo = WorkTrees::Git::Repository.new(base, common)
        repo.cleanup_staged(staged, force: true)

        Dir.exists?(staged).should be_false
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
