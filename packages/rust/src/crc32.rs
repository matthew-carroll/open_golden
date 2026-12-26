//! IEEE 802.3 / ISO 3309 CRC-32 implementation used by PNG chunks.

const CRC32_TABLE: [u32; 256] = {
    let mut table = [0u32; 256];
    let mut i = 0usize;
    while i < 256 {
        let mut crc = i as u32;
        let mut bit = 0;
        while bit < 8 {
            if (crc & 1) != 0 {
                crc = (crc >> 1) ^ 0xEDB8_8320;
            } else {
                crc >>= 1;
            }
            bit += 1;
        }
        table[i] = crc;
        i += 1;
    }
    table
};

/// Updates a running CRC-32 state with `data`.
pub(crate) fn update_crc32(mut crc: u32, data: &[u8]) -> u32 {
    for &byte in data {
        let idx = ((crc ^ u32::from(byte)) & 0xFF) as usize;
        crc = (crc >> 8) ^ CRC32_TABLE[idx];
    }
    crc
}

/// Computes the IEEE 802.3 / ISO 3309 CRC-32 over `data`.
pub(crate) fn compute_crc32(data: &[u8]) -> u32 {
    update_crc32(0xFFFF_FFFF, data) ^ 0xFFFF_FFFF
}

/// Computes the PNG chunk CRC-32 over `chunk_type || data`.
pub(crate) fn compute_chunk_crc32(chunk_type: &[u8; 4], data: &[u8]) -> u32 {
    let crc = update_crc32(0xFFFF_FFFF, chunk_type);
    update_crc32(crc, data) ^ 0xFFFF_FFFF
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn standard_check_vector() {
        assert_eq!(compute_crc32(b"123456789"), 0xCBF4_3926);
    }

    #[test]
    fn iend_chunk_crc() {
        assert_eq!(compute_chunk_crc32(b"IEND", &[]), 0xAE42_6082);
    }
}
