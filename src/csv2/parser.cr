require "./mapped_file"

class CSV2::Reader
  # A fast RFC 4180 parser over a memory-mapped file or an in-memory String.
  class Parser
    @sep : UInt8
    @quote : UInt8
    @buffer : Pointer(UInt8)
    @size : Int64
    @pos : Int64
    @row_ended : Bool
    @owned_string : String?
    @mapped : CSV2::MappedFile?

    def initialize(string_or_io : String | IO, separator : Char = DEFAULT_SEPARATOR, quote_char : Char = DEFAULT_QUOTE_CHAR)
      @sep = separator.ord.to_u8
      @quote = quote_char.ord.to_u8
      @mapped = nil
      @owned_string = nil

      case string_or_io
      when String
        @owned_string = string_or_io
        @buffer = string_or_io.to_unsafe
        @size = string_or_io.bytesize.to_i64
      when File
        begin
          @mapped = CSV2::MappedFile.open(string_or_io.path)
        rescue
          @mapped = nil
        end
        if @mapped
          @buffer = @mapped.not_nil!.data
          @size = @mapped.not_nil!.size
        else
          s = string_or_io.gets_to_end
          @owned_string = s
          @buffer = s.to_unsafe
          @size = s.bytesize.to_i64
        end
      else
        s = string_or_io.gets_to_end
        @owned_string = s
        @buffer = s.to_unsafe
        @size = s.bytesize.to_i64
      end

      @pos = 0_i64
      @row_ended = false
    end

    def parse : Array(Array(String))
      rows = [] of Array(String)
      each_row { |row| rows << row }
      rows
    end

    def each_row(&) : Nil
      while row = next_row
        yield row
      end
    end

    def each_row : Iterator(Array(String))
      RowIterator.new(self)
    end

    def next_row : Array(String) | Nil
      return nil if @pos >= @size

      c = @buffer[@pos]
      if c == '\n'.ord.to_u8
        @pos += 1
        return [] of String
      elsif c == '\r'.ord.to_u8
        @pos += 1
        @pos += 1 if @pos < @size && @buffer[@pos] == '\n'.ord.to_u8
        return [] of String
      end

      row = [] of String
      loop do
        row << parse_field
        break if @row_ended
      end
      row
    end

    def next_row(array : Array(String)) : Array(String) | Nil
      return nil if @pos >= @size

      c = @buffer[@pos]
      if c == '\n'.ord.to_u8
        @pos += 1
        array.clear
        return array
      elsif c == '\r'.ord.to_u8
        @pos += 1
        @pos += 1 if @pos < @size && @buffer[@pos] == '\n'.ord.to_u8
        array.clear
        return array
      end

      array.clear
      loop do
        array << parse_field
        break if @row_ended
      end
      array
    end

    def rewind : Nil
      @pos = 0_i64
      @row_ended = false
    end

    private def parse_field : String
      if @pos >= @size
        @row_ended = true
        return ""
      end

      c = @buffer[@pos]
      case c
      when @sep
        @pos += 1
        @row_ended = false
        ""
      when '\n'.ord.to_u8
        @pos += 1
        @row_ended = true
        ""
      when '\r'.ord.to_u8
        @pos += 1
        @pos += 1 if @pos < @size && @buffer[@pos] == '\n'.ord.to_u8
        @row_ended = true
        ""
      when @quote
        value = scan_quoted
        consume_terminator
        value
      else
        value = scan_unquoted
        consume_terminator
        value
      end
    end

    private def consume_terminator : Nil
      if @pos >= @size
        @row_ended = true
        return
      end

      c = @buffer[@pos]
      case c
      when @sep
        @pos += 1
        @row_ended = false
      when '\n'.ord.to_u8
        @pos += 1
        @row_ended = true
      when '\r'.ord.to_u8
        @pos += 1
        @pos += 1 if @pos < @size && @buffer[@pos] == '\n'.ord.to_u8
        @row_ended = true
      else
        raise_error "Unexpected character after field"
      end
    end

    private def scan_unquoted : String
      start = @pos
      i = @pos
      while i < @size
        c = @buffer[i]
        break if c == @sep || c == '\n'.ord.to_u8 || c == '\r'.ord.to_u8
        if c == @quote
          @pos = i
          raise_error "Unexpected quote"
        end
        i += 1
      end
      @pos = i
      String.new(Slice.new(@buffer + start, (i - start).to_i32))
    end

    private def scan_quoted : String
      start = @pos + 1
      i = start
      has_escape = false

      while i < @size
        if @buffer[i] == @quote
          if i + 1 < @size && @buffer[i + 1] == @quote
            has_escape = true
            i += 2
            next
          end
          break
        end
        i += 1
      end

      if i >= @size
        @pos = @size
        raise_error "Unclosed quote"
      end

      if i + 1 < @size
        n = @buffer[i + 1]
        unless n == @sep || n == '\n'.ord.to_u8 || n == '\r'.ord.to_u8
          @pos = i + 1
          raise_error "Expecting comma, newline or end, not #{n.chr.inspect}"
        end
      end

      content_end = i
      @pos = i + 1

      if has_escape
        String.build(content_end - start) do |io|
          j = start
          while j < content_end
            if @buffer[j] == @quote
              io.write_byte(@quote)
              j += 2
            else
              io.write_byte(@buffer[j])
              j += 1
            end
          end
        end
      else
        String.new(Slice.new(@buffer + start, (content_end - start).to_i32))
      end
    end

    private def raise_error(message : String) : NoReturn
      line, column = line_column(@pos)
      raise MalformedCSVError.new(message, line, column)
    end

    private def line_column(pos : Int64) : {Int32, Int32}
      line = 1
      col = 1
      i = 0_i64
      while i < pos
        c = @buffer[i]
        if c == '\n'.ord.to_u8
          line += 1
          col = 1
        elsif c == '\r'.ord.to_u8
          i += 1 if i + 1 < pos && @buffer[i + 1] == '\n'.ord.to_u8
          line += 1
          col = 1
        else
          col += 1
        end
        i += 1
      end
      {line.to_i32, col.to_i32}
    end

    private struct RowIterator
      include Iterator(Array(String))

      @parser : Parser

      def initialize(@parser)
      end

      def next
        @parser.next_row || stop
      end
    end
  end
end
