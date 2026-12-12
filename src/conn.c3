module conn;

import std::io;
import std::net::tcp;
import std::core::string;
import std::collections::map;
import handshake;
import std::thread;
import server;

enum ConnState {
    HANDSHAKE,
    OPEN,
    CLOSING,
    CLOSED,
}

struct Conn {
    // TODO: maybe also track the thread?
    Server* server;
    ConnState state;
    TcpSocket socket;
}

faultdef CONN_CREATE_FAILED;

fn Conn*? create(TcpSocket socket, Server* server) {
    Conn* new_conn = mem::new(Conn, {
        .server = server,
        .state  = ConnState.HANDSHAKE,
        .socket = socket,
    });
    if (new_conn == null) {
        io::eprintf("Failed to allocate memory for conn\n");
        return CONN_CREATE_FAILED~;
    }
    return new_conn;
}

fn void Conn.close(&self) {
    self.server.remove_conn(self);
    (void)self.socket.close();
    mem::free(self);
}

fn int _start(void* arg) {
    Conn* conn = (Conn*)arg;
    defer conn.close();
    conn.run();
    return 0;
}

faultdef CONN_UNABLE_TO_CREATE_THREAD;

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

fn void Conn.send(&self, char[] data) {
    (void)self.socket.write(data); // TODO: handle the error properly
}

fn void Conn.run(&self) {
    char[1024] buffer;

    while (true) {
        sz? n = self.socket.read(buffer[..]);
        // TODO: what should we do in this case?
        // im just gonna close the connection for now.
        if (catch n) break;
        if (n == 0) break;

        switch(self.state) {
            case ConnState.HANDSHAKE:
                self.state = self.try_handshake(buffer[:n]);
            default:
                continue;
        }
    }
}

fn ConnState Conn.try_handshake(&self, char[] buffer) {
    @pool() {
        // if buffer size > MAX or timeout SEND_ERROR

        sz? header_size = handshake::check_blank_line(buffer);
        if (catch header_size) {
            return ConnState.HANDSHAKE;
        }

        String raw_header_str = (String)buffer[:header_size];
        InHeader? parsed_header = handshake::parse(raw_header_str);
        if (catch parsed_header) {
            return ConnState.CLOSED;
        }

        String client_key = parsed_header.websocket_client_key;
        String response_key = handshake::tmake_accept(client_key);

        self.send(handshake::tmake_101(response_key));
        return ConnState.OPEN;
    };
}
