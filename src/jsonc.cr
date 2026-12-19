require "json"

# `JSONC` converts [JSON with Comments](https://code.visualstudio.com/docs/languages/json#_json-with-comments)
# into plain JSON that the standard library can parse.
#
# It removes:
#
# * line comments (`// ...`)
# * block comments (`/* ... */`)
# * a trailing comma before the `}` or `]` that closes an object or array
#
# Everything else is passed through byte for byte. Removed bytes are replaced
# with spaces (newlines inside block comments are kept), so the result has the
# *same* byte size as the input and every remaining token keeps its original
# offset, line and column — parse errors therefore point at the right spot in
# the original `.jsonc` source.
#
# ```
# require "jsonc"
#
# source = <<-JSONC
#   {
#     /* a block comment */
#     "name": "jsonc", // a line comment
#     "tags": ["json", "comments",],
#   }
#   JSONC
#
# JSON.parse(JSONC.strip(source))["tags"][1] # => "comments"
# ```
#
# `JSONC.strip` is deliberately not a validator: invalid input stays invalid, so
# `JSON.parse` (or `from_json`) still reports the error.
module JSONC
  VERSION = "0.1.0"

  # :nodoc:
  module Byte
    SPACE        = ' '.ord.to_u8
    NEWLINE      = '\n'.ord.to_u8
    TAB          = '\t'.ord.to_u8
    RETURN       = '\r'.ord.to_u8
    QUOTE        = '"'.ord.to_u8
    BACKSLASH    = '\\'.ord.to_u8
    SLASH        = '/'.ord.to_u8
    STAR         = '*'.ord.to_u8
    COMMA        = ','.ord.to_u8
    OBJECT_OPEN  = '{'.ord.to_u8
    OBJECT_CLOSE = '}'.ord.to_u8
    ARRAY_OPEN   = '['.ord.to_u8
    ARRAY_CLOSE  = ']'.ord.to_u8
    NONE         = 0_u8
  end

  # Returns *source* with comments and trailing commas replaced by whitespace.
  #
  # ```
  # JSONC.strip(%({"a": 1, /* two */ "b": 2,})) # => %({"a": 1,           "b": 2 })
  # ```
  def self.strip(source : String) : String
    String.new(strip_to_slice(source))
  end

  # Writes `strip(source)` to *io*.
  def self.strip(source : String, io : IO) : Nil
    io.write(strip_to_slice(source))
  end

  # Strips *source* and parses the result with `JSON.parse`.
  #
  # ```
  # JSONC.parse(%({"a": [1, 2,], /* c */ "b": null})) # => JSON::Any
  # ```
  #
  # Raises `JSON::ParseException` if the stripped source is not valid JSON.
  def self.parse(source : String) : JSON::Any
    JSON.parse(strip(source))
  end

  # :nodoc:
  def self.strip_to_slice(source : String) : Bytes
    src = source.to_slice
    size = src.size
    out = Bytes.new(size)

    # Last significant (non-whitespace, non-comment) byte seen, `Byte::NONE`
    # before the first one. A string is represented by its closing quote.
    prev = Byte::NONE

    # Index in `out` of a comma that is a candidate for removal, or -1. Only a
    # comma that follows a value is a candidate: `[,1]` and `[1,,]` stay
    # invalid instead of being silently repaired.
    comma = -1

    i = 0
    while i < size
      b = src[i]

      case b
      when Byte::QUOTE
        out[i] = b
        i += 1
        # Copy the string verbatim; `//`, `/*` and `,` mean nothing in here.
        while i < size
          c = src[i]
          out[i] = c
          i += 1
          if c == Byte::BACKSLASH
            if i < size
              out[i] = src[i]
              i += 1
            end
          elsif c == Byte::QUOTE
            break
          end
        end
        prev = Byte::QUOTE
        comma = -1
      when Byte::SLASH
        nxt = i + 1 < size ? src[i + 1] : Byte::NONE
        if nxt == Byte::SLASH
          # Line comment: blank it, but keep the terminating newline.
          while i < size && src[i] != Byte::NEWLINE
            out[i] = Byte::SPACE
            i += 1
          end
        elsif nxt == Byte::STAR
          # Block comment: blank it, keeping newlines so line numbers hold.
          out[i] = Byte::SPACE
          out[i + 1] = Byte::SPACE
          i += 2
          while i < size
            if src[i] == Byte::STAR && i + 1 < size && src[i + 1] == Byte::SLASH
              out[i] = Byte::SPACE
              out[i + 1] = Byte::SPACE
              i += 2
              break
            end
            out[i] = src[i] == Byte::NEWLINE ? Byte::NEWLINE : Byte::SPACE
            i += 1
          end
        else
          # A lone `/` is not valid JSON; leave it for the parser to reject.
          out[i] = b
          prev = b
          comma = -1
          i += 1
        end
      when Byte::COMMA
        out[i] = b
        if prev != Byte::NONE &&
           prev != Byte::OBJECT_OPEN &&
           prev != Byte::ARRAY_OPEN &&
           prev != Byte::COMMA
          comma = i
        end
        prev = b
        i += 1
      when Byte::OBJECT_CLOSE, Byte::ARRAY_CLOSE
        out[i] = b
        out[comma] = Byte::SPACE if comma >= 0
        comma = -1
        prev = b
        i += 1
      when Byte::SPACE, Byte::TAB, Byte::NEWLINE, Byte::RETURN
        out[i] = b
        i += 1
      else
        out[i] = b
        prev = b
        comma = -1
        i += 1
      end
    end

    out
  end
end
