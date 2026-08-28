require "./spec_helper"

describe CSV2::Writer do
  it "builds CSV output" do
    CSV2::Writer.build do |builder|
      builder.row "one", "two"
      builder.row "three"
    end.should eq("one,two\nthree\n")
  end

  it "quotes when needed" do
    CSV2::Writer.build do |builder|
      builder.row "a,b", "c\"d", "e"
    end.should eq("\"a,b\",\"c\"\"d\",e\n")
  end
end
