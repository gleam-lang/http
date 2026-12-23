import { BitArray$BitArray, BitArray$BitArray$data } from "./gleam.mjs"
import { BinarySplit$NoMatch, BinarySplit$Split } from "./gleam/http.mjs"

/// Like BitArray$BitArray$data, but copies the bits into an aligned buffer
/// instead of returning invalid data.
/// See: https://github.com/gleam-lang/gleam/issues/5763
function bitArrayData(data) {
  const offset = data.bitOffset
  // guard against future breaking changes where bitOffset or rawBuffer might go away
  if (Number.isInteger(offset) && offset > 0 && offset < 8) {
    const bytes = data.rawBuffer
    if (bytes instanceof Uint8Array) return realign(bytes, offset)
  }
  // let's hope a future version without bitOffset will not require realign...
  return BitArray$BitArray$data(data)
}

function realign(bytes, offset) {
  const size = bytes.length - 1
  const output = new DataView(new ArrayBuffer(size))
  const input = new DataView(bytes.buffer, bytes.byteOffset + 1, size)

  let previous = bytes[0]
  const end = size - size % 4

  for (let i = 0; i < end; i += 4) {
    const next = input.getUint32(i)
    output.setUint32(i, (previous << (24 + offset)) | (next >>> (8 - offset)))
    previous = next
  }
  for (let i = end; i < size; i++) {
    output.setUint8(i, (bytes[i] << offset) | (bytes[i + 1] >>> (8 - offset)))
  }

  return output
}

export function compile(data) {
  const view = bitArrayData(data)
  return new Uint8Array(view.buffer, view.byteOffset, view.byteLength)
}

export function splitBinaryOnce(data, pattern) {
  return split(data, pattern, 0, pattern.length)
}

export function splitBefore(data, pattern, start) {
  return split(data, pattern, start, 0)
}

function split(data, pattern, start, skip) {
  const bytes = compile(data)
  if (pattern.length === 1) {
    return splitAt(bytes, bytes.indexOf(pattern[0], start), skip)
  }
  // On engines with the Buffer global defined, a native function exists.
  if (typeof Buffer !== "undefined") {
    return splitAt(bytes, Buffer.prototype.indexOf.call(bytes, pattern, start), skip)
  }

  const last = bytes.length - pattern.length
  let i = bytes.indexOf(pattern[0], start)
  while (i >= 0 && i <= last) {
    if (matchesRest(bytes, pattern, i)) return splitAt(bytes, i, skip)
    i = bytes.indexOf(pattern[0], i + 1)
  }
  return BinarySplit$NoMatch()
}

function matchesRest(bytes, pattern, index) {
  for (let i = 1; i < pattern.length; i++) {
    if (bytes[index + i] !== pattern[i]) return false
  }
  return true
}

function splitAt(bytes, index, skip) {
  if (index < 0) return BinarySplit$NoMatch()
  const start = index + skip
  return BinarySplit$Split(
    BitArray$BitArray(bytes.subarray(0, index), index * 8, 0),
    BitArray$BitArray(bytes.subarray(start), (bytes.length - start) * 8, 0),
  )
}
