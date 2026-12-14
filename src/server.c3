module server;

import conn;
import std::net::tcp;
import std::io;
import std::thread;
import std::collections::list;

alias OnOpenFn = fn void(conn::Conn* c);
alias OnMessageFn = fn void(conn::Conn* c, bool is_text, char[] data);
alias OnCloseFn = fn void(conn::Conn* c);

struct Server {
    Mutex lock;
    int port;
    OnOpenFn on_open;
    OnMessageFn on_message;
    OnCloseFn on_close;
    List {Conn*} connections;
    Allocator allocator;
}

faultdef SERVER_CREATE_FAILED;

fn Server*? create(int port, OnOpenFn on_open, OnMessageFn on_message, OnCloseFn on_close, Allocator allocator) {
    Server* server = alloc::new(allocator, Server, { // i have to change this too.
        .port       = port,
        .on_open    = on_open,
        .on_message = on_message,
        .on_close   = on_close,
        .allocator  = allocator,
    });

    if (server == null) {
        return SERVER_CREATE_FAILED~;
    }

    if (catch err = server.lock.init()) {
        alloc::free(allocator, server);
        return err~;
    }

    server.connections.init(allocator);
    return server;
}

fn bool Server.remove_conn(&self, Conn* conn) {
    io::printf("Connection removed\n");
    self.lock.lock();
    defer self.lock.unlock();
    return self.connections.remove_first_item(conn);
}

fn void Server.add_conn(&self, Conn* conn) {
    io::printf("Connection added\n");
    self.lock.@in_lock() {
        self.connections.push(conn);
    };
}

fn void Server.destroy(&self) {
    // IGNORE: WHAT IF A LANGUAGE FEATURE THAT LET YOU KNOW IF A POINTER
    //      IS LEFT UNFREED?
    // BUT ALL CONN MUST BE DESTROYED FIRST. how?
    // foreach (conn : self.connections) {
    //     conn.destroy(); // TODO: also have to deal with closing the thread
    // }
    self.lock.@in_lock() {
        foreach (conn : self.connections) {
            // fail shutdown = socket is probably disconnected
            (void)conn.shutdown_socket();
        }
    };
    // ONLY SAFE WHEN CONNS.len == 0
    // How to check? not sure
    self.connections.free();
    self.lock.destroy();
    alloc::free(self.allocator, self);
}

fn void Server.run(&self) {
    TcpServerSocket server = tcp::listen("0.0.0.0", self.port, 16, REUSEADDR)!!;
    io::printf("Server listening on port %d \n", self.port);

    while (true) {
        TcpSocket? socket = tcp::accept(&server);
        if (catch socket) {
            io::eprintf("There's an error while accepting socket connections\n");
            continue;
        }

        Conn*? conn = conn::create(socket, self, self.allocator);
        if (catch conn) {
            (void)socket.close();
            io::eprintf("Failed to create connection\n");
            continue;
        }

        self.add_conn(conn);
        if (catch conn.start()) {
            conn.destroy();
            continue;
        }
    }
}
