require "../spec_helper"

module WorkTrees
  describe Commands do
    describe ".format_command_label" do
      it "formats label with name" do
        result = Commands.format_command_label("post-start", "install")
        result.should contain("post-start")
        result.should contain("install")
      end

      it "formats label without name" do
        result = Commands.format_command_label("pre-merge", nil)
        result.should contain("pre-merge")
        result.should_not contain("null")
      end

      it "formats with build name" do
        result = Commands.format_command_label("post-start", "build")
        result.should contain("post-start")
        result.should contain("build")
      end

      it "formats pre-commit without name" do
        result = Commands.format_command_label("pre-commit", nil)
        result.should contain("pre-commit")
      end
    end
  end
end
