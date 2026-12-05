///|
/// Parse and keep a result derived from the tree.
fn keep_parsed(input : String) -> Int32 {
  @xml.parse(input).root().unwrap().name().length()
}

///|
/// Parse the whole document into events and keep their count.
fn keep_events(input : String) -> Int32 {
  (try! @milk.Reader::from_string(input).read_events_until_eof()).length()
}

///|
/// Concatenate every text node the tree holds.
fn keep_tree_text(input : String) -> Int32 {
  @xml.parse(input).root().unwrap().text().length()
}

///|
/// Concatenate every text event the reader produced.
fn keep_event_text(input : String) -> Int32 {
  let events = try! @milk.Reader::from_string(input).read_events_until_eof()
  let mut total = 0
  for event in events {
    match event.kind {
      @milk.EventKind::Text(content) => total += content.length()
      _ => ()
    }
  }
  total
}

///|
test "parse catalog / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(catalog_xml)) })
}

///|
test "parse catalog / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(catalog_xml)) })
}

///|
test "parse attributes / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(attributes_xml)) })
}

///|
test "parse attributes / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(attributes_xml)) })
}

///|
test "parse deep nesting / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(deep_xml)) })
}

///|
test "parse deep nesting / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(deep_xml)) })
}

///|
test "parse 2 MiB text / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(text_xml)) })
}

///|
test "parse 2 MiB text / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(text_xml)) })
}

///|
test "parse entities / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(entities_xml)) })
}

///|
test "parse entities / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(entities_xml)) })
}

///|
test "parse namespaces / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(namespaces_xml)) })
}

///|
test "parse namespaces / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(namespaces_xml)) })
}

///|
test "read all text / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_tree_text(catalog_xml)) })
}

///|
test "read all text / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_event_text(catalog_xml)) })
}

///|
test "read all text, entities / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_tree_text(entities_xml)) })
}

///|
test "read all text, entities / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_event_text(entities_xml)) })
}
