# `justjavac/xml`

A lossless XML parser for MoonBit, built the same way as [`justjavac/html`](https://github.com/justjavac/moonbit-html): one pass over the source, a compact parallel-array tree, interned names, and values decoded only when read.

Targets `native`, `wasm`, and `wasm-gc`.

## Why it is fast

- **One pass, no intermediate events.** The parser walks the source once and writes nine `Int32` columns. There is no event object per token and no name string per tag: names are interned to integer ids, and a repeated name costs a hash and a probe.
- **Subtree ranges instead of child lists.** Ids are assigned in document order, so a subtree is `(id, stop[id])` and every traversal is index arithmetic. `children()`, `walk()`, and cursor moves allocate nothing per node.
- **Close tags compare bytes, not names.** `</item>` is matched against the open stack by comparing the source slice with the interned name, so the common case never builds a string.
- **Values are lazy.** Attribute pairs, entity-decoded text, and namespace bindings are computed on first read. Parsing entity-heavy input costs the same as parsing plain text, and a document that is never asked for text never decodes anything.
- **Borrowed attribute views.** `attributes()` returns a view over the cached pairs; `to_map()` is the one operation that copies.
- **Capacity follows markup, not length.** A document that is mostly one huge text node allocates a handful of slots rather than one per sixteen bytes.

## Performance

Same input, same amount of materialized output — the tree here, the event array from `Milky2018/xml`'s `read_events_until_eof`. Native, from the CI benchmark run:

| Workload | justjavac/xml | Milky2018/xml | Ratio |
| --- | ---: | ---: | ---: |
| catalogue, 2000 items (260 KB) | 830.05 µs | 9.80 ms | 11.8× |
| 1000 rows × 20 attributes | 314.56 µs | 10.24 ms | 32.5× |
| 2000 nested elements | 113.19 µs | 710.14 µs | 6.3× |
| 2 MiB text node | 186.75 µs | 14.84 ms | 79.5× |
| 5000 entity references | 29.62 µs | 8.28 ms | 280× |
| 1000 namespaced elements | 112.58 µs | 1.09 ms | 9.7× |
| read all text, catalogue | 1.17 ms | 9.74 ms | 8.3× |
| read all text, entities | 636.07 µs | 8.66 ms | 13.6× |

`wasm` reaches 19.0× on the catalogue and 721× on entity-heavy input; `wasm-gc` is narrower (7.9× and 112×) because its allocator is cheap enough that the reference parser's per-event objects cost little. The full three-backend table, the fixtures, and the measurement method are in [`benchmark/README.md`](benchmark/README.md).

## Install

```bash
moon add justjavac/xml
```

## Quick Start

```mbt check
///|
test "parse and query XML" {
  let doc = @xml.parse("<r><item id=\"1\">Hello</item></r>")
  let item = doc.find("item").unwrap()
  assert_eq(item.get_attr("id"), Some("1"))
  assert_eq(item.text(), "Hello")
  assert_eq(doc.stringify(), "<r><item id=\"1\">Hello</item></r>")
}
```

## Reading the tree

```mbt nocheck
let doc = @xml.parse("<r><a>1</a><b>2</b></r>")
for node in doc.root().unwrap().children() {
  match node {
    Element(element) => println(element.name())
    Text(text) => println(text.value())
    _ => ()
  }
}
```

`Element::children` returns direct children; `Element::walk` visits every descendant with a cursor that allocates nothing. `Element::inner()` returns the raw source between the tags, and `Node::stringify()` returns the node's original text.

## Namespaces

```mbt nocheck
let doc = @xml.parse("<r xmlns:p=\"urn:p\"><p:item/></r>")
let item = doc.find("item").unwrap()
item.prefix()         // "p"
item.local_name()     // "item"
item.namespace_uri()  // Some("urn:p")
```

Declarations are resolved from the ancestors on first use and cached per element. Unprefixed attributes are in no namespace, and the `xml` prefix is bound without a declaration.

## Errors

The parser never throws. `Document::error()` returns the offset of the first structural problem, and parsing continues from the next `<`. `is_well_formed()` is the cheap check.

```mbt nocheck
let doc = @xml.parse("<a><b></a>")
doc.is_well_formed() // false
doc.error()          // Some(6)
```

## Scope

Elements, attributes, text, CDATA, comments, processing instructions, the XML declaration, and `<!DOCTYPE>` with an internal subset. Internal general entities are expanded lazily with a depth limit and an output budget. DTD validation, parameter entities, external entities, and XML 1.1 name tables are not implemented.

## License

MIT
