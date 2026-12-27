import { cryptoFramework } from '@kit.CryptoArchitectureKit';

const SHA256_K: number[] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
];

const MD5_S: number[] = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
];

const MD5_K: number[] = [
  0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
  0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
  0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
  0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
  0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
  0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
  0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
  0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
];

const B64_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';

export class CryptoUtils {
  static utf8ToBytes(str: string): Uint8Array {
    const out: number[] = [];
    for (let i = 0; i < str.length; i++) {
      let c = str.charCodeAt(i);
      if (c >= 0xd800 && c <= 0xdbff && i + 1 < str.length) {
        const c2 = str.charCodeAt(i + 1);
        if (c2 >= 0xdc00 && c2 <= 0xdfff) {
          c = 0x10000 + ((c - 0xd800) << 10) + (c2 - 0xdc00);
          i++;
        }
      }
      if (c < 0x80) {
        out.push(c);
      } else if (c < 0x800) {
        out.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f));
      } else if (c < 0x10000) {
        out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f));
      } else {
        out.push(
          0xf0 | (c >> 18),
          0x80 | ((c >> 12) & 0x3f),
          0x80 | ((c >> 6) & 0x3f),
          0x80 | (c & 0x3f)
        );
      }
    }
    return new Uint8Array(out);
  }

  static bytesToUtf8(bytes: Uint8Array): string {
    let out = '';
    let i = 0;
    while (i < bytes.length) {
      const b0 = bytes[i++];
      if (b0 < 0x80) {
        out += String.fromCharCode(b0);
      } else if ((b0 & 0xe0) === 0xc0 && i < bytes.length) {
        const b1 = bytes[i++];
        out += String.fromCharCode(((b0 & 0x1f) << 6) | (b1 & 0x3f));
      } else if ((b0 & 0xf0) === 0xe0 && i + 1 < bytes.length) {
        const b1 = bytes[i++];
        const b2 = bytes[i++];
        out += String.fromCharCode(((b0 & 0x0f) << 12) | ((b1 & 0x3f) << 6) | (b2 & 0x3f));
      } else if ((b0 & 0xf8) === 0xf0 && i + 2 < bytes.length) {
        const b1 = bytes[i++];
        const b2 = bytes[i++];
        const b3 = bytes[i++];
        const cp = (((b0 & 0x07) << 18) | ((b1 & 0x3f) << 12) | ((b2 & 0x3f) << 6) | (b3 & 0x3f)) - 0x10000;
        out += String.fromCharCode(0xd800 + (cp >> 10), 0xdc00 + (cp & 0x3ff));
      }
    }
    return out;
  }

  static bytesToHex(bytes: Uint8Array): string {
    let hex = '';
    for (let i = 0; i < bytes.length; i++) {
      const h = bytes[i].toString(16);
      hex += h.length === 1 ? `0${h}` : h;
    }
    return hex;
  }

  static hexToBytes(hex: string): Uint8Array {
    const clean = hex.trim();
    const len = Math.floor(clean.length / 2);
    const out = new Uint8Array(len);
    for (let i = 0; i < len; i++) {
      out[i] = parseInt(clean.slice(i * 2, i * 2 + 2), 16) & 0xff;
    }
    return out;
  }

  static base64Encode(bytes: Uint8Array): string {
    let res = '';
    for (let i = 0; i < bytes.length; i += 3) {
      const b0 = bytes[i];
      const has1 = i + 1 < bytes.length;
      const has2 = i + 2 < bytes.length;
      const b1 = has1 ? bytes[i + 1] : 0;
      const b2 = has2 ? bytes[i + 2] : 0;
      const n = (b0 << 16) | (b1 << 8) | b2;
      res += B64_CHARS.charAt((n >> 18) & 63);
      res += B64_CHARS.charAt((n >> 12) & 63);
      res += has1 ? B64_CHARS.charAt((n >> 6) & 63) : '=';
      res += has2 ? B64_CHARS.charAt(n & 63) : '=';
    }
    return res;
  }

  static base64Decode(input: string): Uint8Array {
    const clean = input.replace(/[^A-Za-z0-9+/=]/g, '');
    const out: number[] = [];
    for (let i = 0; i < clean.length; i += 4) {
      const c0 = B64_CHARS.indexOf(clean.charAt(i));
      const c1 = B64_CHARS.indexOf(clean.charAt(i + 1));
      const ch2 = clean.charAt(i + 2);
      const ch3 = clean.charAt(i + 3);
      const c2 = ch2 === '=' ? 0 : B64_CHARS.indexOf(ch2);
      const c3 = ch3 === '=' ? 0 : B64_CHARS.indexOf(ch3);
      const n = (c0 << 18) | (c1 << 12) | (c2 << 6) | c3;
      out.push((n >> 16) & 0xff);
      if (ch2 !== '=' && ch2.length > 0) {
        out.push((n >> 8) & 0xff);
      }
      if (ch3 !== '=' && ch3.length > 0) {
        out.push(n & 0xff);
      }
    }
    return new Uint8Array(out);
  }

  static sha256Bytes(data: Uint8Array): Uint8Array {
    const bitLen = data.length * 8;
    const paddedLen = Math.ceil((data.length + 9) / 64) * 64;
    const msg = new Uint8Array(paddedLen);
    msg.set(data);
    msg[data.length] = 0x80;
    const high = Math.floor(bitLen / 0x100000000);
    const low = bitLen >>> 0;
    msg[paddedLen - 8] = (high >>> 24) & 0xff;
    msg[paddedLen - 7] = (high >>> 16) & 0xff;
    msg[paddedLen - 6] = (high >>> 8) & 0xff;
    msg[paddedLen - 5] = high & 0xff;
    msg[paddedLen - 4] = (low >>> 24) & 0xff;
    msg[paddedLen - 3] = (low >>> 16) & 0xff;
    msg[paddedLen - 2] = (low >>> 8) & 0xff;
    msg[paddedLen - 1] = low & 0xff;

    let h0 = 0x6a09e667;
    let h1 = 0xbb67ae85;
    let h2 = 0x3c6ef372;
    let h3 = 0xa54ff53a;
    let h4 = 0x510e527f;
    let h5 = 0x9b05688c;
    let h6 = 0x1f83d9ab;
    let h7 = 0x5be0cd19;

    const w = new Int32Array(64);
    const rotr = (x: number, n: number): number => ((x >>> n) | (x << (32 - n))) >>> 0;

    for (let offset = 0; offset < paddedLen; offset += 64) {
      for (let i = 0; i < 16; i++) {
        const j = offset + i * 4;
        w[i] = ((msg[j] << 24) | (msg[j + 1] << 16) | (msg[j + 2] << 8) | msg[j + 3]) >>> 0;
      }
      for (let i = 16; i < 64; i++) {
        const w15 = w[i - 15] >>> 0;
        const w2 = w[i - 2] >>> 0;
        const s0 = (rotr(w15, 7) ^ rotr(w15, 18) ^ (w15 >>> 3)) >>> 0;
        const s1 = (rotr(w2, 17) ^ rotr(w2, 19) ^ (w2 >>> 10)) >>> 0;
        w[i] = (((w[i - 16] >>> 0) + s0 + (w[i - 7] >>> 0) + s1) >>> 0);
      }
      let a = h0;
      let b = h1;
      let c = h2;
      let d = h3;
      let e = h4;
      let f = h5;
      let g = h6;
      let h = h7;
      for (let i = 0; i < 64; i++) {
        const S1 = (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) >>> 0;
        const ch = ((e & f) ^ ((~e) & g)) >>> 0;
        const temp1 = (h + S1 + ch + SHA256_K[i] + (w[i] >>> 0)) >>> 0;
        const S0 = (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) >>> 0;
        const maj = ((a & b) ^ (a & c) ^ (b & c)) >>> 0;
        const temp2 = (S0 + maj) >>> 0;
        h = g;
        g = f;
        f = e;
        e = (d + temp1) >>> 0;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) >>> 0;
      }
      h0 = (h0 + a) >>> 0;
      h1 = (h1 + b) >>> 0;
      h2 = (h2 + c) >>> 0;
      h3 = (h3 + d) >>> 0;
      h4 = (h4 + e) >>> 0;
      h5 = (h5 + f) >>> 0;
      h6 = (h6 + g) >>> 0;
      h7 = (h7 + h) >>> 0;
    }
    const digest = new Uint8Array(32);
    const words: number[] = [h0, h1, h2, h3, h4, h5, h6, h7];
    for (let i = 0; i < 8; i++) {
      digest[i * 4] = (words[i] >>> 24) & 0xff;
      digest[i * 4 + 1] = (words[i] >>> 16) & 0xff;
      digest[i * 4 + 2] = (words[i] >>> 8) & 0xff;
      digest[i * 4 + 3] = words[i] & 0xff;
    }
    return digest;
  }

  static sha256Hex(text: string): string {
    return CryptoUtils.bytesToHex(CryptoUtils.sha256Bytes(CryptoUtils.utf8ToBytes(text)));
  }

  static md5Hex(text: string): string {
    const data = CryptoUtils.utf8ToBytes(text);
    const bitLen = data.length * 8;
    const paddedLen = Math.ceil((data.length + 9) / 64) * 64;
    const msg = new Uint8Array(paddedLen);
    msg.set(data);
    msg[data.length] = 0x80;
    const low = bitLen >>> 0;
    const high = Math.floor(bitLen / 0x100000000);
    msg[paddedLen - 8] = low & 0xff;
    msg[paddedLen - 7] = (low >>> 8) & 0xff;
    msg[paddedLen - 6] = (low >>> 16) & 0xff;
    msg[paddedLen - 5] = (low >>> 24) & 0xff;
    msg[paddedLen - 4] = high & 0xff;
    msg[paddedLen - 3] = (high >>> 8) & 0xff;
    msg[paddedLen - 2] = (high >>> 16) & 0xff;
    msg[paddedLen - 1] = (high >>> 24) & 0xff;

    let a0 = 0x67452301;
    let b0 = 0xefcdab89;
    let c0 = 0x98badcfe;
    let d0 = 0x10325476;

    const m = new Uint32Array(16);
    const rotl = (x: number, c: number): number => ((x << c) | (x >>> (32 - c))) >>> 0;

    for (let offset = 0; offset < paddedLen; offset += 64) {
      for (let i = 0; i < 16; i++) {
        const j = offset + i * 4;
        m[i] = (msg[j] | (msg[j + 1] << 8) | (msg[j + 2] << 16) | (msg[j + 3] << 24)) >>> 0;
      }
      let a = a0;
      let b = b0;
      let c = c0;
      let d = d0;
      for (let i = 0; i < 64; i++) {
        let f = 0;
        let g = 0;
        if (i < 16) {
          f = ((b & c) | ((~b) & d)) >>> 0;
          g = i;
        } else if (i < 32) {
          f = ((d & b) | ((~d) & c)) >>> 0;
          g = (5 * i + 1) % 16;
        } else if (i < 48) {
          f = (b ^ c ^ d) >>> 0;
          g = (3 * i + 5) % 16;
        } else {
          f = (c ^ (b | (~d))) >>> 0;
          g = (7 * i) % 16;
        }
        const tmp = d;
        d = c;
        c = b;
        const sum = (a + f + MD5_K[i] + m[g]) >>> 0;
        b = (b + rotl(sum, MD5_S[i])) >>> 0;
        a = tmp;
      }
      a0 = (a0 + a) >>> 0;
      b0 = (b0 + b) >>> 0;
      c0 = (c0 + c) >>> 0;
      d0 = (d0 + d) >>> 0;
    }
    const digest = new Uint8Array(16);
    const words: number[] = [a0, b0, c0, d0];
    for (let i = 0; i < 4; i++) {
      digest[i * 4] = words[i] & 0xff;
      digest[i * 4 + 1] = (words[i] >>> 8) & 0xff;
      digest[i * 4 + 2] = (words[i] >>> 16) & 0xff;
      digest[i * 4 + 3] = (words[i] >>> 24) & 0xff;
    }
    return CryptoUtils.bytesToHex(digest);
  }

  static async encryptAesGcm(plainText: string, password: string): Promise<string> {
    try {
      const rand = cryptoFramework.createRandom();
      const saltBlob = await rand.generateRandom(16);
      const ivBlob = await rand.generateRandom(12);
      const keyBytes = CryptoUtils.deriveKey32(password, saltBlob.data);
      const symKeyGen = cryptoFramework.createSymKeyGenerator('AES256');
      const symKey = await symKeyGen.convertKey({ data: keyBytes });
      const cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      const gcmParams: cryptoFramework.GcmParamsSpec = {
        iv: { data: ivBlob.data },
        aad: { data: CryptoUtils.utf8ToBytes('yunx-harmony-v1') },
        authTag: { data: new Uint8Array(16) },
        algName: 'GcmParamsSpec'
      };
      await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, gcmParams);
      const plainBytes = CryptoUtils.utf8ToBytes(plainText);
      const encPart = await cipher.update({ data: plainBytes });
      const tagPart = await cipher.doFinal(null);
      const payloadObj: Record<string, Object> = {
        'v': 1,
        'alg': 'AES-256-GCM',
        'salt': CryptoUtils.base64Encode(saltBlob.data),
        'iv': CryptoUtils.base64Encode(ivBlob.data),
        'tag': CryptoUtils.base64Encode(tagPart.data),
        'ct': CryptoUtils.base64Encode(encPart.data)
      };
      return JSON.stringify(payloadObj);
    } catch (e) {
      throw new Error(`AES-GCM 加密失败: ${(e as Error).message}`);
    }
  }

  static async decryptAesGcm(payloadJson: string, password: string): Promise<string> {
    try {
      const obj = JSON.parse(payloadJson) as Record<string, Object>;
      const salt = CryptoUtils.base64Decode(String(obj['salt'] ?? ''));
      const iv = CryptoUtils.base64Decode(String(obj['iv'] ?? ''));
      const tag = CryptoUtils.base64Decode(String(obj['tag'] ?? ''));
      const ct = CryptoUtils.base64Decode(String(obj['ct'] ?? ''));
      const keyBytes = CryptoUtils.deriveKey32(password, salt);
      const symKeyGen = cryptoFramework.createSymKeyGenerator('AES256');
      const symKey = await symKeyGen.convertKey({ data: keyBytes });
      const cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      const gcmParams: cryptoFramework.GcmParamsSpec = {
        iv: { data: iv },
        aad: { data: CryptoUtils.utf8ToBytes('yunx-harmony-v1') },
        authTag: { data: tag },
        algName: 'GcmParamsSpec'
      };
      await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, gcmParams);
      const decPart = await cipher.update({ data: ct });
      const finalPart = await cipher.doFinal(null);
      const combined = new Uint8Array(decPart.data.length + (finalPart ? finalPart.data.length : 0));
      combined.set(decPart.data, 0);
      if (finalPart && finalPart.data.length > 0) {
        combined.set(finalPart.data, decPart.data.length);
      }
      return CryptoUtils.bytesToUtf8(combined);
    } catch (e) {
      throw new Error(`AES-GCM 解密失败: ${(e as Error).message}`);
    }
  }

  static async aes128EcbEncryptHex(plainText: string, keyUtf8: string): Promise<string> {
    try {
      const keyBytes = CryptoUtils.utf8ToBytes(keyUtf8);
      const symKeyGen = cryptoFramework.createSymKeyGenerator('AES128');
      const symKey = await symKeyGen.convertKey({ data: keyBytes });
      const cipher = cryptoFramework.createCipher('AES128|ECB|PKCS7');
      await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, null);
      const plainBytes = CryptoUtils.utf8ToBytes(plainText);
      const out = await cipher.doFinal({ data: plainBytes });
      return CryptoUtils.bytesToHex(out.data);
    } catch (e) {
      throw new Error(`AES-ECB 加密失败: ${(e as Error).message}`);
    }
  }

  static async aes128CbcEncryptBase64(plainText: string, keyUtf8: string): Promise<string> {
    try {
      const rand = cryptoFramework.createRandom();
      const ivBlob = await rand.generateRandom(16);
      const keyBytes = CryptoUtils.utf8ToBytes(keyUtf8);
      const symKeyGen = cryptoFramework.createSymKeyGenerator('AES128');
      const symKey = await symKeyGen.convertKey({ data: keyBytes });
      const cipher = cryptoFramework.createCipher('AES128|CBC|PKCS7');
      const ivParams: cryptoFramework.IvParamsSpec = {
        iv: { data: ivBlob.data },
        algName: 'IvParamsSpec'
      };
      await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, ivParams);
      const plainBytes = CryptoUtils.utf8ToBytes(plainText);
      const enc = await cipher.doFinal({ data: plainBytes });
      const combined = new Uint8Array(16 + enc.data.length);
      combined.set(ivBlob.data, 0);
      combined.set(enc.data, 16);
      return CryptoUtils.base64Encode(combined);
    } catch (e) {
      throw new Error(`AES-CBC 加密失败: ${(e as Error).message}`);
    }
  }

  static async aes128CbcDecryptBase64(b64: string, keyUtf8: string): Promise<string> {
    try {
      const raw = CryptoUtils.base64Decode(b64.trim());
      if (raw.length <= 16) {
        throw new Error('AES-CBC 密文长度不足');
      }
      const iv = raw.slice(0, 16);
      const ct = raw.slice(16);
      const keyBytes = CryptoUtils.utf8ToBytes(keyUtf8);
      const symKeyGen = cryptoFramework.createSymKeyGenerator('AES128');
      const symKey = await symKeyGen.convertKey({ data: keyBytes });
      const cipher = cryptoFramework.createCipher('AES128|CBC|PKCS7');
      const ivParams: cryptoFramework.IvParamsSpec = {
        iv: { data: iv },
        algName: 'IvParamsSpec'
      };
      await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, ivParams);
      const dec = await cipher.doFinal({ data: ct });
      return CryptoUtils.bytesToUtf8(dec.data);
    } catch (e) {
      throw new Error(`AES-CBC 解密失败: ${(e as Error).message}`);
    }
  }

  private static deriveKey32(password: string, salt: Uint8Array): Uint8Array {
    const pwBytes = CryptoUtils.utf8ToBytes(password);
    let buf = new Uint8Array(pwBytes.length + salt.length);
    buf.set(pwBytes, 0);
    buf.set(salt, pwBytes.length);
    let hash = CryptoUtils.sha256Bytes(buf);
    for (let i = 0; i < 2048; i++) {
      const next = new Uint8Array(hash.length + salt.length);
      next.set(hash, 0);
      next.set(salt, hash.length);
      hash = CryptoUtils.sha256Bytes(next);
    }
    return hash;
  }
}
