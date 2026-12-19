// Compact 8x8 bitmap font (64-bit packed: row 0 in bits 56..63, row 7 in bits 0..7)
u64 font8x8_sym(int ch) {
    if (ch == 32) { return (u64)0x0000000000000000; }
    if (ch == 33) { return (u64)0x1818181818001800; }
    if (ch == 34) { return (u64)0x6666240000000000; }
    if (ch == 35) { return (u64)0x36367F367F363600; }
    if (ch == 36) { return (u64)0x183E603C067C1800; }
    if (ch == 37) { return (u64)0x6264081026460000; }
    if (ch == 38) { return (u64)0x386C3876DC6C7600; }
    if (ch == 39) { return (u64)0x1818300000000000; }
    if (ch == 40) { return (u64)0x0C18303030180C00; }
    if (ch == 41) { return (u64)0x30180C0C0C183000; }
    if (ch == 42) { return (u64)0x00663CFF3C660000; }
    if (ch == 43) { return (u64)0x0018187E18180000; }
    if (ch == 44) { return (u64)0x0000000000181830; }
    if (ch == 45) { return (u64)0x0000007E00000000; }
    if (ch == 46) { return (u64)0x0000000000181800; }
    if (ch == 47) { return (u64)0x060C183060C08000; }
    if (ch == 58) { return (u64)0x0018180018180000; }
    if (ch == 59) { return (u64)0x0018180018183000; }
    if (ch == 60) { return (u64)0x0C18306030180C00; }
    if (ch == 61) { return (u64)0x00007E007E000000; }
    if (ch == 62) { return (u64)0x30180C060C183000; }
    if (ch == 63) { return (u64)0x3C66060C18001800; }
    if (ch == 64) { return (u64)0x3C666E6A6E603C00; }
    if (ch == 91) { return (u64)0x3C30303030303C00; }
    if (ch == 92) { return (u64)0xC06030180C060200; }
    if (ch == 93) { return (u64)0x3C0C0C0C0C0C3C00; }
    if (ch == 94) { return (u64)0x10386C0000000000; }
    if (ch == 95) { return (u64)0x0000000000007E00; }
    if (ch == 96) { return (u64)0x30180C0000000000; }
    if (ch == 123) { return (u64)0x0E18187018180E00; }
    if (ch == 124) { return (u64)0x1818181818181800; }
    if (ch == 125) { return (u64)0x7018180E18187000; }
    if (ch == 126) { return (u64)0x0000324C00000000; }
    return (u64)0x3C66666666663C00;
}

u64 font8x8_dig(int ch) {
    assert(ch >= 48 && ch <= 57);
    if (ch == 48) { return (u64)0x3C666E7666663C00; }
    if (ch == 49) { return (u64)0x1838181818187E00; }
    if (ch == 50) { return (u64)0x3C66061C30607E00; }
    if (ch == 51) { return (u64)0x3C66061C06663C00; }
    if (ch == 52) { return (u64)0x0C1C3C6C7E0C0C00; }
    if (ch == 53) { return (u64)0x7E607C0606663C00; }
    if (ch == 54) { return (u64)0x3C607C6666663C00; }
    if (ch == 55) { return (u64)0x7E060C1830303000; }
    if (ch == 56) { return (u64)0x3C66663C66663C00; }
    return (u64)0x3C66663E060C3800;
}

u64 font8x8_alpha(int u) {
    assert(u >= 65 && u <= 90);
    if (u == 65) { return (u64)0x183C66667E666600; }
    if (u == 66) { return (u64)0x7C66667C66667C00; }
    if (u == 67) { return (u64)0x3C66606060663C00; }
    if (u == 68) { return (u64)0x786C6666666C7800; }
    if (u == 69) { return (u64)0x7E60607C60607E00; }
    if (u == 70) { return (u64)0x7E60607C60606000; }
    if (u == 71) { return (u64)0x3C66606E66663E00; }
    if (u == 72) { return (u64)0x6666667E66666600; }
    if (u == 73) { return (u64)0x3C18181818183C00; }
    if (u == 74) { return (u64)0x1E0C0C0C6C6C3800; }
    if (u == 75) { return (u64)0x666C7870786C6600; }
    if (u == 76) { return (u64)0x6060606060607E00; }
    if (u == 77) { return (u64)0x63777F6B63636300; }
    if (u == 78) { return (u64)0x66767E7E6E666600; }
    if (u == 79) { return (u64)0x3C66666666663C00; }
    if (u == 80) { return (u64)0x7C66667C60606000; }
    if (u == 81) { return (u64)0x3C6666666A6C3600; }
    if (u == 82) { return (u64)0x7C66667C6C666600; }
    if (u == 83) { return (u64)0x3C66603C06663C00; }
    if (u == 84) { return (u64)0x7E18181818181800; }
    if (u == 85) { return (u64)0x6666666666663C00; }
    if (u == 86) { return (u64)0x66666666663C1800; }
    if (u == 87) { return (u64)0x6363636B7F776300; }
    if (u == 88) { return (u64)0x66663C183C666600; }
    if (u == 89) { return (u64)0x6666663C18181800; }
    return (u64)0x7E060C1830607E00;
}

u64 font8x8_lower(int l) {
    assert(l >= 97 && l <= 122);
    if (l == 97) { return (u64)0x00003C063E663E00; }
    if (l == 98) { return (u64)0x60607C6666667C00; }
    if (l == 99) { return (u64)0x00003C6060603C00; }
    if (l == 100) { return (u64)0x06063E6666663E00; }
    if (l == 101) { return (u64)0x00003C667E603C00; }
    if (l == 102) { return (u64)0x1C307C3030303000; }
    if (l == 103) { return (u64)0x00003E66663E063C; }
    if (l == 104) { return (u64)0x60607C6666666600; }
    if (l == 105) { return (u64)0x1800381818183C00; }
    if (l == 106) { return (u64)0x0C001C0C0C0C6C38; }
    if (l == 107) { return (u64)0x6060666C786C6600; }
    if (l == 108) { return (u64)0x3818181818183C00; }
    if (l == 109) { return (u64)0x0000667F7F6B6300; }
    if (l == 110) { return (u64)0x00007C6666666600; }
    if (l == 111) { return (u64)0x00003C6666663C00; }
    if (l == 112) { return (u64)0x00007C66667C6060; }
    if (l == 113) { return (u64)0x00003E66663E0606; }
    if (l == 114) { return (u64)0x00007C6660606000; }
    if (l == 115) { return (u64)0x00003E603C067C00; }
    if (l == 116) { return (u64)0x30307C3030301C00; }
    if (l == 117) { return (u64)0x0000666666663E00; }
    if (l == 118) { return (u64)0x00006666663C1800; }
    if (l == 119) { return (u64)0x0000636B7F7F3600; }
    if (l == 120) { return (u64)0x0000663C183C6600; }
    if (l == 121) { return (u64)0x00006666663E063C; }
    return (u64)0x00007E0C18307E00;
}

u64 font8x8_glyph(int ch) {
    if (ch >= 48 && ch <= 57) { return font8x8_dig(ch); }
    if (ch >= 65 && ch <= 90) { return font8x8_alpha(ch); }
    if (ch >= 97 && ch <= 122) { return font8x8_lower(ch); }
    return font8x8_sym(ch);
}
