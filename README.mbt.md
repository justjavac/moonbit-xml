# `justjavac/xml`

[![coverage](https://img.shields.io/codecov/c/github/justjavac/moonbit-xml/main?label=coverage)](https://codecov.io/gh/justjavac/moonbit-xml)

Lossless XML parsing with UTF-16 source offsets, namespace resolution, and lazy entity decoding. Targets `native`, `wasm`, and `wasm-gc`.

## Install

```bash
moon add justjavac/xml
```

## Quick Start

```mbt check
///|
test "parse and query" {
  let doc = @xml.parse(
    "<r xmlns:p=\"urn:p\"><p:item id=\"1\">Hi &amp; bye</p:item></r>",
  )
  let item = doc.find("item").unwrap()
  assert_eq(item.namespace_uri(), Some("urn:p"))
  assert_eq(item.get_attr("id"), Some("1"))
  assert_eq(item.text(), "Hi & bye")
}
```

`find` matches the qualified name as written or its local part, so `find("item")` and `find("p:item")` both find `<p:item>`. `text()` decodes entities; `inner()` returns the source instead.

## Performance

A 260 KB catalogue parses in **613 µs on native**, about **14× faster** than `Milky2018/xml` on the same input while materializing the same document, and up to **827×** on entity-heavy text, which lazy decoding never expands. `wasm` reaches 15×; `wasm-gc` is narrower at 9.7×. Of the six XML parsers on mooncakes this is the fastest — the nearest, `marianoguerra/xml`, is 1.6× behind on the `wasm-gc` catalogue. Tables and method: [`benchmark/README.md`](benchmark/README.md).

## Design

- **Compact tree.** Nine `Int32` columns indexed by node id. A node costs no heap object, and a subtree is the contiguous range `(id, stop[id])`, so traversal is index arithmetic.
- **Interned names, lazy values.** Names compare as integers, and attribute pairs, decoded text, and namespace bindings are computed on first read — a document that is only inspected structurally never decodes an entity.
- **Lossless.** Every node keeps its source range, so `stringify()` returns the original text and `position(offset)` maps back to a line and column.

## Limits

The parser never throws: problems are recorded in `Document::error` and parsing continues from the next `<`. No DTD validation, parameter entities, or external entities; entity replacement text expands as characters, not as markup; XML 1.1 and the full `NameStartChar` production are not enforced. No XInclude, XPath, or XSLT.

## License

MIT
