module c3_websocket;

import conn;
import server;
import std::net::tcp;
import std::io;
import std::thread;

fn void on_open(conn::Conn* c) {
    io::printf("Connection opened\n");
}

fn void on_message(conn::Conn* c, bool is_text, char[] data) {
    io::printf("Message: %s\n", data);
}

fn void on_close(conn::Conn* c) {
    io::printf("Connection closed\n");
}

fn int main(String[] args)
{
    Server*? server = server::create(9001, &on_open, &on_message, &on_close, mem);
    defer (void)server.destroy();
    if (catch server) {
        io::eprintf("Failed to create server\n");
        return 1;
    }
    server.run();

//     server::Server sever = {
//         .port = 9001,
//         .on_open = &on_open,
//         .on_message = &on_message,
//         .on_close = &on_close,
//     };
//
//     server.run()!!;

//     Conn conn;
//     conn.init("0.0.0.0", 9001);
//
//     (void)conn.run();
//     //     sz header_end_index = header::find_header_end(buffer[:n]);
//     //     if (header_end_index != -1) {
//     //         String raw_headers = (String)buffer[:header_end_index];
//     //         // io::printf("Request from a client: \n---\n%s---\n", raw_headers);
//     //
//     //         if (try websocket_key = header::check_header(raw_headers)) {
//     //             String response_key = header::make_accept(websocket_key);
//     //
//     //             DString response;
//     //             response.append("HTTP/1.1 101 Switching Protocols\r\n");
//     //             response.append("Upgrade: websocket\r\n");
//     //             response.append("Connection: Upgrade\r\n");
//     //             response.appendf("Sec-WebSocket-Accept: %s\r\n", response_key);
//     //             response.append("\r\n\r\n");
//     //             client.write(response.str_view())!!;
//     //
//     //             // switch to frame mode
//     //         }
//     //     }
//     //
//     //     // if (n == 1 && buffer[0] == '\n') break;
//     //     // TODO: Do some
//     //     // String s = string::tformat("Msg from server: \"%s\". Size of: %d", (String)buffer[:n-1], n);
//     //     // client.write(s)!!;
//     // }
//     //

	return 0;
}
