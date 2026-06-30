require "../../spec_helper"
require "../../../src/work_trees/config/command_approval"

module WorkTrees::Config
  describe CommandApproval do
    describe "Phase" do
      it "has Hook, Alias, and CommitTemplateAppend variants" do
        Phase.alias.should be_a(Phase)
        Phase.commit_template_append.should be_a(Phase)
        hook_phase = Phase.hook("pre-start")
        hook_phase.hook_type?.should eq("pre-start")
      end
    end

    describe "ApprovableCommand" do
      it "stores phase and command template" do
        cmd = ApprovableCommand.new(
          phase: Phase.hook("pre-start"),
          command_name: "install",
          command_template: "npm install",
        )
        cmd.phase.hook_type?.should eq("pre-start")
        cmd.phase.should be_a(Phase::HookPhase)
        cmd.command_name.should eq("install")
        cmd.command_template.should eq("npm install")
      end

      it "has commit_template_append factory" do
        cmd = ApprovableCommand.commit_template_append("Signed-off-by: AI")
        cmd.phase.display.should eq("commit-template-append")
        cmd.command_template.should eq("Signed-off-by: AI")
      end
    end

    describe ".approve_command_batch" do
      it "returns true when all commands already approved" do
        approvals = Approvals.new
        approvals.approve_command("test-project", "npm install")
        approvals.approve_command("test-project", "npm test")

        cmds = [
          ApprovableCommand.new(phase: Phase.hook("pre-start"), command_name: "install", command_template: "npm install"),
          ApprovableCommand.new(phase: Phase.hook("pre-start"), command_name: "test", command_template: "npm test"),
        ]
        result = CommandApproval.approve_command_batch(cmds, "test-project", approvals, yes: true, already_filtered: false) { true }
        result.should be_true
      end

      it "returns true when --yes flag is set (auto-approve without saving)" do
        approvals = Approvals.new
        cmds = [
          ApprovableCommand.new(phase: Phase.hook("pre-start"), command_name: "install", command_template: "npm install"),
        ]
        result = CommandApproval.approve_command_batch(cmds, "test-project", approvals, yes: true, already_filtered: false) { true }
        result.should be_true
      end

      it "returns false when declined interactively" do
        approvals = Approvals.new
        cmds = [
          ApprovableCommand.new(phase: Phase.hook("pre-start"), command_name: "install", command_template: "npm install"),
        ]
        result = CommandApproval.approve_command_batch(cmds, "test-project", approvals, yes: false, already_filtered: false) { false }
        result.should be_false
        approvals.command_approved?("test-project", "npm install").should be_false
      end

      it "returns true and persists when approved interactively" do
        approvals = Approvals.new
        cmds = [
          ApprovableCommand.new(phase: Phase.hook("pre-start"), command_name: "install", command_template: "npm install"),
        ]
        result = CommandApproval.approve_command_batch(cmds, "test-project", approvals, yes: false, already_filtered: false) { true }
        result.should be_true
        approvals.command_approved?("test-project", "npm install").should be_true
      end
    end

    describe ".approve_hooks" do
      it "returns true when no project config" do
        result = CommandApproval.approve_hooks("test-project", nil, ["pre-start"], Approvals.new, yes: false) { false }
        result.should be_true
      end

      it "returns true when no hooks configured for given types" do
        result = CommandApproval.approve_hooks("test-project", nil, [] of String, Approvals.new, yes: false) { false }
        result.should be_true
      end
    end
  end
end
