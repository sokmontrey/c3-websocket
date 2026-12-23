module frame;

import std::core::mem;

const usz MAX_PAYLOAD_LENGTH = 16 * 1024;
const int MASK_LENGTH = 4;

struct Frame {
    bool fin;
    char opcode;
    char[] payload;
}

fn Frame create(bool fin, char opcode, char[] payload) {
    return {
        .fin        = fin,
        .opcode     = opcode,
        .payload    = payload,
    };
}

enum ParseStatus {
    NEED_MORE,
    OK,
    ERROR,
}

struct ParseResult {
    ParseStatus status;
    usz payload_start;
    usz payload_len;
    usz total_consumed;
    char[4] mask_key;
    bool fin;
    char opcode;
}

fn ParseResult parse_frame(char[] buffer) {
    if (buffer.len < 2) {
        return { .status = NEED_MORE };
    }

    char byte0 = buffer[0];
    char byte1 = buffer[1];

    bool fin = (byte0 & 0x80) != 0; // 1000 0000
    char rsv = byte0 & 0x70;        // 0111 0000
    char opcode = byte0 & 0x0F;
    bool is_masked = (byte1 & 0x80) != 0;
    ulong payload_len = (ulong)byte1 & 0x7F;

    usz pos = 2;

    // client to server must be masked
    if (rsv != 0 || !is_masked) {
        return { .status = ERROR };
    }

    const NEXT_2_BYTES_IS_LENGHT_CODE = 126;
    const NEXT_8_BYTES_IS_LENGHT_CODE = 127;

    if (payload_len == NEXT_2_BYTES_IS_LENGHT_CODE) {
        if (buffer.len < pos + 2) {
            return { .status = NEED_MORE };
        }
        payload_len = ((ulong)buffer[pos] << 8) | buffer[pos+1];
        pos += 2;
    } else if (payload_len == NEXT_8_BYTES_IS_LENGHT_CODE) {
        if (buffer.len < pos + 8) {
            return { .status = NEED_MORE };
        }
        payload_len = 0;
        for (usz i=0; i<8; i++) {
            payload_len = (payload_len << 8) | buffer[pos + i];
        }
        pos += 8;
    } // else payload len is 0..125

    if (payload_len > MAX_PAYLOAD_LENGTH) {
        return { .status = ERROR };
    }

    if (buffer.len < pos + MASK_LENGTH + payload_len) {
        return { .status = NEED_MORE };
    }

    char[4] mask_key = {};
    for (usz i=0; i<4; i++) {
        mask_key[i] = buffer[pos + i];
    }
    pos += 4;

    return {
        .status         = OK,
        .total_consumed       = pos + payload_len,
        .payload_start  = pos,
        .fin            = fin,
        .opcode         = opcode,
        .mask_key       = mask_key,
        .payload_len    = payload_len,
    };
}

fn void apply_unmask(char[] data, char[4] mask_key) {
    for (usz i=0; i<data.len; i++) {
        data[i] = data[i] ^ mask_key[i % 4];
    }
}

// TODO: have a Frame Out struct as the return value
// fn usz encode_frame(char[] out, char opcode, char[] payload) {
//     char fin = 0x80;
//     // TODO: implement masking function and 4 bytes mask codes if true
//     bool is_masked = false;
//     char mask = is_masked ? 0x80 : 0;
//
//     usz pos = 0;
//     out[pos++] = fin | opcode;
//
//     if (payload.len < 126) {
//         out[pos++] = mask | (char)payload.len;
//     } else if (payload.len <= 0xFFFF) {
//         out[pos++] = mask | 126;
//         out[pos++] = (char)(payload.len >> (8 * 1));
//         out[pos++] = (char)(payload.len & 0xFF);
//     } else {
//         out[pos++] = mask | 127;
//         for (int i=7; i>=0; i--) {
//             out[pos++] = (char)(payload.len >> (8 * i));
//         }
//     }
//
//     mem::copy(&out[pos], payload.ptr, payload.len);
//     return pos + payload.len;
// }
