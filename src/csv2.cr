module CSV2
  VERSION = {{ `shards version "#{__DIR__}"`.chomp.stringify }}

  class Error < Exception
  end

  class MalformedCSVError < Error
    getter line_number : Int32
    getter column_number : Int32

    def initialize(message : String, @line_number : Int32, @column_number : Int32)
      super("#{message} at line #{@line_number}, column #{@column_number}")
    end
  end
end

require "./csv2/reader"
require "./csv2/writer"
