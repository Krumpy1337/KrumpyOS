# kcore

`kcore` is an x86-64 kernel written in [K](https://github.com/Krumpy1337/k) with zero C, Rust, or external linker dependencies.

## Features

- Direct Multiboot + 64-bit Long Mode boot (`k build ... x86_64-krumpyos`)
- Dual VGA (`0xB8000`) + COM1 serial (`0x3F8`) console and PS/2 keyboard input
- Writable in-memory root filesystem (`ls`, `cat`, `write`, `vi`, `rm`)
- Interactive `ksh` shell, `vi` modal editor, and embedded `/bin/k` runner (`k run`, `k lex`)
- Clean modular codebase verified by `k lint`

## Build & Run in QEMU

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run-kcore.ps1
```

## Ecosystem

- **Compiler:** [Krumpy1337/k](https://github.com/Krumpy1337/k)
- **Userland:** [Krumpy1337/kbin](https://github.com/Krumpy1337/kbin)
