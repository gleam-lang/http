//// Functions and types for working with HTTP Gleam.

import gleam/bit_array
import gleam/int
import gleam/list
import gleam/result
import gleam/string
import gleam/uri
import splitter

// The compiler currently emits generic runtime encoding code for BitArray
// string constants. We store the ones we use in hot loops inside constants
// here, so we convert them only once instead of every time we use them.
const colon = <<":">>

const cr = <<"\r">>

const crlf = <<"\r\n">>

/// HTTP standard methods as defined by [RFC 2616](https://tools.ietf.org/html/rfc2616),
/// [RFC 5789](https://tools.ietf.org/html/rfc5789),
/// and [RFC 10008](https://www.rfc-editor.org/rfc/rfc10008.html).
pub type Method {
  /// GET requests a resource from a server. It is safe, idempotent, cachable,
  /// and should not have a request body.
  Get
  /// POST sends data to a server.
  Post
  /// PATCH performs a partial update to a resource on a server.
  Patch
  /// PUT sends data to a server. It is idempotent.
  Put
  /// DELETE deletes a resource from a server. It should not have a request
  /// body.
  Delete
  /// HEAD requests metadata about a resource from a server. It is safe,
  /// idempotent, cachable, and should not have a request body.
  Head
  /// TRACE performs a message loop-back test along the path to the target
  /// resource. It should not have a request body.
  /// OPTIONS requests information about what requests are permitted to a
  /// resource, i.e. HTTP methods and CORS.
  Options
  Trace
  /// CONNECT requests that a proxy connects to a specified server and forward
  /// data to and from it. It should not have a request body or a response
  /// body.
  ///
  /// Proxies that support this should only do so for known trustworthy
  /// clients.
  Connect

  /// Non-standard but valid HTTP methods.
  Other(String)
}

pub fn parse_method(method: String) -> Result(Method, Nil) {
  case method {
    "CONNECT" -> Ok(Connect)
    "DELETE" -> Ok(Delete)
    "GET" -> Ok(Get)
    "HEAD" -> Ok(Head)
    "OPTIONS" -> Ok(Options)
    "PATCH" -> Ok(Patch)
    "POST" -> Ok(Post)
    "PUT" -> Ok(Put)
    "TRACE" -> Ok(Trace)
    method ->
      case is_valid_token(method) {
        True -> Ok(Other(method))
        False -> Error(Nil)
      }
  }
}

// A token is defined as:
//
//   token         = 1*tchar
//
//   tchar         = "!" / "#" / "$" / "%" / "&" / "'" / "*"
//                 / "+" / "-" / "." / "^" / "_" / "`" / "|" / "~"
//                 / DIGIT / ALPHA
//                 ; any VCHAR, except delimiters
//
// (From https://www.rfc-editor.org/rfc/rfc9110.html#name-tokens)
//
// Where DIGIT = %x30-39
//       ALPHA = %x41-5A / %x61-7A
// (%xXX is a hexadecimal ASCII value)
//
// (From https://www.rfc-editor.org/rfc/rfc5234#appendix-B.1)
//
fn is_valid_token(token: String) -> Bool {
  case token {
    // A token must have at least a single valid characther
    "" -> False
    _ -> is_valid_token_loop(token)
  }
}

fn is_valid_token_loop(token: String) -> Bool {
  case token {
    "" -> True
    // SYMBOLS
    "!" <> rest
    | "#" <> rest
    | "$" <> rest
    | "%" <> rest
    | "&" <> rest
    | "'" <> rest
    | "*" <> rest
    | "+" <> rest
    | "-" <> rest
    | "." <> rest
    | "^" <> rest
    | "_" <> rest
    | "`" <> rest
    | "|" <> rest
    | "~" <> rest
    | // DIGITS
      "0" <> rest
    | "1" <> rest
    | "2" <> rest
    | "3" <> rest
    | "4" <> rest
    | "5" <> rest
    | "6" <> rest
    | "7" <> rest
    | "8" <> rest
    | "9" <> rest
    | // ALPHA
      "A" <> rest
    | "B" <> rest
    | "C" <> rest
    | "D" <> rest
    | "E" <> rest
    | "F" <> rest
    | "G" <> rest
    | "H" <> rest
    | "I" <> rest
    | "J" <> rest
    | "K" <> rest
    | "L" <> rest
    | "M" <> rest
    | "N" <> rest
    | "O" <> rest
    | "P" <> rest
    | "Q" <> rest
    | "R" <> rest
    | "S" <> rest
    | "T" <> rest
    | "U" <> rest
    | "V" <> rest
    | "W" <> rest
    | "X" <> rest
    | "Y" <> rest
    | "Z" <> rest
    | "a" <> rest
    | "b" <> rest
    | "c" <> rest
    | "d" <> rest
    | "e" <> rest
    | "f" <> rest
    | "g" <> rest
    | "h" <> rest
    | "i" <> rest
    | "j" <> rest
    | "k" <> rest
    | "l" <> rest
    | "m" <> rest
    | "n" <> rest
    | "o" <> rest
    | "p" <> rest
    | "q" <> rest
    | "r" <> rest
    | "s" <> rest
    | "t" <> rest
    | "u" <> rest
    | "v" <> rest
    | "w" <> rest
    | "x" <> rest
    | "y" <> rest
    | "z" <> rest -> is_valid_token_loop(rest)
    _ -> False
  }
}

pub fn method_to_string(method: Method) -> String {
  case method {
    Connect -> "CONNECT"
    Delete -> "DELETE"
    Get -> "GET"
    Head -> "HEAD"
    Options -> "OPTIONS"
    Patch -> "PATCH"
    Post -> "POST"
    Put -> "PUT"
    Trace -> "TRACE"
    Other(method) -> method
  }
}

/// The two URI schemes for HTTP
///
pub type Scheme {
  Http
  Https
}

/// Convert a scheme into a string.
///
/// # Examples
///
/// ```gleam
/// assert "http" == scheme_to_string(Http)
/// assert "https" == scheme_to_string(Https)
/// ```
///
pub fn scheme_to_string(scheme: Scheme) -> String {
  case scheme {
    Http -> "http"
    Https -> "https"
  }
}

/// Parse a HTTP scheme from a string
///
/// # Examples
///
/// ```gleam
/// assert Ok(Http) == scheme_from_string("http")
/// assert Error(Nil) == scheme_from_string("ftp")
/// ```
///
pub fn scheme_from_string(scheme: String) -> Result(Scheme, Nil) {
  case string.lowercase(scheme) {
    "http" -> Ok(Http)
    "https" -> Ok(Https)
    _ -> Error(Nil)
  }
}

pub type MultipartHeaders {
  /// The headers for the part have been fully parsed.
  /// Header keys are all lowercase.
  MultipartHeaders(
    headers: List(#(String, String)),
    /// The remaining content that has not yet been parsed. This will contain
    /// the body for this part, if any, and can be parsed with the
    /// `parse_multipart_body` function.
    remaining: BitArray,
  )
  /// More input is required to parse the headers for this part.
  MoreRequiredForHeaders(
    /// Call this function to continue parsing the headers for this part.
    continuation: fn(BitArray) -> Result(MultipartHeaders, Nil),
  )
}

pub type MultipartBody {
  /// The body for the part has been fully parsed.
  MultipartBody(
    // The rest of the body for this part. The full body of the part is this
    // concatenated onto the end of each chunk returned by any previous
    // `MoreRequiredForBody` returns.
    chunk: BitArray,
    /// This is `True` if this was the last part in the multipart message,
    /// otherwise there are more parts to parse.
    done: Bool,
    /// The remaining content that has not yet been parsed. This will contain
    /// the next part if `done` is `False`, otherwise it will contain the
    /// epilogue, if any.
    remaining: BitArray,
  )
  MoreRequiredForBody(
    // The body that has been parsed so far. The full body of the part is this
    // concatenated with the chunk returned by each `MoreRequiredForBody` return
    // value, and the final `MultipartBody` return value.
    chunk: BitArray,
    /// Call this function to continue parsing the body for this part.
    continuation: fn(BitArray) -> Result(MultipartBody, Nil),
  )
}

/// Parse the headers for part of a multipart message, as defined in RFC 2045.
///
/// This function skips any preamble before the boundary. The preamble may be
/// retrieved using `parse_multipart_body`.
///
/// This function will accept input of any size, it is up to the caller to limit
/// it if needed.
///
/// To enable streaming parsing of multipart messages, this function will return
/// a continuation if there is not enough data to fully parse the headers.
/// Further information is available in the documentation for `MultipartBody`.
///
pub fn parse_multipart_headers(
  data: BitArray,
  boundary: String,
) -> Result(MultipartHeaders, Nil) {
  let boundary = bit_array.from_string(boundary)
  let boundary_bytes = bit_array.byte_size(boundary)
  case data {
    <<_:bytes>> -> do_parse_multipart_headers(data, boundary, boundary_bytes)
    _ -> Error(Nil)
  }
}

fn do_parse_multipart_headers(
  data: BitArray,
  boundary: BitArray,
  boundary_bytes: Int,
) -> Result(MultipartHeaders, Nil) {
  case data {
    // The headers start right away with a boundary.
    <<"--", found:size(boundary_bytes)-bytes, rest:bits>> if found == boundary ->
      case rest {
        // Final boundary `--boundary--`.
        <<"--", rest:bits>> -> Ok(MultipartHeaders([], remaining: rest))

        // Regular boundary `--boundary`.
        <<_, _, _:bits>> -> do_parse_headers(rest)

        // Not enough bytes to make a choice, we have to wait for more.
        _ ->
          more_please_headers(data, fn(data) {
            do_parse_multipart_headers(data, boundary, boundary_bytes)
          })
      }

    // Only skip a preamble once we can rule out an opening boundary.
    <<_, _, _:size(boundary_bytes)-bytes, _:bits>> ->
      skip_preamble(data, boundary, boundary_bytes)

    _ ->
      more_please_headers(data, fn(data) {
        do_parse_multipart_headers(data, boundary, boundary_bytes)
      })
  }
}

fn skip_preamble(
  data: BitArray,
  boundary: BitArray,
  boundary_bytes: Int,
) -> Result(MultipartHeaders, Nil) {
  case data {
    // We might have found the preamble end!
    <<"\r\n--", rest:bytes>> -> {
      case rest {
        // It is indeed the end, we go on parsing the headers that come after
        // the boundary.
        <<found:size(boundary_bytes)-bytes, rest:bits>> if found == boundary ->
          do_parse_headers(rest)

        // This was not the end because `\r\n--` is not followed by the expected
        // boundary, so we keep ignoring bytes.
        <<_found:size(boundary_bytes)-bytes, _:bits>> ->
          skip_preamble(rest, boundary, boundary_bytes)

        // There's not enough bytes to make sure the `\r\n--` is not followed
        // by the closing boundary so we have to wait for more to come.
        _ ->
          more_please_headers(data, skip_preamble(_, boundary, boundary_bytes))
      }
    }

    // We don't have enough bytes to be sure this is not the end of the preamble
    // so we have to wait for more to come.
    <<>> | <<"\r">> | <<"\r\n">> | <<"\r\n-">> ->
      more_please_headers(data, skip_preamble(_, boundary, boundary_bytes))

    // The byte is surely part of the preamble and can be skipped.
    <<_, data:bytes>> -> skip_preamble(data, boundary, boundary_bytes)

    _ -> panic as "unreachable"
  }
}

fn do_parse_headers(data: BitArray) -> Result(MultipartHeaders, Nil) {
  case data {
    // We've reached the end, there are no headers.
    <<"\r\n\r\n", data:bytes>> -> Ok(MultipartHeaders([], remaining: data))

    // Skip the line break after the boundary.
    <<"\r\n", data:bytes>> ->
      parse_header_name(data, [], multipart_header_patterns())

    <<"\r">> | <<>> -> more_please_headers(data, do_parse_headers)

    _ -> Error(Nil)
  }
}

type MultipartHeaderPatterns {
  MultipartHeaderPatterns(colon: BinaryPattern, crlf: BinaryPattern)
}

fn multipart_header_patterns() {
  MultipartHeaderPatterns(colon: compile(colon), crlf: compile(crlf))
}

fn parse_header_name(
  data: BitArray,
  headers: List(#(String, String)),
  patterns: MultipartHeaderPatterns,
) -> Result(MultipartHeaders, Nil) {
  case data {
    // We first have to skip all whitespace preceding the name.
    <<" ", rest:bits>> | <<"\t", rest:bits>> ->
      parse_header_name(rest, headers, patterns)
    _ ->
      case split_binary_once(data, patterns.colon) {
        // We've found the end of the header, we can now start parsing its value.
        Split(name, rest) -> {
          use name <- result.try(bit_array.to_string(name))
          parse_header_value(rest, headers, name, patterns)
        }
        // We don't have enough bits to make a choice and will have to wait for more
        // to come.
        NoMatch ->
          more_please_headers(data, parse_header_name(_, headers, patterns))
      }
  }
}

fn parse_header_value(
  data: BitArray,
  headers: List(#(String, String)),
  name: String,
  patterns: MultipartHeaderPatterns,
) {
  case data {
    // We first have to skip all whitespace preceding the value.
    <<" ", rest:bits>> | <<"\t", rest:bits>> ->
      parse_header_value(rest, headers, name, patterns)

    <<_, _:bits>> ->
      parse_header_value_loop(data, headers, name, <<>>, patterns)

    // We don't have enough bits to make a choice and will have to wait for more
    // to come.
    _ ->
      more_please_headers(data, parse_header_value(_, headers, name, patterns))
  }
}

fn parse_header_value_loop(
  data: BitArray,
  headers: List(#(String, String)),
  name: String,
  value: BitArray,
  patterns: MultipartHeaderPatterns,
) -> Result(MultipartHeaders, Nil) {
  // We need two bytes after the line break to check for the end of the headers.
  case split_binary_once(data, patterns.crlf) {
    Split(part, <<_, _, _:bits>> as rest) -> {
      let value = append_bits(value, part)
      case rest {
        // We first have to skip all whitespace preceding the value.
        <<" ", data:bytes>> | <<"\t", data:bytes>> ->
          parse_header_value_loop(data, headers, name, value, patterns)

        // We reached 2 sets of CRLF immediately following each other, marking
        // the end of the headers.
        <<"\r\n", data:bytes>> -> {
          use value <- result.map(bit_array.to_string(value))
          let headers =
            list.reverse([#(string.lowercase(name), value), ..headers])
          MultipartHeaders(headers:, remaining: data)
        }

        _ -> {
          use value <- result.try(bit_array.to_string(value))
          let headers = [#(string.lowercase(name), value), ..headers]
          parse_header_name(rest, headers, patterns)
        }
      }
    }
    _ ->
      more_please_headers(data, fn(data) {
        parse_header_value_loop(data, headers, name, value, patterns)
      })
  }
}

/// Parse the body for part of a multipart message, as defined in RFC 2045. The
/// body is everything until the next boundary. This function is generally to be
/// called after calling `parse_multipart_headers` for a given part.
///
/// This function will accept input of any size, it is up to the caller to limit
/// it if needed.
///
/// To enable streaming parsing of multipart messages, this function will return
/// a continuation if there is not enough data to fully parse the body, along
/// with the data that has been parsed so far. Further information is available
/// in the documentation for `MultipartBody`.
///
pub fn parse_multipart_body(
  data: BitArray,
  boundary: String,
) -> Result(MultipartBody, Nil) {
  let boundary = bit_array.from_string(boundary)
  let boundary_bytes = bit_array.byte_size(boundary)
  case data {
    <<"--", found:size(boundary_bytes)-bytes, _:bytes>> if found == boundary ->
      Ok(MultipartBody(<<>>, done: False, remaining: data))
    <<_:bytes>> -> parse_body_loop(data, multipart_body_patterns(boundary), 0)
    _ -> Error(Nil)
  }
}

type MultipartBodyPatterns {
  MultipartBodyPatterns(
    prefix: BinaryPattern,
    prefix_size: Int,
    cr: BinaryPattern,
  )
}

fn multipart_body_patterns(boundary: BitArray) -> MultipartBodyPatterns {
  let prefix = <<"\r\n--", boundary:bits>>
  MultipartBodyPatterns(
    prefix: compile(prefix),
    prefix_size: bit_array.byte_size(prefix),
    cr: compile(cr),
  )
}

fn parse_body_loop(
  data: BitArray,
  patterns: MultipartBodyPatterns,
  start: Int,
) -> Result(MultipartBody, Nil) {
  case split_before(data, patterns.prefix, start) {
    Split(body, <<"\r\n", remaining:bits>> as pending) -> {
      // The next header parser needs the boundary without the leading CRLF.
      let boundary_bytes = patterns.prefix_size - 2
      case remaining {
        // This string match is written as `"\r", "\n"` (instead of just
        // `"\r\n"`) to work around this compiler bug:
        // https://github.com/gleam-lang/gleam/issues/4993
        //
        // Even after that is fixed want to keep it like this to make sure the
        // http library will work with older gleam versions on the js target.
        // So please don't change it!
        //
        //                              vvvvvvvvvv This one right here!
        <<_:size(boundary_bytes)-bytes, "\r", "\n", _:bits>> ->
          Ok(MultipartBody(chunk: body, done: False, remaining:))
        // Same goes for this match as well!
        //                              vvvvvvvv This one right here!
        <<_:size(boundary_bytes)-bytes, "-", "-", rest:bits>> ->
          Ok(MultipartBody(chunk: body, done: True, remaining: rest))

        <<_:size(boundary_bytes)-bytes, _, _, _:bits>> ->
          parse_body_loop(data, patterns, bit_array.byte_size(body) + 2)

        _ -> more_please_body(body, pending, parse_body_loop(_, patterns, 0))
      }
    }
    _ -> {
      // We found no complete prefix, so only a shorter suffix could start one.
      let tail_start =
        int.max(start, bit_array.byte_size(data) - patterns.prefix_size)
      case find_possible_boundary_start(data, patterns.cr, tail_start) {
        Split(body, pending) ->
          more_please_body(body, pending, parse_body_loop(_, patterns, 0))
        NoMatch -> more_please_body(data, <<>>, parse_body_loop(_, patterns, 0))
      }
    }
  }
}

/// Keep a possible boundary starting at a CRLF or a trailing CR.
fn find_possible_boundary_start(
  data: BitArray,
  cr: BinaryPattern,
  start: Int,
) -> BinarySplit {
  case split_before(data, cr, start) {
    Split(_, <<"\r\n", _:bits>>) as split -> split
    Split(before, <<"\r", _, _:bits>>) ->
      find_possible_boundary_start(data, cr, bit_array.byte_size(before) + 1)
    split -> split
  }
}

fn more_please_headers(
  pending: BitArray,
  parse: fn(BitArray) -> Result(MultipartHeaders, Nil),
) -> Result(MultipartHeaders, Nil) {
  Ok(MoreRequiredForHeaders(resume(pending, _, parse)))
}

fn more_please_body(
  chunk: BitArray,
  pending: BitArray,
  parse: fn(BitArray) -> Result(MultipartBody, Nil),
) -> Result(MultipartBody, Nil) {
  Ok(MoreRequiredForBody(chunk, resume(pending, _, parse)))
}

fn resume(
  pending: BitArray,
  more: BitArray,
  parse: fn(BitArray) -> Result(a, Nil),
) -> Result(a, Nil) {
  case more {
    <<_, _:bytes>> -> parse(append_bits(pending, more))
    _ -> Error(Nil)
  }
}

pub type ContentDisposition {
  ContentDisposition(String, parameters: List(#(String, String)))
}

pub fn parse_content_disposition(
  header: String,
) -> Result(ContentDisposition, Nil) {
  // Within multipart uploads, each Content-Disposition header must start with
  // "form-data" as its name, so we special-case this here.
  case header {
    "form-data;" <> rest ->
      parse_disposition_parameters(rest, "form-data", [], parameter_patterns())
    "attachment;" <> rest ->
      parse_disposition_parameters(rest, "attachment", [], parameter_patterns())
    "inline;" <> rest ->
      parse_disposition_parameters(rest, "inline", [], parameter_patterns())
    _ -> {
      let patterns = parameter_patterns()
      let #(name, _, rest) = splitter.split(patterns.value_end, header)
      parse_disposition_parameters(rest, string.lowercase(name), [], patterns)
    }
  }
}

type ParameterParseResult {
  Assigned(name: String, value: String, rest: String)
  Bare(name: String, rest: String)
  InvalidParameter
}

type ParameterPatterns {
  ParameterPatterns(value_end: splitter.Splitter, quotes: splitter.Splitter)
}

fn parameter_patterns() -> ParameterPatterns {
  ParameterPatterns(
    value_end: splitter.new([";", " ", "\t"]),
    quotes: splitter.new(["\"", "\\"]),
  )
}

fn parse_disposition_parameters(
  header: String,
  disposition: String,
  parameters: List(#(String, String)),
  patterns: ParameterPatterns,
) -> Result(ContentDisposition, Nil) {
  case header {
    "" -> Ok(ContentDisposition(disposition, list.reverse(parameters)))
    ";" <> rest | " " <> rest | "\t" <> rest ->
      parse_disposition_parameters(rest, disposition, parameters, patterns)
    _ ->
      case parse_parameter(header, patterns) {
        Bare(_, _) | InvalidParameter -> Error(Nil)
        Assigned(name, value, rest) -> {
          let parameters = [#(name, value), ..parameters]
          parse_disposition_parameters(rest, disposition, parameters, patterns)
        }
      }
  }
}

fn parse_parameter(
  header: String,
  patterns: ParameterPatterns,
) -> ParameterParseResult {
  case header {
    // Common parameters in browser uploads and Link headers.
    "name=" <> rest -> parse_parameter_value(rest, "name", patterns)
    "filename=" <> rest -> parse_parameter_value(rest, "filename", patterns)
    "rel=" <> rest -> parse_parameter_value(rest, "rel", patterns)
    _ -> {
      let #(name, rest) =
        splitter.split_before(splitter.new(["=", ";", " ", "\t"]), header)
      let name = string.lowercase(name)
      case name, skip_whitespace(rest) {
        "", _ -> InvalidParameter
        _, "=" <> rest -> parse_parameter_value(rest, name, patterns)
        _, rest -> Bare(name, rest)
      }
    }
  }
}

fn skip_whitespace(input: String) -> String {
  case input {
    " " <> rest | "\t" <> rest -> skip_whitespace(rest)
    _ -> input
  }
}

fn parse_parameter_value(
  header: String,
  name: String,
  patterns: ParameterPatterns,
) -> ParameterParseResult {
  case skip_whitespace(header) {
    "\"" <> rest ->
      parse_quoted_parameter_value(rest, name, "", patterns.quotes)
    rest ->
      case splitter.split_before(patterns.value_end, rest) {
        #("", _) -> InvalidParameter
        #(value, rest) -> Assigned(name, value, rest)
      }
  }
}

fn parse_quoted_parameter_value(
  header: String,
  name: String,
  value: String,
  quotes: splitter.Splitter,
) -> ParameterParseResult {
  case splitter.split(quotes, header) {
    #(before, "\"", rest) -> Assigned(name, value <> before, rest)
    #(before, "\\", "\"" as escaped <> rest)
    | #(before, "\\", "\\" as escaped <> rest) -> {
      let value = value <> before <> escaped
      parse_quoted_parameter_value(rest, name, value, quotes)
    }
    #(before, "\\", rest) ->
      parse_quoted_parameter_value(rest, name, value <> before, quotes)
    _ -> InvalidParameter
  }
}

/// A link parsed from a Link header value.
///
/// Link headers are used in REST APIs for pagination and discoverability,
/// as described by [RFC 8288](https://www.rfc-editor.org/rfc/rfc8288.html).
///
/// The `uri` field contains the parsed URI reference from within the angle brackets,
/// and the `parameters` field contains any link parameters such as `rel`,
/// `title`, etc. Parameter names are lowercased. Extended parameters
/// (e.g. `title*`) are not decoded and are returned as raw strings.
///
pub type HeaderLink {
  HeaderLink(uri: uri.Uri, parameters: List(#(String, String)))
}

/// Parse a Link header value into its component links and parameters.
///
/// Parses the syntax described by
/// [RFC 8288](https://www.rfc-editor.org/rfc/rfc8288.html).
/// Link headers are commonly used in REST APIs for pagination and resource
/// navigation. For example, an API might return:
///
/// ```
/// Link: <https://api.example.com/items?page=2>; rel="next",
///       <https://api.example.com/items?page=5>; rel="last"
/// ```
///
/// Parameters are returned in the order they appear. Duplicate parameters
/// (such as multiple `rel` or `title` values) are preserved as-is; it is
/// the caller's responsibility to select the appropriate value, for example
/// by using `list.find` to get the first occurrence.
///
pub fn parse_link_header(header: String) -> Result(List(HeaderLink), Nil) {
  let sep = splitter.new([",", "\"", "\\"])
  let patterns = parameter_patterns()
  header
  |> split_link_values(sep, _, [])
  |> list.try_map(parse_link_value(_, patterns))
}

// Link values are comma-separated, but commas can also appear inside quoted
// parameter values like `title="page, two"`. We split in two phases:
//
// 1. Use `split_once(_, ">")` to quickly jump past the URI (which is always
//    enclosed in angle brackets). The `>` character is not valid in URIs
//    per RFC 3986, so the first `>` always closes the URI.
//
// 2. Scan the remaining params character-by-character to find the comma
//    separator, skipping commas inside quoted strings.
//
fn split_link_values(
  sep: splitter.Splitter,
  remaining: String,
  acc: List(String),
) -> List(String) {
  case string.trim(remaining) {
    "" -> list.reverse(acc)
    "," <> rest -> split_link_values(sep, rest, acc)
    trimmed -> {
      case string.split_once(trimmed, ">") {
        // No closing `>`, so include the text as-is. parse_link_value
        // will reject it, propagating Error through try_map.
        Error(_) -> list.reverse([trimmed, ..acc])
        Ok(#(before_close, after_close)) ->
          find_link_separator(sep, after_close, before_close <> ">", acc, False)
      }
    }
  }
}

// Walk the params portion after `>` looking for an unquoted comma.
// Escaped characters inside quotes (e.g. `\"`) are consumed in pairs
// so they don't toggle the quote state.
fn find_link_separator(
  sep: splitter.Splitter,
  remaining: String,
  current: String,
  acc: List(String),
  in_quote: Bool,
) -> List(String) {
  case splitter.split(sep, remaining) {
    // No delimiter found — end of input.
    #(rest, "", "") -> {
      case string.trim(current <> rest) {
        "" -> list.reverse(acc)
        trimmed -> list.reverse([trimmed, ..acc])
      }
    }

    // Inside quotes, a backslash escapes the next character.
    #(before, "\\", rest) if in_quote -> {
      case string.pop_grapheme(rest) {
        Ok(#(escaped, rest)) ->
          find_link_separator(
            sep,
            rest,
            current <> before <> "\\" <> escaped,
            acc,
            in_quote,
          )
        Error(_) ->
          find_link_separator(
            sep,
            rest,
            current <> before <> "\\",
            acc,
            in_quote,
          )
      }
    }

    // Backslash outside quotes — not special, just include it.
    #(before, "\\", rest) ->
      find_link_separator(sep, rest, current <> before <> "\\", acc, in_quote)

    // Quote toggles in_quote state.
    #(before, "\"", rest) ->
      find_link_separator(sep, rest, current <> before <> "\"", acc, !in_quote)

    // Comma inside quotes — not a separator, keep going.
    #(before, ",", rest) if in_quote ->
      find_link_separator(sep, rest, current <> before <> ",", acc, in_quote)

    // Unquoted comma means this link value is complete.
    #(before, ",", rest) ->
      split_link_values(sep, rest, [string.trim(current <> before), ..acc])

    #(before, delim, rest) ->
      find_link_separator(sep, rest, current <> before <> delim, acc, in_quote)
  }
}

fn parse_link_value(
  link_value: String,
  patterns: ParameterPatterns,
) -> Result(HeaderLink, Nil) {
  case string.trim_start(link_value) {
    "<" <> after_open -> {
      use #(uri_string, params) <- result.try(string.split_once(after_open, ">"))
      use uri <- result.try(uri.parse(uri_string))
      use parameters <- result.try(parse_link_parameters(params, [], patterns))
      Ok(HeaderLink(uri:, parameters:))
    }
    _ -> Error(Nil)
  }
}

fn parse_link_parameters(
  header: String,
  parameters: List(#(String, String)),
  patterns: ParameterPatterns,
) -> Result(List(#(String, String)), Nil) {
  case skip_whitespace(header) {
    "" -> Ok(list.reverse(parameters))
    ";" <> rest ->
      case parse_parameter(skip_whitespace(rest), patterns) {
        InvalidParameter -> Error(Nil)
        Bare(name, rest) ->
          parse_link_parameters(rest, [#(name, ""), ..parameters], patterns)
        Assigned(name, value, rest) ->
          parse_link_parameters(rest, [#(name, value), ..parameters], patterns)
      }
    _ -> Error(Nil)
  }
}

@deprecated("Use #(String, String) instead")
pub type Header =
  #(String, String)

// BINARY PATTERN --------------------------------------------------------------

/// A BinaryPattern can be used to find a sequence of bytes more efficiently
/// than pattern-matching individually.
type BinaryPattern

/// Compile a non-empty, byte-aligned sequence of whole bytes.
@external(erlang, "binary", "compile_pattern")
@external(javascript, "../gleam_http_ffi.mjs", "compile")
fn compile(pattern: BitArray) -> BinaryPattern

@internal
pub type BinarySplit {
  Split(prefix: BitArray, suffix: BitArray)
  NoMatch
}

@external(erlang, "gleam_http_ffi", "split_binary_once")
@external(javascript, "../gleam_http_ffi.mjs", "splitBinaryOnce")
fn split_binary_once(data: BitArray, pattern: BinaryPattern) -> BinarySplit

// Search from the byte offset and keep the delimiter in the second half.
@external(erlang, "gleam_http_ffi", "split_before")
@external(javascript, "../gleam_http_ffi.mjs", "splitBefore")
fn split_before(
  data: BitArray,
  pattern: BinaryPattern,
  start: Int,
) -> BinarySplit

/// Appends 2 BitArrays. Faster than bit_array.append or using a bit pattern.
fn append_bits(prefix: BitArray, suffix: BitArray) -> BitArray {
  case prefix, suffix {
    <<>>, _ -> suffix
    _, <<>> -> prefix
    _, _ -> <<prefix:bits, suffix:bits>>
  }
}
