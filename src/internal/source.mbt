///|
/// The code unit at `index`, or -1 when out of bounds.
pub fn code_at(source : String, index : Int32) -> Int32 {
  if index >= 0 && index < source.length() {
    source.unsafe_get(index).to_int()
  } else {
    -1
  }
}

///|
/// The code unit at `index` without a bounds check.
pub fn unsafe_code_at(source : String, index : Int32) -> Int32 {
  source.unsafe_get(index).to_int()
}

///|
/// The substring of `source` between two UTF-16 offsets.
pub fn slice(source : String, start : Int32, end : Int32) -> String {
  source.unsafe_substring(start~, end~)
}

///|
/// Whether `value` occurs in `source` at exactly `start`.
pub fn starts_at(source : String, value : String, start : Int32) -> Bool {
  let length = value.length()
  start >= 0 &&
  start + length <= source.length() &&
  source.unsafe_range_equal(start~, value, other_start=0, len=length)
}

///|
/// Search `value` from `start` to the end, returning -1 when absent.
fn find_impl(source : String, value : String, start : Int32) -> Int32 {
  if start > source.length() {
    return -1
  }
  match source.unsafe_view(start~, end=source.length()).find(value) {
    Some(index) => start + index
    None => -1
  }
}

///|
/// The offset of the first occurrence of `value` at or after `start`, or -1.
pub fn find_from(source : String, value : String, start : Int32) -> Int32 {
  find_impl(source, value, start)
}

///|
/// Like `find_from`, but the match must end at or before `end`.
fn find_in(
  source : String,
  value : String,
  start : Int32,
  end : Int32,
) -> Int32 {
  if start < 0 || end > source.length() || start >= end {
    return -1
  }
  match source.unsafe_view(start~, end~).find(value) {
    Some(index) => start + index
    None => -1
  }
}

///|
/// Whether the code unit is an ASCII letter.
pub fn is_alpha(code : Int32) -> Bool {
  (code >= 97 && code <= 122) || (code >= 65 && code <= 90)
}

///|
/// Whether the code unit is an ASCII digit.
pub fn is_digit(code : Int32) -> Bool {
  code >= 48 && code <= 57
}

///|
/// Whether the code unit is one of XML's four whitespace characters.
pub fn is_space(code : Int32) -> Bool {
  code == 32 || code == 9 || code == 10 || code == 13
}

///|
/// Whether the code unit can start an XML name.
///
/// XML allows letters, `_`, `:`, and any code unit above ASCII; the non-ASCII
/// range is accepted wholesale rather than checked against the full
/// `NameStartChar` production.
pub fn is_name_start(code : Int32) -> Bool {
  is_alpha(code) || code == 95 || code == 58 || code >= 128
}

///|
/// Whether the code unit can continue an XML name.
pub fn is_name_char(code : Int32) -> Bool {
  is_name_start(code) || is_digit(code) || code == 45 || code == 46
}

///|
/// Compare a source slice with a string, byte for byte.
///
/// XML names are case-sensitive, so this is an exact comparison; it exists to
/// avoid allocating the slice just to compare it.
pub fn same_bytes(
  source : String,
  from : Int32,
  to : Int32,
  name : String,
) -> Bool {
  if to - from != name.length() {
    return false
  }
  let mut i = 0
  while i < name.length() {
    if unsafe_code_at(source, from + i) != name.unsafe_get(i).to_int() {
      return false
    }
    i += 1
  }
  true
}
