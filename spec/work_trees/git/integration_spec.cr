require "../../spec_helper"

describe WorkTrees::Git::Integration do
  describe ".check" do
    it "detects same commit (trivially integrated)" do
      repo = WorkTrees::Git::Repository.current
      branch = repo.current_worktree.current_branch
      # A branch is always integrated into itself
      result = WorkTrees::Git::Integration.check(repo, branch, branch)
      result.should be_true
    end

    it "detects ancestor relationship" do
      repo = WorkTrees::Git::Repository.current
      default = repo.default_branch
      # Default branch is ancestor of any branch created from it
      result = WorkTrees::Git::Integration.check(repo, default, default)
      result.should be_true
    end

    it "returns false for divergent branches" do
      repo = WorkTrees::Git::Repository.current
      # A non-existent branch cannot be integrated
      result = WorkTrees::Git::Integration.check(repo, "nonexistent-branch-xyz", "main")
      result.should be_false
    end

    it "provides reason for integration" do
      repo = WorkTrees::Git::Repository.current
      branch = repo.current_worktree.current_branch
      reason = WorkTrees::Git::Integration.reason(repo, branch, branch)
      reason.should_not be_nil
      reason.to_s.should_not be_empty
    end
  end

  describe ".reason (isolated repo, repo-context resolution)" do
    it "reports SameCommit for two branches at the same commit" do
      TestRepo.with do |dir, repo|
        # `topic` points at the same commit as `main`.
        TestRepo.git(dir, "branch", "topic")
        reason = WorkTrees::Git::Integration.reason(repo, "topic", "main")
        reason.should eq(WorkTrees::Git::Integration::Reason::SameCommit)
      end
    end

    it "returns nil for a branch whose content is not integrated into the target" do
      TestRepo.with do |dir, repo|
        TestRepo.git(dir, "checkout", "-q", "-b", "topic")
        File.write(File.join(dir, "topic.txt"), "divergent content")
        TestRepo.git(dir, "add", "topic.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "topic work")
        reason = WorkTrees::Git::Integration.reason(repo, "topic", "main")
        reason.should be_nil
      end
    end
  end
end

describe WorkTrees::Git::Repository do
  describe "#integration_reason" do
    it "returns {target, reason} when integrated into the local target (no upstream)" do
      TestRepo.with do |dir, repo|
        TestRepo.git(dir, "branch", "topic")
        target, reason = repo.integration_reason("topic", "main")
        target.should eq("main")
        reason.should eq(WorkTrees::Git::Integration::Reason::SameCommit)
      end
    end

    it "returns {target, nil} when not integrated into the local target (no upstream)" do
      TestRepo.with do |dir, repo|
        TestRepo.git(dir, "checkout", "-q", "-b", "topic")
        File.write(File.join(dir, "t.txt"), "x")
        TestRepo.git(dir, "add", "t.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "work")
        TestRepo.git(dir, "checkout", "-q", "main")
        target, reason = repo.integration_reason("topic", "main")
        target.should eq("main")
        reason.should be_nil
      end
    end

    # Effective-target substitution: when local `main` is strictly behind its
    # upstream `origin/main`, the upstream ref is checked so a branch merged only
    # upstream is still reported as integrated.
    it "substitutes the upstream ref when the local target is behind its upstream" do
      TestRepo.with do |dir, repo|
        c1 = TestRepo.git(dir, "rev-parse", "HEAD")
        remote = "#{dir}-remote.git"
        begin
          TestRepo.git(dir, "init", "-q", "--bare", remote)
          TestRepo.git(dir, "remote", "add", "origin", remote)
          TestRepo.git(dir, "push", "-q", "-u", "origin", "main")
          # Advance + push so origin/main is ahead; branch topic at the tip;
          # then rewind local main behind its upstream.
          File.write(File.join(dir, "feature.txt"), "content")
          TestRepo.git(dir, "add", "feature.txt")
          TestRepo.git(dir, "commit", "-q", "-m", "second")
          TestRepo.git(dir, "push", "-q", "origin", "main")
          TestRepo.git(dir, "branch", "topic")
          TestRepo.git(dir, "reset", "-q", "--hard", c1)

          # Against local main alone, topic is not integrated...
          WorkTrees::Git::Integration.reason(repo, "topic", "main").should be_nil

          # ...but integration_reason substitutes origin/main and finds it.
          target, reason = repo.integration_reason("topic", "main")
          target.should eq("origin/main")
          reason.should_not be_nil
        ensure
          FileUtils.rm_rf(remote) rescue nil
        end
      end
    end
  end
end
