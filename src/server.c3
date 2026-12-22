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
    ConditionVariable cond;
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
    Server* server = alloc::new(allocator, Server, {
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

    if (catch err = server.cond.init()) {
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
    defer self.cond.signal();
    return self.connections.remove_first_item(conn);
}

fn void Server.add_conn(&self, Conn* conn) {
    io::printf("Connection added\n");
    self.lock.@in_lock() {
        self.connections.push(conn);
    };
}

fn void Server.destroy(&self) {
    self.lock.@in_lock() {
        foreach (conn : self.connections) {
            // fail shutdown = socket is probably already disconnected
            (void)conn.shutdown_socket();
        }
        while (self.connections.len() != 0) {
            self.cond.wait(&self.lock);
        }
        self.connections.free();
    };
    self.lock.destroy();
    self.cond.destroy();
    alloc::free(self.allocator, self);
}

fn int _listen_for_quit(void * arg) {
    TcpServerSocket* server = (TcpServerSocket*)arg;
    // listen for ctrl c somehow
    // should i be flushing or just closing the server?
    return 0;
}

fn void Server.run(&self) {
    TcpServerSocket server = tcp::listen("0.0.0.0", self.port, 16, REUSEADDR)!!;
    defer (void)server.close(); // handle all of these (void) error
    io::printf("Server listening on port %d \n", self.port);

    Thread quit_thread;
    if (catch quit_thread.create(&_listen_for_quit, &server)) {
        io::eprintf("Failed to create quit thread\n");
        return;
    }

    if (catch quit_thread.detach()) {
        io::eprintf("Failed to detach quit thread\n");
        return;
    }

    while (true) {
        TcpSocket? socket = tcp::accept(&server); // but the problem here is that server is being passed in and not a struct method like socket?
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
