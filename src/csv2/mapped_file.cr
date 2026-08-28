{% if flag?(:win32) %}
  lib LibC
    fun CreateFileMappingW(hFile : HANDLE, lpFileMappingAttributes : HANDLE,
                           flProtect : DWORD, dwMaximumSizeHigh : DWORD,
                           dwMaximumSizeLow : DWORD,
                           lpName : LPWSTR) : HANDLE
  end
{% end %}

module CSV2
  # A read-only memory-mapped file.
  class MappedFile
    @addr : Pointer(Void)   # base address returned by the mapping call
    @size : Int64           # logical file size (number of valid bytes)
    @mapped_length : UInt64 # number of bytes passed to the mapping call
    @closed : Bool = false

    getter size : Int64

    # The mapped bytes, as a UInt8 pointer.
    def data : Pointer(UInt8)
      @addr.as(Pointer(UInt8))
    end

    private def initialize(@addr : Pointer(Void), @size : Int64, @mapped_length : UInt64)
    end

    # Maps +path+ read-only. Raises File::NotFoundError if the file does not
    # exist, and IO::Error if the file is empty or cannot be mapped.
    def self.open(path : String) : MappedFile
      {% if flag?(:win32) %}
        map_win32(path)
      {% else %}
        map_posix(path)
      {% end %}
    end

    {% if flag?(:win32) %}
      PAGE_READONLY =   0x02_u32
      FILE_MAP_READ = 0x0004_u32

      private def self.map_win32(path : String) : MappedFile
        file_size = ::File.size(path)
        if file_size <= 0
          raise IO::Error.new("Cannot mmap empty file: #{path}")
        end

        handle = LibC.CreateFileW(
          path.to_utf16,
          LibC::GENERIC_READ.to_u32,
          LibC::FILE_SHARE_READ.to_u32 | LibC::FILE_SHARE_WRITE.to_u32,
          nil,
          LibC::OPEN_EXISTING.to_u32,
          LibC::FILE_ATTRIBUTE_NORMAL.to_u32,
          LibC::HANDLE.null
        )
        if handle == LibC::INVALID_HANDLE_VALUE
          err = LibC.GetLastError
          raise IO::Error.new("CreateFileW failed (code=#{err}) for file: #{path}")
        end

        begin
          # Max size 0 = the current file size; the section is exactly the file.
          mapping = LibC.CreateFileMappingW(
            handle,
            LibC::HANDLE.null,
            PAGE_READONLY,
            0_u32,
            0_u32,
            Pointer(UInt16).null
          )
          if mapping.null?
            err = LibC.GetLastError
            raise IO::Error.new("CreateFileMappingW failed (code=#{err}) for file: #{path}")
          end

          begin
            addr = LibC.MapViewOfFile(mapping, FILE_MAP_READ, 0_u32, 0_u32, file_size.to_u64)
            if addr.null?
              err = LibC.GetLastError
              raise IO::Error.new("MapViewOfFile failed (code=#{err}) for file: #{path}")
            end
            new(addr, file_size, file_size.to_u64)
          ensure
            LibC.CloseHandle(mapping)
          end
        ensure
          LibC.CloseHandle(handle)
        end
      end
    {% else %}
      private def self.map_posix(path : String) : MappedFile
        file = ::File.open(path, "r")
        begin
          size = file.size
          if size <= 0
            raise IO::Error.new("Cannot mmap empty file: #{path}")
          end

          addr = LibC.mmap(
            Pointer(Void).null,
            size.to_u64,
            LibC::PROT_READ,
            LibC::MAP_PRIVATE,
            file.fd,
            0_i64
          )
          if addr == LibC::MAP_FAILED
            raise IO::Error.new("mmap failed for file: #{path}")
          end

          new(addr, size, size.to_u64)
        ensure
          file.close
        end
      end
    {% end %}

    # Releases the mapping.
    def close : Nil
      return if @closed
      @closed = true
      {% if flag?(:win32) %}
        LibC.UnmapViewOfFile(@addr)
      {% else %}
        LibC.munmap(@addr, @mapped_length)
      {% end %}
      @addr = Pointer(Void).null
    end

    def finalize
      close
    end
  end
end
