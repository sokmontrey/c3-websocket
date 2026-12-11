#!/bin/sh
# Send a WebSocket handshake (HTTP Upgrade) request to a server.
# Defaults: host=127.0.0.1 port=9001 path=/

HOST="${1:-127.0.0.1}"
PORT="${2:-9001}"
PATH_="${3:-/}"

# Generate a valid 16-byte base64 Sec-WebSocket-Key.
KEY="$(openssl rand -base64 16)"

printf 'Sending WebSocket handshake to %s:%s%s\n' "$HOST" "$PORT" "$PATH_"
printf 'Sec-WebSocket-Key: %s\n' "$KEY"

# Build and send the HTTP Upgrade request, then wait briefly for a reply.
{
    printf 'GET %s HTTP/1.1\r\n' "$PATH_"
    printf 'Host: %s:%s\r\n' "$HOST" "$PORT"
    printf 'Upgrade: websocket\r\n'
    printf 'Connection: Upgrade\r\n'
    printf 'Sec-WebSocket-Key: %s\r\n' "$KEY"
    printf 'Sec-WebSocket-Version: 13\r\n'
    printf '\r\n'
} | nc -w 3 "$HOST" "$PORT"
