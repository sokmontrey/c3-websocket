module frame;

import std::core::mem;

const usz MAX_PAYLOAD_LENGTH = 16 * 1024;
const int MASK_LENGTH = 4;

struct Frame {
    bool fin;
    char opcode;
    char[] payload;
}

enum ParseStatus {
    NEED_MORE,
    OK,
    ERROR,
}

struct ParseResult {
    ParseStatus status;
    usz consumed;
    Frame frame;
    // i feel like we need to fundamentally change the way frame is produce instead of doing all of these.
    // maybe remove frame from parsed result. instead, return pos and len.
    // and let the _run_frame_loop create frame from the consume instead.
    // the problem here would be the masking decoding which the parse frame already apply the unmasking to the buffer directly via pointer.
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

    char[] payload = buffer[pos:payload_len]; // violating the responsibility
    if (is_masked) {
        for (usz i=0; i<payload_len; i++) {
            payload[i] = payload[i] ^ mask_key[i % 4];
        }
    }

    return {
        .status = OK,
        .consumed = pos + payload_len,
        .frame = {
            .fin = fin,
            .opcode = opcode,
            .payload = payload,
        }
    };
}

// TODO: have a Frame Out struct as the return value
fn usz encode_frame(char[] out, char opcode, char[] payload) {
    char fin = 0x80;
    // TODO: implement masking function and 4 bytes mask codes if true
    bool is_masked = false;
    char mask = is_masked ? 0x80 : 0;

    usz pos = 0;
    out[pos++] = fin | opcode;

    if (payload.len < 126) {
        out[pos++] = mask | (char)payload.len;
    } else if (payload.len <= 0xFFFF) {
        out[pos++] = mask | 126;
        out[pos++] = (char)(payload.len >> (8 * 1));
        out[pos++] = (char)(payload.len & 0xFF);
    } else {
        out[pos++] = mask | 127;
        for (int i=7; i>=0; i--) {
            out[pos++] = (char)(payload.len >> (8 * i));
        }
    }

    mem::copy(&out[pos], payload.ptr, payload.len);
    return pos + payload.len;
}
