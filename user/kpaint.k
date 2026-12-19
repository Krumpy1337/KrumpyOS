// Standalone Ring-3 GUI Paint app for kOS (/bin/kpaint)
// Uses kcore Ring-3 framebuffer & event syscalls (SYS_FB_INFO..SYS_POLL_EVT)

int sys_fb_info() {
    return (int)syscall0(200);
}

void sys_fb_rect(int x, int y, int w, int h, int col) {
    let r = syscall5(201, x, y, w, h, col);
    assert(r >= -1);
}

void sys_fb_text(int x, int y, char* s, int fg, int bg) {
    let r = syscall5(202, x, y, (int)s, fg, bg);
    assert(r >= -1);
}

int sys_poll_evt() {
    return (int)syscall0(203);
}

int main() {
    let info = sys_fb_info();
    let w = (info >> 16) & 65535;
    let h = info & 65535;
    if (w < 320 || h < 200) { return 1; }
    let wx = 180;
    let wy = 90;
    let ww = 420;
    let wh = 300;
    sys_fb_rect(wx, wy, ww, wh, 0xEAE6E2);
    sys_fb_rect(wx, wy, ww, 22, 0x222222);
    sys_fb_text(wx + 8, wy + 7, "kpaint (Ring-3 GUI)", 0xFFFFFF, 0x222222);
    sys_fb_rect(wx + 8, wy + 30, ww - 16, wh - 38, 0xFFFFFF);
    let col = 0x2060D0;
    let steps = 0;
    while (steps < 200000) {
        steps += 1;
        let evt = sys_poll_evt();
        let key = evt & 255;
        if (key == 27 || key == 113) { return 0; }
        let btn = (evt >> 8) & 1;
        let mx = (evt >> 12) & 2047;
        let my = (evt >> 23) & 2047;
        if (btn != 0 && mx > wx + 10 && mx < wx + ww - 12 && my > wy + 32 && my < wy + wh - 12) {
            sys_fb_rect(mx - 2, my - 2, 5, 5, col);
        }
    }
    return 0;
}
