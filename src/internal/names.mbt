///|
/// A growable open-addressed table that maps name slices to small integer ids.
///
/// XML names are case-sensitive and unbounded in variety (namespace prefixes,
/// ids, generated names), so unlike the HTML tag table this one has to grow.
/// Interning a slice never allocates unless the name is new, which keeps the
/// parser's per-tag cost to a hash and a few probes.
pub struct NameTable {
  mut slots : Array[String?]
  mut ids : Array[Int32]
  strings : Array[String]
  mut mask : Int32
  mut count : Int32
}

///|
/// The hash of a source slice.
fn hash_slice(source : String, from : Int32, to : Int32) -> Int32 {
  let mut hash = 0
  for i in from..<to {
    hash = (hash * 31 + unsafe_code_at(source, i)) & 0x7fffffff
  }
  hash
}

///|
/// Create an empty table.
pub fn NameTable::new() -> NameTable {
  let slots : Array[String?] = Array::make(64, None)
  { slots, ids: Array::make(64, 0), strings: [""], mask: 63, count: 0, }
}

///|
/// Insert every string in `names` up front.
pub fn NameTable::reserve(self : NameTable, names : Array[String]) -> Unit {
  for name in names {
    let _ = self.intern_string(name)
  }
}

///|
/// Double the table and reinsert every slot.
fn NameTable::grow(self : NameTable) -> Unit {
  let capacity = (self.mask + 1) * 2
  let slots : Array[String?] = Array::make(capacity, None)
  let ids : Array[Int32] = Array::make(capacity, 0)
  let mask = capacity - 1
  let mut index = 0
  while index <= self.mask {
    match self.slots[index] {
      Some(name) => {
        let mut at = hash_slice(name, 0, name.length()) & mask
        while slots[at] is Some(_) {
          at = (at + 1) & mask
        }
        slots[at] = Some(name)
        ids[at] = self.ids[index]
      }
      None => ()
    }
    index += 1
  }
  self.slots = slots
  self.ids = ids
  self.mask = mask
}

///|
/// Intern a source slice and return its id.
pub fn NameTable::intern(
  self : NameTable,
  source : String,
  from : Int32,
  to : Int32,
) -> Int32 {
  let mut index = hash_slice(source, from, to) & self.mask
  while true {
    match self.slots[index] {
      None => {
        let name = slice(source, from, to)
        let id = self.strings.length()
        self.strings.push(name)
        self.slots[index] = Some(name)
        self.ids[index] = id
        self.count += 1
        if self.count * 2 > self.mask + 1 {
          self.grow()
        }
        return id
      }
      Some(name) => {
        if same_bytes(source, from, to, name) {
          return self.ids[index]
        }
        index = (index + 1) & self.mask
      }
    }
  }
  0
}

///|
/// Intern a whole string and return its id.
pub fn NameTable::intern_string(self : NameTable, name : String) -> Int32 {
  self.intern(name, 0, name.length())
}

///|
/// The string for an id.
pub fn NameTable::get(self : NameTable, id : Int32) -> String {
  if id >= 0 && id < self.strings.length() {
    self.strings[id]
  } else {
    ""
  }
}
