import { BitArray$BitArray } from "./gleam.mjs"
import { BinarySplit$NoMatch, BinarySplit$Split } from "./gleam/http.mjs"

export function compile(delimiter) {
  return delimiter.rawBuffer
}

export function splitBinaryOnce(data, pattern) {
  return split(data, pattern, 0, pattern.length)
}

export function splitBefore(data, pattern, start) {
  return split(data, pattern, start, 0)
}

function split(data, pattern, start, skip) {
  const bytes = data.bitOffset === 0 ? data.rawBuffer : null
  if (bytes && pattern.length === 1) {
    return splitAt(data, bytes.indexOf(pattern[0], start), skip)
  }
  // On engines with the Buffer global defined, a native function exists.
  if (bytes && typeof Buffer !== "undefined") {
    return splitAt(data, Buffer.prototype.indexOf.call(bytes, pattern, start), skip)
  }

  const last = data.byteSize - pattern.length
  let i = nextByte(data, pattern[0], start)
  while (i >= 0 && i <= last) {
    if (matchesRest(data, pattern, i)) {
      return splitAt(data, i, skip)
    }

    i = nextByte(data, pattern[0], i + 1)
  }
  return BinarySplit$NoMatch()
}

function nextByte(data, byte, start) {
  if (data.bitOffset === 0) return data.rawBuffer.indexOf(byte, start)
  while (start < data.byteSize && data.byteAt(start) !== byte) start++
  return start
}

function matchesRest(data, pattern, index) {
  for (let i = 1; i < pattern.length; i++) {
    if (data.byteAt(index + i) !== pattern[i]) return false
  }
  return true
}

function splitAt(data, index, skip) {
  if (index < 0) return BinarySplit$NoMatch()
  const { rawBuffer, bitOffset, bitSize } = data
  // An unaligned prefix extends into the next byte.
  const end = bitOffset === 0 ? index : index + 1
  const start = index + skip
  return BinarySplit$Split(
    BitArray$BitArray(rawBuffer.subarray(0, end), index * 8, bitOffset),
    BitArray$BitArray(rawBuffer.subarray(start), bitSize - start * 8, bitOffset),
  )
}
