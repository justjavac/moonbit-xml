# `justjavac/xml`

[![coverage](https://img.shields.io/codecov/c/github/justjavac/moonbit-xml/main?label=coverage)](https://codecov.io/gh/justjavac/moonbit-xml)

Lossless XML parsing with UTF-16 source offsets, namespace resolution, and lazy entity decoding. Supports `native`, `wasm`, and `wasm-gc`.

## Performance

Parsing a 260 KB catalogue takes **613 µs on native** — about **14× faster** than `Milky2018/xml` on the same input while materializing the same document. The gap widens on entity-heavy input, where lazy decoding avoids expanding entities nobody reads: **827×** on 5000 references, and **130×** on a 2 MiB text node. `wasm` reaches 15× on the catalogue; `wasm-gc` is narrower (9.7×) because its allocator is cheap enough that per-event objects cost little.

Four other XML parsers on mooncakes are measured against the same fixtures. The closest, `marianoguerra/xml`, is 5.0× behind on native and 1.6× on the `wasm-gc` catalogue; `moonbit-community/XMLParser`, `moonbitstack/moonxml`, and `thy1016/moonxml` are 8.8× or more behind everywhere. Tables in [`benchmark/README.md`](benchmark/README.md).

## Install

```bash
moon add justjavac/xml
```

## Quick Start

```mbt check
///|
test "parse and query XML" {
  let doc = @xml.parse(
    "<r xmlns:p=\"urn:p\"><p:item id=\"1\">Hi &amp; bye</p:item></r>",
  )
  let item = doc.find("item").unwrap()
  assert_eq(item.prefix(), "p")
  assert_eq(item.namespace_uri(), Some("urn:p"))
  assert_eq(item.get_attr("id"), Some("1"))
  assert_eq(item.text(), "Hi & bye")
  assert_eq(doc.is_well_formed(), true)
}
```

`find` matches the qualified name as written or its local part, so `find("item")` and `find("p:item")` both find `<p:item>`.

## Design

XML parsing is done in one pass over the source, and the result is a compact tree rather than a stream of events:

- **Compact tree:** nine `Int32` columns indexed by node id. A node costs no heap object of its own, and a subtree is the contiguous id range `(id, stop[id])`, so walking and sibling navigation are index arithmetic.
- **Interned names:** tag names map to small integer ids through a growable open-addressed table, so comparing a close tag to the open stack is a byte comparison and name equality is an integer comparison.
- **Lazy values:** attribute pairs, decoded text, and namespace bindings are computed on first read and cached. A document that is only queried for its structure never decodes an entity.
- **Borrowed views:** `attributes()` reads through the cached pairs instead of copying a map.
- **Lossless offsets:** every node keeps its source range, so `stringify()` returns the original text and `position(offset)` maps back to line and column.

## What it parses

Elements, attributes (single or double quoted), text, CDATA sections, comments, processing instructions including the XML declaration, and `<!DOCTYPE>` with an internal subset. Internal general entity declarations are collected and expanded on demand, with a depth limit and an output budget so nested declarations cannot expand without bound.

The parser never throws. Structural problems are recorded in `Document::error` and parsing continues from the next `<`, which keeps the fast path free of error plumbing:

```mbt nocheck
let doc = @xml.parse("<a><b></a>")
doc.is_well_formed() // false
doc.error()          // Some(6), the offset of the mismatched close tag
```

## Namespaces

`namespace_uri()` walks the declarations in scope, built from the ancestors on first use and cached per element. Unprefixed attributes are in no namespace, as the spec requires, and the `xml` prefix is bound without a declaration.

## Not implemented

- DTD validation, parameter entities, and external entities. The internal subset is scanned for general entity declarations only.
- Entity replacement text is expanded as characters, not re-parsed as markup. A declared entity whose value contains elements yields that markup as text rather than as children.
- XML 1.1 and the full `NameStartChar` production: non-ASCII code units are accepted as name characters wholesale rather than checked against the character tables.
- XInclude, XPath, and XSLT.

## License

MIT
