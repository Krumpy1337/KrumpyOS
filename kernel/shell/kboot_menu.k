void kboot_draw_menu(int sel, int secs_left) {
    vga_clear();
    con_puts("kboot 0.1.0 (x86_64)\n");
    con_puts("==========================================\n\n");
    if (sel == 0) {
        con_puts("  > [1] kcore  Text Mode (ksh)\n");
        con_puts("    [2] kcore  GUI Mode  (1024x768 + mouse)\n");
    } else {
        con_puts("    [1] kcore  Text Mode (ksh)\n");
        con_puts("  > [2] kcore  GUI Mode  (1024x768 + mouse)\n");
    }
    con_puts("\nUp/Down or 1/2, Enter to boot (auto in ");
    con_put_u64((u64)secs_left);
    con_puts("s)...\n");
}

u8 kboot_poll_key() {
    if (serial_has_byte()) {
        let b = serial_getc_now();
        if (b == (u8)13) { return (u8)10; }
        if (b == (u8)27) { return con_decode_serial_esc(); }
        return b;
    }
    return kbd_ring_pop();
}

int kboot_select_mode() {
    let sel = 0;
    let t0 = pit_ticks;
    let last_sec = 3;
    kboot_draw_menu(sel, 3);
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps = steps + 1;
        if ((int)((pit_ticks - t0) / (u64)100) >= 3) { return sel; }
        let rem = 3 - (int)((pit_ticks - t0) / (u64)100);
        if (rem != last_sec) {
            last_sec = rem;
            kboot_draw_menu(sel, rem);
        }
        let ch = kboot_poll_key();
        if (ch == (u8)49) { return 0; }
        if (ch == (u8)50) { return 1; }
        if (ch == (u8)10) { return sel; }
        if (ch == (u8)KEY_UP && sel != 0) { sel = 0; t0 = pit_ticks; kboot_draw_menu(sel, 3); }
        if (ch == (u8)KEY_DOWN && sel != 1) { sel = 1; t0 = pit_ticks; kboot_draw_menu(sel, 3); }
        pause();
    }
    k_warn_limit("kboot_menu");
    return 0;
}

void gui_draw_window(int x, int y, int w, int h, char* title) {
    fb_back_rect(x + 4, y + 4, w, h, (u32)0x00050810);
    fb_back_rect(x, y, w, h, (u32)0x00131924);
    fb_back_rect(x, y, w, 26, (u32)0x001E293B);
    fb_back_outline(x, y, w, h, (u32)0x0038BDF8);
    fb_back_text(x + 10, y + 6, title, (u32)0x00E6EDF3, 2);
}

void gui_render_frame(int win_x, int win_y) {
    fb_back_rect(0, 0, fb_w, fb_h, (u32)0x000B1120);
    fb_back_rect(0, 0, fb_w, 30, (u32)0x00161E2E);
    fb_back_rect(0, 30, fb_w, 1, (u32)0x00243047);
    fb_back_text(12, 7, "kcore 0.1.0  |  GUI Mode (Double-Buffered 1024x768)", (u32)0x0038BDF8, 2);
    fb_back_rect(fb_w - 136, 4, 128, 22, (u32)0x002563EB);
    fb_back_text(fb_w - 126, 8, "Text Mode", (u32)0x00FFFFFF, 1);

    gui_draw_window(win_x, win_y, 460, 220, "kcore System Status");
    fb_back_text(win_x + 16, win_y + 42, "Memory   : 256 MiB PMM + 4 MiB Backbuffer", (u32)0x00CBD5E1, 1);
    fb_back_text(win_x + 16, win_y + 62, "Storage  : kfs2 (64 slots x 32 KiB)", (u32)0x00CBD5E1, 1);
    fb_back_text(win_x + 16, win_y + 82, "Packages : kpkg -> 10.0.0.73 (pkg.krumpy.xyz)", (u32)0x00CBD5E1, 1);
    fb_back_text(win_x + 16, win_y + 102, "Input    : PS/2 Keyboard + IRQ12 Mouse", (u32)0x0034D399, 1);
    fb_back_text(win_x + 16, win_y + 138, "Drag title bar with Left-Click!", (u32)0x0094A3B8, 1);
    fb_back_text(win_x + 16, win_y + 164, "Press [ESC] or click [Text Mode] for ksh", (u32)0x00FBBF24, 1);

    fb_back_cursor(mouse_x, mouse_y);
    fb_present();
}

void kcore_gui_run() {
    if (!fb_set_mode(1024, 768, 1)) {
        con_puts("gui: Bochs VBE framebuffer not found, falling back to Text Mode\n");
        return;
    }
    let wx = 120;
    let wy = 90;
    let dragging = 0;
    let dox = 0;
    let doy = 0;
    let quit = false;
    mouse_dirty = 1;
    let steps = 0;
    while (steps < limit_poll_spins()) {
        steps = steps + 1;
        if (quit) {
            let ok = fb_set_mode(1024, 768, 2);
            assert(ok);
            return;
        }
        let ch = kboot_poll_key();
        if (ch == (u8)27 || ch == (u8)113) { quit = true; }
        if (ch == (u8)KEY_LEFT) { mouse_x = mouse_x - 16; mouse_dirty = 1; }
        if (ch == (u8)KEY_RIGHT) { mouse_x = mouse_x + 16; mouse_dirty = 1; }
        if (ch == (u8)KEY_UP) { mouse_y = mouse_y - 16; mouse_dirty = 1; }
        if (ch == (u8)KEY_DOWN) { mouse_y = mouse_y + 16; mouse_dirty = 1; }
        if (mouse_x < 0) { mouse_x = 0; }
        if (mouse_y < 0) { mouse_y = 0; }
        if (mouse_x >= fb_w - 1) { mouse_x = fb_w - 1; }
        if (mouse_y >= fb_h - 1) { mouse_y = fb_h - 1; }
        if ((mouse_btns & 1) != 0) {
            if (mouse_y < 30 && mouse_x >= fb_w - 136) { quit = true; }
            if (dragging == 0 && mouse_x >= wx && mouse_x < wx + 460 && mouse_y >= wy && mouse_y < wy + 26) {
                dragging = 1;
                dox = mouse_x - wx;
                doy = mouse_y - wy;
            }
            if (dragging != 0) {
                wx = mouse_x - dox;
                wy = mouse_y - doy;
                mouse_dirty = 1;
            }
        } else {
            dragging = 0;
        }
        if (wy < 32) { wy = 32; }
        if (mouse_dirty != 0 && !quit) {
            mouse_dirty = 0;
            gui_render_frame(wx, wy);
        }
        pause();
    }
    k_warn_limit("kcore_gui_run");
}
