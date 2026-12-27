import { CryptoUtils } from '../../common/CryptoUtils';

export const ALIPAN_SECP_APP_ID = '5dde4e1bdf9e4966b387ba58f4b3fdc3';

export class AlipanDeviceSession {
  deviceId: string;
  publicKeyHex: string;
  signatureHex: string;
  nonce: number;

  constructor(deviceId: string, publicKeyHex: string, signatureHex: string, nonce: number) {
    this.deviceId = deviceId;
    this.publicKeyHex = publicKeyHex;
    this.signatureHex = signatureHex;
    this.nonce = nonce;
  }
}

class ECPoint {
  x: bigint;
  y: bigint;
  infinity: boolean;

  constructor(x: bigint, y: bigint, infinity: boolean = false) {
    this.x = x;
    this.y = y;
    this.infinity = infinity;
  }
}

export class AlipanDeviceSigner {
  static readonly P: bigint = BigInt('0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F');
  static readonly N: bigint = BigInt('0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141');
  static readonly HALF_N: bigint = AlipanDeviceSigner.N >> BigInt(1);
  static readonly GX: bigint = BigInt('0x79BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798');
  static readonly GY: bigint = BigInt('0x483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8');
  private static readonly ZERO: bigint = BigInt(0);
  private static readonly ONE: bigint = BigInt(1);
  private static readonly TWO: bigint = BigInt(2);
  private static readonly THREE: bigint = BigInt(3);
  private static readonly G: ECPoint = new ECPoint(AlipanDeviceSigner.GX, AlipanDeviceSigner.GY, false);
  private static readonly INF: ECPoint = new ECPoint(BigInt(0), BigInt(0), true);

  static buildSession(userId: string, nonce: number = 0): AlipanDeviceSession {
    const seed = userId.trim();
    const deviceId = CryptoUtils.sha256Hex(`yunx-harmony-alipan-dev:${seed}`);
    const privBytes = CryptoUtils.sha256Bytes(CryptoUtils.utf8ToBytes(`yunx-harmony-alipan-key:${seed}`));
    let priv = AlipanDeviceSigner.bytesToBigInt(privBytes) % (AlipanDeviceSigner.N - AlipanDeviceSigner.ONE) + AlipanDeviceSigner.ONE;
    const pubPoint = AlipanDeviceSigner.scalarMul(priv, AlipanDeviceSigner.G);
    const pubHex = `04${AlipanDeviceSigner.bigIntToHex64(pubPoint.x)}${AlipanDeviceSigner.bigIntToHex64(pubPoint.y)}`;

    const msg = `${ALIPAN_SECP_APP_ID}:${deviceId}:${seed}:${nonce}`;
    const digest = CryptoUtils.sha256Bytes(CryptoUtils.utf8ToBytes(msg));
    const z = AlipanDeviceSigner.bytesToBigInt(digest);

    // RFC 6979-style deterministic k derived from (priv, digest)
    let attempt = 0;
    while (attempt < 32) {
      const kHash = CryptoUtils.sha256Bytes(CryptoUtils.utf8ToBytes(`k:${AlipanDeviceSigner.bigIntToHex64(priv)}:${CryptoUtils.bytesToHex(digest)}:${attempt}`));
      const k = AlipanDeviceSigner.bytesToBigInt(kHash) % (AlipanDeviceSigner.N - AlipanDeviceSigner.ONE) + AlipanDeviceSigner.ONE;
      const R = AlipanDeviceSigner.scalarMul(k, AlipanDeviceSigner.G);
      if (R.infinity) {
        attempt++;
        continue;
      }
      const r = AlipanDeviceSigner.mod(R.x, AlipanDeviceSigner.N);
      if (r === AlipanDeviceSigner.ZERO) {
        attempt++;
        continue;
      }
      const kInv = AlipanDeviceSigner.modInverse(k, AlipanDeviceSigner.N);
      let s = AlipanDeviceSigner.mod(kInv * (z + r * priv), AlipanDeviceSigner.N);
      if (s === AlipanDeviceSigner.ZERO) {
        attempt++;
        continue;
      }
      let recId = (R.y & AlipanDeviceSigner.ONE) === AlipanDeviceSigner.ONE ? 1 : 0;
      if (R.x >= AlipanDeviceSigner.N) {
        recId += 2;
      }
      if (s > AlipanDeviceSigner.HALF_N) {
        s = AlipanDeviceSigner.N - s;
        recId ^= 1;
      }
      const recHex = recId < 16 ? `0${recId.toString(16)}` : recId.toString(16);
      const sigHex = `${AlipanDeviceSigner.bigIntToHex64(r)}${AlipanDeviceSigner.bigIntToHex64(s)}${recHex}`;
      return new AlipanDeviceSession(deviceId, pubHex, sigHex, nonce);
    }
    throw new Error('Failed to generate secp256k1 signature');
  }

  static verifySignature(publicKeyHex: string, digestHex: string, signatureHex: string): boolean {
    if (publicKeyHex.length !== 130 || !publicKeyHex.startsWith('04') || signatureHex.length !== 130) {
      return false;
    }
    const qx = BigInt(`0x${publicKeyHex.slice(2, 66)}`);
    const qy = BigInt(`0x${publicKeyHex.slice(66, 130)}`);
    const Q = new ECPoint(qx, qy, false);
    const r = BigInt(`0x${signatureHex.slice(0, 64)}`);
    const s = BigInt(`0x${signatureHex.slice(64, 128)}`);
    if (r <= AlipanDeviceSigner.ZERO || r >= AlipanDeviceSigner.N || s <= AlipanDeviceSigner.ZERO || s >= AlipanDeviceSigner.N) {
      return false;
    }
    const z = BigInt(`0x${digestHex}`);
    const w = AlipanDeviceSigner.modInverse(s, AlipanDeviceSigner.N);
    const u1 = AlipanDeviceSigner.mod(z * w, AlipanDeviceSigner.N);
    const u2 = AlipanDeviceSigner.mod(r * w, AlipanDeviceSigner.N);
    const pt = AlipanDeviceSigner.pointAdd(
      AlipanDeviceSigner.scalarMul(u1, AlipanDeviceSigner.G),
      AlipanDeviceSigner.scalarMul(u2, Q)
    );
    if (pt.infinity) {
      return false;
    }
    return AlipanDeviceSigner.mod(pt.x, AlipanDeviceSigner.N) === r;
  }

  private static mod(a: bigint, m: bigint): bigint {
    const r = a % m;
    return r >= AlipanDeviceSigner.ZERO ? r : r + m;
  }

  private static modInverse(a: bigint, m: bigint): bigint {
    let t = AlipanDeviceSigner.ZERO;
    let newT = AlipanDeviceSigner.ONE;
    let r = m;
    let newR = AlipanDeviceSigner.mod(a, m);
    while (newR !== AlipanDeviceSigner.ZERO) {
      const q = r / newR;
      const tmpT = t - q * newT;
      t = newT;
      newT = tmpT;
      const tmpR = r - q * newR;
      r = newR;
      newR = tmpR;
    }
    return t < AlipanDeviceSigner.ZERO ? t + m : t;
  }

  private static pointDouble(p: ECPoint): ECPoint {
    if (p.infinity || p.y === AlipanDeviceSigner.ZERO) {
      return AlipanDeviceSigner.INF;
    }
    const P = AlipanDeviceSigner.P;
    const num = AlipanDeviceSigner.mod(AlipanDeviceSigner.THREE * p.x * p.x, P);
    const den = AlipanDeviceSigner.modInverse(AlipanDeviceSigner.TWO * p.y, P);
    const lam = AlipanDeviceSigner.mod(num * den, P);
    const x3 = AlipanDeviceSigner.mod(lam * lam - AlipanDeviceSigner.TWO * p.x, P);
    const y3 = AlipanDeviceSigner.mod(lam * (p.x - x3) - p.y, P);
    return new ECPoint(x3, y3, false);
  }

  private static pointAdd(p: ECPoint, q: ECPoint): ECPoint {
    if (p.infinity) {
      return q;
    }
    if (q.infinity) {
      return p;
    }
    const P = AlipanDeviceSigner.P;
    if (p.x === q.x) {
      if (AlipanDeviceSigner.mod(p.y + q.y, P) === AlipanDeviceSigner.ZERO) {
        return AlipanDeviceSigner.INF;
      }
      return AlipanDeviceSigner.pointDouble(p);
    }
    const lam = AlipanDeviceSigner.mod((q.y - p.y) * AlipanDeviceSigner.modInverse(q.x - p.x, P), P);
    const x3 = AlipanDeviceSigner.mod(lam * lam - p.x - q.x, P);
    const y3 = AlipanDeviceSigner.mod(lam * (p.x - x3) - p.y, P);
    return new ECPoint(x3, y3, false);
  }

  private static scalarMul(k: bigint, point: ECPoint): ECPoint {
    let result = AlipanDeviceSigner.INF;
    let addend = point;
    let n = k;
    while (n > AlipanDeviceSigner.ZERO) {
      if ((n & AlipanDeviceSigner.ONE) === AlipanDeviceSigner.ONE) {
        result = AlipanDeviceSigner.pointAdd(result, addend);
      }
      addend = AlipanDeviceSigner.pointDouble(addend);
      n = n >> AlipanDeviceSigner.ONE;
    }
    return result;
  }

  private static bytesToBigInt(bytes: Uint8Array): bigint {
    return BigInt(`0x${CryptoUtils.bytesToHex(bytes)}`);
  }

  private static bigIntToHex64(v: bigint): string {
    const raw = v.toString(16);
    return raw.length >= 64 ? raw.slice(raw.length - 64) : `${'0'.repeat(64 - raw.length)}${raw}`;
  }
}
