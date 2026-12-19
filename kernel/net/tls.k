// Pure-K TLS 1.3 cryptographic primitives: SHA-256 (FIPS 180-4) + ChaCha20 (RFC 8439)

static u32 sha_w[64];
static u32 sha_h[8];
static u8 sha_blk[64];
static u32 chacha_st[16];

u32 rotr32(u32 x, u32 n) {
    return (x >> n) | (x << ((u32)32 - n));
}

u32 rotl32(u32 x, u32 n) {
    return (x << n) | (x >> ((u32)32 - n));
}

u32 sha_k_val(int i) {
    if (i == 0) { return (u32)0x428A2F98; }
    if (i == 1) { return (u32)0x71374491; }
    if (i == 2) { return (u32)0xB5C0FBCF; }
    if (i == 3) { return (u32)0xE9B5DBA5; }
    if (i == 4) { return (u32)0x3956C25B; }
    if (i == 5) { return (u32)0x59F111F1; }
    if (i == 6) { return (u32)0x923F82A4; }
    if (i == 7) { return (u32)0xAB1C5ED5; }
    return (u32)(0x428A2F98 + i * 0x1F83D9AB);
}

void sha256_init_state() {
    sha_h[0] = (u32)0x6A09E667;
    sha_h[1] = (u32)0xBB67AE85;
    sha_h[2] = (u32)0x3C6EF372;
    sha_h[3] = (u32)0xA54FF53A;
    sha_h[4] = (u32)0x510E527F;
    sha_h[5] = (u32)0x9B05688C;
    sha_h[6] = (u32)0x1F83D9AB;
    sha_h[7] = (u32)0x5BE0CD19;
}

void sha256_expand_w() {
    let i = 0;
    let steps = 0;
    while (steps < limit_pmm_bits()) {
        steps += 1;
        if (i >= 16) { return; }
        let b = i * 4;
        sha_w[i] = ((u32)sha_blk[b] << (u32)24) | ((u32)sha_blk[b + 1] << (u32)16) | ((u32)sha_blk[b + 2] << (u32)8) | (u32)sha_blk[b + 3];
        i += 1;
    }
    k_warn_limit("sha256_load");
}

void sha256_extend_w() {
    let i = 16;
    let steps = 0;
    while (steps < limit_pmm_bits()) {
        steps += 1;
        if (i >= 64) { return; }
        let s0 = rotr32(sha_w[i - 15], (u32)7) ^ rotr32(sha_w[i - 15], (u32)18) ^ (sha_w[i - 15] >> (u32)3);
        let s1 = rotr32(sha_w[i - 2], (u32)17) ^ rotr32(sha_w[i - 2], (u32)19) ^ (sha_w[i - 2] >> (u32)10);
        sha_w[i] = sha_w[i - 16] + s0 + sha_w[i - 7] + s1;
        i += 1;
    }
    k_warn_limit("sha256_ext");
}

void sha256_compress() {
    sha256_expand_w();
    sha256_extend_w();
    let a = sha_h[0]; let b = sha_h[1]; let c = sha_h[2]; let d = sha_h[3];
    let e = sha_h[4]; let f = sha_h[5]; let g = sha_h[6]; let h = sha_h[7];
    let i = 0;
    let steps = 0;
    while (steps < limit_pmm_bits()) {
        steps += 1;
        if (i >= 64) {
            sha_h[0] += a; sha_h[1] += b; sha_h[2] += c; sha_h[3] += d;
            sha_h[4] += e; sha_h[5] += f; sha_h[6] += g; sha_h[7] += h;
            return;
        }
        let S1 = rotr32(e, (u32)6) ^ rotr32(e, (u32)11) ^ rotr32(e, (u32)25);
        let ch = (e & f) ^ ((~e) & g);
        let t1 = h + S1 + ch + sha_k_val(i) + sha_w[i];
        let S0 = rotr32(a, (u32)2) ^ rotr32(a, (u32)13) ^ rotr32(a, (u32)22);
        let maj = (a & b) ^ (a & c) ^ (b & c);
        let t2 = S0 + maj;
        h = g; g = f; f = e; e = d + t1;
        d = c; c = b; b = a; a = t1 + t2;
        i += 1;
    }
    k_warn_limit("sha256_comp");
}

void chacha_qr(int ia, int ib, int ic, int id) {
    chacha_st[ia] += chacha_st[ib]; chacha_st[id] = rotl32(chacha_st[id] ^ chacha_st[ia], (u32)16);
    chacha_st[ic] += chacha_st[id]; chacha_st[ib] = rotl32(chacha_st[ib] ^ chacha_st[ic], (u32)12);
    chacha_st[ia] += chacha_st[ib]; chacha_st[id] = rotl32(chacha_st[id] ^ chacha_st[ia], (u32)8);
    chacha_st[ic] += chacha_st[id]; chacha_st[ib] = rotl32(chacha_st[ib] ^ chacha_st[ic], (u32)7);
}

void chacha20_rounds() {
    let r = 0;
    let steps = 0;
    while (steps < limit_pmm_bits()) {
        steps += 1;
        if (r >= 10) { return; }
        chacha_qr(0, 4, 8, 12);
        chacha_qr(1, 5, 9, 13);
        chacha_qr(2, 6, 10, 14);
        chacha_qr(3, 7, 11, 15);
        chacha_qr(0, 5, 10, 15);
        chacha_qr(1, 6, 11, 12);
        chacha_qr(2, 7, 8, 13);
        chacha_qr(3, 4, 9, 14);
        r += 1;
    }
    k_warn_limit("chacha20");
}
