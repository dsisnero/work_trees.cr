require "../spec_helper"
require "../../src/work_trees/pager"

module WorkTrees::Pager
  describe ".parse_pager_value" do
    it "returns nil for empty string" do
      parse_pager_value("").should be_nil
      parse_pager_value("  ").should be_nil
    end

    it "returns nil for cat" do
      parse_pager_value("cat").should be_nil
      parse_pager_value("  cat  ").should be_nil
    end

    it "returns trimmed value for valid pagers" do
      parse_pager_value("less").should eq("less")
      parse_pager_value("  less  ").should eq("less")
      parse_pager_value("delta").should eq("delta")
      parse_pager_value("less -R").should eq("less -R")
    end
  end

  describe ".compute_less_flags" do
    it "appends -FRX for empty/nil user flags" do
      compute_less_flags(nil).should eq(" -FRX")
      compute_less_flags("").should eq(" -FRX")
    end

    it "appends -FRX to existing short flags" do
      compute_less_flags("-R").should eq("-R -FRX")
      compute_less_flags("-iMRS").should eq("-iMRS -FRX")
    end

    it "appends -FRX to long options" do
      compute_less_flags("--mouse").should eq("--mouse -FRX")
      compute_less_flags("--mouse --shift=4").should eq("--mouse --shift=4 -FRX")
    end

    it "appends -FRX to mixed flags" do
      compute_less_flags("-R --mouse").should eq("-R --mouse -FRX")
    end
  end
end
