struct Assembler {
    bool is_active;
    bool is_text;
    char[] data;
    usz len;
    usz cap;
}

const usz MAX_MESSAGE = 1024 * 1024;
