require "./spec_helper"

describe CSV2::Reader do
  it "parses a plain row" do
    CSV2::Reader.parse("a,b,c").should eq([["a", "b", "c"]])
  end

  it "ignores a single trailing newline" do
    CSV2::Reader.parse("a,b,c\n").should eq([["a", "b", "c"]])
  end

  it "produces an empty row for a blank line" do
    CSV2::Reader.parse("a,b\n\nc").should eq([["a", "b"], [] of String, ["c"]])
  end

  it "keeps a trailing empty cell" do
    CSV2::Reader.parse("a,b,").should eq([["a", "b", ""]])
    CSV2::Reader.parse("a,b,\n").should eq([["a", "b", ""]])
  end

  it "strips outer quotes" do
    CSV2::Reader.parse("\"foo\"").should eq([["foo"]])
  end

  it "keeps embedded separators inside quotes" do
    CSV2::Reader.parse("\"a,b\",c").should eq([["a,b", "c"]])
  end

  it "keeps embedded newlines inside quotes" do
    CSV2::Reader.parse("\"a\nb\",c").should eq([["a\nb", "c"]])
  end

  it "unescapes doubled quotes" do
    CSV2::Reader.parse("a,\"b\"\"c\",d").should eq([["a", "b\"c", "d"]])
  end

  it "preserves spaces by default" do
    CSV2::Reader.parse(" a , b ").should eq([[" a ", " b "]])
  end

  it "handles CRLF line endings" do
    CSV2::Reader.parse("a,b\r\nc,d").should eq([["a", "b"], ["c", "d"]])
    CSV2::Reader.parse("a,b,c\r\n").should eq([["a", "b", "c"]])
  end

  it "parses an empty input" do
    CSV2::Reader.parse("").should eq([] of Array(String))
  end

  it "parses trailing newlines correctly" do
    CSV2::Reader.parse("a\n").should eq([["a"]])
    CSV2::Reader.parse("a\n\n").should eq([["a"], [] of String])
  end

  it "handles leading and consecutive separators" do
    CSV2::Reader.parse(",a,b").should eq([["", "a", "b"]])
    CSV2::Reader.parse("a,,b").should eq([["a", "", "b"]])
  end

  it "uses a comma separator by default" do
    CSV2::Reader.parse("a;b;c").should eq([["a;b;c"]])
  end

  it "raises for a quote followed by junk" do
    ex = expect_raises(CSV2::MalformedCSVError) { CSV2::Reader.parse("a,\"b\"x,c") }
    ex.message.should eq("Expecting comma, newline or end, not 'x' at line 1, column 6")
  end

  it "raises for an unclosed quote" do
    ex = expect_raises(CSV2::MalformedCSVError) { CSV2::Reader.parse("a,\"b,c") }
    ex.message.should eq("Unclosed quote at line 1, column 7")
  end

  it "supports custom separator and quote char" do
    CSV2::Reader.parse("one;two\n'three;'", separator: ';', quote_char: '\'').should eq([["one", "two"], ["three;"]])
  end

  it "iterates rows with each_row" do
    rows = [] of Array(String)
    CSV2::Reader.each_row("a,b\nc,d") { |row| rows << row }
    rows.should eq([["a", "b"], ["c", "d"]])
  end

  it "supports the cursor API with headers" do
    reader = CSV2::Reader.new("Name, Age\nJohn, 20\nPeter, 30", headers: true)
    reader.next.should be_true
    reader["Name"].should eq("John")
    reader[0].should eq("John")
    reader["Age"].should eq(" 20")
    reader.row.to_a.should eq(["John", " 20"])
    reader.row.to_h.should eq({"Name" => "John", "Age" => " 20"})
    reader.next.should be_true
    reader["Name"].should eq("Peter")
    reader.next.should be_false
  end

  it "supports strip" do
    reader = CSV2::Reader.new("a, b", strip: true)
    reader.next.should be_true
    reader[1].should eq("b")
  end

  describe "RFC 4180" do
    it "parses an empty quoted field" do
      CSV2::Reader.parse("\"\"").should eq([[""]])
      CSV2::Reader.parse("a,\"\"").should eq([["a", ""]])
    end

    it "unescapes quotes inside quoted fields" do
      CSV2::Reader.parse("\"\"\"\"").should eq([["\""]])
      CSV2::Reader.parse("\"\"\"a\"\"\"").should eq([["\"a\""]])
    end

    it "preserves CRLF inside quoted fields" do
      CSV2::Reader.parse("\"a\r\nb\",c").should eq([["a\r\nb", "c"]])
    end

    it "keeps a trailing empty cell after quoted fields" do
      CSV2::Reader.parse("\"a\",\"b\",").should eq([["a", "b", ""]])
    end

    it "raises on an unexpected quote in an unquoted field" do
      ex = expect_raises(CSV2::MalformedCSVError) { CSV2::Reader.parse("a\"b,c") }
      ex.message.should eq("Unexpected quote at line 1, column 2")
    end
  end
end
