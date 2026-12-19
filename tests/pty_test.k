static u8 t_buf[16384];
static u8 t_sink[8192];
static int t_pumps;
static int t_pumped_bytes;

void k_warn_limit(char* what) {
    print("k_limit: ");
    print(what);
    print("\n");
}

int kterm_pump() {
    t_pumps = t_pumps + 1;
    let n = pty_master_read(0, t_sink, 8192);
    if (n > 0) { t_pumped_bytes = t_pumped_bytes + n; }
    return n;
}

void t_fill(u8* b, int n, u8 ch) {
    let i = 0;
    while (i < n) {
        b[i] = ch;
        i = i + 1;
    }
}

void t_free(int id) {
    pty_release_master(id);
    pty_release_slave(id);
}

void test_ring3_never_gets_zero() {
    let a = pty_alloc();
    let b = pty_alloc();
    let c = pty_alloc();
    assert(a == 1 && b == 2 && c == 3);
    assert(pty_alloc() == -1);
    assert(pty_open_slave(0) == -16);
    assert(pty_open_slave(a) == 0);
    t_free(a);
    pty_release_master(b);
    pty_release_master(c);
    assert(pty_alloc() == 1);
    pty_release_master(1);
}

void test_empty_read_eagain_vs_eof() {
    let id = pty_alloc();
    assert(id > 0);
    assert(pty_master_read(id, t_buf, 16) == 0);
    assert(pty_open_slave(id) == 0);
    assert(pty_master_read(id, t_buf, 16) == -11);
    assert(pty_slave_read(id, t_buf, 16) == -11);
    pty_release_master(id);
    assert(pty_slave_read(id, t_buf, 16) == 0);
    pty_release_slave(id);
}

void test_directions_are_raw() {
    let id = pty_alloc();
    assert(pty_open_slave(id) == 0);
    assert(pty_master_write(id, (u8*)"hi\n", 3) == 3);
    assert(pty_master_read(id, t_buf, 16) == -11);
    assert(pty_slave_read(id, t_buf, 16) == 3);
    assert(t_buf[0] == (u8)104 && t_buf[2] == (u8)10);
    assert(pty_slave_write(id, (u8*)"ok\n", 3) == 3);
    assert(pty_master_read(id, t_buf, 16) == 3);
    assert(t_buf[1] == (u8)107 && t_buf[2] == (u8)10);
    t_free(id);
}

void test_wraparound() {
    let id = pty_alloc();
    assert(pty_open_slave(id) == 0);
    let i = 0;
    while (i < 1000) {
        t_buf[i] = (u8)(i % 251);
        i = i + 1;
    }
    assert(pty_master_write(id, t_buf, 1000) == 1000);
    assert(pty_slave_read(id, t_sink, 900) == 900);
    assert(t_sink[899] == (u8)(899 % 251));
    i = 0;
    while (i < 500) {
        t_buf[i] = (u8)((1000 + i) % 251);
        i = i + 1;
    }
    assert(pty_master_write(id, t_buf, 500) == 500);
    assert(pty_dropped_count(id, 0) == 0);
    assert(pty_slave_read(id, t_sink, 8192) == 600);
    i = 0;
    while (i < 600) {
        assert(t_sink[i] == (u8)((900 + i) % 251));
        i = i + 1;
    }
    t_free(id);
}

void test_overflow_rolls_back_to_line() {
    let id = pty_alloc();
    assert(pty_open_slave(id) == 0);
    t_fill(t_buf, 8190, (u8)97);
    t_buf[4095] = (u8)10;
    assert(pty_slave_write(id, t_buf, 4096) == 4096);
    assert(pty_slave_write(id, (u8*)"partial", 7) == 7);
    t_fill(t_buf, 8190, (u8)98);
    assert(pty_slave_write(id, t_buf, 8190) == 8190);
    assert(pty_dropped_count(id, 1) == 1);
    assert(pty_slave_write(id, (u8*)"tail\nok\n", 8) == 8);
    let n = pty_master_read(id, t_sink, 8192);
    assert(n == 4099);
    assert(t_sink[4095] == (u8)10);
    assert(t_sink[4096] == (u8)111 && t_sink[4097] == (u8)107 && t_sink[4098] == (u8)10);
    assert(pty_dropped_count(id, 1) == 1);
    t_free(id);
}

void test_overflow_without_newline_empties_ring() {
    let id = pty_alloc();
    assert(pty_open_slave(id) == 0);
    t_fill(t_buf, 9000, (u8)120);
    assert(pty_slave_write(id, t_buf, 8192) == 8192);
    assert(pty_dropped_count(id, 1) == 0);
    assert(pty_slave_write(id, t_buf, 5) == 5);
    assert(pty_dropped_count(id, 1) == 1);
    assert(pty_master_read(id, t_sink, 8192) == -11);
    assert(pty_slave_write(id, (u8*)"y", 1) == 1);
    assert(pty_master_read(id, t_sink, 8192) == 1);
    assert(t_sink[0] == (u8)121);
    t_free(id);
}

void test_reader_drain_ends_dropping() {
    let id = pty_alloc();
    assert(pty_open_slave(id) == 0);
    t_fill(t_buf, 1024, (u8)122);
    t_buf[9] = (u8)10;
    assert(pty_master_write(id, t_buf, 1024) == 1024);
    t_fill(t_sink, 20, (u8)122);
    assert(pty_master_write(id, t_sink, 20) == 20);
    assert(pty_dropped_count(id, 0) == 1);
    assert(pty_master_write(id, (u8*)"abc", 3) == 3);
    assert(pty_slave_read(id, t_sink, 4096) == 10);
    assert(pty_master_write(id, (u8*)"abc", 3) == 3);
    assert(pty_slave_read(id, t_sink, 4096) == 3);
    assert(t_sink[0] == (u8)97);
    t_free(id);
}

void test_kernel_writer_pumps_and_never_drops() {
    pty_claim_kernel(0);
    t_pumps = 0;
    t_pumped_bytes = 0;
    let i = 0;
    while (i < 20000) {
        pty_kernel_putc(0, (u8)(65 + i % 26));
        i = i + 1;
    }
    assert(t_pumps > 0);
    let rest = pty_master_read(0, t_sink, 8192);
    assert(rest > 0);
    assert(t_pumped_bytes + rest == 20000);
    assert(pty_dropped_count(0, 1) == 0);
    pty_kernel_putc(0, (u8)33);
    pty_reset(0);
    assert(pty_master_read(0, t_sink, 8192) == -11);
}

int main() {
    test_ring3_never_gets_zero();
    test_empty_read_eagain_vs_eof();
    test_directions_are_raw();
    test_wraparound();
    test_overflow_rolls_back_to_line();
    test_overflow_without_newline_empties_ring();
    test_reader_drain_ends_dropping();
    test_kernel_writer_pumps_and_never_drops();
    print("pty_test: ok\n");
    return 0;
}
