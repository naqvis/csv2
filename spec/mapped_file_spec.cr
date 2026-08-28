require "./spec_helper"

private def tmp_file(content : String) : String
  path = File.tempname("csv2_mmap")
  File.write(path, content)
  path
end

describe CSV2::MappedFile do
  it "maps a file read-only" do
    path = tmp_file("hello")
    mf = CSV2::MappedFile.open(path)
    mf.size.should eq(5)
    mf.data[0].should eq('h'.ord.to_u8)
    mf.data[4].should eq('o'.ord.to_u8)
    mf.close
    File.delete(path)
  end

  it "raises on a missing file" do
    expect_raises(File::NotFoundError) { CSV2::MappedFile.open("/nonexistent/csv2-file.csv") }
  end

  it "raises on an empty file" do
    path = tmp_file("")
    expect_raises(IO::Error) { CSV2::MappedFile.open(path) }
    File.delete(path)
  end

  it "is safe to close twice" do
    path = tmp_file("abc")
    mf = CSV2::MappedFile.open(path)
    mf.close
    mf.close
    File.delete(path)
  end
end
