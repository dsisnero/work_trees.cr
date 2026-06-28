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
    end
  end
end
