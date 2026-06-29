require "../spec_helper"

module WorkTrees
  describe "Switch command" do
    describe "worktree_for_branch" do
      it "finds existing worktree by branch name" do
        TestRepo.with do |dir, repo|
          TestRepo.git(dir, "checkout", "-q", "-b", "feature")
          TestRepo.commit(dir, "feature work")
          TestRepo.git(dir, "checkout", "-q", "main")
          TestRepo.git(dir, "worktree", "add", "-q", "#{dir}-feature", "feature")

          path = repo.worktree_for_branch("feature")
          path.should_not be_nil
        end
      end

      it "returns nil for unknown branch" do
        TestRepo.with do |dir, repo|
          path = repo.worktree_for_branch("nonexistent")
          path.should be_nil
        end
      end

      it "returns correct path for each worktree" do
        TestRepo.with do |dir, repo|
          TestRepo.git(dir, "checkout", "-q", "-b", "topic-a")
          TestRepo.commit(dir, "topic a")
          TestRepo.git(dir, "checkout", "-q", "main")

          TestRepo.git(dir, "checkout", "-q", "-b", "topic-b")
          TestRepo.commit(dir, "topic b")
          TestRepo.git(dir, "checkout", "-q", "main")

          TestRepo.git(dir, "worktree", "add", "-q", "#{dir}-a", "topic-a")
          TestRepo.git(dir, "worktree", "add", "-q", "#{dir}-b", "topic-b")

          path_a = repo.worktree_for_branch("topic-a")
          path_b = repo.worktree_for_branch("topic-b")

          path_a.should_not be_nil
          path_b.should_not be_nil
          path_a.should_not be_nil
          path_b.should_not be_nil
          path_a.should_not eq(path_b)
        end
      end
    end

    describe "list_worktrees" do
      it "lists all worktrees including linked ones" do
        TestRepo.with do |dir, repo|
          TestRepo.git(dir, "checkout", "-q", "-b", "feat")
          TestRepo.commit(dir, "feat work")
          TestRepo.git(dir, "checkout", "-q", "main")
          TestRepo.git(dir, "worktree", "add", "-q", "#{dir}-feat", "feat")

          worktrees = repo.list_worktrees
          worktrees.size.should be >= 2
          worktrees.any? { |w| w.branch == "feat" }.should be_true
        end
      end

      it "has the main worktree first" do
        TestRepo.with do |_dir, repo|
          worktrees = repo.list_worktrees
          worktrees.size.should be >= 1
          worktrees.first.head.empty?.should be_false
        end
      end
    end
  end
end
