/**
 * Small QR code encoder (byte mode, error correction level L, versions 1 to 6, up to 134 bytes),
 * following ISO/IEC 18004. encode() returns rows of '1' (dark) and '0' (light) without the quiet
 * zone; toPng() and toHtmlTable() render them for emails, and the site draws them as SVG.
 */
public without sharing class AssemvoQrCode {
    private static final List<Integer> TOTAL_CODEWORDS = new List<Integer>{ 0, 26, 44, 70, 100, 134, 172 };
    private static final List<Integer> ECC_PER_BLOCK = new List<Integer>{ 0, 7, 10, 15, 20, 26, 18 };
    private static final List<Integer> NUM_BLOCKS = new List<Integer>{ 0, 1, 1, 1, 1, 1, 2 };

    private Integer version;
    private Integer size;
    private List<List<Boolean>> modules = new List<List<Boolean>>();
    private List<List<Boolean>> isFunction = new List<List<Boolean>>();

    public static List<String> encode(String text) {
        List<Integer> bytes = toBytes(text);
        Integer chosen = 0;
        for (Integer v = 1; v <= 6; v++) {
            Integer dataCw = TOTAL_CODEWORDS[v] - ECC_PER_BLOCK[v] * NUM_BLOCKS[v];
            if (12 + bytes.size() * 8 <= dataCw * 8) {
                chosen = v;
                break;
            }
        }
        if (chosen == 0) {
            throw new IllegalArgumentException('Text is too long for a QR code.');
        }
        AssemvoQrCode q = new AssemvoQrCode(chosen);
        List<Integer> codewords = q.addEccAndInterleave(q.buildData(bytes));
        q.drawFunctionPatterns();
        q.drawCodewords(codewords);
        Integer best = 0;
        Integer bestScore;
        for (Integer m = 0; m < 8; m++) {
            q.applyMask(m);
            q.drawFormatBits(m);
            Integer score = q.penalty();
            if (bestScore == null || score < bestScore) {
                bestScore = score;
                best = m;
            }
            q.applyMask(m); // XOR again to undo
        }
        q.applyMask(best);
        q.drawFormatBits(best);
        return q.rows();
    }

    private AssemvoQrCode(Integer version) {
        this.version = version;
        this.size = version * 4 + 17;
        for (Integer y = 0; y < size; y++) {
            List<Boolean> a = new List<Boolean>();
            List<Boolean> b = new List<Boolean>();
            for (Integer x = 0; x < size; x++) {
                a.add(false);
                b.add(false);
            }
            modules.add(a);
            isFunction.add(b);
        }
    }

    // ---------- data ----------

    private static List<Integer> toBytes(String text) {
        String hex = EncodingUtil.convertToHex(Blob.valueOf(text == null ? '' : text));
        List<Integer> out = new List<Integer>();
        for (Integer i = 0; i < hex.length(); i += 2) {
            out.add(hexDigit(hex.substring(i, i + 1)) * 16 + hexDigit(hex.substring(i + 1, i + 2)));
        }
        return out;
    }

    private static Integer hexDigit(String c) {
        return '0123456789abcdef'.indexOf(c.toLowerCase());
    }

    private List<Integer> buildData(List<Integer> bytes) {
        Integer dataCw = TOTAL_CODEWORDS[version] - ECC_PER_BLOCK[version] * NUM_BLOCKS[version];
        List<Integer> bits = new List<Integer>();
        appendBits(bits, 4, 4);
        appendBits(bits, bytes.size(), 8);
        for (Integer b : bytes) {
            appendBits(bits, b, 8);
        }
        Integer capacity = dataCw * 8;
        appendBits(bits, 0, Math.min(4, capacity - bits.size()));
        appendBits(bits, 0, Math.mod(8 - Math.mod(bits.size(), 8), 8));
        List<Integer> out = new List<Integer>();
        for (Integer i = 0; i < bits.size(); i += 8) {
            Integer v = 0;
            for (Integer j = 0; j < 8; j++) {
                v = (v << 1) | bits[i + j];
            }
            out.add(v);
        }
        Integer pad = 236;
        while (out.size() < dataCw) {
            out.add(pad);
            pad = pad == 236 ? 17 : 236;
        }
        return out;
    }

    private static void appendBits(List<Integer> bits, Integer val, Integer len) {
        for (Integer i = len - 1; i >= 0; i--) {
            bits.add((val >>> i) & 1);
        }
    }

    private List<Integer> addEccAndInterleave(List<Integer> data) {
        Integer numBlocks = NUM_BLOCKS[version];
        Integer blockEccLen = ECC_PER_BLOCK[version];
        Integer raw = TOTAL_CODEWORDS[version];
        Integer numShort = numBlocks - Math.mod(raw, numBlocks);
        Integer shortLen = raw / numBlocks;
        List<Integer> divisor = rsDivisor(blockEccLen);
        List<List<Integer>> blocks = new List<List<Integer>>();
        Integer k = 0;
        for (Integer i = 0; i < numBlocks; i++) {
            Integer datLen = shortLen - blockEccLen + (i < numShort ? 0 : 1);
            List<Integer> dat = new List<Integer>();
            for (Integer j = 0; j < datLen; j++) {
                dat.add(data[k + j]);
            }
            k += datLen;
            List<Integer> ecc = rsRemainder(dat, divisor);
            List<Integer> block = new List<Integer>(dat);
            if (i < numShort) {
                block.add(0);
            }
            block.addAll(ecc);
            blocks.add(block);
        }
        List<Integer> result = new List<Integer>();
        for (Integer i = 0; i < blocks[0].size(); i++) {
            for (Integer j = 0; j < blocks.size(); j++) {
                if (i != shortLen - blockEccLen || j >= numShort) {
                    result.add(blocks[j][i]);
                }
            }
        }
        return result;
    }

    private static List<Integer> rsDivisor(Integer degree) {
        List<Integer> result = new List<Integer>();
        for (Integer i = 0; i < degree - 1; i++) {
            result.add(0);
        }
        result.add(1);
        Integer root = 1;
        for (Integer i = 0; i < degree; i++) {
            for (Integer j = 0; j < degree; j++) {
                result[j] = gfMul(result[j], root);
                if (j + 1 < degree) {
                    result[j] = result[j] ^ result[j + 1];
                }
            }
            root = gfMul(root, 2);
        }
        return result;
    }

    private static List<Integer> rsRemainder(List<Integer> data, List<Integer> divisor) {
        List<Integer> result = new List<Integer>();
        for (Integer i = 0; i < divisor.size(); i++) {
            result.add(0);
        }
        for (Integer b : data) {
            Integer factor = b ^ result.remove(0);
            result.add(0);
            for (Integer i = 0; i < result.size(); i++) {
                result[i] = result[i] ^ gfMul(divisor[i], factor);
            }
        }
        return result;
    }

    private static Integer gfMul(Integer x, Integer y) {
        Integer z = 0;
        for (Integer i = 7; i >= 0; i--) {
            z = (z << 1) ^ ((z >>> 7) * 285);
            z = z ^ (((y >>> i) & 1) * x);
        }
        return z;
    }

    // ---------- matrix ----------

    private void setFn(Integer x, Integer y, Boolean dark) {
        modules[y][x] = dark;
        isFunction[y][x] = true;
    }

    private void drawFunctionPatterns() {
        for (Integer i = 0; i < size; i++) {
            setFn(6, i, Math.mod(i, 2) == 0);
            setFn(i, 6, Math.mod(i, 2) == 0);
        }
        drawFinder(3, 3);
        drawFinder(size - 4, 3);
        drawFinder(3, size - 4);
        if (version >= 2) {
            drawAlignment(size - 7, size - 7);
        }
        drawFormatBits(0);
    }

    private void drawFinder(Integer x, Integer y) {
        for (Integer dy = -4; dy <= 4; dy++) {
            for (Integer dx = -4; dx <= 4; dx++) {
                Integer dist = Math.max(Math.abs(dx), Math.abs(dy));
                Integer xx = x + dx;
                Integer yy = y + dy;
                if (xx >= 0 && xx < size && yy >= 0 && yy < size) {
                    setFn(xx, yy, dist != 2 && dist != 4);
                }
            }
        }
    }

    private void drawAlignment(Integer x, Integer y) {
        for (Integer dy = -2; dy <= 2; dy++) {
            for (Integer dx = -2; dx <= 2; dx++) {
                setFn(x + dx, y + dy, Math.max(Math.abs(dx), Math.abs(dy)) != 1);
            }
        }
    }

    private void drawFormatBits(Integer mask) {
        Integer data = (1 << 3) | mask; // level L
        Integer rem = data;
        for (Integer i = 0; i < 10; i++) {
            rem = (rem << 1) ^ ((rem >>> 9) * 1335);
        }
        Integer bits = ((data << 10) | rem) ^ 21522;
        for (Integer i = 0; i <= 5; i++) {
            setFn(8, i, bit(bits, i));
        }
        setFn(8, 7, bit(bits, 6));
        setFn(8, 8, bit(bits, 7));
        setFn(7, 8, bit(bits, 8));
        for (Integer i = 9; i < 15; i++) {
            setFn(14 - i, 8, bit(bits, i));
        }
        for (Integer i = 0; i < 8; i++) {
            setFn(size - 1 - i, 8, bit(bits, i));
        }
        for (Integer i = 8; i < 15; i++) {
            setFn(8, size - 15 + i, bit(bits, i));
        }
        setFn(8, size - 8, true);
    }

    private static Boolean bit(Integer x, Integer i) {
        return ((x >>> i) & 1) != 0;
    }

    private void drawCodewords(List<Integer> data) {
        Integer i = 0;
        Integer total = data.size() * 8;
        for (Integer right = size - 1; right >= 1; right -= 2) {
            if (right == 6) {
                right = 5;
            }
            for (Integer vert = 0; vert < size; vert++) {
                for (Integer j = 0; j < 2; j++) {
                    Integer x = right - j;
                    Boolean upward = ((right + 1) & 2) == 0;
                    Integer y = upward ? size - 1 - vert : vert;
                    if (!isFunction[y][x] && i < total) {
                        modules[y][x] = bit(data[i >>> 3], 7 - (i & 7));
                        i++;
                    }
                }
            }
        }
    }

    private void applyMask(Integer m) {
        for (Integer y = 0; y < size; y++) {
            for (Integer x = 0; x < size; x++) {
                if (isFunction[y][x]) {
                    continue;
                }
                Boolean invert;
                switch on m {
                    when 0 { invert = Math.mod(x + y, 2) == 0; }
                    when 1 { invert = Math.mod(y, 2) == 0; }
                    when 2 { invert = Math.mod(x, 3) == 0; }
                    when 3 { invert = Math.mod(x + y, 3) == 0; }
                    when 4 { invert = Math.mod(x / 3 + y / 2, 2) == 0; }
                    when 5 { invert = Math.mod(x * y, 2) + Math.mod(x * y, 3) == 0; }
                    when 6 { invert = Math.mod(Math.mod(x * y, 2) + Math.mod(x * y, 3), 2) == 0; }
                    when else { invert = Math.mod(Math.mod(x + y, 2) + Math.mod(x * y, 3), 2) == 0; }
                }
                if (invert) {
                    modules[y][x] = !modules[y][x];
                }
            }
        }
    }

    /** Simplified penalty: long runs, 2x2 blocks and dark/light balance. */
    private Integer penalty() {
        Integer score = 0;
        Integer dark = 0;
        for (Integer y = 0; y < size; y++) {
            Integer runX = 1;
            Integer runY = 1;
            for (Integer x = 0; x < size; x++) {
                if (modules[y][x]) {
                    dark++;
                }
                if (x > 0) {
                    if (modules[y][x] == modules[y][x - 1]) {
                        runX++;
                        if (runX == 5) { score += 3; } else if (runX > 5) { score++; }
                    } else {
                        runX = 1;
                    }
                    if (modules[x][y] == modules[x - 1][y]) {
                        runY++;
                        if (runY == 5) { score += 3; } else if (runY > 5) { score++; }
                    } else {
                        runY = 1;
                    }
                }
                if (x > 0 && y > 0) {
                    Boolean c = modules[y][x];
                    if (c == modules[y][x - 1] && c == modules[y - 1][x] && c == modules[y - 1][x - 1]) {
                        score += 3;
                    }
                }
            }
        }
        Integer total = size * size;
        Integer k = (Math.abs(dark * 20 - total * 10) + total - 1) / total - 1;
        return score + Math.max(0, k) * 10;
    }

    private List<String> rows() {
        List<String> out = new List<String>();
        for (Integer y = 0; y < size; y++) {
            String r = '';
            for (Integer x = 0; x < size; x++) {
                r += modules[y][x] ? '1' : '0';
            }
            out.add(r);
        }
        return out;
    }

    // ---------- rendering ----------

    /** Email-safe HTML table (works without images). Merges runs with colspan to keep emails small. */
    public static String toHtmlTable(List<String> qr, Integer cell) {
        Integer quiet = 4;
        Integer n = qr.size() + quiet * 2;
        String html = '<table role="presentation" cellpadding="0" cellspacing="0" border="0" style="border-collapse:collapse;background:#ffffff;line-height:0;font-size:0">';
        for (Integer y = 0; y < n; y++) {
            html += '<tr>';
            Integer x = 0;
            while (x < n) {
                Boolean d = isDark(qr, x - quiet, y - quiet);
                Integer run = 1;
                while (x + run < n && isDark(qr, x + run - quiet, y - quiet) == d) {
                    run++;
                }
                html += '<td' + (run > 1 ? ' colspan="' + run + '"' : '') + ' width="' + (cell * run) + '" height="' + cell +
                    '" style="width:' + (cell * run) + 'px;height:' + cell + 'px;padding:0;background:' + (d ? '#000000' : '#ffffff') + '" bgcolor="' + (d ? '#000000' : '#ffffff') + '"></td>';
                x += run;
            }
            html += '</tr>';
        }
        return html + '</table>';
    }

    private static Boolean isDark(List<String> qr, Integer x, Integer y) {
        return y >= 0 && y < qr.size() && x >= 0 && x < qr.size() && qr[y].substring(x, x + 1) == '1';
    }

    /** 1-bit grayscale PNG (stored deflate, no compression library needed). */
    public static Blob toPng(List<String> qr, Integer scale) {
        Integer quiet = 4;
        Integer n = qr.size() + quiet * 2;
        Integer px = n * scale;
        Integer rowBytes = (px + 7) / 8;
        List<Integer> raw = new List<Integer>();
        for (Integer y = 0; y < px; y++) {
            raw.add(0); // filter: none
            Integer my = y / scale - quiet;
            for (Integer bx = 0; bx < rowBytes; bx++) {
                Integer v = 0;
                for (Integer b = 0; b < 8; b++) {
                    Integer xpix = bx * 8 + b;
                    Boolean white = xpix >= px || !isDark(qr, xpix / scale - quiet, my);
                    v = (v << 1) | (white ? 1 : 0);
                }
                raw.add(v);
            }
        }
        // zlib stream with stored (uncompressed) deflate blocks
        List<Integer> z = new List<Integer>{ 120, 1 };
        Integer pos = 0;
        while (pos < raw.size()) {
            Integer len = Math.min(65535, raw.size() - pos);
            Boolean last = pos + len >= raw.size();
            z.add(last ? 1 : 0);
            z.add(len & 255);
            z.add((len >>> 8) & 255);
            Integer nlen = 65535 - len;
            z.add(nlen & 255);
            z.add((nlen >>> 8) & 255);
            for (Integer i = 0; i < len; i++) {
                z.add(raw[pos + i]);
            }
            pos += len;
        }
        Long a = 1;
        Long b2 = 0;
        for (Integer v : raw) {
            a = Math.mod(a + v, 65521);
            b2 = Math.mod(b2 + a, 65521);
        }
        z.addAll(be32((b2 << 16) | a));

        String hex = '89504e470d0a1a0a';
        List<Integer> ihdr = new List<Integer>();
        ihdr.addAll(be32(px));
        ihdr.addAll(be32(px));
        ihdr.addAll(new List<Integer>{ 1, 0, 0, 0, 0 });
        hex += chunk('IHDR', ihdr) + chunk('IDAT', z) + chunk('IEND', new List<Integer>());
        return EncodingUtil.convertFromHex(hex);
    }

    private static List<Integer> crcTable;

    private static String chunk(String type, List<Integer> data) {
        List<Integer> typed = toBytes(type);
        typed.addAll(data);
        if (crcTable == null) {
            crcTable = new List<Integer>();
            for (Integer nn = 0; nn < 256; nn++) {
                Integer c = nn;
                for (Integer k = 0; k < 8; k++) {
                    c = (c & 1) != 0 ? (-306674912 ^ (c >>> 1)) : (c >>> 1);
                }
                crcTable.add(c);
            }
        }
        Integer crc = -1;
        for (Integer v : typed) {
            crc = crcTable[(crc ^ v) & 255] ^ (crc >>> 8);
        }
        crc = crc ^ -1;
        return hexOf(be32(data.size())) + hexOf(typed) + hexOf(be32(((Long) crc) & 4294967295L));
    }

    private static List<Integer> be32(Long v) {
        return new List<Integer>{ (Integer) ((v >>> 24) & 255), (Integer) ((v >>> 16) & 255), (Integer) ((v >>> 8) & 255), (Integer) (v & 255) };
    }

    private static String hexOf(List<Integer> bytes) {
        String digits = '0123456789abcdef';
        List<String> parts = new List<String>();
        for (Integer v : bytes) {
            parts.add(digits.substring(v >>> 4, (v >>> 4) + 1) + digits.substring(v & 15, (v & 15) + 1));
        }
        return String.join(parts, '');
    }
}
