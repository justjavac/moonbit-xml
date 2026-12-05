// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html

name = "justjavac/xml"

version = "0.1.1"

source = "src"

readme = "README.mbt.md"

repository = "https://github.com/justjavac/moonbit-xml"

license = "MIT"

keywords = [ "xml", "parser", "dom" ]

preferred_target = "native"

supported_targets = "+all"

description = "A lossless XML parser for MoonBit with UTF-16 source offsets, compact tree storage, and lazy entity decoding. About 15x faster than Milky2018/xml on the same input"
