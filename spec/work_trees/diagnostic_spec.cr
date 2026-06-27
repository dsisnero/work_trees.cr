require "../spec_helper"
require "../../src/work_trees/diagnostic"

module WorkTrees::Diagnostic
  describe ".format_config_section" do
    it "reports file not found" do
      result = format_config_section("/nonexistent/path.toml", "Test")
      result.should contain("Test: /nonexistent/path.toml")
      result.should contain("(file not found)")
    end

    it "reports empty file" do
      tmp = File.tempname("diag")
      begin
        File.write(tmp, "")
        result = format_config_section(tmp, "Test")
        result.should contain("(empty file)")
      ensure
        File.delete(tmp) rescue nil
      end
    end

    it "includes file content" do
      tmp = File.tempname("diag")
      begin
        File.write(tmp, "key = \"value\"\n")
        result = format_config_section(tmp, "Test")
        result.should contain("key = \"value\"")
      ensure
        File.delete(tmp) rescue nil
      end
    end

    it "adds trailing newline when missing" do
      tmp = File.tempname("diag")
      begin
        File.write(tmp, "no-newline")
        result = format_config_section(tmp, "Test")
        result.should end_with("\n")
      ensure
        File.delete(tmp) rescue nil
      end
    end

    it "truncates long content" do
      tmp = File.tempname("diag")
      begin
        content = "x" * 5000
        File.write(tmp, content)
        result = format_config_section(tmp, "Test")
        result.should contain("(truncated)")
      ensure
        File.delete(tmp) rescue nil
      end
    end
  end

  describe ".truncate_log" do
    it "returns small content unchanged" do
      result = truncate_log("small log content")
      result.should eq("small log content")
    end

    it "truncates large content keeping tail" do
      content = "x" * (60 * 1024)
      result = truncate_log(content)
      result.should start_with("(log truncated to last ~50KB)")
      result.size.should be < (55 * 1024)
    end
  end

  describe ".strip_ansi_codes" do
    it "removes ANSI escape sequences" do
      input = "\e[31mred\e[0m and \e[32mgreen\e[0m"
      result = strip_ansi_codes(input)
      result.should eq("red and green")
    end
  end
end
