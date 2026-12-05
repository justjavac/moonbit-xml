// Benchmarks against the other XML parsers in the MoonBit ecosystem, on the
// fixtures that all of them accept. See "The rest of the ecosystem" in
// README.md for the two fixtures that not every library survives.

///|
/// `moonbit-community/XMLParser`: parser combinators over `Iter[Char]`.
fn keep_community(input : String) -> Int32 {
  match @xparser.xml_from_string(input) {
    Some(document) => document.root.children.length()
    None => -1
  }
}

///|
/// `marianoguerra/xml`: a streaming pull parser that builds a document tree.
fn keep_marianoguerra(input : String) -> Int32 {
  (try! @mgxml.Document::read_from(input)).root.name.length()
}

///|
/// `moonbitstack/moonxml`: HTML, XML, and SVG over one tree.
fn keep_moonxml(input : String) -> Int32 {
  (try! @stackxml.loads(input)).root.name.length()
}

///|
/// `thy1016/moonxml`: a spec-shaped document model.
fn keep_thy(input : String) -> Int32 {
  (try! @thyxml.parse(input)).root.name.qualified_name.length()
}

///|
test "ecosystem catalogue / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(catalog_xml)) })
}

///|
test "ecosystem catalogue / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(catalog_xml)) })
}

///|
test "ecosystem catalogue / community/XMLParser" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_community(catalog_xml)) })
}

///|
test "ecosystem catalogue / marianoguerra/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_marianoguerra(catalog_xml)) })
}

///|
test "ecosystem catalogue / moonbitstack/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_moonxml(catalog_xml)) })
}

///|
test "ecosystem catalogue / thy1016/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_thy(catalog_xml)) })
}

///|
test "ecosystem attributes / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(attributes_xml)) })
}

///|
test "ecosystem attributes / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(attributes_xml)) })
}

///|
test "ecosystem attributes / community/XMLParser" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_community(attributes_xml)) })
}

///|
test "ecosystem attributes / marianoguerra/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_marianoguerra(attributes_xml)) })
}

///|
test "ecosystem attributes / moonbitstack/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_moonxml(attributes_xml)) })
}

///|
test "ecosystem attributes / thy1016/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_thy(attributes_xml)) })
}

///|
test "ecosystem entities / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(entities_xml)) })
}

///|
test "ecosystem entities / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(entities_xml)) })
}

///|
test "ecosystem entities / community/XMLParser" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_community(entities_xml)) })
}

///|
test "ecosystem entities / marianoguerra/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_marianoguerra(entities_xml)) })
}

///|
test "ecosystem entities / moonbitstack/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_moonxml(entities_xml)) })
}

///|
test "ecosystem entities / thy1016/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_thy(entities_xml)) })
}

///|
test "ecosystem namespaces / justjavac/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_parsed(namespaces_xml)) })
}

///|
test "ecosystem namespaces / Milky2018/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_events(namespaces_xml)) })
}

///|
test "ecosystem namespaces / community/XMLParser" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_community(namespaces_xml)) })
}

///|
test "ecosystem namespaces / marianoguerra/xml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_marianoguerra(namespaces_xml)) })
}

///|
test "ecosystem namespaces / moonbitstack/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_moonxml(namespaces_xml)) })
}

///|
test "ecosystem namespaces / thy1016/moonxml" (it : @bench.T) {
  it.bench(fn() { it.keep(keep_thy(namespaces_xml)) })
}
