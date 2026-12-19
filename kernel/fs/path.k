enum PathResult {
    PATH_OK = 0,
    PATH_TOO_LONG = 1,
    PATH_EMPTY = 2,
}

const PATH_MAX_LEN = 47;
const PATH_IN_MAX = 200;
const PATH_SCRATCH_BYTES = 256;
const PATH_NAME_STRIDE = 48;
const PATH_SLASH = 47;
const PATH_DOT = 46;
const PATH_TILDE = 126;

static u8 path_scratch[256];

bool path_is_slash(u8 c) { return c == (u8)PATH_SLASH; }

int path_seg_end(u8* p, int len, int start) {
    assert(start >= 0);
    assert(len <= PATH_SCRATCH_BYTES);
    let i = start;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= len || path_is_slash(p[i])) { return i; }
        i += 1;
    }
    assert(false);
    return len;
}

bool path_seg_is_dot(u8* seg, int slen) {
    return slen == 1 && seg[0] == (u8)PATH_DOT;
}

bool path_seg_is_dotdot(u8* seg, int slen) {
    return slen == 2 && seg[0] == (u8)PATH_DOT && seg[1] == (u8)PATH_DOT;
}

bool path_is_canonical(u8* p, int len) {
    if (len < 1 || len > PATH_MAX_LEN || !path_is_slash(p[0])) { return false; }
    if (len == 1) { return true; }
    let i = 1;
    let steps = 0;
    while (steps < limit_ramfs_name()) {
        steps += 1;
        if (i > len) { return true; }
        let e = path_seg_end(p, len, i);
        let seg = (u8*)((int)p + i);
        if (e == i || path_seg_is_dot(seg, e - i) || path_seg_is_dotdot(seg, e - i)) { return false; }
        i = e + 1;
    }
    assert(false);
    return false;
}

void path_copy(u8* dst, u8* src, int len) {
    assert(len >= 0);
    assert(len <= PATH_SCRATCH_BYTES);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= len) { return; }
        dst[i] = src[i];
        i += 1;
    }
    assert(false);
}

int path_load_base(u8* base, int blen) {
    assert(path_is_canonical(base, blen));
    assert(blen < PATH_SCRATCH_BYTES);
    if (blen == 1) { return 0; }
    path_copy(path_scratch, base, blen);
    return blen;
}

int path_pop(int w) {
    assert(w >= 0 && w < PATH_SCRATCH_BYTES);
    assert(w == 0 || path_is_slash(path_scratch[0]));
    let i = w - 1;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i <= 0 || path_is_slash(path_scratch[i])) {
            if (i < 0) { return 0; }
            return i;
        }
        i -= 1;
    }
    assert(false);
    return 0;
}

int path_apply_seg(int w, u8* seg, int slen) {
    assert(w >= 0 && slen >= 0);
    assert(w + 1 + slen <= PATH_SCRATCH_BYTES);
    if (slen == 0 || path_seg_is_dot(seg, slen)) { return w; }
    if (path_seg_is_dotdot(seg, slen)) { return path_pop(w); }
    path_scratch[w] = (u8)PATH_SLASH;
    path_copy((u8*)((int)path_scratch + w + 1), seg, slen);
    return w + 1 + slen;
}

int path_emit(int w, u8* out, int* out_len) {
    assert(w >= 0 && w < PATH_SCRATCH_BYTES);
    assert(w == 0 || path_is_slash(path_scratch[0]));
    if (w > PATH_MAX_LEN) { return PATH_TOO_LONG; }
    if (w == 0) {
        out[0] = (u8)PATH_SLASH;
        *out_len = 1;
        return PATH_OK;
    }
    path_copy(out, path_scratch, w);
    *out_len = w;
    assert(path_is_canonical(out, w));
    return PATH_OK;
}

int path_normalize(u8* cwd, int cwd_len, u8* home, int home_len, u8* in, int in_len, u8* out, int* out_len) {
    assert(path_is_canonical(cwd, cwd_len));
    assert(path_is_canonical(home, home_len));
    if (in_len <= 0) { return PATH_EMPTY; }
    if (in_len > PATH_IN_MAX) { return PATH_TOO_LONG; }
    let w = 0;
    let i = 0;
    if (in[0] == (u8)PATH_TILDE && (in_len == 1 || path_is_slash(in[1]))) {
        w = path_load_base(home, home_len);
        i = 1;
    } else if (!path_is_slash(in[0])) {
        w = path_load_base(cwd, cwd_len);
    }
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= in_len) { return path_emit(w, out, out_len); }
        let e = path_seg_end(in, in_len, i);
        w = path_apply_seg(w, (u8*)((int)in + i), e - i);
        i = e + 1;
    }
    assert(false);
    return PATH_TOO_LONG;
}

bool path_has_slash_from(u8* p, int len, int start) {
    assert(start >= 0);
    assert(len <= PATH_MAX_LEN);
    return path_seg_end(p, len, start) < len;
}

bool path_prefix_eq(u8* dir, int dlen, u8* name) {
    assert(dlen >= 1 && dlen <= PATH_MAX_LEN);
    assert(path_is_slash(dir[0]));
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_name()) {
        steps += 1;
        if (i >= dlen) { return true; }
        if (dir[i] != name[i]) { return false; }
        i += 1;
    }
    assert(false);
    return false;
}

bool path_is_under(u8* dir, int dlen, u8* name, int nlen) {
    assert(path_is_canonical(dir, dlen));
    assert(nlen >= 1 && nlen <= PATH_MAX_LEN && path_is_slash(name[0]));
    if (dlen == 1) { return nlen > 1; }
    if (nlen <= dlen + 1) { return false; }
    return path_is_slash(name[dlen]) && path_prefix_eq(dir, dlen, name);
}

bool path_is_child(u8* dir, int dlen, u8* name, int nlen) {
    assert(path_is_canonical(dir, dlen));
    assert(nlen >= 1 && nlen <= PATH_MAX_LEN && path_is_slash(name[0]));
    if (!path_is_under(dir, dlen, name, nlen)) { return false; }
    let start = dlen + 1;
    if (dlen == 1) { start = 1; }
    return !path_has_slash_from(name, nlen, start);
}

int path_basename(u8* p, int len) {
    assert(len >= 1 && len <= PATH_MAX_LEN);
    assert(path_is_slash(p[0]));
    if (len == 1) { return 0; }
    let i = len - 1;
    let steps = 0;
    while (steps < limit_ramfs_name()) {
        steps += 1;
        if (path_is_slash(p[i])) { return i + 1; }
        i -= 1;
    }
    assert(false);
    return 0;
}

int path_dirname(u8* p, int len) {
    assert(len >= 1 && len <= PATH_MAX_LEN);
    assert(path_is_slash(p[0]));
    let base = path_basename(p, len);
    if (base <= 1) { return 1; }
    return base - 1;
}

int path_cmp(u8* a, int alen, u8* b, int blen) {
    assert(alen >= 0 && alen <= PATH_MAX_LEN);
    assert(blen >= 0 && blen <= PATH_MAX_LEN);
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_name()) {
        steps += 1;
        if (i >= alen || i >= blen) { return alen - blen; }
        if (a[i] != b[i]) { return (int)a[i] - (int)b[i]; }
        i += 1;
    }
    assert(false);
    return 0;
}

u8* ls_name_at(u8* names, int idx) {
    assert(idx >= 0 && idx < limit_ramfs_files());
    assert(PATH_NAME_STRIDE > PATH_MAX_LEN);
    return (u8*)((int)names + idx * PATH_NAME_STRIDE);
}

bool ls_keep(u8* dir, int dlen, bool show_all, u8* name, int nlen) {
    assert(path_is_canonical(dir, dlen));
    assert(path_is_canonical(name, nlen));
    if (!path_is_child(dir, dlen, name, nlen)) { return false; }
    if (show_all) { return true; }
    return name[path_basename(name, nlen)] != (u8)PATH_DOT;
}

bool ls_before(u8* names, int* lens, int a, int b) {
    assert(a != b);
    assert(lens[a] <= PATH_MAX_LEN && lens[b] <= PATH_MAX_LEN);
    return path_cmp(ls_name_at(names, a), lens[a], ls_name_at(names, b), lens[b]) < 0;
}

void ls_insert_one(u8* names, int* lens, int* out_idx, int k) {
    assert(k >= 1);
    assert(k < limit_ramfs_files());
    let cur = out_idx[k];
    let j = k;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (j <= 0 || !ls_before(names, lens, cur, out_idx[j - 1])) {
            out_idx[j] = cur;
            return;
        }
        out_idx[j] = out_idx[j - 1];
        j -= 1;
    }
    assert(false);
}

int ls_sort(u8* names, int* lens, int* out_idx, int n) {
    assert(n >= 0);
    assert(n <= limit_ramfs_files());
    let k = 1;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (k >= n) { return n; }
        ls_insert_one(names, lens, out_idx, k);
        k += 1;
    }
    assert(false);
    return n;
}

int ls_select(u8* dir, int dlen, bool show_all, u8* names, int* lens, int* used, int count, int* out_idx, int cap) {
    assert(path_is_canonical(dir, dlen));
    assert(count >= 0 && count <= limit_ramfs_files() && cap >= 0);
    let n = 0;
    let i = 0;
    let steps = 0;
    while (steps < limit_ramfs_scan()) {
        steps += 1;
        if (i >= count || n >= cap) { return ls_sort(names, lens, out_idx, n); }
        if (used[i] != 0 && ls_keep(dir, dlen, show_all, ls_name_at(names, i), lens[i])) {
            out_idx[n] = i;
            n += 1;
        }
        i += 1;
    }
    assert(false);
    return n;
}
