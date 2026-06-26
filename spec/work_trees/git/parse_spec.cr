require "../../spec_helper"

# Ported from vendor/worktrunk/src/git/parse.rs tests.
describe WorkTrees::Git::Parse do
  describe ".parse_porcelain_z" do
    it "returns empty for empty input" do
      WorkTrees::Git::Parse.parse_porcelain_z("").should be_empty
    end

    it "parses a modified file" do
      WorkTrees::Git::Parse.parse_porcelain_z(" M src/main.rs\0").should eq(["src/main.rs"])
    end

    it "parses multiple files" do
      WorkTrees::Git::Parse.parse_porcelain_z(" M src/main.rs\0?? new_file.txt\0")
        .should eq(["src/main.rs", "new_file.txt"])
    end

    it "includes the old path for renames" do
      WorkTrees::Git::Parse.parse_porcelain_z("R  new_name.rs\0old_name.rs\0")
        .should eq(["new_name.rs", "old_name.rs"])
    end

    it "includes the original path for copies" do
      WorkTrees::Git::Parse.parse_porcelain_z("C  copy.rs\0original.rs\0")
        .should eq(["copy.rs", "original.rs"])
    end

    it "handles a rename among other entries" do
      WorkTrees::Git::Parse.parse_porcelain_z(" M keep.rs\0R  new.rs\0old.rs\0?? untracked.txt\0")
        .should eq(["keep.rs", "new.rs", "old.rs", "untracked.txt"])
    end

    it "handles spaces in the path" do
      WorkTrees::Git::Parse.parse_porcelain_z(" M path with spaces/file name.rs\0")
        .should eq(["path with spaces/file name.rs"])
    end

    it "skips entries shorter than 3 chars" do
      WorkTrees::Git::Parse.parse_porcelain_z(" M valid.rs\0ab\0").should eq(["valid.rs"])
    end
  end

  describe ".parse_untracked_files" do
    it "returns empty for empty input" do
      WorkTrees::Git::Parse.parse_untracked_files("").should be_empty
    end

    it "collects only untracked entries" do
      WorkTrees::Git::Parse.parse_untracked_files("?? new_file.txt\0?? another.rs\0")
        .should eq(["new_file.txt", "another.rs"])
    end

    it "filters out tracked entries" do
      WorkTrees::Git::Parse.parse_untracked_files(" M modified.rs\0?? untracked.txt\0A  added.rs\0")
        .should eq(["untracked.txt"])
    end

    it "skips the old path of a rename" do
      WorkTrees::Git::Parse.parse_untracked_files("R  new.rs\0old.rs\0?? untracked.txt\0")
        .should eq(["untracked.txt"])
    end

    it "returns empty when there are no untracked files" do
      WorkTrees::Git::Parse.parse_untracked_files(" M modified.rs\0A  added.rs\0").should be_empty
    end

    it "handles spaces in the path" do
      WorkTrees::Git::Parse.parse_untracked_files("?? path with spaces/new file.txt\0")
        .should eq(["path with spaces/new file.txt"])
    end
  end
end
