# `justjavac/xml`

A lossless XML parser for MoonBit, built the same way as [`justjavac/html`](https://github.com/justjavac/moonbit-html): one pass over the source, a compact parallel-array tree, interned names, and values decoded only when read.

Targets `native`, `wasm`, and `wasm-gc`.

## Why it is fast

- **One pass, no intermediate events.** The parser walks the source once and writes nine `Int32` columns. There is no event object per token and no name string per tag: names are interned to integer ids, and a repeated name costs a hash and a probe.
- **Subtree ranges instead of child lists.** Ids are assigned in document order, so a subtree is `(id, stop[id])` and every traversal is index arithmetic. The tree holds no per-node object and no child arrays; the handles a caller receives are one small struct each.
- **Close tags compare bytes, not names.** `</item>` is matched against the open stack by comparing the source slice with the interned name, so the common case never builds a string.
- **Values are lazy.** Attribute pairs, entity-decoded text, and namespace bindings are computed on first read. Parsing entity-heavy input costs the same as parsing plain text, and a document that is never asked for text never decodes anything.
- **Borrowed attribute views.** `attributes()` returns a view over the cached pairs; `to_map()` is the one operation that copies.
- **Capacity follows markup, not length.** A document that is mostly one huge text node allocates a handful of slots rather than one per sixteen bytes.

## Performance

Same input, same amount of materialized output — the tree here, the event array from `Milky2018/xml`'s `read_events_until_eof`. Native, from a CI benchmark run on `ubuntu-latest`:

| Workload | justjavac/xml | Milky2018/xml | Ratio |
| --- | ---: | ---: | ---: |
| catalogue, 2000 items (260 KB) | 613.09 µs | 8.27 ms | 13.5× |
| 1000 rows × 20 attributes | 248.21 µs | 8.29 ms | 33.4× |
| 2000 nested elements | 96.89 µs | 746.10 µs | 7.7× |
| 2 MiB text node | 128.52 µs | 16.69 ms | 129.9× |
| 5000 entity references | 10.06 µs | 8.32 ms | 827× |
| 1000 namespaced elements | 99.19 µs | 1.00 ms | 10.1× |
| read all text, catalogue | 1.05 ms | 10.10 ms | 9.6× |
| read all text, entities | 372.03 µs | 7.94 ms | 21.3× |

`wasm` reaches 14.6× on the catalogue and 459× on entity-heavy input; `wasm-gc` is narrower (9.7× and 63.0×) because its allocator is cheap enough that the reference parser's per-event objects cost little. Absolute times on shared runners move by up to 50% between runs; the ratios are the stable part.

The other side is [`moonbit-community/xml-mbt`](https://github.com/moonbit-community/xml-mbt), which publishes as `Milky2018/xml`. Its own seven benchmark cases are reproduced too, in `benchmark/bench_upstream.mbt`; the narrowest result there is namespace resolution on `wasm-gc` at 1.6×, and the widest is 876× on a 4096-reference queue.

Four more XML parsers published on mooncakes are measured against the same fixtures: `marianoguerra/xml`, `moonbit-community/XMLParser`, `moonbitstack/moonxml`, and `thy1016/moonxml`. The closest of them is `marianoguerra/xml` at 5.0× on native and 1.6× on the `wasm-gc` catalogue; no other library comes within 7.5× on any fixture. The full three-backend tables, the fixtures, and the measurement method are in [`benchmark/README.md`](benchmark/README.md).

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

`Element::children` returns direct children; `Element::walk` visits every descendant through a cursor, one small struct per node visited. `Element::inner()` returns the raw source between the tags, and `Node::stringify()` returns the node's original text.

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
