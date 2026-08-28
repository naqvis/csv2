require "./mapped_file"

module CSV2
  # CSV reader with an API matching Crystal's stdlib CSV module.
  class Reader
    DEFAULT_SEPARATOR  = ','
    DEFAULT_QUOTE_CHAR = '"'

    def self.parse(string_or_io : String | IO, separator : Char = DEFAULT_SEPARATOR, quote_char : Char = DEFAULT_QUOTE_CHAR) : Array(Array(String))
      Parser.new(string_or_io, separator, quote_char).parse
    end

    def self.each_row(string_or_io : String | IO, separator : Char = DEFAULT_SEPARATOR, quote_char : Char = DEFAULT_QUOTE_CHAR, &)
      Parser.new(string_or_io, separator, quote_char).each_row do |row|
        yield row
      end
    end

    def self.each_row(string_or_io : String | IO, separator : Char = DEFAULT_SEPARATOR, quote_char : Char = DEFAULT_QUOTE_CHAR) : Iterator(Array(String))
      Parser.new(string_or_io, separator, quote_char).each_row
    end

    @headers : Array(String)?
    @indices : Hash(String, Int32)?
    @strip : Bool
    @parser : Parser
    @row : Array(String)?
    @traversed : Bool

    def initialize(string_or_io : String | IO, headers : Bool = false, @strip : Bool = false, separator : Char = DEFAULT_SEPARATOR, quote_char : Char = DEFAULT_QUOTE_CHAR)
      @parser = Parser.new(string_or_io, separator, quote_char)
      if headers
        hs = @parser.next_row || ([] of String)
        hs = @headers = hs.map(&.strip)
        indices = @indices = {} of String => Int32
        hs.each_with_index do |header, index|
          indices.put_if_absent(header, index)
        end
      end
      @traversed = false
    end

    def self.new(string_or_io : String | IO, headers = false, strip = false, separator : Char = DEFAULT_SEPARATOR, quote_char : Char = DEFAULT_QUOTE_CHAR, &)
      reader = new(string_or_io, headers, strip, separator, quote_char)
      reader.each do
        yield reader
      end
      reader
    end

    def headers : Array(String)
      @headers || raise(Error.new("Headers not requested"))
    end

    def headers? : Array(String)?
      @headers
    end

    def indices : Hash(String, Int32)
      @indices || raise(Error.new("Headers not requested"))
    end

    def strip? : Bool
      @strip
    end

    def each(&) : Nil
      while self.next
        yield self
      end
    end

    def next : Bool
      return false if @traversed

      row = @row ||= [] of String
      row.clear
      @row = @parser.next_row(row)
      if @row
        true
      else
        @traversed = true
        false
      end
    end

    def [](header : String) : String
      row_internal[header]
    end

    def []?(header : String) : String?
      row_internal[header]?
    end

    def [](column : Int) : String
      row_internal[column]
    end

    def []?(column : Int) : String?
      row_internal[column]?
    end

    def [](header_pattern : Regex, *, options : Regex::MatchOptions = Regex::MatchOptions::None) : String
      row_internal[header_pattern, options: options]
    end

    def []?(header_pattern : Regex, *, options : Regex::MatchOptions = Regex::MatchOptions::None) : String?
      row_internal[header_pattern, options: options]?
    end

    def values_at(*columns : Int)
      columns.map { |column| row_internal[column] }
    end

    def values_at(*headers : String)
      headers.map { |header| row_internal[header] }
    end

    def row : Row
      Row.new(self, current_row.dup)
    end

    def rewind : Nil
      @parser.rewind
      @parser.next_row if @headers
      @traversed = false
    end

    private def row_internal
      Row.new(self, current_row)
    end

    private def current_row
      row = @row
      return row if row

      if @traversed
        raise Error.new("After last row")
      else
        raise Error.new("Before first row")
      end
    end

    # A row of a Reader instance.
    struct Row
      private getter reader : Reader
      @row : Array(String)

      def initialize(@reader, @row)
      end

      def [](header : String) : String
        value = self.[]?(header)
        raise KeyError.new("Missing header: #{header}") unless value
        value
      end

      def []?(header : String) : String?
        index = reader.indices[header]?
        if index
          maybe_strip(@row[index]? || "")
        end
      end

      def [](column : Int) : String
        value = self.[]?(column)
        raise IndexError.new("Missing column index: #{column}") unless value
        value
      end

      def []?(column : Int) : String?
        size = reader.headers?.try(&.size) || @row.size
        column += size if column < 0
        value = @row[column]?
        value ||= "" if 0 <= column < size
        value ? maybe_strip(value) : nil
      end

      def [](header_pattern : Regex, *, options : Regex::MatchOptions = Regex::MatchOptions::None) : String
        value = self.[]?(header_pattern, options: options)
        raise KeyError.new("Missing header pattern: #{header_pattern}") unless value
        value
      end

      def []?(header_pattern : Regex, *, options : Regex::MatchOptions = Regex::MatchOptions::None) : String?
        reader.headers.each_with_index do |header, i|
          if header.matches?(header_pattern, options: options)
            return maybe_strip(@row[i]? || "")
          end
        end
        nil
      end

      def size : Int32
        @row.size
      end

      def to_a : Array(String)
        @row.map!(&.strip) if reader.strip?
        @row
      end

      def to_h : Hash(String, String)
        h = {} of String => String
        reader.headers.each_with_index do |header, i|
          h[header] = maybe_strip(@row[i]? || "")
        end
        h
      end

      def values_at(*columns : Int)
        columns.map { |column| self[column] }
      end

      def values_at(*headers : String)
        headers.map { |header| self[header] }
      end

      private def maybe_strip(value)
        reader.strip? ? value.strip : value
      end
    end
  end
end

require "./parser"
