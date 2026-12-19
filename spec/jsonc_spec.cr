require "./spec_helper"

private FIXTURES = File.join(__DIR__, "fixtures")

# Reads a fixture from `spec/fixtures`.
private def fixture(name : String) : String
  File.read(File.join(FIXTURES, name))
end

# Strips *source* and asserts that the result is parseable, returning it.
private def strip_and_parse(source : String) : JSON::Any
  stripped = JSONC.strip(source)
  stripped.bytesize.should eq(source.bytesize)
  JSON.parse(stripped)
end

describe JSONC do
  describe ".strip" do
    it "leaves plain JSON untouched" do
      source = %({"a":1,"b":[1,2,3],"c":{"d":null},"e":"f"})
      JSONC.strip(source).should eq(source)
    end

    it "leaves an empty string untouched" do
      JSONC.strip("").should eq("")
    end

    describe "line comments" do
      it "strips a trailing line comment" do
        JSONC.strip(%({"a": 1} // done)).should eq(%({"a": 1}        ))
      end

      it "strips a whole-line comment and keeps the newline" do
        source = "{\n// comment\n\"a\": 1\n}"
        JSONC.strip(source).should eq("{\n          \n\"a\": 1\n}")
      end

      it "strips a comment that runs to end of input without a newline" do
        strip_and_parse("[1] // eof").should eq(JSON.parse("[1]"))
      end

      it "strips a comment made only of slashes" do
        strip_and_parse("[1] ////////").should eq(JSON.parse("[1]"))
      end

      it "keeps a CRLF line ending usable" do
        strip_and_parse("{\r\n\"a\": 1 // c\r\n}").should eq(JSON.parse(%({"a":1})))
      end

      it "strips several comments" do
        source = <<-JSONC
          {
            // first
            "a": 1, // second
            // third
            "b": 2
          }
          JSONC
        strip_and_parse(source).should eq(JSON.parse(%({"a":1,"b":2})))
      end
    end

    describe "block comments" do
      it "strips a single line block comment" do
        JSONC.strip(%({/* hi */"a": 1})).should eq(%({        "a": 1}))
      end

      it "strips a multi line block comment and keeps its newlines" do
        source = "{\n/* one\n   two */\n\"a\": 1\n}"
        JSONC.strip(source).should eq("{\n      \n         \n\"a\": 1\n}")
      end

      it "stops at the first */" do
        strip_and_parse(%([/* a */ 1 /* b */])).should eq(JSON.parse("[1]"))
      end

      it "treats an unterminated block comment as running to end of input" do
        strip_and_parse("[1] /* never closed").should eq(JSON.parse("[1]"))
      end

      it "strips a comment containing slashes, stars and quotes" do
        strip_and_parse(%([1 /* a * b / c "d" // e */])).should eq(JSON.parse("[1]"))
      end

      it "strips an empty block comment" do
        strip_and_parse(%([1/**/])).should eq(JSON.parse("[1]"))
      end

      it "strips a block comment with a lone star before the close" do
        strip_and_parse(%([1/***/])).should eq(JSON.parse("[1]"))
      end

      it "strips nested-looking comments only to the first close" do
        # `/* /* */` closes at the first `*/`; the rest is JSON again.
        strip_and_parse(%([/* /* */ 1])).should eq(JSON.parse("[1]"))
      end

      it "separates tokens so values do not get glued together" do
        JSONC.strip("[1/* x */2]").should eq("[1       2]")
      end
    end

    describe "strings" do
      it "does not strip // inside a string" do
        source = %({"url": "https://example.com/a//b"})
        JSONC.strip(source).should eq(source)
      end

      it "does not strip /* */ inside a string" do
        source = %({"s": "/* not a comment */"})
        JSONC.strip(source).should eq(source)
      end

      it "does not treat a comma inside a string as structural" do
        source = %({"s": "a,"})
        JSONC.strip(source).should eq(source)
      end

      it "handles an escaped quote" do
        source = %({"s": "a\\"// b"})
        JSONC.strip(source).should eq(source)
        strip_and_parse(source)["s"].should eq(%(a"// b))
      end

      it "handles a trailing escaped backslash" do
        source = %({"s": "a\\\\"} // c)
        strip_and_parse(source)["s"].should eq("a\\")
      end

      it "handles many consecutive backslashes" do
        source = %(["\\\\\\\\", "b"] // c)
        strip_and_parse(source).should eq(JSON.parse(%(["\\\\\\\\","b"])))
      end

      it "keeps unicode escapes and multi byte characters" do
        source = %({"s": "\\u00e6 æøå 日本", /* c */ "t": "ü"})
        parsed = strip_and_parse(source)
        parsed["s"].should eq("æ æøå 日本")
        parsed["t"].should eq("ü")
      end

      it "passes an unterminated string through unchanged" do
        source = %({"a": "oops)
        JSONC.strip(source).should eq(source)
      end

      it "does not strip a comment-like key" do
        source = %({"// not a comment": 1})
        JSONC.strip(source).should eq(source)
      end
    end

    describe "trailing commas" do
      it "strips a trailing comma in an object" do
        JSONC.strip(%({"a": 1,})).should eq(%({"a": 1 }))
      end

      it "strips a trailing comma in an array" do
        JSONC.strip(%([1, 2,])).should eq(%([1, 2 ]))
      end

      it "strips a trailing comma followed by whitespace" do
        strip_and_parse("[1,\n  \t]").should eq(JSON.parse("[1]"))
      end

      it "strips a trailing comma followed by a line comment" do
        strip_and_parse("[1, // last\n]").should eq(JSON.parse("[1]"))
      end

      it "strips a trailing comma followed by a block comment" do
        strip_and_parse("[1, /* last */ ]").should eq(JSON.parse("[1]"))
      end

      it "strips a comma after a closing brace" do
        strip_and_parse(%([{"a": 1},])).should eq(JSON.parse(%([{"a":1}])))
      end

      it "strips a comma after a closing bracket" do
        strip_and_parse(%({"a": [1],})).should eq(JSON.parse(%({"a":[1]})))
      end

      it "strips a comma after a string value" do
        strip_and_parse(%(["a",])).should eq(JSON.parse(%(["a"])))
      end

      it "strips a comma after true, false and null" do
        strip_and_parse(%([true,])).should eq(JSON.parse("[true]"))
        strip_and_parse(%([false,])).should eq(JSON.parse("[false]"))
        strip_and_parse(%([null,])).should eq(JSON.parse("[null]"))
      end

      it "strips trailing commas at every level of nesting" do
        source = <<-JSONC
          {
            "a": [1, [2, [3,],],],
            "b": {"c": {"d": 1,},},
          }
          JSONC
        strip_and_parse(source).should eq(
          JSON.parse(%({"a":[1,[2,[3]]],"b":{"c":{"d":1}}}))
        )
      end

      it "keeps commas between elements" do
        JSONC.strip(%([1, 2, 3])).should eq(%([1, 2, 3]))
      end

      it "keeps a comma that is not before a closer" do
        # Invalid JSON must stay invalid.
        source = %({"a": 1},)
        JSONC.strip(source).should eq(source)
        expect_raises(JSON::ParseException) { JSON.parse(JSONC.strip(source)) }
      end

      it "does not repair a leading comma" do
        expect_raises(JSON::ParseException) { JSON.parse(JSONC.strip(%([,1]))) }
        expect_raises(JSON::ParseException) { JSON.parse(JSONC.strip(%([,]))) }
        expect_raises(JSON::ParseException) { JSON.parse(JSONC.strip(%({,}))) }
      end

      it "does not repair doubled commas" do
        expect_raises(JSON::ParseException) { JSON.parse(JSONC.strip(%([1,,]))) }
        expect_raises(JSON::ParseException) { JSON.parse(JSONC.strip(%([1,,2]))) }
      end

      it "leaves empty containers alone" do
        JSONC.strip(%({"a": {}, "b": []})).should eq(%({"a": {}, "b": []}))
      end

      it "handles an empty container after a trailing comma" do
        strip_and_parse(%([{}, [],])).should eq(JSON.parse("[{},[]]"))
      end
    end

    describe "offsets" do
      it "keeps the line number of a later parse error" do
        source = <<-JSONC
          {
            // a comment
            "a": 1,
            /* block
               comment */
            "b": @
          }
          JSONC

        ex = expect_raises(JSON::ParseException) { JSON.parse(JSONC.strip(source)) }
        ex.line_number.should eq(6)
      end

      it "keeps byte offsets of every token" do
        source = %({ /* c */ "a": 1, // c\n})
        stripped = JSONC.strip(source)
        stripped.byte_index(%("a")).should eq(source.byte_index(%("a")))
      end
    end

    describe "scalars and whitespace at the top level" do
      it "strips comments around a top level scalar" do
        strip_and_parse(%(/* c */ 42 // c)).should eq(JSON.parse("42"))
        strip_and_parse(%(// c\n"hello")).should eq(JSON.parse(%("hello")))
        strip_and_parse("/* c */ true").should eq(JSON.parse("true"))
      end

      it "handles a document that is only comments" do
        JSONC.strip("// nothing here").should eq("               ")
      end
    end

    describe "fixtures" do
      # Every spec/fixtures/*.jsonc file is paired with a .json file holding
      # the document it must strip down to.
      sources = Dir.glob(File.join(FIXTURES, "*.jsonc")).sort!
      invalid = Dir.glob(File.join(FIXTURES, "invalid", "*.jsonc")).sort!

      it "finds the fixture files" do
        sources.size.should be >= 8
        invalid.size.should be >= 5
      end

      sources.each do |path|
        name = File.basename(path)

        describe name do
          source = File.read(path)
          expected = File.read(path.sub(/\.jsonc$/, ".json"))

          it "strips to the expected document" do
            JSON.parse(JSONC.strip(source)).should eq(JSON.parse(expected))
          end

          it "preserves the byte size" do
            JSONC.strip(source).bytesize.should eq(source.bytesize)
          end

          it "is idempotent" do
            once = JSONC.strip(source)
            JSONC.strip(once).should eq(once)
          end

          it "keeps the byte offset of every surviving line" do
            # Lines are only ever blanked, never shifted, so each line of the
            # output starts where the matching input line starts.
            JSONC.strip(source).lines(chomp: false).map(&.bytesize)
              .should eq(source.lines(chomp: false).map(&.bytesize))
          end
        end
      end

      invalid.each do |path|
        it "leaves #{File.basename(path)} invalid" do
          source = File.read(path)
          stripped = JSONC.strip(source)
          stripped.bytesize.should eq(source.bytesize)
          expect_raises(JSON::ParseException) { JSON.parse(stripped) }
        end
      end

      it "leaves a fixture without comments or trailing commas untouched" do
        source = fixture("plain.jsonc")
        JSONC.strip(source).should eq(source)
      end
    end

    describe "real world shapes" do
      it "feeds from_json" do
        source = <<-JSONC
          {
            "name": "jsonc", // the shard
            /* semantic version */
            "version": "0.1.0",
          }
          JSONC

        record = NamedTuple(name: String, version: String).from_json(JSONC.strip(source))
        record[:name].should eq("jsonc")
        record[:version].should eq("0.1.0")
      end

      it "drops commented-out settings of a tsconfig" do
        parsed = strip_and_parse(fixture("tsconfig.jsonc"))
        parsed["compilerOptions"]["lib"].should eq(JSON.parse(%(["es2020","dom"])))
        parsed["compilerOptions"]["paths"]["@app/*"].should eq(JSON.parse(%(["./src/*"])))
        parsed["compilerOptions"]["strict"]?.should be_nil
        parsed["compilerOptions"]["noEmit"]?.should be_nil
        parsed["exclude"].should eq(JSON.parse(%(["node_modules"])))
      end

      it "handles a config read from disk" do
        config = NamedTuple(test: Int32, another: String)
          .from_json(JSONC.strip(fixture("config.jsonc")))
        config[:test].should eq(24)
        config[:another].should eq("Something Else")
      end
    end

    describe "idempotence" do
      it "is a no-op on already stripped output" do
        source = <<-JSONC
          {
            "a": [1, 2,], // c
            /* b */ "b": {"c": 1,},
          }
          JSONC
        once = JSONC.strip(source)
        JSONC.strip(once).should eq(once)
      end
    end

    describe "IO overload" do
      it "writes to an IO" do
        io = IO::Memory.new
        JSONC.strip(%([1, 2,] // c), io)
        io.to_s.should eq(%([1, 2 ]     ))
      end
    end
  end

  describe ".parse" do
    it "parses JSONC directly" do
      JSONC.parse(%({"a": 1, /* c */ "b": [2,],})).should eq(
        JSON.parse(%({"a":1,"b":[2]}))
      )
    end

    it "raises on invalid JSONC" do
      expect_raises(JSON::ParseException) { JSONC.parse(%({"a": })) }
    end
  end

  it "exposes a version" do
    JSONC::VERSION.should_not be_empty
  end
end
