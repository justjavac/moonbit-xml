///|
/// The kind of a tree node.
#derive(Eq, Debug)
pub(all) enum Kind {
  Document
  Element
  Text
  CData
  Comment
  PI
  DocType
}

///|
/// The compact parse tree: parallel arrays indexed by node id.
///
/// Node ids are assigned in document order, so a subtree always occupies the
/// contiguous range `(id, stop[id])`. Every column is a plain `Int32` array, so
/// a node costs nine array slots and no per-node object.
pub struct Tree {
  source : String
  mut size : Int32
  kind : Array[Kind]
  name : Array[Int32]
  names : NameTable
  parent : Array[Int32]
  stop : Array[Int32]
  start : Array[Int32]
  end : Array[Int32]
  from : Array[Int32]
  to : Array[Int32]
  head : Array[Int32]
  mut error : Int32?
  mut entities : Map[String, String]?
  mut values : Array[String?]?
  mut pairs : Array[Array[String]?]?
  mut bindings : Array[Scope?]?
}

///|
/// Incremental tree construction state.
priv struct Builder {
  tree : Tree
  stack : Array[Int32]
  mut text : Int32
  mut self_closing : Bool
}

///|
/// Create a builder for one source document.
fn Builder::new(source : String) -> Builder {
  // Node count tracks markup, not source length: a document that is mostly one
  // huge text node needs a handful of slots, so the guess is capped and the
  // columns grow on demand instead.
  let estimate = source.length() / 16
  let capacity = if estimate > 16384 {
    16384
  } else if estimate < 64 {
    64
  } else {
    estimate
  }
  let tree : Tree = {
    source,
    size: 1,
    kind: Array::make(capacity, Kind::Document),
    name: Array::make(capacity, 0),
    names: NameTable::new(),
    parent: Array::make(capacity, 0),
    stop: Array::make(capacity, 0),
    start: Array::make(capacity, 0),
    end: Array::make(capacity, 0),
    from: Array::make(capacity, 0),
    to: Array::make(capacity, 0),
    head: Array::make(capacity, 0),
    error: None,
    entities: None,
    values: None,
    pairs: None,
    bindings: None,
  }
  tree.parent[0] = -1
  tree.end[0] = source.length()
  tree.to[0] = source.length()
  { tree, stack: [0], text: 0, self_closing: false, }
}

///|
/// Append a node and return its id.
///
/// The nine columns share one capacity, so the room for the new id is checked
/// once per node rather than once per column.
fn Builder::add(
  self : Builder,
  kind : Kind,
  name : Int32,
  outer : Int32,
  close : Int32,
  inner : Int32,
  until : Int32,
  attrs : Int32,
) -> Int32 {
  let id = self.tree.size
  let tree = self.tree
  if id < tree.kind.length() {
    tree.kind[id] = kind
    tree.name[id] = name
    tree.parent[id] = self.stack.unsafe_get(self.stack.length() - 1)
    tree.stop[id] = id + 1
    tree.start[id] = outer
    tree.end[id] = close
    tree.from[id] = inner
    tree.to[id] = until
    tree.head[id] = attrs
  } else {
    tree.kind.push(kind)
    tree.name.push(name)
    tree.parent.push(self.stack.unsafe_get(self.stack.length() - 1))
    tree.stop.push(id + 1)
    tree.start.push(outer)
    tree.end.push(close)
    tree.from.push(inner)
    tree.to.push(until)
    tree.head.push(attrs)
  }
  tree.size = id + 1
  id
}

///|
/// Attach pending text up to `until`.
fn Builder::flush(self : Builder, until : Int32) -> Unit {
  if until > self.text {
    let _ = self.add(
      Kind::Text,
      0,
      self.text,
      until,
      self.text,
      until,
      self.text,
    )
  }
}

///|
/// Close the innermost open element.
fn Builder::pop(self : Builder, at : Int32, inner : Int32) -> Unit {
  let id = self.stack.unsafe_pop()
  self.tree.end[id] = at
  self.tree.to[id] = inner
  self.tree.stop[id] = self.tree.size
}

///|
/// Record the first structural error and keep going.
fn Builder::fail(self : Builder, at : Int32) -> Unit {
  if self.tree.error is None {
    self.tree.error = Some(at)
  }
}

///|
/// The offset of the code unit closing a quoted attribute value, or -1.
///
/// Attribute values are usually short, so the first code units are scanned
/// directly and only a longer value falls back to the vectorized search.
const QUOTED_HEAD = 32

///|
fn quoted_end(source : String, quote : Int32, from : Int32) -> Int32 {
  let length = source.length()
  let head = if from + QUOTED_HEAD < length {
    from + QUOTED_HEAD
  } else {
    length
  }
  let mut i = from
  while i < head {
    if unsafe_code_at(source, i) == quote {
      return i
    }
    i += 1
  }
  if head == length {
    return -1
  }
  let token = if quote == 34 { "\"" } else { "'" }
  find_from(source, token, head)
}

///|
/// The offset just past an open tag, or -1.
///
/// Attribute values are skipped rather than parsed: the tag only has to be
/// delimited here, and the pairs are read on demand later. Whether the tag
/// self-closes is recorded on the builder rather than returned, because a tuple
/// would allocate on every tag.
fn Builder::tag_end(self : Builder, from : Int32) -> Int32 {
  let source = self.tree.source
  let length = source.length()
  let mut i = from
  while i < length {
    let mut code = unsafe_code_at(source, i)
    if code == 32 || code == 62 {
      if code == 62 {
        return i + 1
      }
      i += 1
      continue
    }
    if code == 47 {
      i += 1
      while i < length && is_space(unsafe_code_at(source, i)) {
        i += 1
      }
      if code_at(source, i) == 62 {
        self.self_closing = true
        return i + 1
      }
      continue
    }
    if is_space(code) {
      i += 1
      continue
    }
    i += 1
    while i < length {
      code = unsafe_code_at(source, i)
      if code > 62 {
        i += 1
        continue
      }
      if code == 61 || code == 47 || code == 62 || is_space(code) {
        break
      }
      i += 1
    }
    if code != 61 {
      continue
    }
    i += 1
    while i < length && is_space(unsafe_code_at(source, i)) {
      i += 1
    }
    let quote = code_at(source, i)
    if quote == 34 || quote == 39 {
      let close = quoted_end(source, quote, i + 1)
      if close == -1 {
        return -1
      }
      i = close + 1
      continue
    }
    while i < length && !is_space(unsafe_code_at(source, i)) {
      let next = unsafe_code_at(source, i)
      if next == 62 {
        break
      }
      i += 1
    }
  }
  -1
}

///|
/// The offset of the next single-code-unit token at or after `from`, or -1.
///
/// Markup usually sits right behind markup, so the first code units are scanned
/// directly and only a long run of text falls back to the vectorized search.
/// That is what keeps a multi-megabyte text node cheap while a tag-dense
/// document never pays for a searcher it does not need.
const LOOKAHEAD = 32

///|
fn find_near(source : String, token : String, from : Int32) -> Int32 {
  let length = source.length()
  let head = if from + LOOKAHEAD < length { from + LOOKAHEAD } else { length }
  let code = token.unsafe_get(0).to_int()
  let mut i = from
  while i < head {
    if unsafe_code_at(source, i) == code {
      return i
    }
    i += 1
  }
  if head == length {
    return -1
  }
  find_from(source, token, head)
}

///|
/// The offset just past a `<!DOCTYPE ...>` declaration, or -1.
///
/// The internal subset can contain `>` inside declarations and quoted strings,
/// so the scan tracks bracket depth and skips quotes and comments.
fn doctype_end(source : String, from : Int32) -> Int32 {
  let length = source.length()
  let mut i = from
  let mut depth = 0
  while i < length {
    let code = unsafe_code_at(source, i)
    if code == 91 {
      depth += 1
      i += 1
      continue
    }
    if code == 93 {
      if depth > 0 {
        depth -= 1
      }
      i += 1
      continue
    }
    if code == 34 || code == 39 {
      let close = quoted_end(source, code, i + 1)
      if close == -1 {
        return -1
      }
      i = close + 1
      continue
    }
    if code == 45 && starts_at(source, "--", i) {
      let close = find_from(source, "-->", i + 2)
      if close == -1 {
        return -1
      }
      i = close + 3
      continue
    }
    if code == 62 && depth == 0 {
      return i + 1
    }
    i += 1
  }
  -1
}

///|
/// Collect general entity declarations from a DOCTYPE internal subset.
///
/// Parameter entities (`<!ENTITY % ...>`) are skipped: they cannot appear in
/// document content, and expanding them would require a second declaration
/// pass.
fn collect_entities(
  source : String,
  from : Int32,
  to : Int32,
  out : Map[String, String],
) -> Unit {
  let mut i = from
  while i < to {
    let at = find_in(source, "<!ENTITY", i, to)
    if at == -1 {
      return
    }
    let mut j = at + 8
    while j < to && is_space(code_at(source, j)) {
      j += 1
    }
    if code_at(source, j) == 37 {
      i = j + 1
      continue
    }
    let name_start = j
    while j < to && is_name_char(code_at(source, j)) {
      j += 1
    }
    let name_end = j
    while j < to && is_space(code_at(source, j)) {
      j += 1
    }
    let quote = code_at(source, j)
    if quote != 34 && quote != 39 {
      i = j + 1
      continue
    }
    let close = quoted_end(source, quote, j + 1)
    if close == -1 || close > to {
      return
    }
    if name_end > name_start {
      out[slice(source, name_start, name_end)] = slice(source, j + 1, close)
    }
    i = close + 1
  }
}

///|
/// Parse `source` into a tree.
pub fn build(source : String) -> Tree {
  let builder = Builder::new(source)
  let length = source.length()
  let mut i = 0
  while i < length {
    let lt = find_near(source, "<", i)
    if lt == -1 {
      break
    }
    let code = code_at(source, lt + 1)
    if code == 33 {
      builder.flush(lt)
      if starts_at(source, "--", lt + 2) {
        let close = find_from(source, "-->", lt + 4)
        let (stop, to) = if close == -1 {
          builder.fail(lt)
          (length, length)
        } else {
          (close + 3, close)
        }
        let _ = builder.add(Kind::Comment, 0, lt, stop, lt + 4, to, lt)
        i = stop
        builder.text = stop
        continue
      }
      if starts_at(source, "[CDATA[", lt + 2) {
        let close = find_from(source, "]]>", lt + 9)
        let (stop, to) = if close == -1 {
          builder.fail(lt)
          (length, length)
        } else {
          (close + 3, close)
        }
        let _ = builder.add(Kind::CData, 0, lt, stop, lt + 9, to, lt)
        i = stop
        builder.text = stop
        continue
      }
      let is_doctype = lt + 9 <= length &&
        source
        .unsafe_view(start=lt + 2, end=lt + 9)
        .equal_ignore_ascii_case("doctype")
      if is_doctype {
        let stop = doctype_end(source, lt + 9)
        if stop == -1 {
          builder.fail(lt)
          let _ = builder.add(Kind::DocType, 0, lt, length, lt + 9, length, lt)
          i = length
          builder.text = length
          continue
        }
        let subset = find_in(source, "[", lt + 9, stop)
        if subset != -1 {
          let close = find_in(source, "]", subset + 1, stop)
          if close != -1 {
            let entities : Map[String, String] = Map([])
            collect_entities(source, subset + 1, close, entities)
            builder.tree.entities = Some(entities)
          }
        }
        let _ = builder.add(Kind::DocType, 0, lt, stop, lt + 9, stop - 1, lt)
        i = stop
        builder.text = stop
        continue
      }
      let close = find_near(source, ">", lt + 2)
      let (stop, to) = if close == -1 {
        builder.fail(lt)
        (length, length)
      } else {
        (close + 1, close)
      }
      let _ = builder.add(Kind::DocType, 0, lt, stop, lt + 2, to, lt)
      i = stop
      builder.text = stop
      continue
    }
    if code == 63 {
      builder.flush(lt)
      let close = find_from(source, "?>", lt + 2)
      let (stop, to) = if close == -1 {
        builder.fail(lt)
        (length, length)
      } else {
        (close + 2, close)
      }
      let mut j = lt + 2
      while j < to && !is_space(unsafe_code_at(source, j)) {
        j += 1
      }
      let _ = builder.add(Kind::PI, 0, lt, stop, lt + 2, to, j)
      i = stop
      builder.text = stop
      continue
    }
    if code == 47 {
      let close = find_near(source, ">", lt + 2)
      if close == -1 {
        builder.flush(lt)
        builder.fail(lt)
        i = length
        builder.text = length
        continue
      }
      let mut j = lt + 2
      while j < close && !is_space(unsafe_code_at(source, j)) {
        j += 1
      }
      builder.flush(lt)
      i = close + 1
      builder.text = close + 1
      // Close tags normally name the innermost open element, so compare the
      // source slice against the open names before doing anything else.
      let mut pos = builder.stack.length() - 1
      while pos > 0 &&
            !same_bytes(
              source,
              lt + 2,
              j,
              builder.tree.names.get(builder.tree.name[builder.stack[pos]]),
            ) {
        pos -= 1
      }
      if pos > 0 {
        if builder.stack.length() - 1 > pos {
          // Closing an element that is not the innermost open one: XML forbids
          // this, so record it and close the ones in between.
          builder.fail(lt)
        }
        while builder.stack.length() - 1 > pos {
          builder.pop(lt, lt)
        }
        builder.pop(close + 1, lt)
      } else {
        builder.fail(lt)
      }
      continue
    }
    if !is_name_start(code) {
      i = lt + 1
      continue
    }
    let mut j = lt + 1
    while j < length && is_name_char(unsafe_code_at(source, j)) {
      j += 1
    }
    builder.self_closing = false
    let close = builder.tag_end(j)
    if close == -1 {
      builder.flush(lt)
      builder.fail(lt)
      i = length
      builder.text = length
      break
    }
    builder.flush(lt)
    i = close
    builder.text = close
    let id = builder.tree.names.intern(source, lt + 1, j)
    let node = builder.add(Kind::Element, id, lt, close, close, close, j)
    if !builder.self_closing {
      builder.stack.push(node)
    }
  }
  builder.flush(length)
  while builder.stack.length() > 1 {
    builder.fail(builder.tree.start[builder.stack[builder.stack.length() - 1]])
    builder.pop(length, length)
  }
  builder.tree.stop[0] = builder.tree.size
  builder.tree
}
