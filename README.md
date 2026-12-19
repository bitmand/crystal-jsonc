# jsonc

[![CI](https://github.com/bitmand/crystal-jsonc/actions/workflows/ci.yml/badge.svg)](https://github.com/bitmand/crystal-jsonc/actions/workflows/ci.yml)

Strip comments and trailing commas from [JSON with Comments](https://code.visualstudio.com/docs/languages/json#_json-with-comments)
so Crystal's standard library can parse it.

- `//` line comments and `/* ... */` block comments are removed.
- A trailing comma before the `}` or `]` that closes an object or array is removed.
- The output has the **same byte size** as the input: removed bytes become spaces
  and newlines inside block comments are kept, so every remaining token keeps its
  original offset, line and column. Parse errors point at the right spot in the
  original `.jsonc` source.
- No validation and no repair: invalid input stays invalid, so `JSON.parse` /
  `from_json` still report the error (`[,1]`, `[1,,]` and `{,}` are *not* fixed up).

## Installation

1. Add the dependency to your `shard.yml`:

   ```yaml
   dependencies:
     jsonc:
       github: bitmand/crystal-jsonc
   ```

2. Run `shards install`

## Usage

```crystal
require "jsonc"

source = <<-JSONC
  {
    /* this jsonc file is
       full of comments */
    "test": 24,                   // a number
    "another": "Something Else",  // trailing comma below is fine
  }
  JSONC

JSON.parse(JSONC.strip(source)) # => {"test" => 24, "another" => "Something Else"}
JSONC.parse(source)             # => the same, in one step

struct Config
  include JSON::Serializable
  getter test : Int32
  getter another : String
end

Config.from_json(JSONC.strip(source)) # => Config(@test=24, @another="Something Else")
```

### API

| Method | Description |
| --- | --- |
| `JSONC.strip(source : String) : String` | Returns plain JSON. |
| `JSONC.strip(source : String, io : IO) : Nil` | Writes plain JSON to `io`. |
| `JSONC.parse(source : String) : JSON::Any` | `JSON.parse(JSONC.strip(source))`. |

Comments and commas inside strings are left alone, so `"https://example.com"`,
`"/* text */"` and `"a,"` survive untouched. Escapes (`\"`, `\\`, `\uXXXX`) and
multi-byte UTF-8 are handled.

## Development

```sh
crystal spec
crystal tool format
```

Table-driven cases live in `spec/fixtures`: every `name.jsonc` is paired with the
`name.json` it must strip down to, and the specs pick the pairs up automatically
(checking the parsed result, the preserved byte size, idempotence and per-line
offsets). Files under `spec/fixtures/invalid` have no pair — each one must stay
unparseable after stripping.

### Releasing

`shards` resolves dependencies from git tags, so the tag *is* the release.

```sh
# bump `version:` in shard.yml, commit as "Release v1.2.3", push to main
git tag -a v1.2.3 -m "v1.2.3"
git push origin v1.2.3
```

## Contributing

1. Fork it (<https://github.com/bitmand/crystal-jsonc/fork>)
2. Create your feature branch (`git checkout -b my-new-feature`)
3. Commit your changes (`git commit -am 'Add some feature'`)
4. Push to the branch (`git push origin my-new-feature`)
5. Create a new Pull Request

## Contributors

- [Lasse Brandt Thomsen](https://github.com/bitmand) - creator and maintainer
