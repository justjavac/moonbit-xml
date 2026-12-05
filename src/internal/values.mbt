///|
/// The index of a key in a flat key/value array, or -1.
///
/// XML names are case-sensitive, so this is an exact comparison.
pub fn find_pair(
  list : Array[String],
  key : String,
  stride~ : Int32 = 2,
) -> Int32 {
  let mut i = 0
  while i < list.length() {
    if list[i] == key {
      return i
    }
    i += stride
  }
  -1
}

///|
/// The maximum nesting depth followed when expanding DTD entities.
const MAX_ENTITY_DEPTH = 8

///|
/// The maximum number of code units written by one entity expansion.
const MAX_ENTITY_OUTPUT = 1_000_000

///|
/// Write one Unicode code point as UTF-16.
fn write_code_point(out : StringBuilder, code : Int32) -> Unit {
  if code < 0 || code > 0x10FFFF {
    return
  }
  if code <= 0xFFFF {
    out.write_char(code.unsafe_to_char())
  } else {
    let value = code - 0x10000
    out.write_char((0xD800 + (value >> 10)).unsafe_to_char())
    out.write_char((0xDC00 + (value & 0x3FF)).unsafe_to_char())
  }
}

///|
/// Write `&name;` unchanged, for a reference that is not resolved.
fn write_reference_literal(
  out : StringBuilder,
  source : String,
  from : Int32,
  to : Int32,
) -> Unit {
  out.write_char('&')
  out.write_substring(source, from, to - from)
  out.write_char(';')
}

///|
/// Decode a character or numeric reference starting at `at`, which holds `&`.
///
/// Returns the offset just past the reference, or -1 when it is malformed, and
/// charges the budget through `budget`. The remaining budget travels by
/// reference rather than in the return value: a tuple would allocate on every
/// reference, which is the one thing this loop cannot afford.
///
/// The name is compared in place, so a predefined reference allocates nothing;
/// only an entity the document itself declared needs the name as a string, and
/// only to look it up.
fn decode_reference(
  tree : Tree,
  out : StringBuilder,
  source : String,
  at : Int32,
  to : Int32,
  depth : Int32,
  budget : Ref[Int32],
) -> Int32 {
  let limit = if at + 34 < to { at + 34 } else { to }
  let from = at + 1
  let mut i = from
  while i < limit && unsafe_code_at(source, i) != 59 {
    i += 1
  }
  if i >= limit || unsafe_code_at(source, i) != 59 || i == from {
    return -1
  }
  let end = i + 1
  if unsafe_code_at(source, from) == 35 {
    let hex = i - from > 1 &&
      (
        unsafe_code_at(source, from + 1) == 120 ||
        unsafe_code_at(source, from + 1) == 88
      )
    let start = if hex { from + 2 } else { from + 1 }
    if start >= i {
      return -1
    }
    let mut code = 0
    let mut j = start
    while j < i {
      let digit = unsafe_code_at(source, j)
      let value = if digit >= 48 && digit <= 57 {
        digit - 48
      } else if hex && digit >= 97 && digit <= 102 {
        digit - 87
      } else if hex && digit >= 65 && digit <= 70 {
        digit - 55
      } else {
        return -1
      }
      code = code * (if hex { 16 } else { 10 }) + value
      if code > 0x10FFFF {
        return -1
      }
      j += 1
    }
    write_code_point(out, code)
    budget.val -= 1
    return end
  }
  if same_bytes(source, from, i, "lt") {
    out.write_char('<')
    budget.val -= 1
    return end
  }
  if same_bytes(source, from, i, "gt") {
    out.write_char('>')
    budget.val -= 1
    return end
  }
  if same_bytes(source, from, i, "amp") {
    out.write_char('&')
    budget.val -= 1
    return end
  }
  if same_bytes(source, from, i, "quot") {
    out.write_char('"')
    budget.val -= 1
    return end
  }
  if same_bytes(source, from, i, "apos") {
    out.write_char('\'')
    budget.val -= 1
    return end
  }
  if tree.entities is Some(entities) && depth < MAX_ENTITY_DEPTH {
    match entities.get(slice(source, from, i)) {
      Some(replacement) => {
        decode_range(
          tree,
          out,
          replacement,
          0,
          replacement.length(),
          depth + 1,
          budget,
        )
        end
      }
      None => {
        write_reference_literal(out, source, from, i)
        budget.val -= 1
        end
      }
    }
  } else {
    write_reference_literal(out, source, from, i)
    budget.val -= 1
    end
  }
}

///|
/// Decode every entity reference in the source range `[from, to)`.
///
/// The range is used instead of a string so that a text node never has to be
/// copied out of the source before it is decoded. The budget is a safety valve
/// for entity bombs: once it runs out, the rest of the range is dropped rather
/// than expanded.
fn decode_range(
  tree : Tree,
  out : StringBuilder,
  source : String,
  from : Int32,
  to : Int32,
  depth : Int32,
  budget : Ref[Int32],
) -> Unit {
  let mut at = from
  let mut clean = from
  while true {
    if budget.val <= 0 {
      return
    }
    let hit = find_in(source, "&", at, to)
    if hit == -1 {
      break
    }
    if hit > clean {
      out.write_substring(source, clean, hit - clean)
    }
    let next = decode_reference(tree, out, source, hit, to, depth, budget)
    if next == -1 {
      out.write_char('&')
      at = hit + 1
      budget.val -= 1
    } else {
      at = next
    }
    clean = at
  }
  if to > clean {
    out.write_substring(source, clean, to - clean)
  }
}

///|
/// Decode every entity reference in `raw`.
pub fn decode(tree : Tree, raw : String) -> String {
  if !raw.contains("&") {
    return raw
  }
  let out = StringBuilder()
  let budget : Ref[Int32] = { val: MAX_ENTITY_OUTPUT, }
  decode_range(tree, out, raw, 0, raw.length(), 0, budget)
  out.to_string()
}

///|
/// Decode an attribute value: entity references plus XML's whitespace
/// normalization, which folds tab, newline, and carriage return into a space.
fn decode_attribute(tree : Tree, raw : String) -> String {
  let mut dirty = false
  let mut i = 0
  while i < raw.length() {
    let code = unsafe_code_at(raw, i)
    if code == 38 || code == 9 || code == 10 || code == 13 {
      dirty = true
      break
    }
    i += 1
  }
  if !dirty {
    return raw
  }
  let expanded = if raw.contains("&") {
    let out = StringBuilder()
    let budget : Ref[Int32] = { val: MAX_ENTITY_OUTPUT, }
    decode_range(tree, out, raw, 0, raw.length(), 0, budget)
    out.to_string()
  } else {
    raw
  }
  let out = StringBuilder()
  let mut j = 0
  let mut clean = 0
  while j < expanded.length() {
    let code = unsafe_code_at(expanded, j)
    if code == 9 || code == 10 || code == 13 {
      if j > clean {
        out.write_substring(expanded, clean, j - clean)
      }
      out.write_char(' ')
      j += 1
      clean = j
      continue
    }
    j += 1
  }
  if expanded.length() > clean {
    out.write_substring(expanded, clean, expanded.length() - clean)
  }
  out.to_string()
}

///|
/// The element's attributes as a flat `[name, value, ...]` array.
///
/// Values are entity-decoded and whitespace-normalized; names keep their
/// authored case and prefix.
pub fn pairs(tree : Tree, id : Int32) -> Array[String] {
  if tree.pairs is Some(cache) && cache[id] is Some(cached) {
    return cached
  }
  let output : Array[String] = []
  let source = tree.source
  // `from` is where the element's content starts, which for an element is the
  // offset of the `>` that ends its start tag. `end` would be the end of the
  // whole element, so scanning to it would read the attributes of every
  // descendant as well.
  let end = tree.from[id] - 1
  let mut i = tree.head[id]
  while i < end {
    let code = unsafe_code_at(source, i)
    if is_space(code) || code == 47 {
      i += 1
      continue
    }
    let from = i
    i += 1
    while i < end && is_name_char(unsafe_code_at(source, i)) {
      i += 1
    }
    let name = slice(source, from, i)
    while i < end && is_space(unsafe_code_at(source, i)) {
      i += 1
    }
    let mut value = ""
    if code_at(source, i) == 61 {
      i += 1
      while i < end && is_space(unsafe_code_at(source, i)) {
        i += 1
      }
      let quote = code_at(source, i)
      if quote == 34 || quote == 39 {
        let close = quoted_end(source, quote, i + 1)
        if close == -1 || close > end {
          value = slice(source, i + 1, end)
          i = end
        } else {
          value = slice(source, i + 1, close)
          i = close + 1
        }
      } else {
        let start = i
        while i < end &&
              !is_space(unsafe_code_at(source, i)) &&
              unsafe_code_at(source, i) != 47 {
          i += 1
        }
        value = slice(source, start, i)
      }
    }
    if find_pair(output, name) == -1 {
      output.push(name)
      output.push(decode_attribute(tree, value))
    }
  }
  if tree.pairs is None {
    tree.pairs = Some(Array::make(tree.size, None))
  }
  tree.pairs.unwrap()[id] = Some(output)
  output
}

///|
/// The decoded value of one attribute, or `None` when absent.
pub fn attribute(tree : Tree, id : Int32, name : String) -> String? {
  let list = pairs(tree, id)
  let at = find_pair(list, name)
  if at == -1 {
    None
  } else {
    Some(list[at + 1])
  }
}

///|
/// The decoded content of a leaf node, built on first use.
pub fn value(tree : Tree, id : Int32) -> String {
  if tree.values is Some(cache) && cache[id] is Some(cached) {
    return cached
  }
  let source = tree.source
  let from = tree.from[id]
  let to = tree.to[id]
  let output = if tree.kind[id] == Kind::Text {
    if find_in(source, "&", from, to) == -1 {
      slice(source, from, to)
    } else {
      let out = StringBuilder()
      let budget : Ref[Int32] = { val: MAX_ENTITY_OUTPUT, }
      decode_range(tree, out, source, from, to, 0, budget)
      out.to_string()
    }
  } else {
    slice(source, from, to)
  }
  if tree.values is None {
    tree.values = Some(Array::make(tree.size, None))
  }
  tree.values.unwrap()[id] = Some(output)
  output
}

///|
/// The decoded text of all descendant text and CDATA nodes of `id`.
pub fn text(tree : Tree, id : Int32) -> String {
  if tree.kind[id] == Kind::Text || tree.kind[id] == Kind::CData {
    return value(tree, id)
  }
  let output = StringBuilder()
  let source = tree.source
  // One budget for the whole concatenation, reset per node so that a document
  // with many small entity-bearing nodes is limited the same way a single big
  // one is.
  let budget : Ref[Int32] = { val: MAX_ENTITY_OUTPUT, }
  for current in (id + 1)..<tree.stop[id] {
    let kind = tree.kind[current]
    if kind == Kind::Text {
      budget.val = MAX_ENTITY_OUTPUT
      let from = tree.from[current]
      let to = tree.to[current]
      decode_range(tree, output, source, from, to, 0, budget)
    } else if kind == Kind::CData {
      output.write_substring(
        source,
        tree.from[current],
        tree.to[current] - tree.from[current],
      )
    }
  }
  output.to_string()
}

///|
/// The target of a processing instruction.
pub fn target(tree : Tree, id : Int32) -> String {
  slice(tree.source, tree.from[id], tree.head[id])
}

///|
/// The data of a processing instruction, without the leading whitespace.
pub fn data(tree : Tree, id : Int32) -> String {
  let from = tree.head[id]
  let to = tree.to[id]
  let mut start = from
  while start < to && is_space(unsafe_code_at(tree.source, start)) {
    start += 1
  }
  slice(tree.source, start, to)
}

///|
/// Whether `name` is `xmlns` or starts with `xmlns:`, tested without slicing.
fn is_declaration(name : String) -> Bool {
  name.length() >= 5 &&
  name.unsafe_get(0).to_int() == 120 &&
  name.unsafe_get(1).to_int() == 109 &&
  name.unsafe_get(2).to_int() == 108 &&
  name.unsafe_get(3).to_int() == 110 &&
  name.unsafe_get(4).to_int() == 115 &&
  (name.length() == 5 || name.unsafe_get(5).to_int() == 58)
}

///|
/// The namespace declarations in effect for one element.
///
/// A scope is shared by every element that inherits it, so a wide root costs
/// one list no matter how many descendants it has. `index` is filled the first
/// time a wide scope is queried and then reused by everyone sharing it.
pub struct Scope {
  list : Array[(String, String)]
  mut index : Map[String, String]?
}

///|
/// Above this many bindings a reverse scan costs more than a hash lookup.
const SCOPE_INDEX_MIN : Int32 = 16

///|
/// The declarations `id` adds to `inherited`.
///
/// A scope that declares nothing returns `inherited` unchanged, so the common
/// case shares the parent's scope instead of copying it. This is what keeps a
/// deep document with a wide root cheap: only the elements that introduce a
/// prefix pay for a list.
fn extend_bindings(tree : Tree, id : Int32, inherited : Scope) -> Scope {
  if tree.kind[id] != Kind::Element {
    return inherited
  }
  let list = pairs(tree, id)
  let mut declares = false
  let mut i = 0
  while i < list.length() {
    if is_declaration(list[i]) {
      declares = true
      break
    }
    i += 2
  }
  if !declares {
    return inherited
  }
  let output : Array[(String, String)] = []
  output.reserve_capacity(inherited.list.length() + list.length() / 2)
  output.append(inherited.list)
  let mut i = 0
  while i < list.length() {
    let name = list[i]
    if is_declaration(name) {
      let prefix = if name.length() == 5 {
        ""
      } else {
        slice(name, 6, name.length())
      }
      output.push((prefix, list[i + 1]))
    }
    i += 2
  }
  { list: output, index: None, }
}

///|
/// The namespace declarations in scope at `id`, outermost first.
///
/// Each entry is a prefix and its URI; the empty prefix is the default
/// namespace. Scopes are built from the nearest ancestor that already has one
/// and cached per element, so a document that never asks about namespaces pays
/// nothing and a repeated query is a lookup.
fn scope_at(tree : Tree, id : Int32) -> Scope {
  if tree.bindings is Some(cache) && cache[id] is Some(cached) {
    return cached
  }
  let chain : Array[Int32] = []
  let mut inherited : Scope = { list: [], index: None, }
  let mut current = id
  while current >= 0 {
    if tree.bindings is Some(cache) && cache[current] is Some(cached) {
      inherited = cached
      break
    }
    chain.push(current)
    current = tree.parent[current]
  }
  if tree.bindings is None {
    tree.bindings = Some(Array::make(tree.size, None))
  }
  let cache = tree.bindings.unwrap()
  let mut at = chain.length() - 1
  while at >= 0 {
    inherited = extend_bindings(tree, chain[at], inherited)
    cache[chain[at]] = Some(inherited)
    at -= 1
  }
  inherited
}

///|
/// The URI bound to `prefix` at `id`, or `None` when unbound.
pub fn namespace_uri(tree : Tree, id : Int32, prefix : String) -> String? {
  if prefix == "xml" {
    return Some("http://www.w3.org/XML/1998/namespace")
  }
  let scope = scope_at(tree, id)
  let list = scope.list
  if list.length() > SCOPE_INDEX_MIN {
    if scope.index is None {
      let index : Map[String, String] = Map([])
      let mut i = 0
      while i < list.length() {
        let (bound, uri) = list[i]
        index[bound] = uri
        i += 1
      }
      scope.index = Some(index)
    }
    return match scope.index.unwrap().get(prefix) {
      Some(uri) => if uri == "" { None } else { Some(uri) }
      None => None
    }
  }
  let mut i = list.length() - 1
  while i >= 0 {
    let (bound, uri) = list[i]
    if bound == prefix {
      if uri == "" {
        return None
      }
      return Some(uri)
    }
    i -= 1
  }
  None
}
