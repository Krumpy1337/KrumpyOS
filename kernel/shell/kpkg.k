void kpkg_list() {
    con_puts("available packages:\n");
    con_puts("  fib      fibonacci calculator (fib.k)\n");
    con_puts("  bench    loop benchmark (bench.k)\n");
    con_puts("  sysinfo  cpu & tsc report (sysinfo.k)\n");
}

void kpkg_install_one(char* fname, char* src) {
    let nlen = cstr_len(fname);
    let clen = cstr_len(src);
    let id = ramfs_alloc_slot((u8*)fname, nlen);
    if (id < 0) {
        con_puts("kpkg: filesystem full\n");
        return;
    }
    buf_copy((u8*)((int)ramfs_data + id * 2048), (u8*)src, clen);
    ramfs_dlen[id] = clen;
    kfs_sync_slot(id);
    con_puts("kpkg: installed ");
    con_puts(fname);
    con_puts(" (");
    con_put_u64((u64)clen);
    con_puts(" B)\n");
}

void cmd_kpkg(u8* args, int len) {
    if (buf_eq(args, len, "list") || len == 0) {
        kpkg_list();
        return;
    }
    if (buf_starts_with(args, len, "install ")) {
        let pkg = (u8*)((int)args + 8);
        let plen = len - 8;
        if (buf_eq(pkg, plen, "fib")) {
            kpkg_install_one("fib.k", "int main() {\n    let a = 0;\n    let b = 1;\n    let i = 0;\n    while (i < 10) {\n        let t = a + b;\n        a = b;\n        b = t;\n        i = i + 1;\n    }\n    print(\"fib(10) = \");\n    print_int(a);\n    print(\"\\n\");\n    return a;\n}\n");
            return;
        }
        if (buf_eq(pkg, plen, "bench")) {
            kpkg_install_one("bench.k", "int main() {\n    let t0 = rdtsc();\n    let i = 0;\n    let s = 0;\n    while (i < 1000) {\n        s = s + i;\n        i = i + 1;\n    }\n    let dt = rdtsc() - t0;\n    print(\"sum=\");\n    print_int(s);\n    print(\" cycles=\");\n    print_int(dt);\n    print(\"\\n\");\n    return 0;\n}\n");
            return;
        }
        if (buf_eq(pkg, plen, "sysinfo")) {
            kpkg_install_one("sysinfo.k", "int main() {\n    print(\"cpuid=\");\n    print_int(cpuid_eax(0));\n    print(\" tsc=\");\n    print_int(rdtsc());\n    print(\"\\n\");\n    return 0;\n}\n");
            return;
        }
        con_puts("kpkg: unknown package: ");
        con_put_buf(pkg, plen);
        con_putc((u8)10);
        return;
    }
    if (buf_starts_with(args, len, "remove ")) {
        let pkg = (u8*)((int)args + 7);
        vfs_rm(pkg, len - 7);
        return;
    }
    con_puts("usage: kpkg list | kpkg install <pkg> | kpkg remove <file>\n");
}
