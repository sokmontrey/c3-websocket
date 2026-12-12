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
}

faultdef SERVER_CREATE_FAILED;

fn Server*? create(int port, OnOpenFn on_open, OnMessageFn on_message, OnCloseFn on_close, Allocator allocator) {
    Server* server = mem::new(Server, {
        .port       = port,
        .on_open    = on_open,
        .on_message = on_message,
        .on_close   = on_close,
    });

    if (server == null) {
        return SERVER_CREATE_FAILED~;
    }

    if (catch err = server.lock.init()) {
        mem::free(server);
        return err~;
    }

    server.connections.init(allocator);
    return server;
}

fn bool Server.remove_conn(&self, Conn* conn) {
    self.lock.lock();
    defer self.lock.unlock();
    io::printf("Connection removed\n");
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
    // next, let's say that each conn are being destroy one by one and removed
    //      from the connections list (assuming all of their thread and all
    //      successfully stopped), would there be a more effecient way to do
    //      this without having to deal with lock multiple times? or potentially
    //      dealing with the list having to reallocate memory to move the remaining conns?
    self.connections.free();
    self.lock.destroy();
    mem::free(self);
    // TODO: do i also have to deal with allocator?
}

fn void Server.run(&self) {
    TcpServerSocket server = tcp::listen("0.0.0.0", self.port, 16, REUSEADDR)!!;
    io::printf("Server listening on port %d \n", self.port);

    while (true) {
        TcpSocket? socket = tcp::accept(&server);
        if (catch socket) {
            io::eprintf("There's an error while accepting socket connections");
            continue;
        }

        Conn*? conn = conn::create(socket, self);
        if (catch conn) {
            io::eprintf("Failed to create connection\n");
            continue;
        }

        self.add_conn(conn);
        if (catch conn.start()) {
            conn.close();
            continue;
        }
    }
}
