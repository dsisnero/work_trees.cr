require "../spec_helper"
require "../../src/work_trees/copy"

module WorkTrees::Copy
  describe ".remove_if_exists" do
    it "silently ignores nonexistent files" do
      remove_if_exists("/nonexistent/file").should be_nil
    end

    it "returns error for non-file paths (directories)" do
      dir = Dir.current
      result = remove_if_exists(dir)
      result.should be_a(Exception)
    end

    it "removes an existing file" do
      tmp = File.tempname("copy-test")
      begin
        File.write(tmp, "test")
        remove_if_exists(tmp).should be_nil
        File.exists?(tmp).should be_false
      ensure
        File.delete(tmp) rescue nil
      end
    end
  end
end
