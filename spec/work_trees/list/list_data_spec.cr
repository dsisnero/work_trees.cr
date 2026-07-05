require "../../spec_helper"
require "../../../src/work_trees/list/collect/collect_options"

module WorkTrees::List
  describe ListData do
    describe ".from_repo" do
      it "creates ListData from a repository with worktrees" do
        repo = Git::Repository.at(Dir.current)
        data = ListData.from_repo(repo, full: false)

        data.should_not be_nil
        data.not_nil!.items.should_not be_empty
      end

      it "populates items with branch and head info" do
        repo = Git::Repository.at(Dir.current)
        data = ListData.from_repo(repo, full: false)
        data.should_not be_nil

        data.not_nil!.items.each do |item|
          item.branch_name.empty?.should be_false if item.worktree_data
        end
      end

      it "includes standalone branches when branches=true" do
        repo = Git::Repository.at(Dir.current)
        data = ListData.from_repo(repo, full: false, branches: true)
        data.should_not be_nil
        # Should have at least worktree items
        data.not_nil!.items.any? { |i| i.kind.worktree? }.should be_true
      end

      it "marks the current worktree with current=true" do
        repo = Git::Repository.at(Dir.current)
        current_wt = repo.current_worktree
        cwd = File.real_path(Dir.current)

        data = ListData.from_repo(repo, full: false)
        data.should_not be_nil

        items = data.not_nil!.items
        current_item = items.find { |i|
          wt = i.worktree_data
          wt && File.real_path(wt.path) == cwd
        }

        current_item.should_not be_nil
        current_item.not_nil!.current?.should be_true
      end

      it "sets main=true on the primary (first) worktree, not by index" do
        repo = Git::Repository.at(Dir.current)
        data = ListData.from_repo(repo, full: false)
        data.should_not be_nil

        items = data.not_nil!.items
        primary = items.first?
        primary.should_not be_nil

        worktree_items = items.select(&.worktree_data)
        main_item = worktree_items.first?
        main_item.should_not be_nil
        main_item.not_nil!.worktree_data.not_nil!.main?.should be_true
      end
    end
  end
end
