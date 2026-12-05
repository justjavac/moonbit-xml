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

Same input, same amount of materialized output — the tree here, the event array from `Milky2018/xml`'s `read_events_until_eof`. Native, from [a CI benchmark run](https://github.com/justjavac/moonbit-xml/actions/runs/47508373815) on `ubuntu-latest`:

| Workload | justjavac/xml | Milky2018/xml | Ratio |
| --- | ---: | ---: | ---: |
| catalogue, 2000 items (260 KB) | 520.77 µs | 7.70 ms | 14.8× |
| 1000 rows × 20 attributes | 240.42 µs | 8.20 ms | 34.1× |
| 2000 nested elements | 62.94 µs | 556.95 µs | 8.85× |
| 2 MiB text node | 166.36 µs | 11.15 ms | 67.0× |
| 5000 entity references | 27.48 µs | 6.72 ms | 245× |
| 1000 namespaced elements | 69.73 µs | 794.39 µs | 11.4× |
| read all text, catalogue | 749.35 µs | 8.26 ms | 11.0× |
| read all text, entities | 177.47 µs | 6.81 ms | 38.4× |

`wasm` reaches 23.8× on the catalogue and 672× on entity-heavy input; `wasm-gc` is narrower (8.72× and 86.6×) because its allocator is cheap enough that the reference parser's per-event objects cost little. Absolute times belong to a runner and move by up to 2× between them; the ratios are the stable part.

The other side is [`moonbit-community/xml-mbt`](https://github.com/moonbit-community/xml-mbt), which publishes as `Milky2018/xml`. Its own seven benchmark cases are reproduced too, in `benchmark/bench_upstream.mbt`; the narrowest result there is namespace resolution on `wasm-gc` at 2.0×, and the widest is 743× on 16384 character references.

Four more XML parsers published on mooncakes are measured against the same fixtures: `marianoguerra/xml`, `moonbit-community/XMLParser`, `moonbitstack/moonxml`, and `thy1016/moonxml`. The closest of them is `marianoguerra/xml` at 6.5× on native and 1.9× on the `wasm-gc` catalogue; no other library comes within 7.9× on any fixture. The full three-backend tables, the fixtures, and the measurement method are in [`benchmark/README.md`](benchmark/README.md).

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
