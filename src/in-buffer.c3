module in_buffer;

struct InBuffer {
    char[] data;
    usz len;
    usz cap;
}

faultdef BUFFER_FULL;

fn InBuffer create(usz cap, Allocator allocator) {
    return {
        .data = alloc::new_array(allocator, char, (sz)cap),
        .len = 0,
        .cap = cap,
    };
}

fn void InBuffer.free(&self, Allocator allocator) {
    alloc::free(allocator, self.data);
}

fn void? InBuffer.add(&self, char[] bytes) {
    if (self.len + bytes.len > self.data.len) return BUFFER_FULL~;
    self.data[self.len:bytes.len] = bytes[..];
    self.len += bytes.len;
}

fn char[] InBuffer.unread(&self) {
    return self.data[:self.len];
}

faultdef BUFFER_INSUFFICIENT_DATA;

fn char[]? InBuffer.tconsume(&self, usz n) {
    return self.consume(n, tmem);
}

fn char[]? InBuffer.consume(&self, usz n, Allocator allocator) {
    // if (n > self.len) return BUFFER_INSUFFICIENT_DATA~;
    // char[] out = alloc::new_array(allocator, char, (sz)n);
    // usz rest = self.len - n;
    // mem::copy(out.ptr, self.data.ptr, (sz)n);
    // mem::move(self.data.ptr, self.data.ptr + n, (sz)rest);
    // self.len = rest;
    char[]? out = self.create_copy(0, n, allocator);
    if (catch err = out) return err~;
    if (catch err = self.trim(n)) return err~;
    return out;
}

fn char[]? InBuffer.create_copy(&self, usz start, usz n, Allocator allocator) {
    if (start + n > self.len) return BUFFER_INSUFFICIENT_DATA~;
    char[] out = alloc::new_array(allocator, char, (sz)n);
    mem::copy(out.ptr, self.data.ptr + start, (sz)n);
    return out;
}

fn char[]? InBuffer.tcreate_copy(&self, usz start, usz n) {
    return self.create_copy(start, n, tmem);
}


fn void? InBuffer.trim(&self, usz n) {
    if (n > self.len) return BUFFER_INSUFFICIENT_DATA~;
    mem::move(self.data.ptr, self.data.ptr + n, (sz)(self.len - n));
    self.len -= n;
}
