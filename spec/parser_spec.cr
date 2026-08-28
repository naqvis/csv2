require "./spec_helper"

# TEXTDATA = %x20-21 / %x23-2B / %x2D-7E  (printable ASCII except " , CR, LF)
private def random_textdata(random : Random, min : Int32 = 0) : String
  valid = (0x20..0x7E).reject { |b| b == 0x22 || b == 0x2C || b == 0x0D || b == 0x0A }
  n = random.rand(min..6)
  n.times.map { valid[random.rand(valid.size)].chr }.join
end

# A field is unquoted TEXTDATA, or an escaped (quoted) field that may contain
# commas, CR, LF and doubled quotes. Returns {csv_field, parsed_value}.
private def random_field(random : Random) : {String, String}
  if random.rand(2) == 0
    value = random_textdata(random, 1) # non-empty, so a single-field record is never ambiguous
    {value, value}
  else
    content = String.build do |io|
      random.rand(0..8).times do
        case random.rand(4)
        when 0 then io << random_textdata(random)
        when 1 then io << ','
        when 2 then io << (random.rand(2) == 0 ? '\r' : '\n')
        when 3 then io << "\"\""
        end
      end
    end
    {"\"#{content}\"", content.gsub("\"\"", "\"")}
  end
end

private def random_record(random : Random) : {String, Array(String)}
  pairs = Array.new(random.rand(1..4)) { random_field(random) } # at least one field per record
  {pairs.map(&.[0]).join(','), pairs.map(&.[1])}
end

private def random_csv(random : Random) : {String, Array(Array(String))}
  records = Array.new(random.rand(0..4)) { random_record(random) }
  expected = records.map(&.[1])
  csv = records.map(&.[0]).join("\r\n")
  csv += "\r\n" if !records.empty? && random.rand(2) == 0
  {csv, expected}
end

describe "CSV2::Reader::Parser (RFC 4180)" do
  it "parses the RFC 4180 examples" do
    # unquoted fields.
    CSV2::Reader.parse("aaa,bbb,ccc\r\nzzz,yyy,xxx\r\n")
      .should eq([["aaa", "bbb", "ccc"], ["zzz", "yyy", "xxx"]])
    #  all fields quoted.
    CSV2::Reader.parse("\"aaa\",\"bbb\",\"ccc\"\r\n\"zzz\",\"yyy\",\"xxx\"\r\n")
      .should eq([["aaa", "bbb", "ccc"], ["zzz", "yyy", "xxx"]])
    # escaped quotes inside quoted fields.
    CSV2::Reader.parse("\"aaa\",\"b\"\"bb\",\"ccc\"\r\n\"zzz\",\"yyy\",\"xxx\"\r\n")
      .should eq([["aaa", "b\"bb", "ccc"], ["zzz", "yyy", "xxx"]])
  end

  it "handles the RFC 4180 field and record rules" do
    CSV2::Reader.parse("a,b,c").should eq([["a", "b", "c"]])
    CSV2::Reader.parse("a,b,c\n").should eq([["a", "b", "c"]])
    CSV2::Reader.parse("a,b\n\nc").should eq([["a", "b"], [] of String, ["c"]])
    CSV2::Reader.parse("a,b,").should eq([["a", "b", ""]])
    CSV2::Reader.parse("\"foo\"").should eq([["foo"]])
    CSV2::Reader.parse("\"a,b\",c").should eq([["a,b", "c"]])
    CSV2::Reader.parse("\"a\nb\",c").should eq([["a\nb", "c"]])
    CSV2::Reader.parse("a,\"b\"\"c\",d").should eq([["a", "b\"c", "d"]])
    CSV2::Reader.parse(" a , b ").should eq([[" a ", " b "]])
    CSV2::Reader.parse("a,b\r\nc,d").should eq([["a", "b"], ["c", "d"]])
    CSV2::Reader.parse("\"a\r\nb\",c").should eq([["a\r\nb", "c"]])
    CSV2::Reader.parse("\"\"").should eq([[""]])
    CSV2::Reader.parse("\"\"\"\"").should eq([["\""]])
    CSV2::Reader.parse("\"\"\"a\"\"\"").should eq([["\"a\""]])
    CSV2::Reader.parse(",a,b").should eq([["", "a", "b"]])
    CSV2::Reader.parse("a,,b").should eq([["a", "", "b"]])
    CSV2::Reader.parse("\"a\",\"b\",").should eq([["a", "b", ""]])
    CSV2::Reader.parse("a,\"\"").should eq([["a", ""]])
  end

  it "raises on malformed input" do
    expect_raises(CSV2::MalformedCSVError) { CSV2::Reader.parse("a\"b,c") }
    expect_raises(CSV2::MalformedCSVError) { CSV2::Reader.parse("\"a\"b,c") }
    expect_raises(CSV2::MalformedCSVError) { CSV2::Reader.parse("\"a,b") }
    expect_raises(CSV2::MalformedCSVError) { CSV2::Reader.parse("a,\"b\"x,c") }
  end

  it "round-trips randomly generated RFC 4180 data" do
    random = Random.new(42)
    500.times do
      csv, expected = random_csv(random)
      CSV2::Reader.parse(csv).should eq(expected), "mismatch for #{csv.inspect}"
    end
  end
end
