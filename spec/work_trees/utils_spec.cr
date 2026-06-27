require "../spec_helper"
require "../../src/work_trees/utils"

module WorkTrees::Utils
  describe ".epoch_now" do
    it "returns reasonable timestamp after 2020" do
      now = epoch_now
      now.should be > 1577836800_u64
    end

    it "respects WORKTRUNK_TEST_EPOCH env var" do
      original = ENV["WORKTRUNK_TEST_EPOCH"]?
      ENV["WORKTRUNK_TEST_EPOCH"] = "1718273932"
      begin
        epoch_now.should eq(1718273932_u64)
      ensure
        ENV["WORKTRUNK_TEST_EPOCH"] = original
      end
    end
  end

  describe ".format_timestamp_iso8601" do
    it "formats valid timestamp as ISO 8601" do
      result = format_timestamp_iso8601(1718273932_u64)
      result.should match(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/)
    end

    it "returns placeholder for out-of-range timestamp" do
      result = format_timestamp_iso8601(9_000_000_000_000_u64)
      result.should start_with("invalid-timestamp(")
    end
  end

  describe ".now_iso8601" do
    it "returns current time as ISO 8601" do
      result = now_iso8601
      result.should match(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/)
    end
  end
end
