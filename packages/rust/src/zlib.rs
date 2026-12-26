//! Pure-Rust RFC 1950 (zlib) + RFC 1951 (DEFLATE) codec with bounded
//! decompression and Adler-32 verification.

use crate::error::OpenGoldenError;

const MAX_BITS: usize = 15;
const ADLER32_MOD: u32 = 65521;

const CODE_LENGTH_ORDER: [usize; 19] = [
    16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15,
];

const LEN_BASE: [usize; 29] = [
    3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131,
    163, 195, 227, 258,
];

const LEN_EXTRA: [u8; 29] = [
    0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
];

const DIST_BASE: [usize; 30] = [
    1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537,
    2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577,
];

const DIST_EXTRA: [u8; 30] = [
    0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13,
    13,
];

fn adler32(data: &[u8]) -> u32 {
    let mut s1: u32 = 1;
    let mut s2: u32 = 0;
    for chunk in data.chunks(5552) {
        for &b in chunk {
            s1 += u32::from(b);
            s2 += s1;
        }
        s1 %= ADLER32_MOD;
        s2 %= ADLER32_MOD;
    }
    (s2 << 16) | s1
}

fn err(msg: impl Into<String>) -> OpenGoldenError {
    OpenGoldenError::DecompressionError(msg.into())
}

// ---------------------------------------------------------------------------
// Decompressor (RFC 1950 zlib + RFC 1951 DEFLATE)
// ---------------------------------------------------------------------------

struct BitReader<'a> {
    data: &'a [u8],
    byte_pos: usize,
    bit_buf: u64,
    bit_count: u32,
}

impl<'a> BitReader<'a> {
    fn new(data: &'a [u8]) -> Self {
        Self {
            data,
            byte_pos: 0,
            bit_buf: 0,
            bit_count: 0,
        }
    }

    fn read_bits(&mut self, n: u32) -> Result<u32, OpenGoldenError> {
        if n == 0 {
            return Ok(0);
        }
        while self.bit_count < n {
            if self.byte_pos >= self.data.len() {
                return Err(err("Unexpected end of DEFLATE bitstream."));
            }
            self.bit_buf |= u64::from(self.data[self.byte_pos]) << self.bit_count;
            self.byte_pos += 1;
            self.bit_count += 8;
        }
        let mask = (1u64 << n) - 1;
        let value = (self.bit_buf & mask) as u32;
        self.bit_buf >>= n;
        self.bit_count -= n;
        Ok(value)
    }

    fn align_to_byte(&mut self) {
        let discard = self.bit_count % 8;
        self.bit_buf >>= discard;
        self.bit_count -= discard;
        let buffered_bytes = (self.bit_count / 8) as usize;
        self.byte_pos -= buffered_bytes;
        self.bit_buf = 0;
        self.bit_count = 0;
    }

    fn read_aligned_bytes(&mut self, n: usize) -> Result<&'a [u8], OpenGoldenError> {
        debug_assert_eq!(self.bit_count, 0);
        let end = self
            .byte_pos
            .checked_add(n)
            .ok_or_else(|| err("DEFLATE byte offset overflow."))?;
        if end > self.data.len() {
            return Err(err("Unexpected end of DEFLATE stream."));
        }
        let slice = &self.data[self.byte_pos..end];
        self.byte_pos = end;
        Ok(slice)
    }

    fn remaining_aligned(&self) -> &'a [u8] {
        debug_assert_eq!(self.bit_count, 0);
        &self.data[self.byte_pos..]
    }
}

struct HuffmanTable {
    counts: [u16; MAX_BITS + 1],
    symbols: Vec<u16>,
    max_bits: usize,
}

impl HuffmanTable {
    fn from_lengths(lengths: &[u8], allow_incomplete: bool) -> Result<Self, OpenGoldenError> {
        let mut counts = [0u16; MAX_BITS + 1];
        let mut max_bits = 0usize;
        for &len in lengths {
            let l = usize::from(len);
            if l > MAX_BITS {
                return Err(err("Huffman code length exceeds 15 bits."));
            }
            if l > 0 {
                counts[l] += 1;
                if l > max_bits {
                    max_bits = l;
                }
            }
        }

        if max_bits == 0 {
            return Ok(Self {
                counts,
                symbols: Vec::new(),
                max_bits: 0,
            });
        }

        let mut left: i32 = 1;
        for &count in &counts[1..=MAX_BITS] {
            left <<= 1;
            left -= i32::from(count);
            if left < 0 {
                return Err(err("Oversubscribed Huffman code length table."));
            }
        }
        if left > 0 && !allow_incomplete && !(max_bits == 1 && counts[1] == 1) {
            return Err(err("Incomplete Huffman code length table."));
        }

        let mut offsets = [0usize; MAX_BITS + 1];
        let mut total = 0usize;
        for len in 1..=MAX_BITS {
            offsets[len] = total;
            total += usize::from(counts[len]);
        }

        let mut symbols = vec![0u16; total];
        for (sym, &len) in lengths.iter().enumerate() {
            let l = usize::from(len);
            if l > 0 {
                symbols[offsets[l]] = sym as u16;
                offsets[l] += 1;
            }
        }

        Ok(Self {
            counts,
            symbols,
            max_bits,
        })
    }

    fn is_empty(&self) -> bool {
        self.max_bits == 0
    }

    fn decode(&self, reader: &mut BitReader<'_>) -> Result<u16, OpenGoldenError> {
        if self.max_bits == 0 {
            return Err(err("Attempted to decode from an empty Huffman table."));
        }
        let mut code: i32 = 0;
        let mut first: i32 = 0;
        let mut index: usize = 0;
        for len in 1..=self.max_bits {
            code |= reader.read_bits(1)? as i32;
            let count = i32::from(self.counts[len]);
            if code - count < first {
                return Ok(self.symbols[index + (code - first) as usize]);
            }
            index += count as usize;
            first += count;
            first <<= 1;
            code <<= 1;
        }
        Err(err("Invalid Huffman code in DEFLATE stream."))
    }
}

fn fixed_tables() -> (HuffmanTable, HuffmanTable) {
    let mut litlen = [0u8; 288];
    for len in &mut litlen[0..=143] {
        *len = 8;
    }
    for len in &mut litlen[144..=255] {
        *len = 9;
    }
    for len in &mut litlen[256..=279] {
        *len = 7;
    }
    for len in &mut litlen[280..=287] {
        *len = 8;
    }
    let dist = [5u8; 32];
    let litlen_table = HuffmanTable::from_lengths(&litlen, false).expect("valid fixed litlen");
    let dist_table = HuffmanTable::from_lengths(&dist, false).expect("valid fixed dist");
    (litlen_table, dist_table)
}

fn read_dynamic_tables(
    reader: &mut BitReader<'_>,
) -> Result<(HuffmanTable, HuffmanTable), OpenGoldenError> {
    let hlit = reader.read_bits(5)? as usize + 257;
    let hdist = reader.read_bits(5)? as usize + 1;
    let hclen = reader.read_bits(4)? as usize + 4;

    if hlit > 286 {
        return Err(err("Invalid HLIT count in dynamic Huffman block."));
    }
    if hdist > 32 {
        return Err(err("Invalid HDIST count in dynamic Huffman block."));
    }

    let mut cl_lengths = [0u8; 19];
    for &idx in &CODE_LENGTH_ORDER[..hclen] {
        cl_lengths[idx] = reader.read_bits(3)? as u8;
    }
    let cl_table = HuffmanTable::from_lengths(&cl_lengths, false)?;

    let total = hlit + hdist;
    let mut lengths = Vec::with_capacity(total);
    while lengths.len() < total {
        let sym = cl_table.decode(reader)?;
        match sym {
            0..=15 => lengths.push(sym as u8),
            16 => {
                let prev = *lengths
                    .last()
                    .ok_or_else(|| err("Repeat symbol 16 with no preceding code length."))?;
                let repeat = reader.read_bits(2)? as usize + 3;
                if lengths.len() + repeat > total {
                    return Err(err("Dynamic Huffman code length table overflow."));
                }
                lengths.resize(lengths.len() + repeat, prev);
            }
            17 => {
                let repeat = reader.read_bits(3)? as usize + 3;
                if lengths.len() + repeat > total {
                    return Err(err("Dynamic Huffman code length table overflow."));
                }
                lengths.resize(lengths.len() + repeat, 0);
            }
            18 => {
                let repeat = reader.read_bits(7)? as usize + 11;
                if lengths.len() + repeat > total {
                    return Err(err("Dynamic Huffman code length table overflow."));
                }
                lengths.resize(lengths.len() + repeat, 0);
            }
            _ => return Err(err("Invalid code-length symbol in dynamic Huffman header.")),
        }
    }

    if lengths[256] == 0 {
        return Err(err("Dynamic Huffman block missing end-of-block symbol."));
    }

    let litlen_table = HuffmanTable::from_lengths(&lengths[..hlit], false)?;
    let dist_table = HuffmanTable::from_lengths(&lengths[hlit..], true)?;
    Ok((litlen_table, dist_table))
}

fn decode_huffman_block(
    reader: &mut BitReader<'_>,
    litlen_table: &HuffmanTable,
    dist_table: &HuffmanTable,
    output: &mut Vec<u8>,
    max_output_bytes: usize,
) -> Result<(), OpenGoldenError> {
    loop {
        let sym = litlen_table.decode(reader)?;
        match sym {
            0..=255 => {
                if output.len() >= max_output_bytes {
                    return Err(err(format!(
                        "Decompressed \"opengolden\" payload exceeds limit of {max_output_bytes} bytes."
                    )));
                }
                output.push(sym as u8);
            }
            256 => break,
            257..=285 => {
                let len_idx = usize::from(sym - 257);
                let extra_len = reader.read_bits(u32::from(LEN_EXTRA[len_idx]))? as usize;
                let match_len = LEN_BASE[len_idx] + extra_len;

                if dist_table.is_empty() {
                    return Err(err("Back-reference encountered with empty distance table."));
                }
                let dist_sym = dist_table.decode(reader)?;
                if dist_sym > 29 {
                    return Err(err("Invalid distance symbol in DEFLATE stream."));
                }
                let dist_idx = usize::from(dist_sym);
                let extra_dist = reader.read_bits(u32::from(DIST_EXTRA[dist_idx]))? as usize;
                let distance = DIST_BASE[dist_idx] + extra_dist;

                if distance == 0 || distance > output.len() {
                    return Err(err("Invalid back-reference distance in DEFLATE stream."));
                }
                if output.len().saturating_add(match_len) > max_output_bytes {
                    return Err(err(format!(
                        "Decompressed \"opengolden\" payload exceeds limit of {max_output_bytes} bytes."
                    )));
                }
                for _ in 0..match_len {
                    let byte = output[output.len() - distance];
                    output.push(byte);
                }
            }
            _ => return Err(err("Invalid literal/length symbol in DEFLATE stream.")),
        }
    }
    Ok(())
}

/// Decompresses an RFC 1950 zlib stream with strict Adler-32 verification and
/// a hard `max_output_bytes` cap against decompression bombs.
pub(crate) fn decompress_zlib(
    input: &[u8],
    max_output_bytes: usize,
) -> Result<Vec<u8>, OpenGoldenError> {
    if max_output_bytes == 0 {
        return Err(err("max_decompressed_bytes must be >= 1."));
    }
    if input.len() < 6 {
        return Err(err("Truncated zlib stream (fewer than 6 bytes)."));
    }

    let cmf = input[0];
    let flg = input[1];
    let cm = cmf & 0x0F;
    let cinfo = cmf >> 4;
    if cm != 8 {
        return Err(err(format!(
            "Unsupported zlib compression method {cm} (expected 8 for DEFLATE)."
        )));
    }
    if cinfo > 7 {
        return Err(err(format!(
            "Invalid zlib window size info CINFO={cinfo} (must be <= 7)."
        )));
    }
    let header_check = (u16::from(cmf) << 8) | u16::from(flg);
    if header_check % 31 != 0 {
        return Err(err("Invalid zlib header FCHECK checksum."));
    }
    if (flg & 0x20) != 0 {
        return Err(err("Preset zlib dictionary (FDICT) is not supported."));
    }

    let mut reader = BitReader::new(&input[2..]);
    let mut output = Vec::new();

    loop {
        let bfinal = reader.read_bits(1)?;
        let btype = reader.read_bits(2)?;

        match btype {
            0 => {
                reader.align_to_byte();
                let header = reader.read_aligned_bytes(4)?;
                let len = u16::from_le_bytes([header[0], header[1]]);
                let nlen = u16::from_le_bytes([header[2], header[3]]);
                if len ^ nlen != 0xFFFF {
                    return Err(err("Corrupt stored DEFLATE block LEN/NLEN mismatch."));
                }
                let block_len = usize::from(len);
                if output.len().saturating_add(block_len) > max_output_bytes {
                    return Err(err(format!(
                        "Decompressed \"opengolden\" payload exceeds limit of {max_output_bytes} bytes."
                    )));
                }
                let raw = reader.read_aligned_bytes(block_len)?;
                output.extend_from_slice(raw);
            }
            1 => {
                let (litlen_table, dist_table) = fixed_tables();
                decode_huffman_block(
                    &mut reader,
                    &litlen_table,
                    &dist_table,
                    &mut output,
                    max_output_bytes,
                )?;
            }
            2 => {
                let (litlen_table, dist_table) = read_dynamic_tables(&mut reader)?;
                decode_huffman_block(
                    &mut reader,
                    &litlen_table,
                    &dist_table,
                    &mut output,
                    max_output_bytes,
                )?;
            }
            _ => return Err(err("Invalid DEFLATE block type 3.")),
        }

        if bfinal == 1 {
            break;
        }
    }

    reader.align_to_byte();
    let trailer = reader.remaining_aligned();
    if trailer.len() != 4 {
        return Err(err(format!(
            "Invalid zlib trailer: expected 4 Adler-32 bytes, found {}.",
            trailer.len()
        )));
    }

    let expected_adler = u32::from_be_bytes([trailer[0], trailer[1], trailer[2], trailer[3]]);
    let actual_adler = adler32(&output);
    if actual_adler != expected_adler {
        return Err(err(format!(
            "Zlib Adler-32 checksum mismatch: expected 0x{expected_adler:08x}, computed 0x{actual_adler:08x}."
        )));
    }

    Ok(output)
}

// ---------------------------------------------------------------------------
// Compressor (RFC 1950 zlib + RFC 1951 LZ77/Fixed-Huffman or Stored DEFLATE)
// ---------------------------------------------------------------------------

struct BitWriter {
    out: Vec<u8>,
    bit_buf: u64,
    bit_count: u32,
}

impl BitWriter {
    fn new() -> Self {
        Self {
            out: Vec::new(),
            bit_buf: 0,
            bit_count: 0,
        }
    }

    fn write_bits_lsb(&mut self, value: u32, nbits: u32) {
        if nbits == 0 {
            return;
        }
        self.bit_buf |= u64::from(value) << self.bit_count;
        self.bit_count += nbits;
        while self.bit_count >= 8 {
            self.out.push((self.bit_buf & 0xFF) as u8);
            self.bit_buf >>= 8;
            self.bit_count -= 8;
        }
    }

    fn write_bits_msb(&mut self, value: u32, nbits: u32) {
        debug_assert!(nbits > 0 && nbits <= 16);
        let reversed = value.reverse_bits() >> (32 - nbits);
        self.write_bits_lsb(reversed, nbits);
    }

    fn write_fixed_litlen(&mut self, sym: u16) {
        match sym {
            0..=143 => self.write_bits_msb(0x30 + u32::from(sym), 8),
            144..=255 => self.write_bits_msb(0x190 + u32::from(sym - 144), 9),
            256..=279 => self.write_bits_msb(u32::from(sym - 256), 7),
            280..=287 => self.write_bits_msb(0xC0 + u32::from(sym - 280), 8),
            _ => unreachable!("invalid fixed Huffman symbol"),
        }
    }

    fn finish(mut self) -> Vec<u8> {
        if self.bit_count > 0 {
            self.out.push((self.bit_buf & 0xFF) as u8);
        }
        self.out
    }
}

fn encode_length(len: usize) -> (u16, u32, u32) {
    debug_assert!((3..=258).contains(&len));
    if len == 258 {
        return (285, 0, 0);
    }
    for i in 0..28 {
        if len >= LEN_BASE[i] && len < LEN_BASE[i + 1] {
            return (
                257 + i as u16,
                (len - LEN_BASE[i]) as u32,
                u32::from(LEN_EXTRA[i]),
            );
        }
    }
    unreachable!("length out of range")
}

fn encode_distance(dist: usize) -> (u16, u32, u32) {
    debug_assert!((1..=32768).contains(&dist));
    for i in 0..30 {
        if dist >= DIST_BASE[i] && (i == 29 || dist < DIST_BASE[i + 1]) {
            return (
                i as u16,
                (dist - DIST_BASE[i]) as u32,
                u32::from(DIST_EXTRA[i]),
            );
        }
    }
    unreachable!("distance out of range")
}

fn hash3(b0: u8, b1: u8, b2: u8) -> usize {
    let v = (u32::from(b0) << 16) | (u32::from(b1) << 8) | u32::from(b2);
    ((v.wrapping_mul(0x1E35_A7BD)) >> 20) as usize
}

fn deflate_fixed_lz77(input: &[u8]) -> Vec<u8> {
    let mut writer = BitWriter::new();
    // BFINAL = 1, BTYPE = 01 (fixed Huffman)
    writer.write_bits_lsb(1, 1);
    writer.write_bits_lsb(1, 2);

    const HASH_SIZE: usize = 4096;
    const WINDOW_SIZE: usize = 32768;
    const MAX_MATCH: usize = 258;
    const NONE_POS: u32 = u32::MAX;

    let mut head = [NONE_POS; HASH_SIZE];
    let mut prev = vec![NONE_POS; input.len()];
    let mut pos = 0usize;

    while pos < input.len() {
        let mut best_len = 0usize;
        let mut best_dist = 0usize;

        if pos + 3 <= input.len() {
            let h = hash3(input[pos], input[pos + 1], input[pos + 2]);
            let mut candidate = head[h];
            prev[pos] = candidate;
            head[h] = pos as u32;

            let max_len = MAX_MATCH.min(input.len() - pos);
            let mut steps = 0usize;
            while candidate != NONE_POS && steps < 32 {
                let cpos = candidate as usize;
                let dist = pos - cpos;
                if dist > WINDOW_SIZE {
                    break;
                }
                if input[cpos + best_len] == input[pos + best_len]
                    && input[cpos] == input[pos]
                    && input[cpos + 1] == input[pos + 1]
                    && input[cpos + 2] == input[pos + 2]
                {
                    let mut mlen = 3;
                    while mlen < max_len && input[cpos + mlen] == input[pos + mlen] {
                        mlen += 1;
                    }
                    if mlen > best_len {
                        best_len = mlen;
                        best_dist = dist;
                        if best_len == max_len {
                            break;
                        }
                    }
                }
                candidate = prev[cpos];
                steps += 1;
            }
        }

        if best_len >= 3 {
            let (len_sym, len_extra, len_extra_bits) = encode_length(best_len);
            writer.write_fixed_litlen(len_sym);
            writer.write_bits_lsb(len_extra, len_extra_bits);

            let (dist_sym, dist_extra, dist_extra_bits) = encode_distance(best_dist);
            writer.write_bits_msb(u32::from(dist_sym), 5);
            writer.write_bits_lsb(dist_extra, dist_extra_bits);

            let end = pos + best_len;
            pos += 1;
            while pos < end {
                if pos + 3 <= input.len() {
                    let h = hash3(input[pos], input[pos + 1], input[pos + 2]);
                    prev[pos] = head[h];
                    head[h] = pos as u32;
                }
                pos += 1;
            }
        } else {
            writer.write_fixed_litlen(u16::from(input[pos]));
            pos += 1;
        }
    }

    // End of block (256)
    writer.write_fixed_litlen(256);
    writer.finish()
}

fn deflate_stored(input: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    if input.is_empty() {
        out.push(0x01); // BFINAL=1, BTYPE=00
        out.extend_from_slice(&0u16.to_le_bytes());
        out.extend_from_slice(&0xFFFFu16.to_le_bytes());
        return out;
    }

    let chunks: Vec<&[u8]> = input.chunks(65535).collect();
    for (idx, chunk) in chunks.iter().enumerate() {
        let is_last = idx + 1 == chunks.len();
        out.push(if is_last { 0x01 } else { 0x00 });
        let len = chunk.len() as u16;
        let nlen = !len;
        out.extend_from_slice(&len.to_le_bytes());
        out.extend_from_slice(&nlen.to_le_bytes());
        out.extend_from_slice(chunk);
    }
    out
}

/// Compresses `input` into a standard RFC 1950 zlib stream (DEFLATE + Adler-32).
pub(crate) fn compress_zlib(input: &[u8]) -> Vec<u8> {
    let fixed = deflate_fixed_lz77(input);
    let stored = deflate_stored(input);
    let deflate_bytes = if fixed.len() <= stored.len() {
        fixed
    } else {
        stored
    };

    let mut out = Vec::with_capacity(2 + deflate_bytes.len() + 4);
    // CMF = 0x78 (DEFLATE, 32 KiB window), FLG = 0x9C (default level, valid FCHECK).
    out.push(0x78);
    out.push(0x9C);
    out.extend_from_slice(&deflate_bytes);
    out.extend_from_slice(&adler32(input).to_be_bytes());
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_empty_and_repetitive_and_random_like() {
        let samples: Vec<Vec<u8>> = vec![
            Vec::new(),
            b"hello".to_vec(),
            b"{}".to_vec(),
            vec![b'A'; 8192],
            (0..=255u8).cycle().take(1024).collect(),
            b"{\"schemaVersion\":\"0.1.0\",\"sceneType\":\"golden\",\"name\":\"Test\"}".to_vec(),
        ];

        for sample in samples {
            let compressed = compress_zlib(&sample);
            let decompressed = decompress_zlib(&compressed, 1024 * 1024).unwrap();
            assert_eq!(decompressed, sample);
        }
    }

    #[test]
    fn roundtrip_large_multi_block_and_window_boundary() {
        // Compressible payload exceeding the 32 KiB LZ77 sliding window.
        let mut compressible = Vec::with_capacity(80_000);
        for i in 0..80_000usize {
            compressible.push(((i / 17) ^ (i % 13)) as u8);
        }
        let compressed = compress_zlib(&compressible);
        assert!(compressed.len() < compressible.len());
        assert_eq!(decompress_zlib(&compressed, 100_000).unwrap(), compressible);

        // Pseudo-random incompressible payload > 65535 bytes (exercises multi-block stored DEFLATE).
        let mut x: u64 = 0x9E37_79B9_7F4A_7C15;
        let mut incompressible = Vec::with_capacity(70_000);
        for _ in 0..70_000 {
            x ^= x << 13;
            x ^= x >> 7;
            x ^= x << 17;
            incompressible.push((x & 0xFF) as u8);
        }
        let compressed_incomp = compress_zlib(&incompressible);
        assert_eq!(
            decompress_zlib(&compressed_incomp, 100_000).unwrap(),
            incompressible
        );
    }

    #[test]
    fn enforces_max_decompressed_bytes() {
        let payload = vec![b'X'; 4096];
        let compressed = compress_zlib(&payload);
        assert!(compressed.len() < 128);
        let err = decompress_zlib(&compressed, 512).unwrap_err();
        assert_eq!(err.code(), crate::OpenGoldenErrorCode::DecompressionError);
    }

    #[test]
    fn rejects_corrupt_header_and_adler() {
        let mut compressed = compress_zlib(b"hello world");
        let last = compressed.len() - 1;
        compressed[last] ^= 0x01;
        assert!(decompress_zlib(&compressed, 1024).is_err());

        assert!(decompress_zlib(&[0x78, 0x00, 0x00, 0x00, 0x00, 0x00], 1024).is_err());
    }
}
