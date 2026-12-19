const PIC1_CMD = 0x20;
const PIC1_DATA = 0x21;
const PIC2_CMD = 0xA0;
const PIC2_DATA = 0xA1;
const PIT_CH0 = 0x40;
const PIT_CMD = 0x43;

packed struct IdtGate {
    u16 offset_low;
    u16 selector;
    u8 ist;
    u8 type_attr;
    u16 offset_mid;
    u32 offset_high;
    u32 zero;
}

packed struct IdtPtr {
    u16 limit;
    u64 base;
}

align(16) static struct IdtGate idt_table[256];
static u64 pit_ticks;
static u8 kbd_ring[64];
static int kbd_head;
static int kbd_tail;

void pic_io_wait() {
    outb((u16)0x80, (u8)0);
}

void idt_set_gate(int vec, u64 handler) {
    assert(vec >= 0 && vec < 256);
    assert(handler != (u64)0);
    idt_table[vec].offset_low = (u16)(handler & (u64)0xFFFF);
    idt_table[vec].selector = (u16)0x08;
    idt_table[vec].ist = (u8)0;
    idt_table[vec].type_attr = (u8)0x8E;
    idt_table[vec].offset_mid = (u16)((handler >> (u64)16) & (u64)0xFFFF);
    idt_table[vec].offset_high = (u32)((handler >> (u64)32) & (u64)0xFFFFFFFF);
    idt_table[vec].zero = (u32)0;
}

interrupt void isr_default() {
    con_puts("\n[kcore] CPU exception - halting\n");
    cli();
    hlt();
}

interrupt void irq_timer() {
    pit_ticks += (u64)1;
    outb((u16)PIC1_CMD, (u8)0x20);
}

interrupt void irq_kbd() {
    assert(kbd_head >= 0 && kbd_head < 64);
    let ch = kbd_read_hw();
    if (ch != (u8)0) {
        let nxt = (kbd_head + 1) & 63;
        if (nxt != kbd_tail) {
            kbd_ring[kbd_head] = ch;
            kbd_head = nxt;
        }
    }
    outb((u16)PIC1_CMD, (u8)0x20);
}

interrupt void irq_mouse() {
    let st = (int)inb((u16)0x64);
    if ((st & 0x21) == 0x21) {
        let b = (int)inb((u16)0x60);
        mouse_handle_byte(b);
    }
    outb((u16)PIC2_CMD, (u8)0x20);
    outb((u16)PIC1_CMD, (u8)0x20);
}

interrupt void irq_spurious() {
    outb((u16)PIC1_CMD, (u8)0x20);
}

u8 kbd_ring_pop() {
    assert(kbd_tail >= 0 && kbd_tail < 64);
    if (kbd_head == kbd_tail) {
        return (u8)0;
    }
    let ch = kbd_ring[kbd_tail];
    kbd_tail = (kbd_tail + 1) & 63;
    return ch;
}

void pic_remap() {
    outb((u16)PIC1_CMD, (u8)0x11);
    pic_io_wait();
    outb((u16)PIC2_CMD, (u8)0x11);
    pic_io_wait();
    outb((u16)PIC1_DATA, (u8)32);
    pic_io_wait();
    outb((u16)PIC2_DATA, (u8)40);
    pic_io_wait();
    outb((u16)PIC1_DATA, (u8)4);
    pic_io_wait();
    outb((u16)PIC2_DATA, (u8)2);
    pic_io_wait();
    outb((u16)PIC1_DATA, (u8)1);
    pic_io_wait();
    outb((u16)PIC2_DATA, (u8)1);
    pic_io_wait();
    // Unmask IRQ0 (PIT), IRQ1 (PS/2 kbd), IRQ2 (cascade), and IRQ12 (PS/2 mouse)
    outb((u16)PIC1_DATA, (u8)0xF8);
    outb((u16)PIC2_DATA, (u8)0xEF);
}

void pit_init() {
    // 1193182 Hz / 100 Hz = 11932 (0x2E9C)
    outb((u16)PIT_CMD, (u8)0x36);
    outb((u16)PIT_CH0, (u8)0x9C);
    outb((u16)PIT_CH0, (u8)0x2E);
}

void idt_fill_defaults() {
    let i = 0;
    let steps = 0;
    while (steps < limit_idt_entries()) {
        steps += 1;
        if (i >= 256) {
            return;
        }
        if (i < 32) {
            idt_set_gate(i, (u64)isr_default);
        } else {
            idt_set_gate(i, (u64)irq_spurious);
        }
        i += 1;
    }
    k_warn_limit("idt_fill_defaults");
}

void arch_irq_init() {
    assert(sizeof(struct IdtGate) == 16);
    assert(sizeof(struct IdtPtr) == 10);
    pit_ticks = (u64)0;
    kbd_head = 0;
    kbd_tail = 0;
    idt_fill_defaults();
    idt_set_gate(32, (u64)irq_timer);
    idt_set_gate(33, (u64)irq_kbd);
    idt_set_gate(44, (u64)irq_mouse);
    struct IdtPtr idtr;
    idtr.limit = (u16)(256 * 16 - 1);
    idtr.base = (u64)idt_table;
    lidt(&idtr);
    pic_remap();
    pit_init();
}
