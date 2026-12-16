// Window Maker Desktop Apps: File Manager (kfm), Calculator (kcalc_gui), System Monitor (kmon), and Dockapp Widgets

static int kfm_slots[32];
static int kfm_cnt;
static int kfm_sel;
static int kfm_scroll;
static int kfm_note_seq;
static u8 kfm_new_name[24];

static int kc_val;
static int kc_acc;
static int kc_op;
static int kc_fresh;
static u8 kc_disp[24];

void kfm_scan() {
    kfm_cnt = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps = steps + 1;
        if (i >= limit_ramfs_files()) { return; }
        if (ramfs_used[i] != 0 && kfm_cnt < 32) {
            kfm_slots[kfm_cnt] = i;
            kfm_cnt = kfm_cnt + 1;
        }
        i = i + 1;
    }
    k_warn_limit("kfm_scan");
}

void kfm_draw_preview(int x, int y, int w, int slot) {
    fb_back_rect(x + 8, y, w - 16, 56, (u32)0x00FAF8F5);
    fb_back_outline(x + 8, y, w - 16, 56, (u32)0x00666360);
    if (slot < 0 || ramfs_used[slot] == 0) {
        fb_back_text(x + 14, y + 10, "Select a file to preview", (u32)0x00666666, 1);
        return;
    }
    if (ramfs_isdir[slot] != 0) {
        fb_back_text(x + 14, y + 10, "[Directory]", (u32)0x002255AA, 1);
        return;
    }
    let data = ramfs_slot_ptr(slot);
    let dlen = ramfs_dlen[slot];
    let max_c = (w - 30) / 8;
    let r = 0;
    let c = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_line_bytes()) {
        steps = steps + 1;
        if (i >= dlen || r >= 4) { return; }
        let ch = data[i];
        if (ch == (u8)10 || c >= max_c) { r = r + 1; c = 0; }
        else if (ch >= (u8)32 && ch <= (u8)126) {
            fb_back_char(x + 14 + c * 8, y + 6 + r * 12, ch, (u32)0x00181A20, 1);
            c = c + 1;
        }
        i = i + 1;
    }
    k_warn_limit("kfm_prev");
}

void kfm_draw_row(int x, int y, int w, int idx) {
    let slot = kfm_slots[idx];
    let bg = (u32)0x00FAF8F5;
    let fg = (u32)0x00181A20;
    if (idx == kfm_sel) { bg = (u32)0x002255AA; fg = (u32)0x00FFFFFF; }
    fb_back_rect(x + 10, y, w - 20, 16, bg);
    if (ramfs_isdir[slot] != 0) {
        fb_back_text(x + 14, y + 4, "[D]", (u32)0x005BCEFA, 1);
    } else if (buf_starts_with(ramfs_name_ptr(slot), ramfs_nlen[slot], "/bin/")) {
        fb_back_text(x + 14, y + 4, "[X]", (u32)0x0033AA55, 1);
    } else {
        fb_back_text(x + 14, y + 4, "[F]", (u32)0x00886688, 1);
    }
    let _nx = kterm_draw_str_px(x + 44, y + 4, ramfs_name_ptr(slot), ramfs_nlen[slot], fg);
}

void kfm_draw(int x, int y, int w, int h) {
    kfm_scan();
    // Action toolbar: [Run/Open] [New File] [Delete] [Up] [Down]
    kwm_bevel(x + 8, y + 44, 66, 18, (u32)0x00D4C4CC);
    fb_back_text(x + 16, y + 49, "Open", (u32)0x00141414, 1);
    kwm_bevel(x + 80, y + 44, 66, 18, (u32)0x00D8D4D0);
    fb_back_text(x + 88, y + 49, "+File", (u32)0x00141414, 1);
    kwm_bevel(x + 152, y + 44, 66, 18, (u32)0x00D8D4D0);
    fb_back_text(x + 160, y + 49, "Delete", (u32)0x00881122, 1);
    kwm_bevel(x + w - 52, y + 44, 20, 18, (u32)0x00D8D4D0);
    fb_back_text(x + w - 46, y + 49, "^", (u32)0x00141414, 1);
    kwm_bevel(x + w - 28, y + 44, 20, 18, (u32)0x00D8D4D0);
    fb_back_text(x + w - 22, y + 49, "v", (u32)0x00141414, 1);

    let list_h = h - 142;
    if (list_h < 64) { list_h = 64; }
    fb_back_rect(x + 8, y + 66, w - 16, list_h, (u32)0x00FAF8F5);
    fb_back_outline(x + 8, y + 66, w - 16, list_h, (u32)0x00666360);
    let vis = list_h / 16;
    let r = 0;
    let steps = 0;
    while (steps < limit_procs()) {
        steps = steps + 1;
        if (r >= vis || kfm_scroll + r >= kfm_cnt) {
            let sel_slot = -1;
            if (kfm_sel >= 0 && kfm_sel < kfm_cnt) { sel_slot = kfm_slots[kfm_sel]; }
            kfm_draw_preview(x, y + 70 + list_h, w, sel_slot);
            return;
        }
        kfm_draw_row(x, y + 68 + r * 16, w, kfm_scroll + r);
        r = r + 1;
    }
    k_warn_limit("kfm_draw");
}

void kfm_open_selected() {
    if (kfm_sel < 0 || kfm_sel >= kfm_cnt) { return; }
    let slot = kfm_slots[kfm_sel];
    if (ramfs_used[slot] == 0 || ramfs_isdir[slot] != 0) { return; }
    kwm_open_app(0);
    let np = ramfs_name_ptr(slot);
    let nl = ramfs_nlen[slot];
    if (buf_starts_with(np, nl, "/bin/")) {
        kterm_run_cmd(np, nl);
        return;
    }
    let cmd_buf = kfm_new_name;
    buf_copy(cmd_buf, (u8*)"cat ", 4);
    let cl = nl;
    if (cl > 18) { cl = 18; }
    buf_copy((u8*)((int)cmd_buf + 4), np, cl);
    kterm_run_cmd(cmd_buf, 4 + cl);
}

void kfm_create_note() {
    kfm_note_seq = (kfm_note_seq + 1) % 10;
    buf_copy(kfm_new_name, (u8*)"/home/note0.txt", 15);
    kfm_new_name[10] = (u8)(48 + kfm_note_seq);
    let id = ramfs_alloc_slot(kfm_new_name, 15);
    if (id < 0) { return; }
    let txt = "New note created in kOS Workspace Files\n";
    let tl = cstr_len(txt);
    buf_copy(ramfs_slot_ptr(id), (u8*)txt, tl);
    ramfs_dlen[id] = tl;
    kfs_sync_slot(id);
    kfm_scan();
    if (kfm_cnt > 0) { kfm_sel = kfm_cnt - 1; }
    if (kfm_sel >= 6) { kfm_scroll = kfm_sel - 5; }
}

void kfm_delete_selected() {
    if (kfm_sel < 0 || kfm_sel >= kfm_cnt) { return; }
    let slot = kfm_slots[kfm_sel];
    if (ramfs_used[slot] == 0 || ramfs_isdir[slot] != 0) { return; }
    ramfs_used[slot] = 0;
    kfs_sync_slot(slot);
    if (kfm_sel > 0) { kfm_sel = kfm_sel - 1; }
}

void kfm_click(int x, int y, int w, int h, int mx, int my) {
    if (my >= y + 44 && my < y + 62) {
        if (mx >= x + 8 && mx < x + 74) { kfm_open_selected(); return; }
        if (mx >= x + 80 && mx < x + 146) { kfm_create_note(); return; }
        if (mx >= x + 152 && mx < x + 218) { kfm_delete_selected(); return; }
        if (mx >= x + w - 52 && mx < x + w - 32 && kfm_scroll > 0) { kfm_scroll = kfm_scroll - 3; return; }
        if (mx >= x + w - 28 && mx < x + w - 8 && kfm_scroll + 3 < kfm_cnt) { kfm_scroll = kfm_scroll + 3; return; }
    }
    let list_h = h - 142;
    if (list_h < 64) { list_h = 64; }
    if (my >= y + 68 && my < y + 68 + list_h) {
        let idx = kfm_scroll + (my - (y + 68)) / 16;
        if (idx >= 0 && idx < kfm_cnt) { kfm_sel = idx; }
    }
}

void kcalc_gui_init() {
    kc_val = 0;
    kc_acc = 0;
    kc_op = 0;
    kc_fresh = 1;
}

void kcalc_apply_op() {
    if (kc_op == 43) { kc_val = kc_acc + kc_val; }
    if (kc_op == 45) { kc_val = kc_acc - kc_val; }
    if (kc_op == 42) { kc_val = kc_acc * kc_val; }
    if (kc_op == 47 && kc_val != 0) { kc_val = kc_acc / kc_val; }
    kc_op = 0;
    kc_fresh = 1;
}

void kcalc_gui_key(u8 ch) {
    if (ch >= (u8)48 && ch <= (u8)57) {
        let d = (int)ch - 48;
        if (kc_fresh != 0) { kc_val = d; kc_fresh = 0; }
        else { kc_val = kc_val * 10 + d; }
        return;
    }
    if (ch == (u8)99 || ch == (u8)67 || ch == (u8)8) { kcalc_gui_init(); return; }
    if (ch == (u8)61 || ch == (u8)10) { kcalc_apply_op(); return; }
    if (ch == (u8)43 || ch == (u8)45 || ch == (u8)42 || ch == (u8)47) {
        kc_acc = kc_val;
        kc_op = (int)ch;
        kc_fresh = 1;
    }
}

int kcalc_fmt_digits(int v, int div, int pos) {
    let cur = v;
    let d = div;
    let p = pos;
    let s2 = 0;
    while (s2 < limit_u64_digits()) {
        s2 = s2 + 1;
        if (d == 0 || p >= 20) { return p; }
        kc_disp[p] = (u8)(48 + (cur / d));
        cur = cur - (cur / d) * d;
        d = d / 10;
        p = p + 1;
    }
    k_warn_limit("kcalc_digs");
    return p;
}

int kcalc_fmt_val() {
    let v = kc_val;
    let pos = 0;
    if (v < 0) { kc_disp[0] = (u8)45; pos = 1; v = 0 - v; }
    if (v == 0) { kc_disp[pos] = (u8)48; return pos + 1; }
    let div = 1;
    let s1 = 0;
    while (s1 < limit_u64_digits()) {
        s1 = s1 + 1;
        if (v / div < 10) { return kcalc_fmt_digits(v, div, pos); }
        div = div * 10;
    }
    k_warn_limit("kcalc_fmt");
    return pos;
}

u8 kcalc_btn_ch(int r, int c) {
    if (r == 0 && c == 0) { return (u8)55; }
    if (r == 0 && c == 1) { return (u8)56; }
    if (r == 0 && c == 2) { return (u8)57; }
    if (r == 0 && c == 3) { return (u8)47; }
    if (r == 1 && c == 0) { return (u8)52; }
    if (r == 1 && c == 1) { return (u8)53; }
    if (r == 1 && c == 2) { return (u8)54; }
    if (r == 1 && c == 3) { return (u8)42; }
    if (r == 2 && c == 0) { return (u8)49; }
    if (r == 2 && c == 1) { return (u8)50; }
    if (r == 2 && c == 2) { return (u8)51; }
    if (r == 2 && c == 3) { return (u8)45; }
    if (r == 3 && c == 0) { return (u8)67; }
    if (r == 3 && c == 1) { return (u8)48; }
    if (r == 3 && c == 2) { return (u8)61; }
    return (u8)43;
}

void kcalc_draw_row(int x, int y, int r) {
    let c = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (c >= 4) { return; }
        let bx = x + 12 + c * 46;
        let by = y + 82 + r * 32;
        let col = (u32)0x00D8D4D0;
        if (c == 3 || (r == 3 && c == 2)) { col = (u32)0x00D4C4CC; }
        kwm_bevel(bx, by, 40, 26, col);
        fb_back_char(bx + 16, by + 9, kcalc_btn_ch(r, c), (u32)0x00141414, 1);
        c = c + 1;
    }
    k_warn_limit("kcalc_row");
}

void kcalc_gui_draw(int x, int y, int w, int h) {
    fb_back_rect(x + 12, y + 48, w - 24, 26, (u32)0x0014181C);
    fb_back_outline(x + 12, y + 48, w - 24, 26, (u32)0x00444444);
    let len = kcalc_fmt_val();
    let _dx = kterm_draw_str_px(x + 20, y + 57, kc_disp, len, (u32)0x005BCEFA);
    if (kc_op != 0) { fb_back_char(x + w - 28, y + 57, (u8)kc_op, (u32)0x00F5A9B8, 1); }
    let r = 0;
    let steps = 0;
    while (steps < limit_swatch()) {
        steps = steps + 1;
        if (r >= 4) { return; }
        kcalc_draw_row(x, y, r);
        r = r + 1;
    }
    k_warn_limit("kcalc_draw");
}

void kcalc_gui_click(int x, int y, int mx, int my) {
    if (mx < x + 12 || my < y + 82) { return; }
    let c = (mx - (x + 12)) / 46;
    let r = (my - (y + 82)) / 32;
    if (c >= 0 && c < 4 && r >= 0 && r < 4) {
        kcalc_gui_key(kcalc_btn_ch(r, c));
    }
}

void kmon_draw(int x, int y, int w, int h) {
    let used_mib = (pmm_used_frames * 4) / 1024;
    let ram_bar = (used_mib * (w - 40)) / 1024;
    if (ram_bar < 6) { ram_bar = 6; }
    fb_back_text(x + 14, y + 50, "RAM Usage (1024 MiB / 1 GiB)", (u32)0x00141414, 1);
    fb_back_rect(x + 14, y + 64, w - 28, 16, (u32)0x00181A20);
    fb_back_rect(x + 16, y + 66, ram_bar, 12, (u32)0x005BCEFA);
    fb_back_text(x + 14, y + 92, "Network Interface", (u32)0x00141414, 1);
    if (vnet_ready != 0) {
        fb_back_rect(x + 14, y + 106, 10, 10, (u32)0x0033AA55);
        if (nic_type == 1) { fb_back_text(x + 30, y + 107, "eth0: virtio-net (ONLINE)", (u32)0x001A6633, 1); }
        else if (nic_type == 2) { fb_back_text(x + 30, y + 107, "eth0: intel-e1000 (ONLINE)", (u32)0x001A6633, 1); }
        else { fb_back_text(x + 30, y + 107, "eth0: rtl8139 (ONLINE)", (u32)0x001A6633, 1); }
    } else {
        fb_back_rect(x + 14, y + 106, 10, 10, (u32)0x00CC4444);
        fb_back_text(x + 30, y + 107, "eth0: offline", (u32)0x00882222, 1);
    }
    fb_back_text(x + 14, y + 132, "OS    : kOS 0.2.0 (kcore x86_64)", (u32)0x00333333, 1);
    fb_back_text(x + 14, y + 148, "Timer : PIT 100Hz + hlt() idle", (u32)0x00333333, 1);
    fb_back_text(x + 14, y + 164, "FS    : kfs2 (64 x 32 KiB)", (u32)0x00333333, 1);
}
