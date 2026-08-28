require "benchmark"
require "csv"
require "../src/csv2"

if ARGV.empty?
  puts "Usage: crystal run --release benchmark/benchmark.cr -- <csv_file>"
  exit 1
end

path = ARGV[0]

puts "csv2 vs stdlib CSV — #{path} (#{File.size(path).humanize})"
puts

Benchmark.ips(calculation: 3.seconds, warmup: 1.seconds, interactive: false) do |bm|
  bm.report("stdlib CSV") do
    total = 0_i64
    File.open(path) do |f|
      CSV.each_row(f) { |row| row.each { |cell| total += cell.bytesize } }
    end
    total
  end

  bm.report("CSV2::Reader") do
    total = 0_i64
    File.open(path) do |f|
      CSV2::Reader.each_row(f) { |row| row.each { |cell| total += cell.bytesize } }
    end
    total
  end
end
