import handshake;
import std::io;
import std::collections::map;

fn void header_websocket_key_parse() @test {
    String buffer = "GET / HTTP/1.1\r\nHost: 127.0.0.1:9001\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n";

    InHeader? parsed_header = handshake::parse(buffer);
    if (catch parsed_header) {
        assert(false, "header::parse() should works");
    }

    String key = parsed_header.websocket_client_key;

    const String IDEAL_KEY = "dGhlIHNhbXBsZSBub25jZQ==";
    assert(key == IDEAL_KEY, "key \"%s\" does not equal to \"%s\"", key, IDEAL_KEY);
}

fn void assert_blank_line_pos(String input, sz expected) {
    sz? pos = handshake::check_blank_line(input);
    if (catch err = pos) {
        unreachable("check_blank_line(\"%s\") faulted with %s, expected %d", input, err.description, expected);
    }
    assert(pos == expected, "check_blank_line(\"%s\") = %d, expected %d", input, pos, expected);
}

fn void assert_blank_line_fault(String input, fault expected) {
    sz? pos = handshake::check_blank_line(input);
    if (catch err = pos) {
        assert(err == expected, "check_blank_line(\"%s\") faulted with %s, expected %s", input, err.description, expected.description);
        return;
    }
    unreachable("check_blank_line(\"%s\") = %d, expected fault %s", input, pos, expected.description);
}

fn void header_check_blank_line_short_buffers() @test {
    assert_blank_line_pos("", -1);
    assert_blank_line_pos("A", -1);
    assert_blank_line_pos("\r\n", -1);
    assert_blank_line_pos("A\r\n", -1);
}

fn void header_check_blank_line_found() @test {
    assert_blank_line_pos("\r\n\r\n", 4);
    assert_blank_line_pos("Host: a\r\n\r\n", 11);
    assert_blank_line_pos("A\r\n\r\nB", 5);
    assert_blank_line_fault("Host: a\r\n", handshake::HEADER_NO_BLANK_LINE);
}
