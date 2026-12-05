///|
test "parse a small document" {
  let doc = @xml.parse("<root><item id=\"1\">Hello</item></root>")
  assert_true(doc.is_well_formed())
  let root = doc.root().unwrap()
  assert_eq(root.name(), "root")
  assert_eq(root.children().length(), 1)
  let item = doc.find("item").unwrap()
  assert_eq(item.get_attr("id"), Some("1"))
  assert_eq(item.text(), "Hello")
}

///|
test "self-closing elements have no children" {
  let doc = @xml.parse("<root><a/><b></b></root>")
  let a = doc.find("a").unwrap()
  let b = doc.find("b").unwrap()
  assert_true(a.is_empty_element())
  assert_false(b.is_empty_element())
  assert_eq(a.children().length(), 0)
  assert_eq(b.children().length(), 0)
  assert_eq(a.stringify(), "<a/>")
  assert_eq(b.stringify(), "<b></b>")
}

///|
test "entities decode in text and attributes" {
  let doc = @xml.parse(
    "<r a=\"&lt;&amp;&quot;\">x &lt; y &amp; z &#65;&#x42;</r>",
  )
  let r = doc.root().unwrap()
  assert_eq(r.get_attr("a"), Some("<\u{26}\""))
  assert_eq(r.text(), "x < y & z AB")
}

///|
test "cdata is character data, not markup" {
  let doc = @xml.parse("<r><![CDATA[<b>raw & text</b>]]></r>")
  let r = doc.root().unwrap()
  assert_eq(r.text(), "<b>raw & text</b>")
  guard r.children() is [CData(cdata)] else { abort("expected CDATA") }
  assert_eq(cdata.value(), "<b>raw & text</b>")
}

///|
test "comments and processing instructions" {
  let doc = @xml.parse(
    "<?xml version=\"1.0\"?><r><!--note--><?target data?></r>",
  )
  guard doc.children() is [PI(decl), Element(r)] else {
    abort("expected a declaration and a root")
  }
  assert_eq(decl.target(), "xml")
  assert_eq(decl.data(), "version=\"1.0\"")
  guard r.children() is [Comment(comment), PI(pi)] else {
    abort("expected a comment and a PI")
  }
  assert_eq(comment.value(), "note")
  assert_eq(pi.target(), "target")
  assert_eq(pi.data(), "data")
}

///|
test "doctype internal subset declares entities" {
  let doc = @xml.parse(
    "<!DOCTYPE r [<!ENTITY greet \"hi\"><!ENTITY both \"&greet; &greet;\">]><r>&both;</r>",
  )
  assert_true(doc.is_well_formed())
  assert_eq(doc.root().unwrap().text(), "hi hi")
}

///|
test "doctype with an internal subset keeps its brackets balanced" {
  let doc = @xml.parse("<!DOCTYPE r [<!ENTITY a \"x>y\">]><r/>")
  assert_true(doc.is_well_formed())
  guard doc.children() is [DocType(doctype), Element(_)] else {
    abort("expected a doctype and a root")
  }
  assert_eq(doctype.value(), "r [<!ENTITY a \"x>y\">]")
}

///|
test "namespaces resolve through prefixes and defaults" {
  let doc = @xml.parse(
    "<r xmlns=\"urn:d\" xmlns:p=\"urn:p\"><p:c p:id=\"1\"/><d/></r>",
  )
  let root = doc.root().unwrap()
  assert_eq(root.namespace_uri(), Some("urn:d"))
  let c = doc.find("c").unwrap()
  assert_eq(c.prefix(), "p")
  assert_eq(c.local_name(), "c")
  assert_eq(c.namespace_uri(), Some("urn:p"))
  assert_eq(c.get_attr("p:id"), Some("1"))
  assert_eq(c.attr_namespace_uri("p:id"), Some("urn:p"))
  assert_eq(c.attr_namespace_uri("id"), None)
  let d = doc.find("d").unwrap()
  assert_eq(d.namespace_uri(), Some("urn:d"))
}

///|
test "unprefixed elements have no namespace without a declaration" {
  let doc = @xml.parse("<r><c/></r>")
  assert_eq(doc.root().unwrap().namespace_uri(), None)
}

///|
test "source offsets slice back to the original text" {
  let source = "<r a=\"1\"><b>text</b><!--c--></r>"
  let doc = @xml.parse(source)
  let r = doc.root().unwrap()
  assert_eq(source[r.start():r.end()], source)
  assert_eq(r.inner(), "<b>text</b><!--c-->")
  let b = doc.find("b").unwrap()
  assert_eq(source[b.start():b.end()], "<b>text</b>")
  assert_eq(doc.stringify(), source)
}

///|
test "position reports line and column" {
  let doc = @xml.parse("<r>\n  <b>x</b>\n</r>")
  let b = doc.find("b").unwrap()
  assert_eq(doc.position(b.start()), { line: 2, column: 3, })
}

///|
test "attribute whitespace is normalized" {
  let doc = @xml.parse("<r a=\"x\ty\nz\"/>")
  assert_eq(doc.root().unwrap().get_attr("a"), Some("x y z"))
}

///|
test "mismatched close tag is reported and recovered" {
  let doc = @xml.parse("<a><b></a>")
  assert_false(doc.is_well_formed())
  assert_eq(doc.error(), Some(6))
  assert_eq(doc.find("b").unwrap().text(), "")
}

///|
test "unknown close tag is reported and ignored" {
  let doc = @xml.parse("<a></b>")
  assert_false(doc.is_well_formed())
  assert_eq(doc.find("a").unwrap().text(), "")
}

///|
test "unclosed elements are closed at the end of input" {
  let doc = @xml.parse("<a><b>")
  assert_false(doc.is_well_formed())
  let a = doc.find("a").unwrap()
  assert_eq(a.end(), 6)
  assert_eq(a.text(), "")
}

///|
test "find and all match local names" {
  let doc = @xml.parse("<r><p:i/><p:i/><q:i/></r>")
  assert_eq(doc.all("i").length(), 3)
  assert_eq(doc.all("p:i").length(), 2)
  assert_eq(doc.find("q:i").unwrap().prefix(), "q")
}

///|
test "walk visits every node in document order" {
  let doc = @xml.parse("<r><a>1</a><b>2</b></r>")
  let mut elements = 0
  let mut texts = 0
  doc.walk(fn(cursor) {
    match cursor.kind() {
      @xml.NodeKind::Element => elements += 1
      @xml.NodeKind::Text => texts += 1
      _ => ()
    }
  })
  assert_eq(elements, 3)
  assert_eq(texts, 2)
}

///|
test "attributes view reads without copying" {
  let doc = @xml.parse("<r a=\"1\" b=\"2\"/>")
  let attrs = doc.root().unwrap().attributes()
  assert_eq(attrs.length(), 2)
  assert_false(attrs.is_empty())
  assert_eq(attrs.get("a"), Some("1"))
  assert_eq(attrs.get("A"), None)
  assert_true(attrs.has("b"))
  let seen : Array[String] = []
  attrs.each(fn(name, value) { seen.push("\{name}=\{value}") })
  assert_eq(seen, ["a=1", "b=2"])
  assert_eq(attrs.to_map(), { "a": "1", "b": "2" })
}

///|
test "an empty document has no root" {
  let doc = @xml.parse("")
  assert_true(doc.is_well_formed())
  assert_true(doc.root() is None)
  assert_eq(doc.children().length(), 0)
}

///|
test "single-quoted attributes and bare markup characters" {
  let doc = @xml.parse("<r a='x\"y'>a > b</r>")
  let r = doc.root().unwrap()
  assert_eq(r.get_attr("a"), Some("x\"y"))
  assert_eq(r.text(), "a > b")
}

///|
test "numeric references beyond the basic plane become surrogate pairs" {
  let doc = @xml.parse("<r>&#x1F600;</r>")
  assert_eq(doc.root().unwrap().text(), "\u{1F600}")
}

///|
test "the xml prefix is bound without a declaration" {
  let doc = @xml.parse("<r xml:lang=\"en\"><c/></r>")
  let r = doc.root().unwrap()
  assert_eq(
    r.attr_namespace_uri("xml:lang"),
    Some("http://www.w3.org/XML/1998/namespace"),
  )
  assert_eq(doc.find("c").unwrap().namespace_uri(), None)
}

///|
test "a nested default namespace overrides the outer one" {
  let doc = @xml.parse("<r xmlns=\"urn:a\"><m xmlns=\"urn:b\"><c/></m><d/></r>")
  assert_eq(doc.root().unwrap().namespace_uri(), Some("urn:a"))
  assert_eq(doc.find("m").unwrap().namespace_uri(), Some("urn:b"))
  assert_eq(doc.find("c").unwrap().namespace_uri(), Some("urn:b"))
  assert_eq(doc.find("d").unwrap().namespace_uri(), Some("urn:a"))
}

///|
test "a declaration inside a sibling does not leak out" {
  let doc = @xml.parse(
    "<r xmlns:p=\"urn:p\"><a xmlns:q=\"urn:q\"><q:x/></a><q:z/></r>",
  )
  assert_eq(doc.find("x").unwrap().namespace_uri(), Some("urn:q"))
  // `z` is a sibling of `a`, so `q` was never in scope for it.
  assert_eq(doc.find("z").unwrap().namespace_uri(), None)
}

///|
test "an inner scope overrides a prefix without changing the outer one" {
  let doc = @xml.parse(
    "<r xmlns:p=\"urn:outer\"><m><p:a/></m><o xmlns:p=\"urn:inner\"><p:b/></o><p:c/></r>",
  )
  assert_eq(doc.find("a").unwrap().namespace_uri(), Some("urn:outer"))
  assert_eq(doc.find("b").unwrap().namespace_uri(), Some("urn:inner"))
  // `c` follows `o` in the source but sits outside it, so it keeps the outer
  // binding. This fails if a scope extends the list it inherited in place.
  assert_eq(doc.find("c").unwrap().namespace_uri(), Some("urn:outer"))
}

///|
test "a self-closing root is still the root" {
  let doc = @xml.parse("<?xml version=\"1.0\"?><r/>")
  assert_true(doc.is_well_formed())
  let root = doc.root().unwrap()
  assert_eq(root.name(), "r")
  assert_true(root.is_empty_element())
}

///|
test "attribute order and duplicates follow the source" {
  let doc = @xml.parse("<r b=\"1\" a=\"2\" b=\"3\"/>")
  let attrs = doc.root().unwrap().attributes()
  assert_eq(attrs.length(), 2)
  assert_eq(attrs.get("b"), Some("1"))
  let seen : Array[String] = []
  attrs.each(fn(name, _value) { seen.push(name) })
  assert_eq(seen, ["b", "a"])
}

///|
test "attributes stop at the start tag of an element with children" {
  let doc = @xml.parse(
    "<r id=\"1\" kind=\"k\"><c id=\"2\"><d e=\"3\"/></c></r>",
  )
  let root = doc.root().unwrap()
  let attrs = root.attributes()
  assert_eq(attrs.length(), 2)
  assert_eq(attrs.get("id"), Some("1"))
  assert_eq(attrs.get("kind"), Some("k"))
  assert_eq(doc.find("c").unwrap().get_attr("id"), Some("2"))
  assert_eq(doc.find("d").unwrap().get_attr("e"), Some("3"))
  assert_eq(doc.find("d").unwrap().attributes().length(), 1)
}

///|
test "a wide scope resolves through the index and keeps the later binding" {
  let out = StringBuilder()
  out.write_string("<r")
  for i in 0..<20 {
    out.write_string(" xmlns:p\{i}=\"urn:\{i}\"")
  }
  out.write_string("><m xmlns:p7=\"urn:override\"><p7:c/><p19:d/></m></r>")
  let doc = @xml.parse(out.to_string())
  assert_eq(doc.root().unwrap().namespace_uri(), None)
  let c = doc.find("c").unwrap()
  assert_eq(c.namespace_uri(), Some("urn:override"))
  assert_eq(doc.find("d").unwrap().namespace_uri(), Some("urn:19"))
  // A second query reads the index the first one built.
  assert_eq(c.namespace_uri(), Some("urn:override"))
  assert_eq(doc.find("d").unwrap().namespace_uri(), Some("urn:19"))
}

///|
test "an undeclared entity is kept as written" {
  let doc = @xml.parse("<r>a &nope; b</r>")
  assert_eq(doc.root().unwrap().text(), "a &nope; b")
  // The same when a doctype declares a different entity, so the lookup runs
  // against the table and misses.
  let declared = @xml.parse("<!DOCTYPE r [<!ENTITY a \"x\">]><r>&a; &b;</r>")
  assert_eq(declared.root().unwrap().text(), "x &b;")
}

///|
test "the quick start in the readme compiles and runs" {
  // Kept in step with README.mbt.md, whose code block no tool checks.
  let doc = @xml.parse(
    "<r xmlns:p=\"urn:p\"><p:item id=\"1\">Hi &amp; bye</p:item></r>",
  )
  let item = doc.find("item").unwrap()
  assert_eq(item.namespace_uri(), Some("urn:p"))
  assert_eq(item.get_attr("id"), Some("1"))
  assert_eq(item.text(), "Hi & bye")
}
