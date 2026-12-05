///|
/// Shared parse state behind every handle.
priv struct Context {
  tree : @internal.Tree
  identity : Int32
}

///|
/// Monotonic source of document identities.
let context_counter : Ref[Int32] = { val: 0, }

///|
/// Create shared context for a freshly parsed tree.
fn Context::new(tree : @internal.Tree) -> Context {
  context_counter.val += 1
  { tree, identity: context_counter.val, }
}

///|
/// A one-based line and column, counted in UTF-16 code units.
#derive(Eq, Debug)
pub(all) struct Position {
  line : Int32
  column : Int32
}

///|
/// The kind of a node, as reported by `Cursor::kind`.
#derive(Eq, Debug)
pub(all) enum NodeKind {
  Document
  Element
  Text
  CData
  Comment
  PI
  DocType
}

///|
/// A position in a document, addressed by node id.
///
/// A cursor is a small value: moving one allocates nothing, so walking a tree
/// with `Document::walk` or `Element::walk` creates no per-node heap objects.
pub struct Cursor {
  priv ctx : Context
  priv id : Int32
}

///|
/// A read-only view of an element's attributes.
///
/// The view borrows the document's cached `[name, value, ...]` pairs: creating
/// it copies nothing, and it stays valid for as long as the document does.
/// Names keep their authored case and prefix; values are entity-decoded.
pub struct Attributes {
  priv pairs : Array[String]
}

///|
/// The parent of a node.
#derive(Eq, Debug)
pub(all) enum Parent {
  Document(Document)
  Element(Element)
}

///|
/// A parsed XML document.
pub struct Document {
  priv ctx : Context
}

///|
/// An element node.
pub struct Element {
  priv ctx : Context
  priv id : Int32
}

///|
/// A text node.
pub struct Text {
  priv ctx : Context
  priv id : Int32
}

///|
/// A CDATA section.
pub struct CData {
  priv ctx : Context
  priv id : Int32
}

///|
/// A comment.
pub struct Comment {
  priv ctx : Context
  priv id : Int32
}

///|
/// A processing instruction, including the XML declaration.
pub struct PI {
  priv ctx : Context
  priv id : Int32
}

///|
/// A `<!DOCTYPE ...>` declaration.
pub struct DocType {
  priv ctx : Context
  priv id : Int32
}

///|
/// Any node in the tree.
#derive(Eq, Debug)
pub(all) enum Node {
  Element(Element)
  Text(Text)
  CData(CData)
  Comment(Comment)
  PI(PI)
  DocType(DocType)
}

///|
/// Parse an XML document.
///
/// The parser never fails: markup it cannot make sense of is recorded in
/// `Document::error` and parsing continues from the next `<`. Every node keeps
/// its source offsets, so the document round-trips by slicing the original
/// string.
pub fn parse(source : String) -> Document {
  { ctx: Context::new(@internal.build(source)), }
}

///|
pub impl Eq for Document with fn equal(self, other) {
  self.ctx.identity == other.ctx.identity
}

///|
pub impl Eq for Element with fn equal(self, other) {
  self.id == other.id && self.ctx.identity == other.ctx.identity
}

///|
pub impl Eq for Text with fn equal(self, other) {
  self.id == other.id && self.ctx.identity == other.ctx.identity
}

///|
pub impl Eq for CData with fn equal(self, other) {
  self.id == other.id && self.ctx.identity == other.ctx.identity
}

///|
pub impl Eq for Comment with fn equal(self, other) {
  self.id == other.id && self.ctx.identity == other.ctx.identity
}

///|
pub impl Eq for PI with fn equal(self, other) {
  self.id == other.id && self.ctx.identity == other.ctx.identity
}

///|
pub impl Eq for DocType with fn equal(self, other) {
  self.id == other.id && self.ctx.identity == other.ctx.identity
}

///|
pub impl Debug for Text with fn to_repr(self) {
  Repr::Repr("Text(\{self.value()})")
}

///|
pub impl Debug for CData with fn to_repr(self) {
  Repr::Repr("CData(\{self.value()})")
}

///|
pub impl Debug for Comment with fn to_repr(self) {
  Repr::Repr("Comment(\{self.value()})")
}

///|
pub impl Debug for PI with fn to_repr(self) {
  Repr::Repr("PI(\{self.target()})")
}

///|
pub impl Debug for DocType with fn to_repr(self) {
  Repr::Repr("DocType(offsets=\{self.start()}..\{self.end()})")
}

///|
fn wrap(ctx : Context, id : Int32) -> Node {
  match ctx.tree.kind[id] {
    @internal.Kind::Element => Node::Element({ ctx, id, })
    @internal.Kind::Text => Node::Text({ ctx, id, })
    @internal.Kind::CData => Node::CData({ ctx, id, })
    @internal.Kind::Comment => Node::Comment({ ctx, id, })
    @internal.Kind::PI => Node::PI({ ctx, id, })
    @internal.Kind::DocType => Node::DocType({ ctx, id, })
    @internal.Kind::Document => abort("document cannot be a child node")
  }
}

///|
fn walk_nodes(ctx : Context, root : Int32, visit : (Cursor) -> Unit) -> Unit {
  let stop = ctx.tree.stop[root]
  let mut id = root + 1
  while id < stop {
    visit({ ctx, id, })
    id += 1
  }
}

///|
fn children(ctx : Context, id : Int32) -> Array[Node] {
  let output : Array[Node] = []
  let tree = ctx.tree
  let stop = tree.stop[id]
  let mut current = id + 1
  while current < stop {
    output.push(wrap(ctx, current))
    current = tree.stop[current]
  }
  output
}

///|
/// The offset of the first `:` in a name, or -1.
fn colon_at(name : String) -> Int32 {
  let mut i = 0
  while i < name.length() {
    if name.unsafe_get(i).to_int() == 58 {
      return i
    }
    i += 1
  }
  -1
}

///|
/// Whether a name matches `query` as written or by its local part.
fn name_matches(name : String, query : String) -> Bool {
  if name == query {
    return true
  }
  let at = colon_at(name)
  if at == -1 {
    return false
  }
  @internal.slice(name, at + 1, name.length()) == query
}

///|
/// The source text of the document.
pub fn Document::source(self : Document) -> String {
  self.ctx.tree.source
}

///|
/// The offset where the document starts, always 0.
pub fn Document::start(_self : Document) -> Int32 {
  0
}

///|
/// The offset where the document ends.
pub fn Document::end(self : Document) -> Int32 {
  self.ctx.tree.source.length()
}

///|
/// The document's root element, or `None` when it has none.
pub fn Document::root(self : Document) -> Element? {
  let tree = self.ctx.tree
  let mut current = 1
  while current < tree.size {
    if tree.kind[current] == @internal.Kind::Element {
      return Some({ ctx: self.ctx, id: current, })
    }
    current = tree.stop[current]
  }
  None
}

///|
/// The document's direct children, excluding the document node itself.
pub fn Document::children(self : Document) -> Array[Node] {
  children(self.ctx, 0)
}

///|
/// A cursor at the document root.
pub fn Document::cursor(self : Document) -> Cursor {
  { ctx: self.ctx, id: 0, }
}

///|
/// Visit every node in the document, the document node excluded.
pub fn Document::walk(self : Document, visit : (Cursor) -> Unit) -> Unit {
  walk_nodes(self.ctx, 0, visit)
}

///|
/// The first element whose name matches `query`, in document order.
///
/// `query` matches the qualified name as written or the local part, so both
/// `find("p:item")` and `find("item")` find `<p:item>`.
pub fn Document::find(self : Document, query : String) -> Element? {
  let tree = self.ctx.tree
  let mut current = 1
  while current < tree.size {
    if tree.kind[current] == @internal.Kind::Element &&
      name_matches(tree.names.get(tree.name[current]), query) {
      return Some({ ctx: self.ctx, id: current, })
    }
    current += 1
  }
  None
}

///|
/// Every element whose name matches `query`, in document order.
pub fn Document::all(self : Document, query : String) -> Array[Element] {
  let output : Array[Element] = []
  let tree = self.ctx.tree
  let mut current = 1
  while current < tree.size {
    if tree.kind[current] == @internal.Kind::Element &&
      name_matches(tree.names.get(tree.name[current]), query) {
      output.push({ ctx: self.ctx, id: current, })
    }
    current += 1
  }
  output
}

///|
/// The offset of the first structural problem, or `None` when the document is
/// well formed.
///
/// The parser recovers and keeps going, so this reports where recovery first
/// happened rather than stopping the parse.
pub fn Document::error(self : Document) -> Int32? {
  self.ctx.tree.error
}

///|
/// Whether the document parsed without structural problems.
pub fn Document::is_well_formed(self : Document) -> Bool {
  self.ctx.tree.error is None
}

///|
/// The line and column of a source offset.
pub fn Document::position(self : Document, offset : Int32) -> Position {
  let source = self.ctx.tree.source
  let limit = if offset < source.length() { offset } else { source.length() }
  let mut line = 1
  let mut column = 1
  let mut i = 0
  while i < limit {
    if source.unsafe_get(i).to_int() == 10 {
      line += 1
      column = 1
    } else {
      column += 1
    }
    i += 1
  }
  { line, column, }
}

///|
/// The document's source text, which round-trips by construction.
pub fn Document::stringify(self : Document) -> String {
  self.ctx.tree.source
}

///|
pub impl Debug for Document with fn to_repr(self) {
  Repr::Repr("Document(offsets=0..\{self.end()})")
}

///|
/// The cursor's node kind.
pub fn Cursor::kind(self : Cursor) -> NodeKind {
  match self.ctx.tree.kind[self.id] {
    @internal.Kind::Document => NodeKind::Document
    @internal.Kind::Element => NodeKind::Element
    @internal.Kind::Text => NodeKind::Text
    @internal.Kind::CData => NodeKind::CData
    @internal.Kind::Comment => NodeKind::Comment
    @internal.Kind::PI => NodeKind::PI
    @internal.Kind::DocType => NodeKind::DocType
  }
}

///|
/// The element at this position, or `None` when the node is not an element.
pub fn Cursor::element(self : Cursor) -> Element? {
  if self.ctx.tree.kind[self.id] == @internal.Kind::Element {
    Some({ ctx: self.ctx, id: self.id, })
  } else {
    None
  }
}

///|
/// The node at this position, or `None` for the document root.
pub fn Cursor::node(self : Cursor) -> Node? {
  if self.ctx.tree.kind[self.id] == @internal.Kind::Document {
    None
  } else {
    Some(wrap(self.ctx, self.id))
  }
}

///|
/// The first child of this position, or `None` when it has none.
pub fn Cursor::first_child(self : Cursor) -> Cursor? {
  let next = self.id + 1
  if next < self.ctx.tree.stop[self.id] {
    Some({ ctx: self.ctx, id: next, })
  } else {
    None
  }
}

///|
/// The next sibling of this position, or `None` at the end of the parent.
pub fn Cursor::next_sibling(self : Cursor) -> Cursor? {
  let tree = self.ctx.tree
  let parent = tree.parent[self.id]
  if parent < 0 {
    return None
  }
  let next = tree.stop[self.id]
  if next < tree.stop[parent] {
    Some({ ctx: self.ctx, id: next, })
  } else {
    None
  }
}

///|
/// The parent position, or `None` for the document root.
pub fn Cursor::parent(self : Cursor) -> Cursor? {
  let parent = self.ctx.tree.parent[self.id]
  if parent < 0 {
    None
  } else {
    Some({ ctx: self.ctx, id: parent, })
  }
}

///|
/// The element's qualified name, with its namespace prefix if it has one.
pub fn Element::name(self : Element) -> String {
  self.ctx.tree.names.get(self.ctx.tree.name[self.id])
}

///|
/// The namespace prefix, or `""` when the name is unprefixed.
pub fn Element::prefix(self : Element) -> String {
  let name = self.name()
  let at = colon_at(name)
  if at == -1 {
    ""
  } else {
    @internal.slice(name, 0, at)
  }
}

///|
/// The local part of the name, without any prefix.
pub fn Element::local_name(self : Element) -> String {
  let name = self.name()
  let at = colon_at(name)
  if at == -1 {
    name
  } else {
    @internal.slice(name, at + 1, name.length())
  }
}

///|
/// The namespace URI the element's prefix is bound to, or `None`.
///
/// An unprefixed element resolves through the default namespace; when no
/// declaration is in scope it has no namespace.
pub fn Element::namespace_uri(self : Element) -> String? {
  @internal.namespace_uri(self.ctx.tree, self.id, self.prefix())
}

///|
/// The namespace URI of one of the element's attributes, or `None`.
///
/// Unprefixed attributes are in no namespace, as XML requires.
pub fn Element::attr_namespace_uri(self : Element, name : String) -> String? {
  let at = colon_at(name)
  if at == -1 {
    None
  } else {
    @internal.namespace_uri(
      self.ctx.tree,
      self.id,
      @internal.slice(name, 0, at),
    )
  }
}

///|
/// The element's attributes as a read-only view.
pub fn Element::attributes(self : Element) -> Attributes {
  { pairs: @internal.pairs(self.ctx.tree, self.id), }
}

///|
/// The value of one attribute, matched exactly, or `None`.
pub fn Element::get_attr(self : Element, name : String) -> String? {
  @internal.attribute(self.ctx.tree, self.id, name)
}

///|
/// Whether the attribute is present, matched exactly.
pub fn Element::has_attr(self : Element, name : String) -> Bool {
  self.get_attr(name) is Some(_)
}

///|
/// The number of attributes.
pub fn Attributes::length(self : Attributes) -> Int32 {
  self.pairs.length() / 2
}

///|
/// Whether the element has no attributes.
pub fn Attributes::is_empty(self : Attributes) -> Bool {
  self.pairs.is_empty()
}

///|
/// The decoded value of an attribute, or `None` when absent.
pub fn Attributes::get(self : Attributes, name : String) -> String? {
  let at = @internal.find_pair(self.pairs, name)
  if at == -1 {
    None
  } else {
    Some(self.pairs[at + 1])
  }
}

///|
/// Whether the attribute is present.
pub fn Attributes::has(self : Attributes, name : String) -> Bool {
  @internal.find_pair(self.pairs, name) != -1
}

///|
/// Call `visit` with every attribute name and value, in source order.
pub fn Attributes::each(
  self : Attributes,
  visit : (String, String) -> Unit,
) -> Unit {
  let mut i = 0
  while i < self.pairs.length() {
    visit(self.pairs[i], self.pairs[i + 1])
    i += 2
  }
}

///|
/// An independent, mutable copy of the attributes as a map.
pub fn Attributes::to_map(self : Attributes) -> Map[String, String] {
  let output : Map[String, String] = Map([])
  let mut i = 0
  while i < self.pairs.length() {
    output[self.pairs[i]] = self.pairs[i + 1]
    i += 2
  }
  output
}

///|
pub impl Eq for Attributes with fn equal(self, other) {
  self.pairs == other.pairs
}

///|
pub impl Debug for Attributes with fn to_repr(self) {
  Repr::Repr("Attributes(\{self.length()})")
}

///|
/// The element's direct children.
pub fn Element::children(self : Element) -> Array[Node] {
  children(self.ctx, self.id)
}

///|
/// The element's direct child elements.
pub fn Element::elements(self : Element) -> Array[Element] {
  let output : Array[Element] = []
  let tree = self.ctx.tree
  let stop = tree.stop[self.id]
  let mut current = self.id + 1
  while current < stop {
    if tree.kind[current] == @internal.Kind::Element {
      output.push({ ctx: self.ctx, id: current, })
    }
    current = tree.stop[current]
  }
  output
}

///|
/// A cursor at this element.
pub fn Element::cursor(self : Element) -> Cursor {
  { ctx: self.ctx, id: self.id, }
}

///|
/// Visit every descendant of this element, the element itself excluded.
pub fn Element::walk(self : Element, visit : (Cursor) -> Unit) -> Unit {
  walk_nodes(self.ctx, self.id, visit)
}

///|
/// The first descendant element whose name matches `query`.
pub fn Element::find(self : Element, query : String) -> Element? {
  let tree = self.ctx.tree
  let mut current = self.id + 1
  let stop = tree.stop[self.id]
  while current < stop {
    if tree.kind[current] == @internal.Kind::Element &&
      name_matches(tree.names.get(tree.name[current]), query) {
      return Some({ ctx: self.ctx, id: current, })
    }
    current += 1
  }
  None
}

///|
/// Every descendant element whose name matches `query`, in document order.
pub fn Element::all(self : Element, query : String) -> Array[Element] {
  let output : Array[Element] = []
  let tree = self.ctx.tree
  let stop = tree.stop[self.id]
  let mut current = self.id + 1
  while current < stop {
    if tree.kind[current] == @internal.Kind::Element &&
      name_matches(tree.names.get(tree.name[current]), query) {
      output.push({ ctx: self.ctx, id: current, })
    }
    current += 1
  }
  output
}

///|
/// The decoded text of all descendant text and CDATA nodes, concatenated.
pub fn Element::text(self : Element) -> String {
  @internal.text(self.ctx.tree, self.id)
}

///|
/// The raw source between this element's open and close tags.
pub fn Element::inner(self : Element) -> String {
  @internal.slice(
    self.ctx.tree.source,
    self.ctx.tree.from[self.id],
    self.ctx.tree.to[self.id],
  )
}

///|
/// Whether the element was written as `<name/>`.
pub fn Element::is_empty_element(self : Element) -> Bool {
  let tree = self.ctx.tree
  tree.end[self.id] - 2 >= tree.start[self.id] &&
  tree.source.unsafe_get(tree.end[self.id] - 2).to_int() == 47
}

///|
/// The offset where the element's markup starts.
pub fn Element::start(self : Element) -> Int32 {
  self.ctx.tree.start[self.id]
}

///|
/// The offset just past the element's markup.
pub fn Element::end(self : Element) -> Int32 {
  self.ctx.tree.end[self.id]
}

///|
/// The element's source text, from `<` to the end of its close tag.
pub fn Element::stringify(self : Element) -> String {
  @internal.slice(self.ctx.tree.source, self.start(), self.end())
}

///|
pub impl Debug for Element with fn to_repr(self) {
  Repr::Repr("Element(\{self.name()}, offsets=\{self.start()}..\{self.end()})")
}

///|
/// The decoded text of a text node.
pub fn Text::value(self : Text) -> String {
  @internal.value(self.ctx.tree, self.id)
}

///|
/// The raw content of a text node, before entity decoding.
pub fn Text::raw(self : Text) -> String {
  @internal.slice(
    self.ctx.tree.source,
    self.ctx.tree.from[self.id],
    self.ctx.tree.to[self.id],
  )
}

///|
/// The offset where the node starts.
pub fn Text::start(self : Text) -> Int32 {
  self.ctx.tree.from[self.id]
}

///|
/// The offset where the node ends.
pub fn Text::end(self : Text) -> Int32 {
  self.ctx.tree.to[self.id]
}

///|
/// The decoded content of a CDATA section.
pub fn CData::value(self : CData) -> String {
  @internal.value(self.ctx.tree, self.id)
}

///|
/// The offset where the node starts.
pub fn CData::start(self : CData) -> Int32 {
  self.ctx.tree.start[self.id]
}

///|
/// The offset where the node ends.
pub fn CData::end(self : CData) -> Int32 {
  self.ctx.tree.end[self.id]
}

///|
/// The content of a comment, without the `<!--` and `-->` delimiters.
pub fn Comment::value(self : Comment) -> String {
  @internal.value(self.ctx.tree, self.id)
}

///|
/// The offset where the node starts.
pub fn Comment::start(self : Comment) -> Int32 {
  self.ctx.tree.start[self.id]
}

///|
/// The offset where the node ends.
pub fn Comment::end(self : Comment) -> Int32 {
  self.ctx.tree.end[self.id]
}

///|
/// The target of a processing instruction, e.g. `xml` for the declaration.
pub fn PI::target(self : PI) -> String {
  @internal.target(self.ctx.tree, self.id)
}

///|
/// The data of a processing instruction, without the leading whitespace.
pub fn PI::data(self : PI) -> String {
  @internal.data(self.ctx.tree, self.id)
}

///|
/// The offset where the node starts.
pub fn PI::start(self : PI) -> Int32 {
  self.ctx.tree.start[self.id]
}

///|
/// The offset where the node ends.
pub fn PI::end(self : PI) -> Int32 {
  self.ctx.tree.end[self.id]
}

///|
/// The declaration's text between `<!DOCTYPE` and `>`, without the leading
/// whitespace.
pub fn DocType::value(self : DocType) -> String {
  let raw = @internal.value(self.ctx.tree, self.id)
  let mut start = 0
  while start < raw.length() &&
        @internal.is_space(raw.unsafe_get(start).to_int()) {
    start += 1
  }
  if start == 0 {
    raw
  } else {
    @internal.slice(raw, start, raw.length())
  }
}

///|
/// The offset where the node starts.
pub fn DocType::start(self : DocType) -> Int32 {
  self.ctx.tree.start[self.id]
}

///|
/// The offset where the node ends.
pub fn DocType::end(self : DocType) -> Int32 {
  self.ctx.tree.end[self.id]
}

///|
/// The offset where the node starts.
pub fn Node::start(self : Node) -> Int32 {
  match self {
    Element(node) => node.start()
    Text(node) => node.start()
    CData(node) => node.start()
    Comment(node) => node.start()
    PI(node) => node.start()
    DocType(node) => node.start()
  }
}

///|
/// The offset where the node ends.
pub fn Node::end(self : Node) -> Int32 {
  match self {
    Element(node) => node.end()
    Text(node) => node.end()
    CData(node) => node.end()
    Comment(node) => node.end()
    PI(node) => node.end()
    DocType(node) => node.end()
  }
}

///|
/// The node's source text.
pub fn Node::stringify(self : Node) -> String {
  let (ctx, start, end) = match self {
    Element(node) => (node.ctx, node.start(), node.end())
    Text(node) => (node.ctx, node.start(), node.end())
    CData(node) => (node.ctx, node.start(), node.end())
    Comment(node) => (node.ctx, node.start(), node.end())
    PI(node) => (node.ctx, node.start(), node.end())
    DocType(node) => (node.ctx, node.start(), node.end())
  }
  @internal.slice(ctx.tree.source, start, end)
}
