import 'dart:typed_data';

/// Precomputed IEEE 802.3 / ISO 3309 CRC-32 lookup table (polynomial 0xEDB88320).
final Uint32List _crc32Table = _buildCrc32Table();

Uint32List _buildCrc32Table() {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      if ((c & 1) != 0) {
        c = 0xEDB88320 ^ (c >>> 1);
      } else {
        c = c >>> 1;
      }
    }
    table[n] = c;
  }
  return table;
}

/// Computes the ISO 3309 / IEEE 802.3 CRC-32 over [bytes] from [start] to [end].
int computeCrc32(List<int> bytes, [int start = 0, int? end]) {
  final stop = end ?? bytes.length;
  var crc = 0xFFFFFFFF;
  for (var i = start; i < stop; i++) {
    crc = _crc32Table[(crc ^ bytes[i]) & 0xFF] ^ (crc >>> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

/// Computes the CRC-32 of a PNG chunk's 4-byte [chunkType] followed by [chunkData].
int computeChunkCrc32(List<int> chunkType, List<int> chunkData) {
  var crc = 0xFFFFFFFF;
  for (var i = 0; i < chunkType.length; i++) {
    crc = _crc32Table[(crc ^ chunkType[i]) & 0xFF] ^ (crc >>> 8);
  }
  for (var i = 0; i < chunkData.length; i++) {
    crc = _crc32Table[(crc ^ chunkData[i]) & 0xFF] ^ (crc >>> 8);
  }
  return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
