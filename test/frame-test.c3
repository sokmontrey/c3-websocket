import std::io;
import frame;

fn void test_frame_parse_ideal() @test {
    char[] buffer = {0x81, 0x85, 0x37, 0xfa, 0x21, 0x3d, 0x7f, 0x9f, 0x4d, 0x51, 0x58};
    ParseResult parsed = frame::parse_frame(buffer);
    assert((String)parsed.frame.payload[..] == "Hello");
}

fn void test_frame_parse_incomplete_buffer() @test {
    char[] buffer = { 0xff };
    ParseResult parsed = frame::parse_frame(buffer);
    assert(parsed.status == NEED_MORE);
}

fn void test_frame_encode_ideal_no_mask() @test {
    const String PAYLOAD = "Hello";
    char[PAYLOAD.len + 10] out;
    usz len = frame::encode_frame(&out, 0x1, PAYLOAD);
    assert(PAYLOAD.len + 2 == len);
}
