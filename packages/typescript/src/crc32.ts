/**
 * Precomputed IEEE 802.3 / ISO 3309 CRC-32 lookup table (polynomial 0xEDB88320).
 */
const CRC32_TABLE: Uint32Array = buildCrc32Table();

function buildCrc32Table(): Uint32Array {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      if ((c & 1) !== 0) {
        c = 0xedb88320 ^ (c >>> 1);
      } else {
        c = c >>> 1;
      }
    }
    table[n] = c >>> 0;
  }
  return table;
}

/**
 * Computes the ISO 3309 / IEEE 802.3 CRC-32 over `bytes[start..end)`.
 */
export function computeCrc32(
  bytes: Uint8Array,
  start = 0,
  end = bytes.byteLength,
): number {
  let crc = 0xffffffff;
  for (let i = start; i < end; i++) {
    crc = CRC32_TABLE[(crc ^ bytes[i]!) & 0xff]! ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}

/**
 * Computes the CRC-32 of a PNG chunk's 4-byte `chunkType` followed by `chunkData`.
 */
export function computeChunkCrc32(
  chunkType: Uint8Array,
  chunkData: Uint8Array,
): number {
  let crc = 0xffffffff;
  for (let i = 0; i < chunkType.byteLength; i++) {
    crc = CRC32_TABLE[(crc ^ chunkType[i]!) & 0xff]! ^ (crc >>> 8);
  }
  for (let i = 0; i < chunkData.byteLength; i++) {
    crc = CRC32_TABLE[(crc ^ chunkData[i]!) & 0xff]! ^ (crc >>> 8);
  }
  return (crc ^ 0xffffffff) >>> 0;
}
