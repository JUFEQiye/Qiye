#!/system/bin/sh
# 七叶清理 V6 · 旗舰版 (已修复云更新死循环)
# @QiyeYS

if command -v readlink >/dev/null 2>&1; then
    _rp=$(readlink -f "$0" 2>/dev/null)
    [ -n "$_rp" ] && SELF="$_rp"
fi
if [ -z "$SELF" ] || [ ! -f "$SELF" ]; then
    SELF_DIR=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
    SELF="$SELF_DIR/$(basename "$0")"
fi

BRAND="七叶清理"
AUTH="@QiyeYS"
ROOT="${QY_ROOT:-}"
DRY="${QY_DRYRUN:-0}"

# 数据与日志强制存放在 /data
QDIR="/data/七叶清理"
CARD_FILE="$QDIR/卡密.txt"
LOG_FILE="$QDIR/日志.txt"
CFG="$QDIR/设置.conf"
TMP="${QY_TMP:-/data/local/tmp}"

mkdir -p "$QDIR" 2>/dev/null
mkdir -p "$TMP" 2>/dev/null

if [ -t 1 ] && [ -z "$QY_NOCOLOR" ]; then
  E=$(printf '\033')
  RST="$E[0m"; BLD="$E[1m"; DIM="$E[2m"
  RED="$E[38;5;203m"; GRN="$E[38;5;114m"; YEL="$E[38;5;221m"
  BLU="$E[38;5;111m"; GRY="$E[38;5;245m"; CYN="$E[38;5;80m"; MAG="$E[38;5;176m"
else
  RST=""; BLD=""; DIM=""; RED=""; GRN=""; YEL=""; BLU=""; GRY=""; CYN=""; MAG=""
fi

hr() { printf '  %s-----------------------------------------------%s\n' "$GRY" "$RST"; }
say0() { printf '  %s\n' "$1"; }
ok()   { printf '  %s[OK]%s %s\n' "$GRN" "$RST" "$1"; }
warn() { printf '  %s[!]%s  %s\n' "$YEL" "$RST" "$1"; }
bad()  { printf '  %s[X]%s  %s\n' "$RED" "$RST" "$1"; }
inf()  { printf '  %s[.]%s  %s\n' "$CYN" "$RST" "$1"; }
gapo() { printf '\n'; }

ensure_qdir() {
  mkdir -p "$QDIR" 2>/dev/null
  [ -d "$QDIR" ] || return 1
  [ -f "$LOG_FILE" ] || : > "$LOG_FILE" 2>/dev/null
  
  if [ -f "$LOG_FILE" ]; then
    _size=$(du -sk "$LOG_FILE" 2>/dev/null | cut -f1)
    if [ "${_size:-0}" -gt 1024 ]; then
      mv -f "$LOG_FILE" "$QDIR/日志_归档_$(date +%Y%m%d%H%M%S).txt" 2>/dev/null
      : > "$LOG_FILE"
    fi
  fi
  return 0
}

log() {
  ensure_qdir || return 0
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" "$1" >> "$LOG_FILE" 2>/dev/null
}

QY_EOF=0
qy_read() {
  REPLY=""
  if IFS= read -r REPLY 2>/dev/null; then return 0; fi
  if [ -r /dev/tty ]; then
    if IFS= read -r REPLY 2>/dev/null < /dev/tty; then return 0; fi
  fi
  QY_EOF=1
  return 1
}

ask() {
  printf '  %s%s%s ' "$MAG" "$1" "$RST"
  qy_read && return 0
  printf '\n'
  printf '  %s[!] 没读到输入(终端输入断了),这一步停住。%s\n' "$YEL" "$RST"
  return 1
}

pause_any() {
  printf '\n'
  printf '  %s回车继续...%s' "$GRY" "$RST"
  if qy_read; then return 0; fi
  printf '\n'
  return 1
}

ui_banner() {
  clear 2>/dev/null
  printf '\n'
  printf '  %s%s%s  %s腾讯标记检测 V6%s\n' "$RED" "$BLD" "$BRAND" "$GRY" "$RST"
  printf '  %s%s%s\n\n' "$DIM" "$AUTH" "$RST"
  hr
  printf '\n'
}

ui_show_last_status() {
  _last=""
  if [ -s "$LOG_FILE" ]; then
    _last=$(grep -E '清理结果|普通清理执行完毕|深度清理完成' "$LOG_FILE" 2>/dev/null | tail -1)
  fi
  _rid=$(settings get secure android_id 2>/dev/null)
  _rep=$(ls -1t "$QDIR"/报告_*.txt 2>/dev/null | head -1)
  printf '   %s上次: %s%s\n' "$DIM" "${_last:-无记录}" "$RST"
  printf '   %s当前ID: %s%s\n' "$DIM" "${_rid:-未知}" "$RST"
  [ -n "$_rep" ] && printf '   %s最近报告: %s%s\n' "$DIM" "$_rep" "$RST"
}

try_root() {
  [ "$(id -u)" = "0" ] && return 0
  for s in /system/bin/su /system/xbin/su /sbin/su /su/bin/su /debug_ramdisk/su \
           /data/adb/ksu/bin/su /data/adb/ap/bin/su /data/adb/magisk/su su; do
    [ -x "$s" ] || command -v "$s" >/dev/null 2>&1 || continue
    for a in "-c" "0 -c" "root -c"; do
      if "$s" $a "id" 2>/dev/null | grep -q 'uid=0'; then
        exec "$s" $a "QY_NOCOLOR='$QY_NOCOLOR' QY_REAL_PATH='$SELF' sh '$SELF'"
      fi
    done
  done
  return 1
}

qy_is_protected() {
  p="$1"
  case "$p" in
    /|/data|/data/data|/data/user|/data/user/0|/data/media|/data/app|/data/local|/data/adb|/data/dalvik-cache) return 0 ;;
    /system|/system/*|/vendor|/vendor/*|/product|/product/*|/system_ext|/system_ext/*|/boot|/boot/*) return 0 ;;
    /cache|/cache/*|/efs|/efs/*|/persist|/persist/*|/firmware|/firmware/*|/modem|/modem/*) return 0 ;;
    /data/system/packages.xml|/data/system/packages.list|/data/system/packages-backup.xml|/data/system/package-usage.list) return 0 ;;
    /data/system/users/*/settings_secure.xml|/data/system/users/*/settings_system.xml|/data/system/users/*/settings_global.xml) return 0 ;;
    /data/system/users/*/settings_ssaid.xml) return 0 ;;
    /data/system/device_policies.xml|/data/system/appops.xml|/data/system/entropy.bin|/data/system/accounts.db|/data/system/users.db) return 0 ;;
    /sdcard|/storage|/storage/*) return 0 ;;
  esac
  return 1
}

T3_LOCAL_PORT="11"
T3_DISPLAY_VERSION="v7"
T3_ENCODE_TYPE="rsa"
T3_NOTICE_CODE="36BC209DFE6FF3C9"
T3_VERSION_CODE="6A0604452663B665"
T3_APPKEY="808942c02daa872ead13c6c564c8744a"
T3_RSA_PUBLIC_KEY='-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCqz425aCe0MjkdpWEGTT32z90M
iTbs9j/ZozSpoX6E3FMNuUCLU8JwiFDgCS64Pxb7LsZQ/QhAcm8r4DGKUPnTcbMb
1zDsvQAcCYHnF68009QbKQyiK9RlBTY3iZHfy0KThRN4/SOH04DGAk7t0RShOGD6
Ay4mjCADRjDxonfZTQIDAQAB
-----END PUBLIC KEY-----'
T3_SERVER_POOL="https://w.t3yanzheng.com/
https://w2.t3yanzheng.com/
https://w3.t3yanzheng.com/
https://w4.t3yanzheng.com/
https://w5.t3yanzheng.com/
https://w.t3data.net/"

T3_SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd || pwd)
T3_AWK_BIN=""
T3_MD5_MODE=""
T3_HTTP_MODE=""
T3_CURRENT_SERVER=""
T3_SHUFFLED_SERVERS=""
T3_RAND_COUNTER=0
T3_LAST_OK=0
T3_LAST_JSON=""
T3_LAST_S_ORIGINAL=""
T3_LAST_POST_BODY=""

# GitHub 配置
GITHUB_USER="JUFEQiye"
GITHUB_REPO="Qiye"
GITHUB_BRANCH="main"
GITHUB_FILE="七叶清理v8.sh"
t3_init_path() {
    for _d in /system/bin /system/xbin /vendor/bin /data/adb/magisk /data/adb/ksu/bin /data/adb/ap/bin /data/user/0/bin.mt.plus/files/term/bin /data/data/bin.mt.plus/files/term/bin; do
        if [ -d "$_d" ]; then
            case ":$PATH:" in *":$_d:"*) ;; *) PATH="$PATH:$_d" ;; esac
        fi
    done
    export PATH
}

t3_cmd_exists() { command -v "$1" >/dev/null 2>&1; }

t3_detect_env() {
    t3_init_path
    if t3_cmd_exists awk; then T3_AWK_BIN="awk"
    elif t3_cmd_exists busybox && busybox awk 'BEGIN{exit 0}' >/dev/null 2>&1; then T3_AWK_BIN="busybox awk"
    elif t3_cmd_exists toybox && toybox awk 'BEGIN{exit 0}' >/dev/null 2>&1; then T3_AWK_BIN="toybox awk"
    else printf '%s\n' "[错误] 缺少 awk"; return 1; fi
    if t3_cmd_exists md5sum; then T3_MD5_MODE="md5sum"
    elif t3_cmd_exists busybox && printf 'a' | busybox md5sum >/dev/null 2>&1; then T3_MD5_MODE="busybox_md5sum"
    elif t3_cmd_exists toybox && printf 'a' | toybox md5sum >/dev/null 2>&1; then T3_MD5_MODE="toybox_md5sum"
    elif t3_cmd_exists md5; then T3_MD5_MODE="md5"
    else printf '%s\n' "[错误] 缺少 md5sum"; return 1; fi
    if t3_cmd_exists curl; then T3_HTTP_MODE="curl"
    elif t3_cmd_exists wget; then T3_HTTP_MODE="gnu_wget"
    elif t3_cmd_exists busybox && busybox wget --help >/dev/null 2>&1; then T3_HTTP_MODE="busybox_cmd_wget"
    else printf '%s\n' "[错误] 未找到 curl 或 wget"; return 1; fi
    t3_shuffle_servers
    return 0
}

t3_awk() { if [ "$T3_AWK_BIN" = "awk" ]; then LC_ALL=C awk "$@"; else LC_ALL=C $T3_AWK_BIN "$@"; fi }
t3_md5() {
    case "$T3_MD5_MODE" in
        md5sum) printf '%s' "$1" | md5sum | t3_awk '{print tolower($1)}' ;;
        busybox_md5sum) printf '%s' "$1" | busybox md5sum | t3_awk '{print tolower($1)}' ;;
        toybox_md5sum) printf '%s' "$1" | toybox md5sum | t3_awk '{print tolower($1)}' ;;
        md5) printf '%s' "$1" | md5 | t3_awk '{print tolower($NF)}' ;;
    esac
}
t3_now() { date '+%s'; }

t3_shuffle_servers() {
    _seed=$(($(t3_now) + $$))
    T3_SHUFFLED_SERVERS=$(printf '%s\n' "$T3_SERVER_POOL" | t3_awk -v seed="$_seed" '
        BEGIN { srand(seed); n = 0 }
        NF > 0 { a[++n] = $0 }
        END { for (i = n; i > 1; i--) { j = 1 + int(rand() * i); tmp = a[i]; a[i] = a[j]; a[j] = tmp } for (i = 1; i <= n; i++) print a[i] }')
    T3_CURRENT_SERVER=$(printf '%s\n' "$T3_SHUFFLED_SERVERS" | t3_awk 'NR==1{print; exit}')
}

t3_rsa_crypt() {
    _mode="$1"; _input="$2"; _pem="$3"; _seed="${4:-1}"
    T3_RSA_IN="$_input" T3_RSA_PEM="$_pem" t3_awk -v mode="$_mode" -v seed="$_seed" '
    function init_tables(    i, c, b64) {
        for (i = 1; i <= 255; i++) { c = sprintf("%c", i); ORD[c] = i }
        b64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        for (i = 0; i < 64; i++) { B64VAL[substr(b64, i + 1, 1)] = i }
        POW2[0] = 1; for (i = 1; i <= 8; i++) POW2[i] = POW2[i - 1] * 2
    }
    function b64_decode_bytes(str, out,    i, n, ch, v, buf, bits, cnt) {
        n = length(str); buf = 0; bits = 0; cnt = 0
        for (i = 1; i <= n; i++) {
            ch = substr(str, i, 1); if (ch == "=") break; if (!(ch in B64VAL)) continue
            v = B64VAL[ch]; buf = buf * 64 + v; bits += 6
            if (bits >= 8) { bits -= 8; cnt++; out[cnt] = int(buf / POW2[bits]); buf = buf - out[cnt] * POW2[bits] }
        }
        return cnt
    }
    function der_read_len(bytes, pos_arr,    p, b, nbytes, len, i) {
        p = pos_arr[1]; b = bytes[p]; p++
        if (b < 128) { pos_arr[1] = p; return b }
        nbytes = b - 128; len = 0; for (i = 0; i < nbytes; i++) { len = len * 256 + bytes[p]; p++ }
        pos_arr[1] = p; return len
    }
    function parse_rsa_pub_pem(pem, mod_bytes, exp_bytes,    lines, nl, i, body, der, dlen, pos, len, j, nlen, elen) {
        nl = split(pem, lines, /\r?\n/); body = ""
        for (i = 1; i <= nl; i++) { if (index(lines[i], "-----") > 0) continue; body = body lines[i] }
        dlen = b64_decode_bytes(body, der); if (dlen < 32) return 0
        pos[1] = 1; if (der[pos[1]] != 48) return 0
        pos[1]++; der_read_len(der, pos)
        if (der[pos[1]] == 48) {
            pos[1]++; len = der_read_len(der, pos); pos[1] += len
            if (der[pos[1]] != 3) return 0
            pos[1]++; der_read_len(der, pos); pos[1]++
            if (der[pos[1]] != 48) return 0
            pos[1]++; der_read_len(der, pos)
        }
        if (der[pos[1]] != 2) return 0
        pos[1]++; nlen = der_read_len(der, pos)
        while (nlen > 0 && der[pos[1]] == 0) { pos[1]++; nlen-- }
        for (j = 1; j <= nlen; j++) { mod_bytes[j] = der[pos[1] + j - 1] }
        pos[1] += nlen
        if (der[pos[1]] != 2) return 0
        pos[1]++; elen = der_read_len(der, pos)
        while (elen > 0 && der[pos[1]] == 0) { pos[1]++; elen-- }
        for (j = 1; j <= elen; j++) { exp_bytes[j] = der[pos[1] + j - 1] }
        mod_bytes["len"] = nlen; exp_bytes["len"] = elen; return nlen
    }
    function bi_trim(a,    l) { l = a["len"]; while (l > 1 && a[l - 1] == 0) l--; a["len"] = l }
    function bi_copy(src, dst,    i, l) { l = src["len"]; dst["len"] = l; for (i = 0; i < l; i++) dst[i] = src[i] }
    function bi_from_bytes(bytes, nbytes, out,    idx, i, lo, hi) {
        idx = 0; for (i = nbytes; i >= 1; i -= 2) { lo = bytes[i]; hi = (i - 1 >= 1) ? bytes[i - 1] : 0; out[idx++] = hi * 256 + lo }
        if (idx == 0) { out[0] = 0; idx = 1 }
        out["len"] = idx; bi_trim(out)
    }
    function bi_to_bytes(a, key_size, out,    i, l, pos, v, hi, lo) {
        for (i = 1; i <= key_size; i++) out[i] = 0
        l = a["len"]; pos = key_size
        for (i = 0; i < l && pos >= 1; i++) { v = a[i]; hi = int(v / 256); lo = v - hi * 256; out[pos] = lo; if (pos - 1 >= 1) out[pos - 1] = hi; pos -= 2 }
    }
    function bi_cmp(a, b,    la, lb, i) {
        la = a["len"]; lb = b["len"]; if (la != lb) return (la > lb) ? 1 : -1
        for (i = la - 1; i >= 0; i--) { if (a[i] != b[i]) return (a[i] > b[i]) ? 1 : -1 }
        return 0
    }
    function bi_mul(a, b, out,    la, lb, i, j, k, carry, v, total) {
        la = a["len"]; lb = b["len"]; total = la + lb; for (k = 0; k < total; k++) out[k] = 0
        for (i = 0; i < la; i++) { if (a[i] == 0) continue; for (j = 0; j < lb; j++) { out[i + j] += a[i] * b[j] } }
        carry = 0; for (k = 0; k < total; k++) { v = out[k] + carry; carry = int(v / 65536); out[k] = v - carry * 65536 }
        out["len"] = total; bi_trim(out)
    }
    function bi_mul_small(a, s, out,    la, i, carry, v) {
        la = a["len"]; carry = 0
        for (i = 0; i < la; i++) { v = a[i] * s + carry; carry = int(v / 65536); out[i] = v - carry * 65536 }
        if (carry > 0) { out[la] = carry; out["len"] = la + 1 } else { out["len"] = la }
        bi_trim(out)
    }
    function bi_div_small(a, s, out,    la, i, rem, cur, q) {
        la = a["len"]; rem = 0; for (i = la - 1; i >= 0; i--) { cur = rem * 65536 + a[i]; q = int(cur / s); rem = cur - q * s; out[i] = q }
        out["len"] = la; bi_trim(out)
    }
    function bi_mod(a, m, out,    cmp, n, l, scale, r, d, j, r_hi, r_mid, r_lo, d1, d2, qhat, rhat, borrow, carry, i, t) {
        cmp = bi_cmp(a, m); if (cmp < 0) { bi_copy(a, out); return }
        if (cmp == 0) { out[0] = 0; out["len"] = 1; return }
        n = m["len"]; if (n == 1) { l = a["len"]; t = 0; for (i = l - 1; i >= 0; i--) { t = (t * 65536 + a[i]) % m[0] }; out[0] = t; out["len"] = 1; return }
        scale = int(65536 / (m[n - 1] + 1)); if (scale > 1) { bi_mul_small(a, scale, r); bi_mul_small(m, scale, d) } else { bi_copy(a, r); bi_copy(m, d) }
        l = r["len"]; r[l] = 0; d1 = d[n - 1]; d2 = d[n - 2]
        for (j = l - n; j >= 0; j--) {
            r_hi = r[j + n]; r_mid = r[j + n - 1]; r_lo = (j + n - 2 >= 0) ? r[j + n - 2] : 0
            if (r_hi == d1) { qhat = 65535 } else { qhat = int((r_hi * 65536 + r_mid) / d1) }
            if (qhat >= 65536) qhat = 65535; rhat = r_hi * 65536 + r_mid - qhat * d1
            while (rhat < 65536 && qhat * d2 > rhat * 65536 + r_lo) { qhat--; rhat += d1 }
            if (qhat == 0) continue
            borrow = 0
            for (i = 0; i < n; i++) { t = r[j + i] - qhat * d[i] - borrow; if (t < 0) { borrow = int((-t + 65535) / 65536); r[j + i] = t + borrow * 65536 } else { borrow = 0; r[j + i] = t } }
            t = r[j + n] - borrow
            if (t < 0) {
                r[j + n] = t + 65536; carry = 0
                for (i = 0; i < n; i++) { t = r[j + i] + d[i] + carry; if (t >= 65536) { r[j + i] = t - 65536; carry = 1 } else { r[j + i] = t; carry = 0 } }
                r[j + n] = (r[j + n] + carry) % 65536
            } else { r[j + n] = t }
        }
        r["len"] = n; bi_trim(r); if (scale > 1) { bi_div_small(r, scale, out) } else { bi_copy(r, out) }
    }
    function bi_modpow(base, exp_bytes, mod, out,    res, tmp, bval, i, bit, b, started) {
        res[0] = 1; res["len"] = 1; bi_mod(base, mod, bval); started = 0
        for (i = 1; i <= exp_bytes["len"]; i++) {
            b = exp_bytes[i]; for (bit = 7; bit >= 0; bit--) {
                if (started) { bi_mul(res, res, tmp); bi_mod(tmp, mod, res) }
                if (int(b / POW2[bit]) % 2 == 1) { started = 1; bi_mul(res, bval, tmp); bi_mod(tmp, mod, res) }
            }
        }
        bi_copy(res, out)
    }
    BEGIN {
        init_tables(); srand(seed); in_str = ENVIRON["T3_RSA_IN"]; pem_str = ENVIRON["T3_RSA_PEM"]
        key_size = parse_rsa_pub_pem(pem_str, mod_bytes, exp_bytes); if (key_size <= 0) exit 2
        bi_from_bytes(mod_bytes, key_size, mod_bi)
        if (mode == "enc") {
            block_size = key_size - 11; in_len = length(in_str); offset = 0; hex_out = ""
            do {
                chunk = in_len - offset; if (chunk > block_size) chunk = block_size
                ps_len = key_size - chunk - 3; blk[1] = 0; blk[2] = 2
                for (i = 1; i <= ps_len; i++) { blk[2 + i] = 1 + int(rand() * 255) }
                blk[3 + ps_len] = 0
                for (i = 1; i <= chunk; i++) { ch = substr(in_str, offset + i, 1); blk[3 + ps_len + i] = (ch in ORD) ? ORD[ch] : 0 }
                bi_from_bytes(blk, key_size, m_bi); bi_modpow(m_bi, exp_bytes, mod_bi, c_bi); bi_to_bytes(c_bi, key_size, out_bytes)
                for (i = 1; i <= key_size; i++) { hex_out = hex_out sprintf("%02X", out_bytes[i]) }
                offset += chunk
            } while (offset < in_len)
            printf "%s", hex_out
        } else {
            clen = b64_decode_bytes(in_str, cbytes); if (clen == 0 || (clen % key_size) != 0) exit 3
            offset = 0
            while (offset < clen) {
                for (i = 1; i <= key_size; i++) { blk[i] = cbytes[offset + i] }
                bi_from_bytes(blk, key_size, c_bi); bi_modpow(c_bi, exp_bytes, mod_bi, m_bi); bi_to_bytes(m_bi, key_size, dec_bytes)
                pad_end = 0; for (i = 3; i <= key_size; i++) { if (dec_bytes[i] == 0) { pad_end = i; break } }
                if (pad_end == 0) exit 4
                for (i = pad_end + 1; i <= key_size; i++) { if (dec_bytes[i] != 0) printf "%c", dec_bytes[i] }
                offset += key_size
            }
        }
    }'
}

t3_encode_value() {
    T3_RAND_COUNTER=$((T3_RAND_COUNTER + 1))
    _seed=$(($(t3_now) + $$ * 131 + T3_RAND_COUNTER * 9973))
    t3_rsa_crypt "enc" "$1" "$T3_RSA_PUBLIC_KEY" "$_seed"
}
t3_decode_response() { t3_rsa_crypt "dec" "$1" "$T3_RSA_PUBLIC_KEY" 1; }

t3_json_get() {
    T3_JSON_STR="$1" t3_awk -v target="$2" '
    function hex_val(h,    i, c, v, idx, digits) {
        digits = "0123456789abcdef"; h = tolower(h); v = 0
        for (i = 1; i <= length(h); i++) { c = substr(h, i, 1); idx = index(digits, c); if (idx == 0) return -1; v = v * 16 + (idx - 1) }
        return v
    }
    function codepoint_to_utf8(cp,    b1, b2, b3, b4) {
        if (cp <= 0) return ""
        if (cp < 128) { return sprintf("%c", cp) } 
        else if (cp < 2048) { b1 = 192 + int(cp / 64); b2 = 128 + (cp % 64); return sprintf("%c%c", b1, b2) } 
        else if (cp < 65536) { b1 = 224 + int(cp / 4096); b2 = 128 + (int(cp / 64) % 64); b3 = 128 + (cp % 64); return sprintf("%c%c%c", b1, b2, b3) } 
        else { b1 = 240 + int(cp / 262144); b2 = 128 + (int(cp / 4096) % 64); b3 = 128 + (int(cp / 64) % 64); b4 = 128 + (cp % 64); return sprintf("%c%c%c%c", b1, b2, b3, b4) }
    }
    function skip_ws() { while (pos <= slen) { ch = substr(s, pos, 1); if (ch == " " || ch == "\t" || ch == "\r" || ch == "\n") pos++; else break } }
    function parse_string(    res, ch, esc, h4, cp, h4b, cp2, full) {
        if (substr(s, pos, 1) != "\"") return ""; pos++; res = ""
        while (pos <= slen) {
            ch = substr(s, pos, 1); pos++
            if (ch == "\"") return res
            if (ch == "\\") {
                if (pos > slen) break
                esc = substr(s, pos, 1); pos++
                if (esc == "\"" || esc == "\\" || esc == "/") res = res esc
                else if (esc == "n") res = res "\n"
                else if (esc == "r") res = res "\r"
                else if (esc == "t") res = res "\t"
                else if (esc == "b") res = res "\b"
                else if (esc == "f") res = res "\f"
                else if (esc == "u" && pos + 3 <= slen) {
                    h4 = substr(s, pos, 4); pos += 4; cp = hex_val(h4)
                    if (cp >= 55296 && cp <= 56319 && substr(s, pos, 2) == "\\u" && pos + 5 <= slen) {
                        h4b = substr(s, pos + 2, 4); cp2 = hex_val(h4b)
                        if (cp2 >= 56320 && cp2 <= 57343) { pos += 6; full = 65536 + (cp - 55296) * 1024 + (cp2 - 56320); res = res codepoint_to_utf8(full); continue }
                    }
                    res = res codepoint_to_utf8(cp)
                } else { res = res esc }
            } else { res = res ch }
        }
        return res
    }
    function skip_nested(open_c, close_c,    depth, ch) {
        depth = 1; pos++
        while (pos <= slen && depth > 0) {
            ch = substr(s, pos, 1)
            if (ch == "\"") { parse_string() } else if (ch == open_c) { depth++; pos++ } else if (ch == close_c) { depth--; pos++ } else { pos++ }
        }
    }
    function parse_value(    ch, start, raw) {
        skip_ws(); if (pos > slen) return ""
        ch = substr(s, pos, 1)
        if (ch == "\"") { return parse_string() } 
        else if (ch == "{") { start = pos; skip_nested("{", "}"); return substr(s, start, pos - start) } 
        else if (ch == "[") { start = pos; skip_nested("[", "]"); return substr(s, start, pos - start) } 
        else {
            start = pos
            while (pos <= slen) { ch = substr(s, pos, 1); if (ch == "," || ch == "}" || ch == "]" || ch == " " || ch == "\t" || ch == "\r" || ch == "\n") break; pos++ }
            raw = substr(s, start, pos - start); if (raw == "null") return ""; return raw
        }
    }
    BEGIN {
        s = ENVIRON["T3_JSON_STR"]; slen = length(s); pos = 1; skip_ws()
        if (substr(s, pos, 1) != "{") exit 1
        pos++; found = 0
        while (pos <= slen) {
            skip_ws(); if (substr(s, pos, 1) == "}") break
            if (substr(s, pos, 1) != "\"") exit 1
            k = parse_string(); skip_ws(); if (substr(s, pos, 1) != ":") exit 1
            pos++; v = parse_value()
            if (k == target) { printf "%s", v; found = 1; break }
            skip_ws(); if (substr(s, pos, 1) == ",") pos++; else if (substr(s, pos, 1) == "}") break; else exit 1
        }
        exit (found ? 0 : 1)
    }'
}

t3_http_post_once() {
    _url="$1"; _body="$2"
    case "$T3_HTTP_MODE" in
        curl)
            _resp=$(curl -sS -k --connect-timeout 5 --max-time 10 -H "Content-Type: application/x-www-form-urlencoded" -X POST --data "$_body" -w '\n%{http_code}' "$_url" 2>/dev/null); _rc=$?
            [ "$_rc" -ne 0 ] && return 1
            _code=$(printf '%s' "$_resp" | t3_awk 'END{print}')
            case "$_code" in 408|5[0-9][0-9]|000|"") return 1 ;; esac
            _content=$(printf '%s' "$_resp" | t3_awk 'NR>1{print prev} {prev=$0}')
            [ -z "$_content" ] && return 1
            printf '%s' "$_content"; return 0 ;;
        *) return 1 ;;
    esac
}

t3_request_json() {
    _api_code="$1"; _post_body="$2"
    T3_LAST_OK=0; T3_LAST_JSON=""
    _try_list="$T3_CURRENT_SERVER
$(printf '%s\n' "$T3_SHUFFLED_SERVERS" | t3_awk -v cur="$T3_CURRENT_SERVER" '$0 != cur {print}')"
    for _srv in $_try_list; do
        [ -z "$_srv" ] && continue
        _base=$(printf '%s' "$_srv" | t3_awk '{sub(/\/+$/, ""); print}')
        _raw=$(t3_http_post_once "$_base/$_api_code" "$_post_body") || continue
        _decoded=$(t3_decode_response "$_raw") || continue
        if t3_json_get "$_decoded" "code" >/dev/null 2>&1; then
            T3_CURRENT_SERVER="$_srv"; T3_LAST_OK=1; T3_LAST_JSON="$_decoded"; return 0
        fi
    done
    return 1
}

t3_encode_params() {
    T3_LAST_S_ORIGINAL=""; T3_LAST_POST_BODY=""; _parts=""
    while [ $# -ge 2 ]; do
        _k="$1"; _v="$2"; shift 2
        _enc=$(t3_encode_value "$_v") || return 1
        if [ -z "$_parts" ]; then _parts="${_k}=${_enc}"; else _parts="${_parts}&${_k}=${_enc}"; fi
    done
    T3_LAST_S_ORIGINAL="${_parts}&${T3_APPKEY}"
    _s_md5=$(t3_md5 "$T3_LAST_S_ORIGINAL"); _enc_s=$(t3_encode_value "$_s_md5") || return 1
    T3_LAST_POST_BODY="${_parts}&s=${_enc_s}"
    return 0
}

t3_get_latest_version() {
    T3_LAST_OK=0; T3_LAST_MSG=""
    t3_encode_params "t" "$(t3_now)" || return 1
    t3_request_json "$T3_VERSION_CODE" "$T3_LAST_POST_BODY" || return 1
    _code=$(t3_json_get "$T3_LAST_JSON" "code"); _msg=$(t3_json_get "$T3_LAST_JSON" "msg")
    if [ "$_code" != "200" ]; then T3_LAST_OK=0; return 1; fi
    T3_LAST_OK=1; T3_LAST_MSG="$_msg"; return 0
}

t3_get_notice() {
    T3_LAST_OK=0; T3_LAST_MSG=""
    t3_encode_params "t" "$(t3_now)" || return 1
    t3_request_json "$T3_NOTICE_CODE" "$T3_LAST_POST_BODY" || return 1
    _code=$(t3_json_get "$T3_LAST_JSON" "code"); _msg=$(t3_json_get "$T3_LAST_JSON" "msg")
    if [ "$_code" != "200" ]; then T3_LAST_OK=0; return 1; fi
    T3_LAST_OK=1; T3_LAST_MSG="$_msg"; return 0
}

# ==========================================
# 智能测速更新模块 (修复覆盖真实文件)
# ==========================================
qy_github_update() {
    inf "正在测试 GitHub 加速节点..."
    RAW_URL="https://raw.githubusercontent.com/$GITHUB_USER/$GITHUB_REPO/$GITHUB_BRANCH"
    
    PROXY1="https://ghproxy.net/$RAW_URL"
    PROXY2="https://mirror.ghproxy.com/$RAW_URL"
    PROXY3="https://gh.api.99988866.xyz/$RAW_URL"
    PROXY4="$RAW_URL"
    
    FASTEST_URL=""
    MIN_TIME="99.0"
    
    for url in "$PROXY1" "$PROXY2" "$PROXY3" "$PROXY4"; do
        _t=$(curl -o /dev/null -s -k -w "%{time_total}" --connect-timeout 3 "$url/version.txt" 2>/dev/null)
        if echo "$_t" | grep -qE '^[0-9.]+$'; then
            if echo "$_t $MIN_TIME" | awk '{if ($1 < 99.0 && $1 < $2) exit 0; else exit 1}'; then
                MIN_TIME="$_t"
                FASTEST_URL="$url"
            fi
        fi
    done
    
    if [ -z "$FASTEST_URL" ]; then
        bad "所有 GitHub 节点均不可用！"
        sleep 3
        return 1
    fi
    
    inf "最优节点: $FASTEST_URL (延迟 ${MIN_TIME}s)"
    
    DL_FILE="/sdcard/qy_update_tmp.sh"
    rm -f "$DL_FILE"
    
    inf "正在下载新版脚本..."
    curl -L -k -A "Mozilla/5.0" --progress-bar --connect-timeout 10 --max-time 60 "$FASTEST_URL/$GITHUB_FILE" -o "$DL_FILE"
    echo ""
    
    if [ -s "$DL_FILE" ] && grep -q "七叶团队加密中" "$DL_FILE" 2>/dev/null; then
        inf "校验通过，正在覆盖真实文件..."
        
        TARGET="${QY_REAL_PATH:-$SELF}"
        if [ -z "$TARGET" ] || [ ! -f "$TARGET" ]; then
            TARGET="$SELF"
        fi
        
        inf "目标文件: $TARGET"
        
        chmod +x "$DL_FILE"
        cat "$DL_FILE" > "$TARGET" 2>/dev/null
        if [ $? -ne 0 ] || [ ! -s "$TARGET" ]; then
            cp -f "$DL_FILE" "$TARGET" 2>/dev/null
        fi
        
        if grep -q "七叶团队加密中" "$TARGET" 2>/dev/null && [ -s "$TARGET" ]; then
            chmod +x "$TARGET"
            rm -f "$DL_FILE"
            ok "更新覆盖成功！"
            gapo
            warn "请务必【彻底退出当前终端窗口】或【结束终端进程】"
            warn "然后【重新手动运行一次】该脚本，新版本才会真正生效！"
            log "云更新成功，已覆盖到 $TARGET"
            pause_any
            exit 0
        else
            bad "覆盖失败！请确认该目录是否有写入权限。"
            rm -f "$DL_FILE"
            sleep 3
            return 1
        fi
    else
        bad "下载失败或文件不完整（检查 GitHub 上的 $GITHUB_FILE 是否存在）！"
        rm -f "$DL_FILE"
        sleep 3
        return 1
    fi
}

t3_main() {
    t3_detect_env || return 0
    echo "正在获取数据..."
    SERVER_PORT="0"
    if t3_get_latest_version; then
        SERVER_PORT=$(echo "$T3_LAST_MSG" | tr -d '[:space:]')
    else
        echo "获取服务器信息失败，已跳过公告检查。"
        return 0
    fi
    RAW_NOTICE=""
    if t3_get_notice; then RAW_NOTICE="$T3_LAST_MSG"; fi
    RAW_NOTICE=$(echo "$RAW_NOTICE" | tr -d '\r')
    RAW_NOTICE=$(echo "$RAW_NOTICE" | sed 's/｜/|/g')
    DOWNLOAD_URL=$(echo "$RAW_NOTICE" | grep -oE 'https?://[a-zA-Z0-9./?=_%:-]*' | head -n 1)
    UPDATE_MSG="${RAW_NOTICE##*|}"
    
    if [ "$SERVER_PORT" -gt "$T3_LOCAL_PORT" ] 2>/dev/null; then
        echo "========================================"
        echo "   发现新版本 ($T3_DISPLAY_VERSION) - 强制更新"
        echo "========================================"
        echo "【更新内容】:"
        echo "$UPDATE_MSG"
        echo ""
        echo "【下载链接】:"
        echo "$DOWNLOAD_URL"
        echo "========================================"
        while true; do
            printf "请选择更新方式:\n"
            printf "1) 本地下载（推荐使用）\n"
            printf "2) 跳转浏览器下载\n"
            printf "0) 退出\n"
            printf "选择 [0/1/2]: "
            read -r CHOICE
            CHOICE=$(echo "$CHOICE" | tr -d '\r')
            case "$CHOICE" in
                1)
                    qy_github_update
                    return 1
                    ;;
                2)
                    if [ -n "$DOWNLOAD_URL" ]; then
                        echo "正在尝试唤起系统浏览器..."
                        am start -a android.intent.action.VIEW -d "$DOWNLOAD_URL" >/dev/null 2>&1
                        if [ $? -ne 0 ]; then
                            cmd activity start -a android.intent.action.VIEW -d "$DOWNLOAD_URL" >/dev/null 2>&1
                        fi
                        echo "（若浏览器未弹出，请手动复制上方链接去下载）"
                    else
                        echo "未在公告中检测到下载链接。"
                    fi
                    return 1 ;;
                0) return 1 ;;
                *) echo "输入无效，请输入 0、1 或 2。" ;;
            esac
        done
    else
        echo "========================================"
        echo " 当前公告:"
        echo "$UPDATE_MSG"
        echo "========================================"
        echo "当前版本: $T3_DISPLAY_VERSION (端口: $T3_LOCAL_PORT)"
        echo ""
    fi
    return 0
}

if [ "$DRY" != "1" ]; then
  if [ "$(id -u)" != "0" ]; then
    printf '\n  %s正在申请 root...%s\n' "$YEL" "$RST"
    if ! try_root; then
      printf '  %s未取得 root,退出。请先在 root 管理器里给终端授权。%s\n' "$RED" "$RST"
      exit 1
    fi
  fi
fi

if [ "$DRY" != "1" ]; then
    t3_main
    _t3rc=$?
    if [ "$_t3rc" != "0" ]; then
        exit 0
    fi
    printf '\n按回车继续进入七叶清理...'
    IFS= read -r _ 2>/dev/null
fi
DATA_ROOTS=""
add_root() {
  [ -n "$1" ] || return 0
  [ -d "$1" ] || return 0
  case " $DATA_ROOTS " in *" $1 "*) return 0 ;; esac
  DATA_ROOTS="$DATA_ROOTS $1"
}

build_roots() {
  add_root "$ROOT/data/data"
  for d in "$ROOT"/data/user/*; do add_root "$d"; done
  for d in "$ROOT"/data/media/*/Android/data; do add_root "$d"; done
  add_root "$ROOT/sdcard/Android/data"
  add_root "$ROOT/storage/emulated/0/Android/data"
  add_root "$ROOT/storage/self/primary/Android/data"
}

preset_list() {
  cat <<'EOF'
com.tencent.tmgp.dfm|三角洲行动
com.tencent.tmgp.pubgmhd|和平精英
com.tencent.mf.uam|暗区突围
com.tencent.tmgp.sgame|王者荣耀
com.tencent.lolm|英雄联盟手游
com.tencent.tmgp.cf|穿越火线·枪战王者
com.tencent.tmgp.cod|使命召唤手游
com.tencent.tmgp.speedmobile|QQ飞车手游
com.tencent.KiHan|火影忍者
com.tencent.jkchess|金铲铲之战
EOF
}

build_pkgs() {
  : > "$TMP/.pkgs"
  if [ "$DRY" != "1" ] && command -v pm >/dev/null 2>&1; then
    pm list packages 2>/dev/null | sed 's/^package://' | sort -u > "$TMP/.pkgs"
  fi
  if [ ! -s "$TMP/.pkgs" ]; then
    for r in $DATA_ROOTS; do ls "$r" 2>/dev/null; done | grep '^com\.' | sort -u > "$TMP/.pkgs"
  fi
}

is_installed() {
  p="$1"
  for r in $DATA_ROOTS; do [ -d "$r/$p" ] && return 0; done
  if [ -s "$TMP/.pkgs" ] && grep -qx "$p" "$TMP/.pkgs" 2>/dev/null; then return 0; fi
  return 1
}

build_games() {
  preset_list | while IFS='|' read -r pkg name; do
    if is_installed "$pkg"; then ins=1; else ins=0; fi
    printf '%s|%s|%s|0\n' "$pkg" "$name" "$ins"
  done > "$TMP/.games"
  if [ -s "$TMP/.pkgs" ]; then
    grep '^com\.tencent\.' "$TMP/.pkgs" 2>/dev/null | while IFS= read -r pkg; do
      [ -z "$pkg" ] && continue
      case "$pkg" in
        com.tencent.mm|com.tencent.mobileqq|com.tencent.tim|com.tencent.qqlive|com.tencent.qqmusic|com.tencent.wework|com.tencent.android.qqdownloader|com.tencent.edu) continue ;;
      esac
      grep -q "^$pkg|" "$TMP/.games" 2>/dev/null && continue
      printf '%s|%s|1|1\n' "$pkg" "$pkg"
    done >> "$TMP/.games"
  fi
  : > "$TMP/.sel"
}

sel_has() { grep -qx "$1" "$TMP/.sel" 2>/dev/null; }
sel_toggle() {
  p="$1"
  if sel_has "$p"; then
    grep -vx "$p" "$TMP/.sel" > "$TMP/.sel.t" 2>/dev/null
    mv -f "$TMP/.sel.t" "$TMP/.sel"
  else
    printf '%s\n' "$p" >> "$TMP/.sel"
  fi
}

qy_collect_state() {
  _out="$1"
  : > "$_out"
  printf 'TIME=%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" >> "$_out"
  printf 'ANDROID_ID=%s\n' "$(settings get secure android_id 2>/dev/null)" >> "$_out"
  printf 'SERIAL=%s\n' "$(getprop ro.serialno 2>/dev/null)" >> "$_out"
  printf 'MODEL=%s %s\n' "$(getprop ro.product.brand 2>/dev/null)" "$(getprop ro.product.model 2>/dev/null)" >> "$_out"
  printf 'ANDROID_VER=%s\n' "$(getprop ro.build.version.release 2>/dev/null)" >> "$_out"
  _ssaid=""
  for f in "$ROOT"/data/system/users/*/settings_ssaid.xml; do
    [ -f "$f" ] || continue
    _ssaid=$(grep -o 'package="com\.tencent[^"]*"[^>]*value="[^"]*"' "$f" 2>/dev/null | head -20 | tr '\n' '|')
    break
  done
  printf 'SSAID=%s\n' "$_ssaid" >> "$_out"
  for d in /data/local/tmp /data/system/dropbox /data/tombstones /data/anr /data/system/usagestats; do
    if [ -d "$d" ]; then
      _sz=$(du -sk "$d" 2>/dev/null | cut -f1)
      printf 'DIR=%s:%s\n' "$d" "${_sz:-0}" >> "$_out"
    fi
  done
  if [ -s "$TMP/.hits" ]; then
    _hn=$(grep -c . "$TMP/.hits" 2>/dev/null)
    _hk=$(awk -F'|' '{s+=$2} END{print s+0}' "$TMP/.hits" 2>/dev/null)
    printf 'HITS=%s:%s\n' "${_hn:-0}" "${_hk:-0}" >> "$_out"
  fi
}

qy_compare_state() {
  _before="$1"; _after="$2"
  _b_id=$(grep '^ANDROID_ID=' "$_before" 2>/dev/null | cut -d= -f2-)
  _a_id=$(grep '^ANDROID_ID=' "$_after" 2>/dev/null | cut -d= -f2-)
  _b_h=$(grep '^HITS=' "$_before" 2>/dev/null | cut -d= -f2-)
  _a_h=$(grep '^HITS=' "$_after" 2>/dev/null | cut -d= -f2-)
  printf '\n  %s%s清理前 → 清理后对比%s\n' "$BLD" "$CYN" "$RST"
  hr
  if [ -n "$_b_id" ] && [ "$_b_id" != "$_a_id" ]; then
    printf '  android_id:\n'
    printf '    %s旧 %s%s\n' "$GRY" "$_b_id" "$RST"
    printf '    %s新 %s%s  %s(已更换)%s\n' "$GRN" "$_a_id" "$RST" "$GRN" "$RST"
  else
    printf '  android_id: %s (未变化)\n' "${_a_id:-未知}"
  fi
  if [ -n "$_b_h" ] && [ -n "$_a_h" ]; then
    _bn=$(printf '%s' "$_b_h" | cut -d: -f1)
    _bk=$(printf '%s' "$_b_h" | cut -d: -f2)
    _an=$(printf '%s' "$_a_h" | cut -d: -f1)
    _ak=$(printf '%s' "$_a_h" | cut -d: -f2)
    printf '  命中标记: %s 项/%sK → %s 项/%sK\n' "$_bn" "$_bk" "$_an" "$_ak"
    if [ "$_an" -lt "$_bn" ] 2>/dev/null; then
      printf '    %s↓ 减少 %s 项 / %sK%s\n' "$GRN" "$((_bn - _an))" "$((_bk - _ak))" "$RST"
    fi
  fi
}

qy_write_report() {
  _type="$1"; _before="$2"; _after="$3"; _extra="$4"
  ensure_qdir || return 1
  _report="$QDIR/报告_$(date +%Y%m%d_%H%M%S).txt"
  {
    echo "════════ 七叶清理报告 ════════"
    echo "类型: $_type"
    echo "时间: $(date '+%Y-%m-%d %H:%M:%S')"
    echo ""
    echo "【设备信息】"
    grep -E '^(MODEL|ANDROID_VER|ANDROID_ID|SERIAL)=' "$_after" 2>/dev/null | sed 's/^/  /'
    echo ""
    echo "【清理前】"
    cat "$_before" 2>/dev/null | sed 's/^/  /'
    echo ""
    echo "【清理后】"
    cat "$_after" 2>/dev/null | sed 's/^/  /'
    echo ""
    echo "【明细】"
    printf '%s\n' "$_extra" 2>/dev/null | sed 's/^/  /'
    echo ""
    echo "════════ 报告结束 ════════"
  } > "$_report" 2>/dev/null
  [ -s "$_report" ] && ok "报告已保存: $_report"
  log "报告已保存: $_report"
}

card_ok() {
  c=$(printf '%s' "$1" | tr -d ' \t\r\n')
  c=$(printf '%s' "$c" | sed 's/^@*//')
  lc=$(printf '%s' "$c" | tr '[:upper:]' '[:lower:]')
  [ "$lc" = "qiyeys" ] && return 0
  return 1
}

save_card() {
  ensure_qdir || return 1
  printf '%s\n' "$1" > "$CARD_FILE" 2>/dev/null
  [ -s "$CARD_FILE" ] && return 0
  return 1
}

load_saved_card() {
  [ -s "$CARD_FILE" ] || return 1
  CARD=$(head -n 1 "$CARD_FILE" 2>/dev/null | tr -d '\r\n')
  [ -n "$CARD" ] || return 1
  card_ok "$CARD" || return 1
  return 0
}

ui_login() {
  tries=0
  while :; do
    ui_banner
    printf '  %s%s%s\n' "$BLD" "请输入卡密" "$RST"
    gapo
    printf '  %s%s%s\n' "$DIM" "官方频道 $AUTH" "$RST"
    gapo
    if ! ask "卡密:"; then return 1; fi
    if card_ok "$REPLY"; then
      CARD=$(printf '%s' "$REPLY" | tr -d ' \t\r\n')
      if save_card "$CARD"; then
        ok "卡密正确,已记录"
        log "卡密验证通过: $CARD"
      else
        ok "卡密正确"
        warn "卡密文件写入失败(目录没权限),本次仍可正常使用"
        log "卡密验证通过(未写入文件): $CARD"
      fi
      sleep 1
      return 0
    fi
    tries=$((tries + 1))
    log "卡密验证失败 第${tries}次"
    gapo
    bad "卡密不正确,请重新输入"
    if [ "$tries" -ge 3 ]; then
      gapo
      say0 "连续 3 次错误,已退出。"
      log "卡密连续错误,退出"
      return 1
    fi
    sleep 1
  done
}

ui_disclaimer() {
  ui_banner
  printf '  %s%s\n' "$RED" "  ============== 免责声明 · 请认真阅读 =============="
  printf '%s\n' "$RST"
  printf '  %s  本文件 无任何病毒或格机代码%s\n' "$RED" "$RST"
  printf '  %s  如遇到无法开机或无限重启等问题 均对本文件无关%s\n' "$RED" "$RST"
  printf '  %s  本文件如果遇到 收费等问题 并非七叶团队制作 请注意查看%s\n' "$RED" "$RST"
  printf '  %s  本文件只授予同意之后才进行清理 使用代表同意%s\n' "$RED" "$RST"
  printf '  %s  认准官方频道 %s%s\n' "$RED" "$AUTH" "$RST"
  printf '%s\n' "$RST"
  printf '  %s%s\n' "$RED" "  ===================================================="
  printf '%s\n' "$RST"
  gapo
  say0 "${BLD}请在下面填写「同意」才能进入程序${RST}"
  say0 "${GRY}不填直接回车 = 退出。${RST}"
  gapo
  if ! ask "填写同意:"; then return 1; fi
  ans=$(printf '%s' "$REPLY" | tr -d ' \t\r\n')
  case "$ans" in
    同意|同意。|同意!|同意！|同意,|同意，|同意. )
      ok "已同意,正在进入程序"
      log "免责声明: 已同意"
      sleep 1
      return 0 ;;
    *)
      gapo
      say0 "未填写同意,已退出,未做任何改动。"
      log "免责声明: 未同意,退出"
      return 1 ;;
  esac
}

flow_boot() {
  ensure_qdir || warn "数据目录 $QDIR 建不了,日志与卡密本次不记录"
  log "======== 程序启动 ========"
  if load_saved_card; then
    ui_banner
    printf '  %s%s%s\n' "$BLD" "检测到已保存的卡密" "$RST"
    gapo
    say0 "${GRY}卡密: $CARD${RST}"
    gapo
    say0 "已保留卡密输入 Y进入程序"
    gapo
    if ! ask "自动登录? [Y/n]"; then return 1; fi
    case "$REPLY" in
      ""|y|Y|yes|YES)
        ok "已自动载入卡密"
        log "卡密自动登录: $CARD" ;;
      *)
        rm -f "$CARD_FILE" 2>/dev/null
        log "用户放弃自动登录,重新输入卡密"
        ui_login || return 1 ;;
    esac
  else
    ui_login || return 1
  fi
  ui_disclaimer || return 1
  return 0
}

flow_change_card() {
  ui_banner
  printf '  %s%s%s\n' "$BLD" "更换卡密" "$RST"
  gapo
  say0 "${GRY}当前卡密: ${CARD:-无}${RST}"
  gapo
  if ! ask "确认更换? [y/N]"; then return 0; fi
  case "$REPLY" in
    y|Y)
      rm -f "$CARD_FILE" 2>/dev/null
      log "用户选择更换卡密"
      if ui_login; then
        gapo
        ok "卡密已更换"
        log "卡密已更换: $CARD"
      fi ;;
    *) say0 "已取消。" ;;
  esac
  pause_any
}

# ==========================================
# 自定义包名
# ==========================================
select_games() {
  total=$(grep -c . "$TMP/.games" 2>/dev/null)
  [ -z "$total" ] && total=0
  while :; do
    ui_banner
    say0 "${BLD}选择要清理的游戏(选哪个清哪个)${RST}"
    gapo
    i=0
    while IFS='|' read -r pkg name ins ext; do
      i=$((i + 1))
      if sel_has "$pkg"; then mk="${GRN}[x]${RST}"; else mk="${GRY}[ ]${RST}"; fi
      if [ "$ins" = "1" ]; then st="${GRN}已装${RST}"; else st="${GRY}未装${RST}"; fi
      if [ "$ext" = "1" ]; then nm="$name ${DIM}(其他)${RST}"; else nm="$name"; fi
      printf '   %s %2d  %s\n        %s%s%s  %s\n' "$mk" "$i" "$nm" "$GRY" "$pkg" "$RST" "$st"
    done < "$TMP/.games"
    gapo
    sel_n=$(grep -c . "$TMP/.sel" 2>/dev/null)
    [ -z "$sel_n" ] && sel_n=0
    printf '   %s已选 %s 个%s\n' "$GRY" "$sel_n" "$RST"
    gapo
    printf '   %s输入编号切换 / a 全选 / n 清空 / add 添加包名 / 回车开始%s\n' "$GRY" "$RST"
    if ! ask ">"; then return 1; fi
    case "$REPLY" in
      "" ) if [ "$sel_n" -gt 0 ]; then return 0; else warn "至少选一个"; sleep 1; fi ;;
      a|A|all|ALL)
        while IFS='|' read -r pkg name ins ext; do printf '%s\n' "$pkg"; done < "$TMP/.games" | sort -u > "$TMP/.sel" ;;
      n|N|none|NONE) : > "$TMP/.sel" ;;
      add|ADD)
        gapo
        if ask "请输入要添加的包名 (多个用空格隔开):"; then
          for newpkg in $REPLY; do
            case "$newpkg" in
              *[a-zA-Z]*.*)
                if ! grep -q "^$newpkg|" "$TMP/.games" 2>/dev/null; then
                  printf '%s|%s|1|1\n' "$newpkg" "自定义-$newpkg" >> "$TMP/.games"
                  ok "已添加: $newpkg"
                else
                  warn "已存在: $newpkg"
                fi
                ;;
              *) warn "包名格式错误，跳过: $newpkg" ;;
            esac
          done
        fi
        ;;
      *)
        for n in $REPLY; do
          case "$n" in ''|*[!0-9]*) continue ;; esac
          [ "$n" -lt 1 ] && continue
          [ "$n" -gt "$total" ] && continue
          pkg=$(sed -n "${n}p" "$TMP/.games" | cut -d'|' -f1)
          [ -n "$pkg" ] && sel_toggle "$pkg"
        done ;;
    esac
  done
}

realpath_of() {
  rp=$(readlink -f "$1" 2>/dev/null)
  [ -z "$rp" ] && rp="$1"
  printf '%s' "$rp"
}

find_hits_in() {
  base="$1"
  [ -d "$base" ] || return 0
  find "$base" -maxdepth 5 \
    \( -iname '*ace*' -o -iname '*anticheat*' -o -iname '*anti_cheat*' -o -iname '*risk*' \
       -o -iname '*tp_*' -o -iname '*tpd*' -o -iname '*tmg*' -o -iname '*bugly*' \
       -o -iname '*beacon*' -o -iname '*oaid*' -o -iname '*deviceid*' -o -iname '*device_id*' \
       -o -iname '*android_id*' -o -iname '*imei*' -o -iname '*mark*' -o -iname '*ban*' \
       -o -iname '*cheat*' -o -iname '*gcloud*' \) \
    ! -iname '*face*' ! -iname '*space*' ! -iname '*trace*' ! -iname '*place*' ! -iname '*replace*' \
    -print 2>/dev/null
}

owner_of() {
  o=$(printf '%s' "$1" | sed -n 's#.*/data/\(data\|user/[0-9]*\)/\([^/]*\)/.*#\2#p')
  [ -z "$o" ] && o=$(printf '%s' "$1" | sed -n 's#.*/Android/data/\([^/]*\)/.*#\1#p')
  printf '%s' "$o"
}

collapse() {
  f="$1"
  [ -s "$f" ] || return 0
  awk -F'|' '
    { p[NR]=$3; o[NR]=$1; k[NR]=$2; has[$3]=1 }
    END {
      for (i=1; i<=NR; i++) {
        q = p[i]; skip = 0
        while (sub(/\/[^\/]+$/, "", q)) {
          if (q != "" && (q in has)) { skip = 1; break }
        }
        if (!skip) printf "%s|%s|%s\n", o[i], k[i], p[i]
      }
    }' "$f" > "$TMP/.col.tmp" 2>/dev/null
  [ -s "$TMP/.col.tmp" ] && mv -f "$TMP/.col.tmp" "$f"
  rm -f "$TMP/.col.tmp" 2>/dev/null
  return 0
}

scan_all() {
  n_sel=$(grep -c . "$TMP/.sel" 2>/dev/null)
  [ -z "$n_sel" ] && n_sel=0
  : > "$TMP/.rawx"
  k=0
  while IFS= read -r pkg; do
    [ -z "$pkg" ] && continue
    k=$((k + 1))
    printf '   %s扫描 %s/%s%s  %s\n' "$GRY" "$k" "$n_sel" "$RST" "$pkg"
    for r in $DATA_ROOTS; do
      find_hits_in "$r/$pkg" >> "$TMP/.rawx"
    done
  done < "$TMP/.sel"
  for t in "$ROOT/data/local/tmp" "$ROOT/data/local"; do
    [ -d "$t" ] || continue
    find "$t" -maxdepth 1 -type f \
      \( -iname '*ace*' -o -iname '*tp_*' -o -iname '*anticheat*' \) -print 2>/dev/null >> "$TMP/.rawx"
  done
  : > "$TMP/.hits"
  if [ -s "$TMP/.rawx" ]; then
    while IFS= read -r f; do realpath_of "$f"; printf '\n'; done < "$TMP/.rawx" \
      | sort -u | while IFS= read -r rp; do
        [ -z "$rp" ] && continue
        [ -e "$rp" ] || continue
        bn=$(basename "$rp" 2>/dev/null)
        if grep -qx "$bn" "$TMP/.sel" 2>/dev/null; then continue; fi
        ow=$(owner_of "$rp")
        kb=$(du -sk "$rp" 2>/dev/null | cut -f1)
        [ -z "$kb" ] && kb=0
        printf '%s|%s|%s\n' "$ow" "$kb" "$rp"
      done > "$TMP/.hits"
  fi
  rm -f "$TMP/.rawx" 2>/dev/null
  collapse "$TMP/.hits"
}

collect_remaining() {
  out="$1"
  : > "$out"
  : > "$TMP/.rawy"
  while IFS= read -r pkg; do
    [ -z "$pkg" ] && continue
    for r in $DATA_ROOTS; do
      find_hits_in "$r/$pkg" >> "$TMP/.rawy"
    done
  done < "$TMP/.sel"
  if [ -s "$TMP/.rawy" ]; then
    while IFS= read -r f; do realpath_of "$f"; printf '\n'; done < "$TMP/.rawy" \
      | sort -u | while IFS= read -r rp; do
        [ -z "$rp" ] && continue
        [ -e "$rp" ] || continue
        bn=$(basename "$rp" 2>/dev/null)
        if grep -qx "$bn" "$TMP/.sel" 2>/dev/null; then continue; fi
        ow=$(owner_of "$rp")
        kb=$(du -sk "$rp" 2>/dev/null | cut -f1)
        [ -z "$kb" ] && kb=0
        printf '%s|%s|%s\n' "$ow" "$kb" "$rp"
      done >> "$out"
  fi
  rm -f "$TMP/.rawy" 2>/dev/null
  collapse "$out"
}

human_size() {
  kb="$1"
  if [ "$kb" -ge 1048576 ]; then printf '%sG' "$((kb / 1048576))"
  elif [ "$kb" -ge 1024 ]; then printf '%sM' "$((kb / 1024))"
  else printf '%sK' "$kb"; fi
}

show_hits() {
  n=$(grep -c . "$TMP/.hits" 2>/dev/null)
  [ -z "$n" ] && n=0
  if [ "$n" -eq 0 ]; then
    ok "没有在本机发现匹配的标记残留"
    gapo
    say0 "${GRY}服务端下发的信誉/封禁标记属于账号维度,本机删不掉;"
    say0 "本工具清的是本机反作弊缓存与设备指纹。${RST}"
    return 1
  fi
  say0 "${BLD}命中 ${n} 项${RST}"
  gapo
  i=0
  tkb=0
  while IFS='|' read -r owner kb p; do
    i=$((i + 1))
    tkb=$((tkb + kb))
    printf '   %2d  %s%6s%s  %s\n' "$i" "$YEL" "$(human_size "$kb")" "$RST" "$p"
  done < "$TMP/.hits"
  gapo
  printf '   %s合计 %s · %s 项%s\n' "$GRY" "$(human_size "$tkb")" "$n" "$RST"
  return 0
}

check_charred() {
  : > "$TMP/.charred"
  : > "$TMP/.charred.paths"
  for d in "$ROOT/data/system" "$ROOT/data/misc" "$ROOT/data/vendor" "$ROOT/data/property"; do
    [ -d "$d" ] || continue
    find "$d" -maxdepth 3 \
      \( -iname '*tencent*' -o -iname '*ace*' -o -iname '*tmg*' -o -iname '*risk*' -o -iname '*cheat*' \) \
      ! -iname '*face*' ! -iname '*space*' ! -iname '*trace*' ! -iname '*place*' ! -iname '*replace*' \
      -print 2>/dev/null | head -40 | while IFS= read -r pp; do
        printf '%s\n' "系统保护区标记: $pp" >> "$TMP/.charred"
        printf '%s\n' "$pp" >> "$TMP/.charred.paths"
      done
  done
  while IFS='|' read -r owner kb p; do
    case "$p" in
      */data/system/*|*/data/misc/*|*/data/vendor/*|*/data/property/*|*/system/*|*/vendor/*)
        printf '%s\n' "系统保护目录内有标记: $p" >> "$TMP/.charred"
        printf '%s\n' "$p" >> "$TMP/.charred.paths" ;;
    esac
    if command -v lsattr >/dev/null 2>&1; then
      a=$(lsattr -d "$p" 2>/dev/null | cut -d' ' -f1)
      case "$a" in *i*)
        printf '%s\n' "标记带不可变属性: $p" >> "$TMP/.charred"
        printf '%s\n' "$p" >> "$TMP/.charred.paths" ;; esac
    fi
    if [ ! -w "$p" ]; then
      printf '%s\n' "$p" >> "$TMP/.charred.paths"
    fi
  done < "$TMP/.hits"
  if [ "$DRY" != "1" ] && command -v getprop >/dev/null 2>&1; then
    getprop 2>/dev/null | grep -E '^\[(persist\.tencent|persist\.ace|persist\.risk)' | head -5 | while IFS= read -r pl; do
      printf '%s\n' "常驻属性: $pl" >> "$TMP/.charred"
    done
  fi
  n=$(grep -c . "$TMP/.charred" 2>/dev/null)
  [ -z "$n" ] && n=0
  [ "$n" -gt 0 ] && printf '1' || printf '0'
}

show_charred() {
  gapo
  printf '  %s%s\n' "$RED" "  ============ 设备状态异常 ============"
  printf '  %s%s%s\n' "$RED" "$BLD" "😂😂您的设备已黑成炭,请自行线刷机🤣🤣" "$RST"
  printf '  %s%s\n' "$RED" "  ====================================="
  printf '%s\n' "$RST"
  gapo
  say0 "判定依据:"
  while IFS= read -r line; do printf '   %s·%s %s\n' "$RED" "$RST" "$line"; done < "$TMP/.charred"
  gapo
  say0 "${GRY}这类标记在系统保护区 / 带不可变属性 / 没有写权限,普通删除会被系统挡回来。${RST}"
  say0 "${GRY}仍然可以强行清理:会先去掉只读属性、把分区挂成可写再删,"
  say0 "能清掉多少看你这台机器的系统分区状态,清不掉的部分才会需要线刷。${RST}"
  gapo
}

build_extra() {
  : > "$TMP/.extra"
  if [ -s "$TMP/.charred.paths" ]; then
    sort -u "$TMP/.charred.paths" 2>/dev/null | while IFS= read -r p; do
      [ -n "$p" ] || continue
      [ -e "$p" ] || continue
      qy_is_protected "$p" && continue
      grep -qxF "$p" "$TMP/.hits" 2>/dev/null && continue
      _bn=$(basename "$p" 2>/dev/null | tr '[:upper:]' '[:lower:]')
      case "$_bn" in
        *ace*|*anticheat*|*anti_cheat*|*risk*|*tp_*|*tpd*|*tmg*|*bugly*|*beacon*|*oaid*|*deviceid*|*device_id*|*android_id*|*imei*|*mark*|*ban*|*cheat*|*gcloud*) ;;
        *) continue ;;
      esac
      case "$p" in
        /|/data|/data/data|/data/user|/data/system|/data/misc|/data/vendor|/data/property) continue ;;
        /sdcard|/storage|/system|/vendor|/product|/system_ext|/data/local|/data/local/tmp) continue ;;
      esac
      ow=$(owner_of "$p")
      kb=$(du -sk "$p" 2>/dev/null | cut -f1)
      [ -z "$kb" ] && kb=0
      printf '%s|%s|%s\n' "$ow" "$kb" "$p"
    done >> "$TMP/.extra"
    collapse "$TMP/.extra"
  fi
  return 0
}

kill_charred_props() {
  [ "$DRY" = "1" ] && return 0
  [ -s "$TMP/.charred" ] || return 0
  sed -n 's/^常驻属性: \[\([^]]*\)\].*/\1/p' "$TMP/.charred" 2>/dev/null | sort -u > "$TMP/.props"
  while IFS= read -r k; do
    [ -n "$k" ] || continue
    if command -v resetprop >/dev/null 2>&1; then
      resetprop -d "$k" 2>/dev/null || resetprop "$k" "" 2>/dev/null
    else
      setprop "$k" "" 2>/dev/null
    fi
  done < "$TMP/.props"
  return 0
}

qy_remount_rw() {
  mp=$(printf '%s' "$1" | sed -n 's#^\(/[^/]*\).*#\1#p')
  case "$mp" in
    /system|/vendor|/system_ext|/product|/data|/cache) ;;
    *) return 0 ;;
  esac
  mount -o remount,rw "$mp" 2>/dev/null
  return 0
}

safe_rm() {
  p="$1"
  [ -n "$p" ] || return 1
  qy_is_protected "$p" && return 1
  case "$p" in
    /|/data|/data/data|/data/user|/data/system|/data/misc|/data/vendor|/data/property) return 1 ;;
    /sdcard|/storage|/system|/vendor|/product|/system_ext|/data/local|/data/local/tmp) return 1 ;;
  esac
  case "$p" in
    */data/data/*/*|*/data/user/*/*/*|*/Android/data/*/*) ;;
    *)
      [ "$FORCE" = "1" ] || return 1
      case "$p" in
        /data/*|/system/*|/vendor/*|/product/*|/system_ext/*|/sdcard/*|/storage/*) ;;
        */data/*|*/system/*|*/vendor/*|*/product/*|*/system_ext/*|*/sdcard/*|*/storage/*) ;;
        *) return 1 ;;
      esac ;;
  esac
  chattr -i "$p" 2>/dev/null
  chmod -R u+w "$p" 2>/dev/null
  rm -rf -- "$p" 2>/dev/null
  [ -e "$p" ] || return 0
  qy_remount_rw "$p"
  chattr -i "$p" 2>/dev/null
  chmod -R u+w "$p" 2>/dev/null
  rm -rf -- "$p" 2>/dev/null
  [ -e "$p" ] && return 1
  return 0
}

do_backup() {
  [ "$BAK" = "1" ] || return 0
  tgz="$TMP/qm_backup_$(date +%Y%m%d_%H%M%S).tar"
  files=""
  while IFS='|' read -r owner kb p; do files="$files $p"; done < "$TMP/.hits"
  if [ -s "$TMP/.extra" ]; then
    while IFS='|' read -r owner kb p; do files="$files $p"; done < "$TMP/.extra"
  fi
  [ -z "$files" ] && return 0
  tar -cf "$tgz" $files 2>/dev/null && inf "备份已存 $tgz"
}

# ==========================================
# 强制杀进程 + 清理分身/安装包残留
# ==========================================
do_delete() {
  inf "正在强制结束进程，防止占用..."
  while IFS='|' read -r owner kb p; do
    _pkg=$(echo "$p" | sed -n 's#.*/data/data/\([^/]*\)/.*#\1#p')
    [ -z "$_pkg" ] && _pkg=$(echo "$p" | sed -n 's#.*/data/user/[0-9]*/\([^/]*\)/.*#\1#p')
    [ -n "$_pkg" ] && am force-stop "$_pkg" 2>/dev/null
  done < "$TMP/.hits"
  
  n=0; f=0
  while IFS='|' read -r owner kb p; do
    if safe_rm "$p"; then n=$((n + 1)); else f=$((f + 1)); fi
  done < "$TMP/.hits"
  if [ -s "$TMP/.extra" ]; then
    while IFS='|' read -r owner kb p; do
      if safe_rm "$p"; then n=$((n + 1)); else f=$((f + 1)); fi
    done < "$TMP/.extra"
  fi
  
  inf "正在清理安装包残留..."
  if [ -s "$TMP/.sel" ]; then
    while IFS= read -r pkg; do
      [ -z "$pkg" ] && continue
      for appdir in /data/app/*"$pkg"*; do
        [ -d "$appdir" ] || continue
        case "$appdir" in
          */$pkg-*)
            rm -rf "$appdir" 2>/dev/null && inf "已清理安装包残留: $appdir" && n=$((n + 1))
            ;;
        esac
      done
    done < "$TMP/.sel"
  fi
  
  inf "正在清理分身/多用户数据..."
  if [ -s "$TMP/.sel" ]; then
    while IFS= read -r pkg; do
      [ -z "$pkg" ] && continue
      for u in /data/user/*; do
        if [ -d "$u/$pkg" ] && [ "$u" != "/data/user/0" ]; then
          rm -rf "$u/$pkg" 2>/dev/null && inf "已清理分身: $u/$pkg" && n=$((n + 1))
        fi
      done
    done < "$TMP/.sel"
  fi
  
  [ "$FORCE" = "1" ] && kill_charred_props
  [ "$n" -gt 0 ] && ok "已清理 $n 项"
  [ "$f" -gt 0 ] && bad "$f 项删不掉(无权限或只读属性)"
  log "清理结果: 成功 ${n} 项 / 失败 ${f} 项"
  QY_DEL_OK="$n"; QY_DEL_FAIL="$f"
  
  _failed_check=0
  if [ -s "$TMP/.sel" ]; then
    while IFS= read -r pkg; do
      if [ -d "/data/data/$pkg/shared_prefs" ]; then
        _c=$(ls -A "/data/data/$pkg/shared_prefs" 2>/dev/null | wc -l)
        if [ "$_c" -gt 0 ]; then
          warn "$pkg 的 shared_prefs 未完全清空，可能有残留保护"
          _failed_check=$((_failed_check+1))
        fi
      fi
    done < "$TMP/.sel"
  fi
  [ "$_failed_check" -eq 0 ] && ok "自检通过：目标游戏核心配置已全部清空"
  
  if [ "$PCLEAR" = "1" ] && [ "$DRY" != "1" ] && command -v pm >/dev/null 2>&1; then
    while IFS= read -r pkg; do
      [ -z "$pkg" ] && continue
      pm clear "$pkg" >/dev/null 2>&1 && inf "已清应用数据: $pkg"
    done < "$TMP/.sel"
  fi
}

verify_remaining() {
  collect_remaining "$TMP/.hits2"
  if [ -s "$TMP/.extra" ]; then
    while IFS='|' read -r o k p; do
      [ -e "$p" ] && printf '%s|%s|%s\n' "$o" "$k" "$p" >> "$TMP/.hits2"
    done < "$TMP/.extra"
    collapse "$TMP/.hits2"
  fi
  n=$(grep -c . "$TMP/.hits2" 2>/dev/null)
  [ -z "$n" ] && n=0
  printf '%s' "$n"
}

show_need_flash() {
  n="$1"
  gapo
  printf '  %s%s\n' "$RED" "  ============== 无法彻底清除 =============="
  say0 "仍有 ${BLD}$n${RST} 项标记留在设备上,运行态没有权限改写。"
  gapo
  say0 "系统分区 / 分区级缓存 / 只读镜像里,"
  say0 "删文件、恢复出厂、双清都盖不掉,只能整包线刷。"
  gapo
  say0 "${BLD}>> 你需要自行线刷设备${RST}"
  say0 "   1. 先备份要留的数据(线刷)"
  say0 "   2. 按机型下载官方线刷包,用对应工具整包线刷"
  say0 "   3. 刷机选项勾上清除全部数据 / 格式化数据分区"
  say0 "   4. 首次开机别急着登游戏账号"
  gapo
  printf '  %s%s%s\n' "$RED" "  ==========================================" "$RST"
  gapo
}

new_hex() {
  v=""
  if [ -r /dev/urandom ]; then v=$(od -An -N8 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n'); fi
  if [ -z "$v" ]; then v=$(cat /proc/sys/kernel/random/uuid 2>/dev/null | tr -d '-' | cut -c1-16); fi
  [ -z "$v" ] && v=$(date +%s%N 2>/dev/null | cut -c1-16)
  printf '%s' "$v"
}

new_uuid() {
  u=$(cat /proc/sys/kernel/random/uuid 2>/dev/null)
  [ -z "$u" ] && u=$(new_hex)-$(new_hex)
  printf '%s' "$u"
}

reset_advert() {
  if [ "$DRY" = "1" ]; then inf "跳过 广告ID(演练模式)"; return 0; fi
  u=$(new_uuid)
  if settings put secure advertising_id "$u" 2>/dev/null; then
    ok "本机广告 ID 已重置"
  else
    warn "广告 ID 重置失败(该 ROM 屏蔽了该键)"
  fi
}

kill_settings_provider() {
  [ "$DRY" = "1" ] && return 0
  pids=$(pidof com.android.providers.settings 2>/dev/null)
  if [ -z "$pids" ] && command -v ps >/dev/null 2>&1; then
    pids=$(ps -A 2>/dev/null | grep 'providers.settings' | grep -v grep | awk '{print $2}' 2>/dev/null)
  fi
  if [ -n "$pids" ]; then
    kill -9 $pids 2>/dev/null
    sleep 1
    inf "设置服务已停(防止旧指纹回写)"
  fi
}

reset_ssaid() {
  list=$(ls "$ROOT"/data/system/users/*/settings_ssaid.xml 2>/dev/null)
  if [ -z "$list" ]; then
    warn "本机没有 SSAID 表(ROM 差异),改用应用数据清除"
    if [ "$DRY" != "1" ] && command -v pm >/dev/null 2>&1; then
      while IFS= read -r pkg; do
        [ -z "$pkg" ] && continue
        pm clear "$pkg" >/dev/null 2>&1 && inf "已清 $pkg"
      done < "$TMP/.sel"
    fi
    return 0
  fi
  done_n=0
  for f in $list; do
    [ -f "$f" ] || continue
    [ -s "$f" ] || continue
    _orig_lines=$(grep -c '<' "$f" 2>/dev/null)
    _orig_size=$(wc -c < "$f" 2>/dev/null)
    chattr -i "$f" 2>/dev/null
    : > "$TMP/.idpool"
    j=0
    while [ "$j" -lt 64 ]; do
      v=$(new_hex)
      printf '%s\n' "$v" >> "$TMP/.idpool"
      j=$((j + 1))
    done
    if command -v awk >/dev/null 2>&1; then
      awk -v pool="$TMP/.idpool" 'BEGIN{ while ((getline l < pool) > 0) { if (l != "") pa[++pn]=l } }
        { if (index($0, "android_id") > 0) { pi++; sub(/value="[^"]*"/, "value=\"" pa[(pi-1)%pn+1] "\"") } print }' "$f" > "$TMP/.ssaid.new" 2>/dev/null
    else
      nid=$(new_hex)
      sed "s/value=\"[^\"]*\"/value=\"$nid\"/" "$f" > "$TMP/.ssaid.new" 2>/dev/null
    fi
    if [ -s "$TMP/.ssaid.new" ] && grep -q '<settings' "$TMP/.ssaid.new" 2>/dev/null; then
      _new_lines=$(grep -c '<' "$TMP/.ssaid.new" 2>/dev/null)
      _new_size=$(wc -c < "$TMP/.ssaid.new" 2>/dev/null)
      if [ "$_new_lines" -lt $((_orig_lines * 9 / 10)) ] 2>/dev/null || [ "$_new_size" -lt $((_orig_size / 2)) ] 2>/dev/null; then
        bad "SSAID 新文件异常(行数 $_new_lines/$_orig_lines, 大小 $_new_size/$_orig_size)，放弃写入"
        rm -f "$TMP/.ssaid.new"
        continue
      fi
      cp -a "$f" "$f.qy.bak" 2>/dev/null
      cat "$TMP/.ssaid.new" > "$f"
      done_n=$((done_n + 1))
    else
      warn "写入失败: $f"
    fi
  done
  rm -f "$TMP/.ssaid.new" "$TMP/.idpool" 2>/dev/null
  [ "$done_n" -gt 0 ] && ok "本机 ID(SSAID)已重置 · $done_n 个用户配置"
  return 0
}

reset_game_ids() {
  f=""
  for c in "$ROOT"/data/system/users/*/settings_ssaid.xml; do [ -f "$c" ] && f="$c" && break; done
  n=0
  if [ -n "$f" ]; then
    while IFS= read -r pkg; do
      [ -z "$pkg" ] && continue
      c=$(grep -c "package=\"$pkg\"" "$f" 2>/dev/null)
      [ -n "$c" ] && [ "$c" -gt 0 ] && n=$((n + 1))
    done < "$TMP/.sel"
  fi
  if [ "$n" -gt 0 ]; then
    ok "游戏 ID 已重置 · $n 款游戏"
  else
    inf "游戏 ID 记录随应用数据一起清掉了"
  fi
}

reset_props() {
  [ "$DPROP" = "1" ] || return 0
  if ! command -v resetprop >/dev/null 2>&1; then
    warn "深度改机需要 Magisk/KernelSU 的 resetprop,未找到已跳过"
    return 0
  fi
  gapo
  warn "深度改机会临时修改 ro.serialno（仅运行时，重启恢复原值）"
  warn "极少数机型可能导致部分系统服务异常甚至卡开机，"
  warn "如有异常，长按电源键强制重启即可恢复（属性随重启复原）"
  gapo
  if ! ask "确认执行深度改机? [y/N]"; then
    say0 "已跳过深度改机"
    return 0
  fi
  sn=$(new_hex | tr 'a-f' 'A-F' | cut -c1-8)
  resetprop -n ro.serialno "$sn" 2>/dev/null && ok "ro.serialno -> $sn"
  resetprop -n ro.boot.serialno "$sn" 2>/dev/null
  resetprop -n ro.boot.serialno2 "$sn" 2>/dev/null
  warn "深度改机已生效,个别机型重启后可能指纹/相机异常,清一次数据可恢复"
}

do_device_id() {
  gapo
  say0 "${BLD}重置本机 ID + 游戏 ID${RST}"
  log "开始重置本机ID + 游戏ID"
  reset_advert
  kill_settings_provider
  reset_ssaid
  reset_game_ids
  reset_props
  log "ID 重置完成"
}

do_reboot() {
  if [ "$DRY" = "1" ]; then inf "演练模式,不重启"; return 0; fi
  gapo
  warn "5 秒后重启,要取消就按 Ctrl+C"
  log "执行重启"
  t=5
  while [ "$t" -gt 0 ]; do
    printf '\r    %s%d%s ' "$YEL" "$t" "$RST"
    sleep 1
    t=$((t - 1))
  done
  printf '\n'
  svc power reboot 2>/dev/null || reboot 2>/dev/null || setprop sys.powerctl reboot 2>/dev/null
}

flow_clean() {
  select_games || return 1
  ui_banner
  say0 "${BLD}标记检测${RST}"
  gapo
  log "开始清理流程,选中: $(tr '\n' ' ' < "$TMP/.sel" 2>/dev/null)"
  scan_all
  gapo
  if ! show_hits; then
    gapo
    if ask "没命中残留,仍要继续重置 ID + 重启? [y/N]"; then
      case "$REPLY" in
        y|Y) do_device_id; do_reboot ;;
        *) say0 "已退出,未做任何改动。" ;;
      esac
    fi
    return 0
  fi

  FORCE=0
  : > "$TMP/.extra"
  ch=$(check_charred)
  if [ "$ch" = "1" ]; then
    show_charred
    gapo
    printf '   %s1%s  仍然清理  %s黑成炭也照清,系统区也会试着删%s\n' "$GRN" "$RST" "$GRY" "$RST"
    printf '   %s2%s  只重置本机ID + 游戏ID  %s不动文件%s\n' "$GRN" "$RST" "$GRY" "$RST"
    printf '   %s3%s  退出,不做任何改动\n' "$GRY" "$RST"
    gapo
    if ! ask "选择 [1/2/3]:"; then return 1; fi
    case "$REPLY" in
      1|y|Y)
        FORCE=1
        build_extra
        ok "继续清理(强制模式:去只读属性 → 挂可写 → 强删)"
        log "黑成炭: 用户选择强制清理,附加目标 $(grep -c . "$TMP/.extra" 2>/dev/null)" ;;
      2)
        qy_collect_state "$TMP/.snap_before"
        do_device_id
        qy_collect_state "$TMP/.snap_after"
        qy_compare_state "$TMP/.snap_before" "$TMP/.snap_after"
        qy_write_report "深度清理·仅改ID" "$TMP/.snap_before" "$TMP/.snap_after" "仅重置 ID，未删文件"
        gapo
        if ask "现在重启? [y/N]"; then
          case "$REPLY" in y|Y) do_reboot ;; *) say0 "未重启,ID 已改好。" ;; esac
        fi
        return 0 ;;
      *) say0 "已退出,未做任何改动。"; return 0 ;;
    esac
  fi
  gapo
  if [ "$FORCE" = "1" ]; then
    say0 "${GRY}下面除了列表里的标记,黑成炭那几项也会一起强制清理。${RST}"
    gapo
  fi
  say0 "[Y] 清理以上标记 → 重置本机ID+游戏ID → 自动重启"
  say0 "[N] 不清理"
  say0 "[D] 看详情"
  gapo
  while :; do
    if ! ask "选择 [Y/N/D]:"; then return 1; fi
    case "$REPLY" in
      y|Y)
        gapo
        if ! ask "确认清理? 输入 yes 执行:"; then return 1; fi
        if [ "$REPLY" != "yes" ]; then say0 "已取消,未做任何改动。"; return 0; fi
        gapo
        qy_collect_state "$TMP/.snap_before"
        inf "已记录清理前状态"
        do_backup
        QY_DEL_OK=0; QY_DEL_FAIL=0
        do_delete
        gapo
        inf "复查中..."
        remain=$(verify_remaining)
        qy_collect_state "$TMP/.snap_after"
        if [ "$remain" -gt 0 ]; then
          ch=$(check_charred)
          show_need_flash "$remain"
          if [ "$ch" = "1" ]; then
            say0 "${RED}其中包含系统保护区 / 不可变属性项,强制清理也可能被系统挡回。${RST}"
            gapo
          fi
          say0 "${GRY}还留在设备上的 ${remain} 项:${RST}"
          while IFS='|' read -r owner kb p; do printf '        %s\n' "$p"; done < "$TMP/.hits2"
          gapo
          printf '   %s1%s  再强制清一次  %s挂可写 + 去只读属性 + 逐项强删%s\n' "$GRN" "$RST" "$GRY" "$RST"
          printf '   %s2%s  继续重置 ID + 游戏ID 并重启\n' "$GRN" "$RST"
          printf '   %s3%s  停在当前状态\n' "$GRY" "$RST"
          gapo
          if ! ask "选择 [1/2/3]:"; then return 1; fi
          case "$REPLY" in
            1)
              FORCE=1
              : > "$TMP/.hits"
              while IFS='|' read -r o k pp2; do
                [ -n "$pp2" ] && [ -e "$pp2" ] && printf '%s|%s|%s\n' "$o" "$k" "$pp2" >> "$TMP/.hits"
              done < "$TMP/.hits2"
              build_extra
              gapo
              inf "强制清理中..."
              QY_DEL_OK=0; QY_DEL_FAIL=0
              do_delete
              gapo
              remain2=$(verify_remaining)
              qy_collect_state "$TMP/.snap_after2"
              if [ "$remain2" -gt 0 ]; then
                show_need_flash "$remain2"
                say0 "${GRY}还在的:${RST}"
                while IFS='|' read -r o k pp3; do printf '        %s\n' "$pp3"; done < "$TMP/.hits2"
                gapo
                qy_compare_state "$TMP/.snap_before" "$TMP/.snap_after2"
                qy_write_report "深度清理·强制(未清空)" "$TMP/.snap_before" "$TMP/.snap_after2" "剩余 $remain2 项，建议线刷"
                if ask "仍要重置 ID + 游戏ID 并重启? [y/N]"; then
                  case "$REPLY" in
                    y|Y) do_device_id; do_reboot ;;
                    *) say0 "已停在当前状态,未改 ID、未重启。" ;;
                  esac
                fi
              else
                ok "强制清理后复查通过,标记已清空"
                qy_compare_state "$TMP/.snap_before" "$TMP/.snap_after2"
                qy_write_report "深度清理·强制成功" "$TMP/.snap_before" "$TMP/.snap_after2" "强制清理成功 $QY_DEL_OK 项"
                do_device_id
                gapo
                hr
                ok "清理完成,即将重启让新指纹生效"
                do_reboot
              fi
              return 0 ;;
            2)
              do_device_id
              gapo
              qy_write_report "深度清理·部分" "$TMP/.snap_before" "$TMP/.snap_after" "剩余 $remain 项，已重置 ID"
              if ask "现在重启? [y/N]"; then
                case "$REPLY" in y|Y) do_reboot ;; *) say0 "未重启,ID 已改好。" ;; esac
              fi
              return 0 ;;
            *) say0 "已停在当前状态,未改 ID、未重启。" ;;
          esac
          return 0
        fi
        ok "复查通过,标记已清空"
        qy_compare_state "$TMP/.snap_before" "$TMP/.snap_after"
        do_device_id
        qy_collect_state "$TMP/.snap_final"
        qy_write_report "深度清理·成功" "$TMP/.snap_before" "$TMP/.snap_final" "已清 $QY_DEL_OK 项，失败 $QY_DEL_FAIL 项"
        gapo
        hr
        ok "清理完成,即将重启"
        do_reboot
        return 0 ;;
      n|N)
        gapo
        say0 "好的"
        return 0 ;;
      d|D)
        gapo
        while IFS='|' read -r owner kb p; do
          printf '   %s%s%s  %s\n' "$GRY" "$owner" "$RST" "$p"
          printf '        %s%s%s\n' "$DIM" "$(ls -ld "$p" 2>/dev/null | cut -d' ' -f1,3,4,5)" "$RST"
        done < "$TMP/.hits"
        gapo ;;
      *) warn "输入 Y / N / D" ;;
    esac
  done
}

flow_normal_clean() {
  select_games || return 1
  ui_banner
  say0 "${BLD}普通清理（七叶清理 V6 · 已选游戏）${RST}"
  gapo
  say0 "将清理选中游戏的数据、分身、安装包残留。"
  say0 "并重置本机 ID 与游戏 ID，完成后自动重启。"
  gapo
  if ! ask "确认执行普通清理? 输入 yes 执行:"; then return 0; fi
  if [ "$REPLY" != "yes" ]; then say0 "已取消，未做任何改动。"; return 0; fi

  gapo
  inf "准备执行..."
  log "用户选择普通清理,选中: $(tr '\n' ' ' < "$TMP/.sel" 2>/dev/null)"
  
  qy_collect_state "$TMP/.snap_norm_before"
  
  _tmpdir=""
  for d in /sdcard/.qy_tmp /storage/emulated/0/.qy_tmp /data/local/tmp/.qy_tmp; do
    mkdir -p "$d" 2>/dev/null
    if [ -d "$d" ] && [ -w "$d" ]; then _tmpdir="$d"; break; fi
  done
  if [ -z "$_tmpdir" ]; then
    bad "找不到可写的临时目录，无法执行普通清理"
    return 1
  fi
  _tmp="$_tmpdir/qy_normal_$$.sh"
  trap 'rm -f "$_tmp" 2>/dev/null' EXIT INT TERM

  cat > "$_tmp" <<'QY_NORMAL_CLEAN_EOF'
#!/system/bin/sh
V="6.0"
SSAID="/data/system/users/0/settings_ssaid.xml"
SECURE="/data/system/users/0/settings_secure.xml"
BK_ROOT="/data/七叶清理"
BACKUP_DIR=""
LOG=""
CNT=0
SELF=""
SEL_FILE="/data/local/tmp/.sel"

init_log() {
    mkdir -p "$BK_ROOT" 2>/dev/null
    LOG="$BK_ROOT/last_clean.log"
    printf "==== 七叶清理 v%s  %s ====\n" "$V" "$(date '+%Y-%m-%d %H:%M:%S')" > "$LOG" 2>/dev/null
}

log()  { [ -n "$LOG" ] && printf "[%s] %s\n" "$(date +%H:%M:%S)" "$*" >> "$LOG" 2>/dev/null; }
red()  { printf "\033[31m%s\033[0m\n" "$*"; }
grn()  { printf "\033[32m%s\033[0m\n" "$*"; }
yel()  { printf "\033[33m%s\033[0m\n" "$*"; }
cyn()  { printf "\033[36m%s\033[0m\n" "$*"; }
dim()  { printf "\033[2m%s\033[0m\n" "$*"; }
hdr()  { printf "\n\033[36m┌─ %s\033[0m\n" "$*"; log "== $* =="; }
item() { CNT=$((CNT+1)); printf "  \033[32m✓\033[0m %s\n" "$*"; log "OK  $*"; }
skip() { printf "  \033[33m·\033[0m %s\n" "$*"; log "--  $*"; }
bad()  { printf "  \033[31m×\033[0m %s\n" "$*"; log "!!  $*"; }

rand_hex() { od -An -tx1 -N"${1:-8}" /dev/urandom 2>/dev/null | tr -d ' \n'; }

deep_clear() {
    _d="$1"
    [ -d "$_d" ] || return 1
    rm -rf "$_d"/* 2>/dev/null
    rm -rf "$_d"/.[!.]* 2>/dev/null
    return 0
}

bk_init() {
    [ -n "$BACKUP_DIR" ] && return 0
    BACKUP_DIR="$BK_ROOT/backup_$(date +%Y%m%d_%H%M%S)"
    mkdir -p "$BACKUP_DIR/files" 2>/dev/null || { red "备份目录建不了，中止"; exit 1; }
}

bk_path() {
    _src="$1"
    [ -e "$_src" ] || return 0
    bk_init
    _rel=$(echo "$_src" | sed 's|^/||')
    _dst="$BACKUP_DIR/files/$_rel"
    mkdir -p "$(dirname "$_dst")" 2>/dev/null
    cp -a "$_src" "$_dst" 2>/dev/null && item "备份 $_src"
}

stop_pkg() {
    _p="$1"
    am force-stop "$_p" 2>/dev/null
    am force-stop "$_p" 2>/dev/null
    sleep 1
    _pid="$(pidof "$_p" 2>/dev/null)"
    [ -n "$_pid" ] && kill -9 $_pid 2>/dev/null && sleep 1
}

clean_game() {
    pkg="$1"
    hdr "清理 $pkg"
    if [ ! -d "/data/data/$pkg" ]; then
        skip "$pkg 没装，跳过"
        return
    fi
    stop_pkg "$pkg"
    item "已结束 $pkg 进程"
    base="/data/data/$pkg"
    for p in app_anogs app_ace app_acsdk files/ace files/anogs files/acsdk \
             files/acegame files/tmgp files/beacon files/bugly files/crash \
             files/log files/Log files/logs; do
        if [ -e "$base/$p" ]; then
            rm -rf "$base/$p" 2>/dev/null
            item "删除 $p"
        fi
    done
    if [ -d "$base/shared_prefs" ]; then
        _n=$(ls -1 "$base/shared_prefs" 2>/dev/null | wc -l)
        bk_path "$base/shared_prefs"
        deep_clear "$base/shared_prefs"
        item "清空 shared_prefs（$_n 个配置）"
    fi
    for p in app_webview app_webview_sandbox app_tmp; do
        if deep_clear "$base/$p"; then item "清空 $p"; fi
    done
    for f in "$base"/databases/webviewCookiesChromium*.db* "$base"/databases/webview* ; do
        [ -e "$f" ] && { rm -rf "$f" 2>/dev/null; item "删除 $(basename "$f")"; }
    done
    for p in cache code_cache; do
        if deep_clear "$base/$p"; then item "清空 $p"; fi
    done
    for f in "$base"/files/*.dmp "$base"/files/*.trace "$base"/files/*.hprof; do
        [ -e "$f" ] && { rm -f "$f" 2>/dev/null; item "删除 $(basename "$f")"; }
    done
    _hit=0
    for pat in '*device*' '*guid*' '*uuid*' '*imei*' '*oaid*' '*serial*' '*fingerprint*'; do
        find "$base" -maxdepth 4 -type f -name "$pat" ! -path "*/lib/*" 2>/dev/null | while IFS= read -r _f; do
            rm -f "$_f" 2>/dev/null
        done
        _hit=1
    done
    [ $_hit -eq 1 ] && item "扫描并清除标识类文件"
    debase="/data/user_de/0/$pkg"
    if [ -d "$debase" ]; then
        for p in shared_prefs cache code_cache; do
            if deep_clear "$debase/$p"; then item "清空 user_de/$p"; fi
        done
    fi
    for sd in "/sdcard/Android/data/$pkg" "/sdcard/Android/media/$pkg"; do
        [ -d "$sd" ] || continue
        for p in Log log logs crash Crash cache Cache bugly anogs ace tmgp; do
            if deep_clear "$sd/files/$p"; then item "清空 SD/files/$p"; fi
        done
        find "$sd" -maxdepth 3 -type f \( -name "*.log" -o -name "*.dmp" -o -name "*.trace" \) 2>/dev/null | while IFS= read -r _f; do
            rm -f "$_f" 2>/dev/null
        done
        item "清完 SD 侧日志"
    done
    for p in "/data/misc/profiles/cur/0/$pkg" "/data/misc/profiles/ref/$pkg"; do
        if [ -d "$p" ]; then
            deep_clear "$p"
            rm -rf "$p" 2>/dev/null
            item "清除 ART profile"
        fi
    done
}

clean_all_games() {
    if [ -s "$SEL_FILE" ]; then
        while IFS= read -r pkg; do
            [ -z "$pkg" ] && continue
            clean_game "$pkg"
        done < "$SEL_FILE"
    fi
}

clean_clone_and_apk() {
    hdr "清理应用分身和安装包残留"
    if [ -s "$SEL_FILE" ]; then
        while IFS= read -r pkg; do
            [ -z "$pkg" ] && continue
            for appdir in /data/app/*"$pkg"*; do
                [ -d "$appdir" ] || continue
                case "$appdir" in
                    */$pkg-*)
                        rm -rf "$appdir" 2>/dev/null && item "已清理安装包残留: $appdir"
                        ;;
                esac
            done
            for u in /data/user/*; do
                if [ -d "$u/$pkg" ] && [ "$u" != "/data/user/0" ]; then
                    rm -rf "$u/$pkg" 2>/dev/null && item "已清理分身: $u/$pkg"
                fi
            done
        done < "$SEL_FILE"
    fi
}

clean_strong_tag() {
    hdr "强标清理 · 系统级痕迹"
    if [ -d /data/local/tmp ]; then
        _selfdir=$(dirname "$SELF" 2>/dev/null)
        if [ "$_selfdir" = "/data/local/tmp" ]; then
            skip "/data/local/tmp（脚本本身在这，跳过）"
        else
            deep_clear /data/local/tmp
            item "清空 /data/local/tmp（反作弊落地区）"
        fi
    fi
    for d in /data/system/dropbox /data/tombstones /data/anr; do
        if [ -d "$d" ]; then deep_clear "$d"; item "清空 $d"; fi
    done
    for d in /data/system/usagestats /data/system_ce/0/usagestats; do
        if [ -d "$d" ]; then deep_clear "$d"; item "清空 $d"; fi
    done
    [ -f /data/system/batterystats.bin ] && { rm -f /data/system/batterystats.bin; item "重置 batterystats"; }
    for d in /data/system_ce/0/recent_images /data/system_ce/0/recent_tasks; do
        if [ -d "$d" ]; then deep_clear "$d"; item "清空 $(basename "$d")"; fi
    done
    logcat -c 2>/dev/null && item "清空 logcat 缓冲"
}

clean_face() {
    pkg="$1"; name="$2"
    hdr "人脸残留清理 · $name"
    base="/data/data/$pkg"
    [ -d "$base" ] || { skip "$name 没装"; return; }
    stop_pkg "$pkg"
    for p in app_webview app_webview_sandbox app_webview_extra; do
        if deep_clear "$base/$p"; then item "清空 $p（H5 会话/Cookie/指纹）"; fi
    done
    for f in "$base"/databases/webviewCookiesChromium*.db*; do
        [ -e "$f" ] && { rm -rf "$f" 2>/dev/null; item "删除 $(basename "$f")"; }
    done
    for p in files/tencent files/msdk files/beacon files/bugly files/tmgp \
             files/wtlogin files/mta files/beacon_upload files/apollo; do
        if [ -e "$base/$p" ]; then
            rm -rf "$base/$p" 2>/dev/null
            item "清除 $p"
        fi
    done
    for f in "$base"/databases/*beacon* "$base"/databases/*bugly* "$base"/databases/*mta*; do
        [ -e "$f" ] && { rm -f "$f" 2>/dev/null; item "删除 $(basename "$f")"; }
    done
    skip "注意：这一步会清掉登录票据，进游戏要重新登录"
}

reset_ssaid() {
    hdr "重置设备标识 · android_id（SSAID）"
    _newid=$(rand_hex 8)
    _done=0
    if [ -f "$SSAID" ]; then
        bk_path "$SSAID"
        _orig_lines=$(grep -c '<' "$SSAID" 2>/dev/null)
        _orig_size=$(wc -c < "$SSAID" 2>/dev/null)
        _own=$(stat -c '%u:%g' "$SSAID" 2>/dev/null); [ -z "$_own" ] && _own="1000:1000"
        _mod=$(stat -c '%a' "$SSAID" 2>/dev/null); [ -z "$_mod" ] && _mod="600"
        awk -v id="$_newid" '
            /com\.tencent\./ { sub(/value="[^"]*"/, "value=\"" id "\""); hit=1 }
            { print }
            END { exit (hit ? 0 : 3) }' "$SSAID" > "$SSAID.qy" 2>/dev/null
        _rc=$?
        if [ $_rc -eq 0 ]; then
            _new_lines=$(grep -c '<' "$SSAID.qy" 2>/dev/null)
            _new_size=$(wc -c < "$SSAID.qy" 2>/dev/null)
            if [ "$_new_lines" -lt $((_orig_lines * 9 / 10)) ] 2>/dev/null || [ "$_new_size" -lt $((_orig_size / 2)) ] 2>/dev/null; then
                bad "SSAID 新文件异常，放弃写入"
                rm -f "$SSAID.qy"
            else
                chown "$_own" "$SSAID.qy" 2>/dev/null
                chmod "$_mod" "$SSAID.qy" 2>/dev/null
                mv -f "$SSAID.qy" "$SSAID" 2>/dev/null
                command -v restorecon >/dev/null 2>&1 && restorecon "$SSAID" >/dev/null 2>&1
                item "SSAID 已改写 → android_id = $_newid"
                _done=1
            fi
        else
            rm -f "$SSAID.qy" 2>/dev/null
            skip "SSAID 表里没有游戏条目"
        fi
    else
        skip "没有 settings_ssaid.xml（Android 7 及以下机型）"
    fi
    if [ -f "$SECURE" ]; then
        if grep -q 'name="android_id"' "$SECURE" 2>/dev/null; then
            bk_path "$SECURE"
            sed -i "s|\(name=\"android_id\"[^>]*value=\"\)[^\"]*\"|\1$_newid\"|" "$SECURE" 2>/dev/null
            item "settings_secure.xml 中的 android_id 已改写"
            _done=1
        fi
    fi
    [ $_done -eq 0 ] && skip "本次未改到系统级标识"
}

reset_adid() {
    hdr "重置广告标识 · GAID / OAID"
    if [ -d /data/data/com.google.android.gms ]; then
        for f in /data/data/com.google.android.gms/shared_prefs/adid*.xml \
                 /data/data/com.google.android.gms/shared_prefs/*advertising*.xml; do
            if [ -e "$f" ]; then bk_path "$f"; rm -f "$f" 2>/dev/null; item "GAID：$(basename "$f") 已重置"; fi
        done
    fi
    for p in com.miui.systemAdSolution com.miui.msa.global com.heytap.openid \
             com.vivo.abe com.huawei.hwid com.hihonor.id com.oplus.stdid; do
        d="/data/data/$p/shared_prefs"
        if [ -d "$d" ]; then bk_path "$d"; deep_clear "$d"; item "OAID：$p 已重置"; fi
    done
}

full_clean() {
    hdr "第 0 步 · 前置检查"
    if [ ! -d /data/system/users/0 ]; then
        red "系统目录读不到，root 可能没给全"; exit 1
    fi
    item "root 正常"
    clean_all_games
    clean_clone_and_apk
    clean_face "com.tencent.tmgp.dfm" "三角洲行动"
    clean_face "com.tencent.tmgp.pubgmhd" "和平精英"
    clean_strong_tag
    reset_ssaid
    reset_adid
    hdr "普通清理完成"
    grn "  共处理 ${CNT} 项"
    grn "  重启手机后全部生效"
}

need_root() {
    [ "$(id -u)" = "0" ] || { red "需要 root 权限运行。"; exit 1; }
}

need_root
init_log
full_clean
exit 0
QY_NORMAL_CLEAN_EOF

  chmod +x "$_tmp" 2>/dev/null
  if [ ! -s "$_tmp" ]; then
    bad "临时脚本写入失败"
    return 1
  fi

  sh "$_tmp" --auto
  _rc=$?
  rm -f "$_tmp" 2>/dev/null
  trap - EXIT INT TERM

  build_roots
  build_pkgs
  build_games

  qy_collect_state "$TMP/.snap_norm_after"
  gapo
  hr
  if [ "$_rc" = "0" ]; then
    ok "普通清理执行完毕"
    log "普通清理执行完毕"
  else
    warn "普通清理异常退出码 ($_rc)"
    log "普通清理异常退出码: $_rc"
  fi

  qy_compare_state "$TMP/.snap_norm_before" "$TMP/.snap_norm_after"
  _detail=""
  [ -s /data/七叶清理/last_clean.log ] && _detail=$(grep -E '^\[' /data/七叶清理/last_clean.log 2>/dev/null | tail -100)
  qy_write_report "普通清理" "$TMP/.snap_norm_before" "$TMP/.snap_norm_after" "$_detail"

  gapo
  ok "清理完成，即将自动重启系统，让新的设备 ID 和游戏 ID 生效..."
  do_reboot
}

flow_id_only() {
  ui_banner
  say0 "${BLD}只改 ID,不清理文件${RST}"
  say0 "[1] 只改本机 ID"
  say0 "[2] 本机 ID + 指定游戏 ID"
  gapo
  if ! ask ">"; then return 0; fi
  case "$REPLY" in
    1) : > "$TMP/.sel"; do_device_id; gapo
       if ask "现在重启? [y/N]"; then case "$REPLY" in y|Y) do_reboot ;; *) say0 "未重启。" ;; esac; fi ;;
    2) select_games || return 0; ui_banner; do_device_id; gapo
       if ask "现在重启? [y/N]"; then case "$REPLY" in y|Y) do_reboot ;; *) say0 "未重启。" ;; esac; fi ;;
    *) say0 "已取消。" ;;
  esac
  pause_any
}

flow_scan_only() {
  select_games
  ui_banner
  say0 "${BLD}只扫描,不改动${RST}"
  gapo
  log "开始扫描,选中: $(tr '\n' ' ' < "$TMP/.sel" 2>/dev/null)"
  scan_all
  gapo
  show_hits
  ch=$(check_charred)
  if [ "$ch" = "1" ]; then show_charred; fi
  gapo
  pause_any
}

flow_settings() {
  while :; do
    ui_banner
    say0 "${BLD}设置${RST}"
    gapo
    [ "$BAK" = "1" ] && s1="开" || s1="关"
    [ "$DPROP" = "1" ] && s2="开" || s2="关"
    [ "$PCLEAR" = "1" ] && s3="开" || s3="关"
    printf '   1  清理前打包备份          %s\n' "$s1"
    printf '   2  深度改机(resetprop)    %s  %s(高风险,默认关)%s\n' "$s2" "$RED" "$RST"
    printf '   3  清理后 pm clear 应用    %s\n' "$s3"
    printf '   4  只改 ID(不清理文件)\n'
    printf '   5  恢复上次清理备份\n'
    printf '   0  返回\n'
    gapo
    if ! ask ">"; then return 0; fi
    case "$REPLY" in
      1) [ "$BAK" = "1" ] && BAK=0 || BAK=1; printf 'BAK=%s\nDPROP=%s\nPCLEAR=%s\n' "$BAK" "$DPROP" "$PCLEAR" > "$CFG" ;;
      2) [ "$DPROP" = "1" ] && DPROP=0 || DPROP=1; printf 'BAK=%s\nDPROP=%s\nPCLEAR=%s\n' "$BAK" "$DPROP" "$PCLEAR" > "$CFG" ;;
      3) [ "$PCLEAR" = "1" ] && PCLEAR=0 || PCLEAR=1; printf 'BAK=%s\nDPROP=%s\nPCLEAR=%s\n' "$BAK" "$DPROP" "$PCLEAR" > "$CFG" ;;
      4) flow_id_only ;;
      5) qy_restore_backup ;;
      0) return 0 ;;
    esac
  done
}

build_roots
ensure_qdir >/dev/null 2>&1
[ -f "$CFG" ] && . "$CFG" 2>/dev/null
build_pkgs
build_games

if ! flow_boot; then
  gapo
  say0 "${GRY}流程没走完,已退出。${RST}"
  exit 0
fi

while :; do
  ui_banner
  printf '   %s1%s  深度清理  %s不太推荐%s\n' "$GRN" "$RST" "$GRY" "$RST"
  printf '   %s2%s  普通清理  %s 推荐 %s\n' "$GRN" "$RST" "$GRY" "$RST"
  printf '   %s3%s  扫描  %s%s\n' "$GRN" "$RST" "$GRY" "$RST"
  printf '   %s4%s  设置\n' "$GRN" "$RST"
  printf '   %s5%s  更换卡密\n' "$GRN" "$RST"
  printf '   %s0%s  退出\n' "$GRY" "$RST"
  gapo
  ui_show_last_status
  gapo
  if ! ask ">"; then
    gapo
    say0 "${GRY}输入断了,程序退出。${RST}"
    log "输入流断开,退出"
    exit 0
  fi
  case "$REPLY" in
    1) flow_clean || true ;;
    2) flow_normal_clean || true ;;
    3) flow_scan_only || true ;;
    4) flow_settings || true ;;
    5) flow_change_card || true ;;
    0|q|Q) log "用户退出程序"; exit 0 ;;
  esac
done