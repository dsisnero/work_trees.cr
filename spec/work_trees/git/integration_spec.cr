require "../../spec_helper"

describe WorkTrees::Git::Integration::Reason do
  # Ported from state.rs::test_integration_reason_into_static_str.
  describe "#json_str" do
    it "serializes each variant to its kebab-case identifier" do
      WorkTrees::Git::Integration::Reason::SameCommit.json_str.should eq("same-commit")
      WorkTrees::Git::Integration::Reason::Ancestor.json_str.should eq("ancestor")
      WorkTrees::Git::Integration::Reason::TreesMatch.json_str.should eq("trees-match")
      WorkTrees::Git::Integration::Reason::NoAddedChanges.json_str.should eq("no-added-changes")
      WorkTrees::Git::Integration::Reason::MergeAddsNothing.json_str.should eq("merge-adds-nothing")
      WorkTrees::Git::Integration::Reason::PatchIdMatch.json_str.should eq("patch-id-match")
    end
  end
end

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

    # Squash-merge where the target advanced with changes to *other* files:
    # merging the branch into the target would not change the target's tree, so
    # merge-tree reports it adds nothing (MergeAddsNothing). The cheaper levels
    # (same-commit / ancestor / no-added-changes / trees-match) all miss it.
    it "reports MergeAddsNothing when merging the branch would not change the target tree" do
      TestRepo.with do |dir, repo|
        File.write(File.join(dir, "a.txt"), "a")
        TestRepo.git(dir, "add", "a.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "base")

        TestRepo.git(dir, "checkout", "-q", "-b", "feat")
        File.write(File.join(dir, "b.txt"), "b")
        TestRepo.git(dir, "add", "b.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "feat adds b")

        TestRepo.git(dir, "checkout", "-q", "main")
        File.write(File.join(dir, "b.txt"), "b")
        File.write(File.join(dir, "c.txt"), "c")
        TestRepo.git(dir, "add", "b.txt", "c.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "squash feat + c")

        reason = WorkTrees::Git::Integration.reason(repo, "feat", "main")
        reason.should eq(WorkTrees::Git::Integration::Reason::MergeAddsNothing)
      end
    end

    # merge-tree conflicts (branch and target both add a different line in the
    # same place), but the target carries a squash commit with the branch's
    # combined patch-id — so the patch-id fallback reports PatchIdMatch.
    it "reports PatchIdMatch when merge-tree conflicts but a target commit matches the branch patch-id" do
      TestRepo.with do |dir, repo|
        File.write(File.join(dir, "f.txt"), "a\n")
        TestRepo.git(dir, "add", "f.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "base")

        TestRepo.git(dir, "checkout", "-q", "-b", "feat")
        File.write(File.join(dir, "f.txt"), "a\nb\n")
        TestRepo.git(dir, "add", "f.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "feat appends b")

        TestRepo.git(dir, "checkout", "-q", "main")
        # Squash commit: same combined patch as feat (a -> a+b).
        File.write(File.join(dir, "f.txt"), "a\nb\n")
        TestRepo.git(dir, "add", "f.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "squash feat")
        # Re-touch the same line so merging feat conflicts (forces the fallback).
        File.write(File.join(dir, "f.txt"), "a\nc\n")
        TestRepo.git(dir, "add", "f.txt")
        TestRepo.git(dir, "commit", "-q", "-m", "replace b with c")

        reason = WorkTrees::Git::Integration.reason(repo, "feat", "main")
        reason.should eq(WorkTrees::Git::Integration::Reason::PatchIdMatch)
      end
    end
  end

  # Ported from integration.rs patch_id_cap_tests. fast-import builds:
  #   base ── feature          (file: A -> B)
  #     └──── squash ── padN  = target  (squash carries feature's combined patch)
  describe ".squash_merged_via_patch_id?" do
    it "detects the squash when base..target is under the cap" do
      TestRepo.with do |dir, repo|
        build_squash_topology(dir, 1)
        WorkTrees::Git::Integration
          .squash_merged_via_patch_id?(repo, "feature", "target").should be_true
      end
    end

    it "bails (returns false) when base..target exceeds the cap" do
      TestRepo.with do |dir, repo|
        build_squash_topology(dir, WorkTrees::Git::Integration::PATCH_ID_SCAN_MAX_COMMITS)
        WorkTrees::Git::Integration
          .squash_merged_via_patch_id?(repo, "feature", "target").should be_false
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

describe WorkTrees::Git::Repository do
  describe "#integration_targets" do
    it "returns the default branch as primary with no secondary when it has no upstream" do
      TestRepo.with do |_dir, repo|
        targets = repo.integration_targets
        targets.should_not be_nil
        targets.not_nil!.primary.should eq("main")
        targets.not_nil!.secondary.should be_nil
      end
    end

    it "returns the upstream as primary when the local target is strictly behind it" do
      TestRepo.with do |dir, repo|
        c1 = TestRepo.git(dir, "rev-parse", "HEAD")
        remote = "#{dir}-remote.git"
        begin
          TestRepo.git(dir, "init", "-q", "--bare", remote)
          TestRepo.git(dir, "remote", "add", "origin", remote)
          TestRepo.git(dir, "push", "-q", "-u", "origin", "main")
          TestRepo.git(dir, "commit", "--allow-empty", "-q", "-m", "upstream advances")
          TestRepo.git(dir, "push", "-q", "origin", "main")
          TestRepo.git(dir, "reset", "-q", "--hard", c1)

          targets = repo.integration_targets
          targets.should_not be_nil
          targets.not_nil!.primary.should eq("origin/main")
          targets.not_nil!.secondary.should be_nil
        ensure
          FileUtils.rm_rf(remote) rescue nil
        end
      end
    end

    it "returns both targets when local and upstream have diverged" do
      TestRepo.with do |dir, repo|
        c1 = TestRepo.git(dir, "rev-parse", "HEAD")
        remote = "#{dir}-remote.git"
        begin
          TestRepo.git(dir, "init", "-q", "--bare", remote)
          TestRepo.git(dir, "remote", "add", "origin", remote)
          TestRepo.git(dir, "push", "-q", "-u", "origin", "main")
          TestRepo.git(dir, "commit", "--allow-empty", "-q", "-m", "upstream side")
          TestRepo.git(dir, "push", "-q", "origin", "main")
          TestRepo.git(dir, "reset", "-q", "--hard", c1)
          TestRepo.git(dir, "commit", "--allow-empty", "-q", "-m", "local side")

          targets = repo.integration_targets
          targets.should_not be_nil
          targets.not_nil!.primary.should eq("main")
          targets.not_nil!.secondary.should eq("origin/main")
        ensure
          FileUtils.rm_rf(remote) rescue nil
        end
      end
    end
  end
end

# Build the patch-id cap topology via a single `git fast-import` stream — fast
# even at N=500, where one `git commit` per pad would dominate. Ported from
# integration.rs patch_id_cap_tests `build`.
private def build_squash_topology(dir : String, n_padding : Int32) : Nil
  stream = String.build do |s|
    s << "blob\nmark :10\ndata 1\nA\n"
    s << "blob\nmark :11\ndata 1\nB\n"
    s << "commit refs/heads/base\nmark :1\ncommitter T <t@x> 1700000000 +0000\ndata 0\nM 100644 :10 file\n\n"
    s << "commit refs/heads/feature\nmark :2\ncommitter T <t@x> 1700000001 +0000\ndata 0\nfrom :1\nM 100644 :11 file\n\n"
    s << "commit refs/heads/target\nmark :3\ncommitter T <t@x> 1700000002 +0000\ndata 0\nfrom :1\nM 100644 :11 file\n\n"
    n_padding.times do |i|
      mark = 4 + i
      parent = i == 0 ? 3 : mark - 1
      s << "commit refs/heads/target\nmark :#{mark}\ncommitter T <t@x> #{1_700_000_003 + i} +0000\ndata 0\nfrom :#{parent}\n\n"
    end
  end

  WorkTrees::Cmd.new("git")
    .args(["fast-import", "--quiet"])
    .current_dir(dir)
    .stdin_data(stream)
    .run!
end
