module handshake;

import std::io;
import std::core::string;
import std::hash::sha1;
import std::encoding::base64;
import std::collections::map;

const String WEBSOCKET_CLIENT_KEY_CHECK = "sec-websocket-key";
const String WEBSOCKET_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";

enum HeaderState {
    WAIT_HEADERS,
    VALIDATE,
    SEND_101,
    SEND_ERROR,
    TO_OPEN,
    TO_CLOSED,
}

faultdef
    INVALID_HEADER,
    NO_WEBSOCKET_KEY,
    INVALID_WEBSOCKET_KEY;

struct InHeader {
    // TODO: Add method, version, etc
    String websocket_client_key;
}

fn InHeader? parse(char[] raw_header) {
    @pool() {
        String raw_header_str = (String)raw_header[..]; 
        HashMap{String, String} map;
        map.tinit();

        String[] lines = raw_header_str.tsplit("\r\n");
        foreach (i, String line : lines) {
            if (i == 0) continue;
            if (!line.len) continue;

            sz? colon_index = line.index_of_char(':');
            if (catch colon_index) {
                continue;
            }
            if (colon_index < 1 || colon_index == line.len-1) {
                continue;
            }

            String key = line[:colon_index].trim().to_lower_tcopy();
            String value = line[colon_index+1..].trim();

            if (map.has_key(key)) {
                return INVALID_HEADER~;
            }

            map[key] = value;
        }

        String? client_key = map[WEBSOCKET_CLIENT_KEY_CHECK];
        if (catch client_key) return NO_WEBSOCKET_KEY~;
        if (!client_key.len) return INVALID_WEBSOCKET_KEY~;

        return {
            .websocket_client_key = client_key, 
        };
    };
}

faultdef HEADER_NO_BLANK_LINE;

fn usz? check_blank_line(char[] buffer) {
    if (buffer.len < 4)  return HEADER_NO_BLANK_LINE~;
    for (usz i=0; i+4 <= buffer.len; i++) {
        if (buffer[i] == '\r' &&
            buffer[i+1] == '\n' &&
            buffer[i+2] == '\r' &&
            buffer[i+3] == '\n'
        ) {
            return (usz)(i + 4);
        }
    }
    return HEADER_NO_BLANK_LINE~;
}

fn String tmake_accept(String client_key) {
    String joined = client_key.tconcat(WEBSOCKET_GUID);
    char[20] digest = sha1::hash(joined);
    return base64::tencode(digest[..]);
}

fn String tmake_101(String response_key) {
    DString response;
    response.append("HTTP/1.1 101 Switching Protocols\r\n");
    response.append("Upgrade: websocket\r\n");
    response.append("Connection: Upgrade\r\n");
    response.appendf("Sec-WebSocket-Accept: %s\r\n", response_key);
    response.append("\r\n");
    return response.str_view();
}
