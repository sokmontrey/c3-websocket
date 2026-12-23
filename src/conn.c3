module conn;

import std::io;
import std::net::tcp;
import std::core::string;
import std::collections::map;
import handshake;
import std::thread;
import server;
import std::collections::list;
import in_buffer;
import frame;

const usz MAX_HANDSHAKE_BUFFER = 8 * 1024;
const usz MAX_TOTAL_BUFFER = 64 * 1024;
const usz MAX_OPEN_BUFFER = MAX_TOTAL_BUFFER;

enum ConnState {
    HANDSHAKE,
    OPEN,
    CLOSING,
    CLOSED,
}

struct Conn {
    Server* server;
    ConnState state;
    TcpSocket socket;
    InBuffer buffer;
    Allocator allocator;
}

faultdef CONN_CREATE_FAILED;

fn Conn*? create(TcpSocket socket, Server* server, Allocator allocator) {
    Conn* new_conn = alloc::new(allocator, Conn, {
        .server             = server,
        .state              = ConnState.HANDSHAKE,
        .socket             = socket,
        .buffer             = in_buffer::create(MAX_TOTAL_BUFFER, allocator),
        .allocator          = allocator,
    });
    if (new_conn == null) {
        io::eprintf("Failed to allocate memory for conn\n");
        return CONN_CREATE_FAILED~;
    }
    return new_conn;
}

fn void Conn.destroy(&self) {
    self.server.remove_conn(self);
    (void)self.socket.close();
    self.buffer.free(self.allocator);
    alloc::free(self.allocator, self);
}

fn int _start(void* arg) {
    Conn* conn = (Conn*)arg;
    defer conn.destroy();
    @pool_init(conn.allocator, 256 * 1024) { // is the unit kb or byte?
        conn.run();
        return 0;
    };
}

faultdef CONN_UNABLE_TO_CREATE_THREAD;

fn void? Conn.shutdown_socket(&self) {
    return self.socket.shutdown(SocketShutdownHow.BOTH);
}

fn void? Conn.start(&self) {
    Thread t;
    if (catch t.create(&_start, self)) {
        io::eprintf("Failed to create thread for client loop\n");
        return CONN_UNABLE_TO_CREATE_THREAD~; // the ownership hasn't been transfered to start yet. server still own the conn
    }

    if (catch t.detach()) {
        io::eprintf("Failed to detach thread for client loop\n");
        return;
    }
}

fn void Conn.send_error(&error) {
    // TODO: figureout the error shape
}

fn void? Conn.send(&self, char[] data) {
    return (void)self.socket.write(data);
}

fn void Conn.run(&self) {
    if (catch err = self.run_handshake()) {
        switch (err) {
        }
    }
}

faultdef
    HANDSHAKE_FAIL_TO_READ_STREAM,
    HANDSHAKE_CLIENT_CLOSE,
    HANDSHAKE_LIMIT_REACHED,
    HANDSHAKE_FAIL_TO_PARSE_HEADER,
    HANDSHAKE_INVALID_HEADER,
    HANDSHAKE_FAIL_TO_SEND_101;

fn void? Conn.run_handshake(&self) {
    char[1024] temp_buffer;
    while (true) {
        sz? n = self.socket.read(temp_buffer[..]);
        if (catch n) return HANDSHAKE_FAIL_TO_READ_STREAM~;
        if (n == 0) return HANDSHAKE_CLIENT_CLOSE~;

        if (self.buffer.len + (usz)n >= MAX_HANDSHAKE_BUFFER) {
            return HANDSHAKE_LIMIT_REACHED~;
        }

        if (catch self.buffer.add(temp_buffer[:n])) {
            return HANDSHAKE_LIMIT_REACHED~;
        }

        usz? header_size = handshake::check_blank_line(self.buffer.unread());
        if (catch header_size) {
            continue;
        }

        @pool() {
            char[]? raw_header = self.buffer.tconsume(header_size);
            if (catch raw_header) {
                return HANDSHAKE_FAIL_TO_PARSE_HEADER~;
            }

            InHeader? parsed_header = handshake::parse((String)raw_header[..]);
            if (catch parsed_header) {
                // invalid method, websocket client key, version, etc
                return HANDSHAKE_INVALID_HEADER~;
            }

            String client_key = parsed_header.websocket_client_key;
            String response_key = handshake::tmake_accept(client_key);

            if (catch self.send(handshake::tmake_101(response_key))) {
                return HANDSHAKE_FAIL_TO_SEND_101~;
            }

            return;
        };
    }
}

fn void? Conn.run_open(&self) {
    while(true) {
        Frame? frame = self._run_frame_loop();
        if (catch err = frame) {
            return err~;
        }
    }
}

faultdef
    FRAME_LOOP_FAILED,
    FRAME_LIMIT_REACHED,
    FRAME_FAIL_TO_READ_STREAM,
    FRAME_CLIENT_CLOSED;

fn Frame? Conn._run_frame_loop(&self) {
    char[1024] temp_buffer;

    while (true) {
        sz? n = self.socket.read(temp_buffer[..]);
        if (catch n) return FRAME_FAIL_TO_READ_STREAM~;
        if (n == 0) return FRAME_CLIENT_CLOSED~;

        if (self.buffer.len + (usz)n >= MAX_OPEN_BUFFER) {
            return FRAME_LIMIT_REACHED~;
        }

        if (catch self.buffer.add(temp_buffer[:n])) {
            return FRAME_FAIL_TO_READ_STREAM~;
        }

        // are we going to have problem since the frame bytes is just a view? and we're consuming the buffer after?
        ParseResult result = frame::parse_frame(self.buffer.unread());
        switch (result.status) {
            case frame::ParseStatus.NEED_MORE:
                continue;
            case frame::ParseStatus.ERROR:
                return FRAME_LOOP_FAILED~;
            case frame::ParseStatus.OK:
                char[]? payload = self.buffer.tcreate_copy(result.payload_start, result.payload_len);
                if (catch payload) {
                    return FRAME_LOOP_FAILED~;
                }
                if (catch self.buffer.trim(result.total_consumed)) {
                    return FRAME_LOOP_FAILED~;
                }
                frame::apply_unmask(payload, result.mask_key);
                return frame::create(result.fin, result.opcode, payload); // is the payload a pointer in frame that will get copy by value when return while the value stays?
        }
    }
}
