require "../spec_helper"
require "../../src/work_trees/priority"

module WorkTrees
  describe Priority do
    describe "Constants" do
      it "defines FOREGROUND_ENV_VAR" do
        Priority::FOREGROUND_ENV_VAR.should eq("WORKTRUNK_FOREGROUND")
      end

      it "defines BACKGROUND_HOOK_VALUE" do
        Priority::BACKGROUND_HOOK_VALUE.should eq("-1")
      end
    end

    describe ".background_hook_value?" do
      it "returns true for the exact sentinel" do
        Priority.background_hook_value?("-1").should be_true
      end

      it "returns false for nil (unset)" do
        Priority.background_hook_value?(nil).should be_false
      end

      it "returns false for empty string" do
        Priority.background_hook_value?("").should be_false
      end

      it "returns false for other numeric values" do
        Priority.background_hook_value?("0").should be_false
        Priority.background_hook_value?("1").should be_false
        Priority.background_hook_value?("-2").should be_false
        Priority.background_hook_value?(" -1").should be_false
      end
    end

    describe ".in_background_hook?" do
      it "returns true when env var matches sentinel" do
        original = ENV["WORKTRUNK_FOREGROUND"]?
        ENV["WORKTRUNK_FOREGROUND"] = "-1"
        begin
          Priority.in_background_hook?.should be_true
        ensure
          ENV["WORKTRUNK_FOREGROUND"] = original
        end
      end

      it "returns false when env var is not set" do
        original = ENV["WORKTRUNK_FOREGROUND"]?
        ENV.delete("WORKTRUNK_FOREGROUND")
        begin
          Priority.in_background_hook?.should be_false
        ensure
          ENV["WORKTRUNK_FOREGROUND"] = original
        end
      end

      it "returns false when env var has different value" do
        original = ENV["WORKTRUNK_FOREGROUND"]?
        ENV["WORKTRUNK_FOREGROUND"] = "0"
        begin
          Priority.in_background_hook?.should be_false
        ensure
          ENV["WORKTRUNK_FOREGROUND"] = original
        end
      end
    end

    describe ".command" do
      it "returns bare command when lower is false" do
        result = Priority.command("echo", lower: false)
        result[:program].should eq("echo")
        result[:args].should be_empty
      end

      it "wraps in taskpolicy on macOS when lower is true" do
        {% if flag?(:darwin) %}
          result = Priority.command("echo", lower: true)
          result[:program].should eq("/usr/sbin/taskpolicy")
          result[:args].should eq(["-b", "echo"])
        {% end %}
      end

      it "lower_current_process does not raise" do
        Priority.lower_current_process
      end
    end
  end
end
