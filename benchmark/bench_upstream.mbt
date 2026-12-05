// Benchmarks that reproduce the cases published by
// https://github.com/moonbit-community/xml-mbt, so the two parsers are compared
// on the workloads their own suite chose rather than on ours.
//
// Their fixtures are rebuilt here verbatim; only the `keep` expression differs,
// because the two libraries report results in different shapes.

///|
/// Parse and resolve the namespace URI of every element.
fn keep_tree_ns(input : String) -> Int32 {
  let doc = @xml.parse(input)
  let mut total = 0
  doc.walk(fn(cursor) {
    match cursor.element() {
      Some(element) =>
        total += match element.namespace_uri() {
          Some(uri) => uri.length()
          None => 0
        }
      None => ()
    }
  })
  total
}

///|
/// Read every namespace-aware event and keep their count.
fn keep_events_ns(input : String) -> Int32 {
  (try! @milk.NamespaceReader::from_string(input).read_events_until_eof()).length()
}

///|
/// Their `benchmark_references`: a queue of character references in one text node.
fn upstream_references(count : Int32) -> String {
  "<root>" + "&#65;".repeat(count) + "</root>"
}

///|
/// Their `benchmark_namespaces`: 512 declarations in scope, then nested children.
fn upstream_namespaces(depth : Int32) -> String {
  let out = StringBuilder()
  out.write_string("<root")
  for i in 0..<512 {
    out.write_string(" xmlns:p\{i}='urn:\{i}'")
  }
  out.write_string(">")
  out.write_string("<p0:child>".repeat(depth))
  out.write_string("</p0:child>".repeat(depth))
  out.write_string("</root>")
  out.to_string()
}

///|
/// Their `bench nested entity markup`: replacement content that is itself markup.
fn upstream_nested_entities() -> String {
  "<!DOCTYPE root [<!ENTITY a '<child a=\"x\">value&amp;tail</child>'><!ENTITY b '&a;&a;&a;&a;'><!ENTITY c '&b;&b;&b;&b;'>]><root>" +
  "&c;".repeat(256) +
  "</root>"
}

///|
let upstream_refs_1024 : String = upstream_references(1024)

///|
let upstream_refs_4096 : String = upstream_references(4096)

///|
let upstream_refs_16384 : String = upstream_references(16384)

///|
let upstream_ns_256 : String = upstream_namespaces(256)

///|
let upstream_ns_1024 : String = upstream_namespaces(1024)

///|
let upstream_entities_xml : String = upstream_nested_entities()

///|
test "upstream refs 1024 / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(upstream_refs_1024)) })
}

///|
test "upstream refs 1024 / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(upstream_refs_1024)) })
}

///|
test "upstream refs 4096 / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(upstream_refs_4096)) })
}

///|
test "upstream refs 4096 / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(upstream_refs_4096)) })
}

///|
test "upstream refs 16384 / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(upstream_refs_16384)) })
}

///|
test "upstream refs 16384 / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(upstream_refs_16384)) })
}

///|
test "upstream refs 4096, text / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_tree_text(upstream_refs_4096)) })
}

///|
test "upstream refs 4096, text / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_event_text(upstream_refs_4096)) })
}

///|
test "upstream ns 256, parse / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(upstream_ns_256)) })
}

///|
test "upstream ns 256, parse / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(upstream_ns_256)) })
}

///|
test "upstream ns 256, resolved / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_tree_ns(upstream_ns_256)) })
}

///|
test "upstream ns 256, resolved / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events_ns(upstream_ns_256)) })
}

///|
test "upstream ns 1024, parse / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(upstream_ns_1024)) })
}

///|
test "upstream ns 1024, parse / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(upstream_ns_1024)) })
}

///|
test "upstream ns 1024, resolved / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_tree_ns(upstream_ns_1024)) })
}

///|
test "upstream ns 1024, resolved / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events_ns(upstream_ns_1024)) })
}

///|
test "upstream nested entities / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(upstream_entities_xml)) })
}

///|
test "upstream nested entities / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(upstream_entities_xml)) })
}

///|
test "upstream 2 MiB text / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(text_xml)) })
}

///|
test "upstream 2 MiB text / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(text_xml)) })
}
