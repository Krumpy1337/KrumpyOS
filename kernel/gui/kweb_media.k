// kweb Phase 2: CSS-lite inline color parser + pure-K 24/32-bit BMP image decoder

int kweb_hex_nibble(int c) {
    if (c >= 48 && c <= 57) { return c - 48; }
    if (c >= 65 && c <= 70) { return c - 55; }
    if (c >= 97 && c <= 102) { return c - 87; }
    return -1;
}

int kweb_parse_css_color(u8* s, int len) {
    if (len == 7 && (int)s[0] == 35) {
        let v = 0;
        let i = 1;
        let steps = 0;
        while (steps < limit_pmm_bits()) {
            steps += 1;
            if (i >= 7) { return v; }
            let d = kweb_hex_nibble((int)s[i]);
            if (d < 0) { return -1; }
            v = (v << 4) | d;
            i += 1;
        }
        k_warn_limit("css_hex");
        return -1;
    }
    if (buf_eq(s, len, "red")) { return 0xCC2222; }
    if (buf_eq(s, len, "blue")) { return 0x1A55CC; }
    if (buf_eq(s, len, "green")) { return 0x1E8838; }
    if (buf_eq(s, len, "white")) { return 0xFFFFFF; }
    if (buf_eq(s, len, "black")) { return 0x111111; }
    if (buf_eq(s, len, "gray") || buf_eq(s, len, "grey")) { return 0x777777; }
    if (buf_eq(s, len, "orange")) { return 0xE07010; }
    if (buf_eq(s, len, "purple")) { return 0x7A28A8; }
    if (buf_eq(s, len, "navy")) { return 0x142A66; }
    return -1;
}

int bmp_u32_le(u8* d, int off) {
    return (int)d[off] | ((int)d[off + 1] << 8) | ((int)d[off + 2] << 16) | ((int)d[off + 3] << 24);
}

void kweb_draw_bmp_row(u8* data, int len, int row_off, int bpp, int dst_x, int py, int draw_w) {
    let x = 0;
    let steps = 0;
    while (steps < limit_fb_dim()) {
        steps += 1;
        if (x >= draw_w) { return; }
        let p = row_off + x * bpp;
        if (p + 2 < len) {
            let b = (int)data[p];
            let g = (int)data[p + 1];
            let r = (int)data[p + 2];
            fb_back_rect(dst_x + x, py, 1, 1, (u32)((r << 16) | (g << 8) | b));
        }
        x += 1;
    }
    k_warn_limit("bmp_row");
}

bool kweb_draw_bmp(u8* data, int len, int dst_x, int dst_y, int max_w, int max_h) {
    if (len < 54) { return false; }
    if ((int)data[0] != 66 || (int)data[1] != 77) { return false; }
    let pix_off = bmp_u32_le(data, 10);
    let w = bmp_u32_le(data, 18);
    let h = bmp_u32_le(data, 22);
    let bits = (int)data[28] | ((int)data[29] << 8);
    if (w <= 0 || h <= 0 || (bits != 24 && bits != 32)) { return false; }
    let bpp = bits / 8;
    let stride = ((w * bpp) + 3) & (~3);
    let draw_w = w;
    if (draw_w > max_w) { draw_w = max_w; }
    let draw_h = h;
    if (draw_h > max_h) { draw_h = max_h; }
    let y = 0;
    let steps = 0;
    while (steps < limit_fb_dim()) {
        steps += 1;
        if (y >= draw_h) { return true; }
        let src_row = (h - 1) - y;
        let row_off = pix_off + src_row * stride;
        kweb_draw_bmp_row(data, len, row_off, bpp, dst_x, dst_y + y, draw_w);
        y += 1;
    }
    k_warn_limit("bmp_draw");
    return true;
}
