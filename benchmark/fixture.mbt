///|
/// A catalogue-shaped document: elements, attributes, and text at a realistic
/// ratio.
fn catalog(count : Int32) -> String {
  let out = StringBuilder()
  out.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<catalog>\n")
  for i in 0..<count {
    out.write_string("  <item id=\"\{i}\" kind=\"book\" available=\"true\">\n")
    out.write_string("    <title>Title \{i} &amp; more</title>\n")
    out.write_string("    <price currency=\"USD\">\{i}.99</price>\n")
    out.write_string("  </item>\n")
  }
  out.write_string("</catalog>")
  out.to_string()
}

///|
/// Elements with many attributes and no text.
fn attributes(count : Int32, per : Int32) -> String {
  let out = StringBuilder()
  out.write_string("<root>")
  for i in 0..<count {
    out.write_string("<row")
    for a in 0..<per {
      out.write_string(" a\{a}=\"\{i}-\{a}\"")
    }
    out.write_string("/>")
  }
  out.write_string("</root>")
  out.to_string()
}

///|
/// Deeply nested elements with no content.
fn deep(depth : Int32) -> String {
  let out = StringBuilder()
  for _ in 0..<depth {
    out.write_string("<a>")
  }
  for _ in 0..<depth {
    out.write_string("</a>")
  }
  out.to_string()
}

///|
/// One element holding a multi-megabyte text node.
fn large_text(bytes : Int32) -> String {
  "<root>" + "x".repeat(bytes) + "</root>"
}

///|
/// Entity-heavy text, the shape where lazy decoding should pay off.
fn entities(count : Int32) -> String {
  "<root>" + "&amp;&lt;&#65;&#x42;".repeat(count) + "</root>"
}

///|
/// Namespace declarations with prefixed elements.
fn namespaces(count : Int32) -> String {
  let out = StringBuilder()
  out.write_string("<root xmlns:p=\"urn:p\" xmlns:q=\"urn:q\">")
  for i in 0..<count {
    out.write_string("<p:item q:id=\"\{i}\">v</p:item>")
  }
  out.write_string("</root>")
  out.to_string()
}

///|
let catalog_xml : String = catalog(2000)

///|
let attributes_xml : String = attributes(1000, 20)

///|
let deep_xml : String = deep(2000)

///|
let text_xml : String = large_text(2 * 1024 * 1024)

///|
let entities_xml : String = entities(5000)

///|
let namespaces_xml : String = namespaces(1000)
