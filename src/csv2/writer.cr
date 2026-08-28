module CSV2
  # CSV writer with an API matching Crystal's stdlib CSV builder.
  class Writer
    enum Quoting
      NONE
      RFC
      ALL
    end

    def self.build(separator : Char = ',', quote_char : Char = '"', quoting : Quoting = Quoting::RFC, &) : String
      String.build do |io|
        build(io, separator, quote_char, quoting) { |builder| yield builder }
      end
    end

    def self.build(io : IO, separator : Char = ',', quote_char : Char = '"', quoting : Quoting = Quoting::RFC, &) : Nil
      builder = new(io, separator, quote_char, quoting)
      yield builder
      io.flush
    end

    @io : IO
    @separator : Char
    @quote_char : Char
    @quoting : Quoting
    @first_cell_in_row : Bool

    def initialize(@io : IO, @separator : Char = ',', @quote_char : Char = '"', @quoting : Quoting = Quoting::RFC)
      @first_cell_in_row = true
    end

    def row(&)
      yield Row.new(self, @separator, @quote_char, @quoting)
      @io << '\n'
      @first_cell_in_row = true
    end

    def row(values : Enumerable) : Nil
      row do |row|
        values.each do |value|
          row << value
        end
      end
    end

    def row(*values) : Nil
      row values
    end

    def cell(&)
      append_cell do
        yield @io
      end
    end

    def quote_cell(value : String) : Nil
      append_cell do
        @io << @quote_char
        value.each_char do |char|
          case char
          when @quote_char
            @io << @quote_char << @quote_char
          else
            @io << char
          end
        end
        @io << @quote_char
      end
    end

    private def append_cell(&)
      @io << @separator unless @first_cell_in_row
      yield
      @first_cell_in_row = false
    end

    struct Row
      @builder : Writer
      @separator : Char
      @quote_char : Char
      @quoting : Quoting

      def initialize(@builder, @separator : Char = ',', @quote_char : Char = '"', @quoting : Quoting = Quoting::RFC)
      end

      def <<(value : String) : Nil
        if needs_quotes?(value)
          @builder.quote_cell value
        else
          @builder.cell { |io| io << value }
        end
      end

      def <<(value : Nil | Bool | Number) : Nil
        case @quoting
        when .all?
          @builder.cell do |io|
            io << @quote_char
            io << value
            io << @quote_char
          end
        else
          @builder.cell { |io| io << value }
        end
      end

      def <<(value) : Nil
        self << value.to_s
      end

      def concat(values : Enumerable) : Nil
        values.each do |value|
          self << value
        end
      end

      def concat(*values) : Nil
        concat values
      end

      def skip_cell : Nil
        self << nil
      end

      private def needs_quotes?(value : String)
        case @quoting
        when .rfc?
          value.each_byte do |byte|
            case byte.unsafe_chr
            when @separator, @quote_char, '\n'
              return true
            else
              # keep scanning
            end
          end
          false
        when .all?
          true
        else
          false
        end
      end
    end
  end
end
