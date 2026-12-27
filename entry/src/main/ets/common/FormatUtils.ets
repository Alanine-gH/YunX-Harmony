export class FormatUtils {
  static formatBytes(bytes: number): string {
    if (!Number.isFinite(bytes) || bytes < 0) {
      return '未知大小';
    }
    if (bytes < 1024) {
      return `${Math.round(bytes)} B`;
    }
    const kb = bytes / 1024;
    if (kb < 1024) {
      return `${kb.toFixed(1)} KB`;
    }
    const mb = kb / 1024;
    if (mb < 1024) {
      return `${mb.toFixed(2)} MB`;
    }
    const gb = mb / 1024;
    if (gb < 1024) {
      return `${gb.toFixed(2)} GB`;
    }
    const tb = gb / 1024;
    return `${tb.toFixed(2)} TB`;
  }

  static formatSpeed(bytesPerSec: number): string {
    if (!Number.isFinite(bytesPerSec) || bytesPerSec <= 0) {
      return '0 B/s';
    }
    return `${FormatUtils.formatBytes(bytesPerSec)}/s`;
  }

  static formatEta(remainingBytes: number, bytesPerSec: number): string {
    if (!Number.isFinite(remainingBytes) || remainingBytes <= 0 || !Number.isFinite(bytesPerSec) || bytesPerSec <= 0) {
      return '--';
    }
    const totalSec = Math.ceil(remainingBytes / bytesPerSec);
    if (totalSec < 60) {
      return `${totalSec} 秒`;
    }
    const mins = Math.floor(totalSec / 60);
    const secs = totalSec % 60;
    if (mins < 60) {
      return `${mins} 分 ${secs} 秒`;
    }
    const hours = Math.floor(mins / 60);
    const remMins = mins % 60;
    return `${hours} 小时 ${remMins} 分`;
  }

  static formatTimestamp(raw: string | number): string {
    if (typeof raw === 'number') {
      if (raw <= 0) {
        return '';
      }
      const ms = raw < 100000000000 ? raw * 1000 : raw;
      return FormatUtils.formatDate(new Date(ms));
    }
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return '';
    }
    if (/^\d{10,13}$/.test(trimmed)) {
      const num = Number(trimmed);
      const ms = trimmed.length === 10 ? num * 1000 : num;
      return FormatUtils.formatDate(new Date(ms));
    }
    const parsed = Date.parse(trimmed);
    if (!Number.isNaN(parsed)) {
      return FormatUtils.formatDate(new Date(parsed));
    }
    return trimmed.slice(0, 16).replace('T', ' ');
  }

  static formatDate(d: Date): string {
    const pad = (n: number): string => n < 10 ? `0${n}` : `${n}`;
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
  }

  static sanitizeFileName(name: string): string {
    const cleaned = name.replace(/[\\/:*?"<>|\x00-\x1f]/g, '_').trim();
    if (cleaned.length === 0 || cleaned === '.' || cleaned === '..') {
      return `download_${Date.now()}`;
    }
    return cleaned.length > 180 ? cleaned.slice(0, 180) : cleaned;
  }

  static extractUrlFromText(text: string): string {
    const match = text.trim().match(/https?:\/\/[^\s]+/i);
    if (!match) {
      return '';
    }
    return match[0].replace(/[。，,;；)\]}"']+$/, '');
  }

  static maskAccountText(text: string): string {
    const s = text.trim();
    if (s.length <= 2) {
      return s;
    }
    if (/^1\d{10}$/.test(s)) {
      return `${s.slice(0, 3)}****${s.slice(7)}`;
    }
    return s;
  }

  static generateRandomPasscode(len: number = 4): string {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    let out = '';
    for (let i = 0; i < len; i++) {
      const idx = Math.floor(Math.random() * chars.length);
      out += chars.charAt(idx);
    }
    return out;
  }

  static parseQueryParams(url: string): Map<string, string> {
    const result = new Map<string, string>();
    const qIdx = url.indexOf('?');
    if (qIdx < 0) {
      return result;
    }
    let query = url.slice(qIdx + 1);
    const hIdx = query.indexOf('#');
    if (hIdx >= 0) {
      query = query.slice(0, hIdx);
    }
    const pairs = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const pair = pairs[i];
      if (pair.length === 0) {
        continue;
      }
      const eq = pair.indexOf('=');
      if (eq < 0) {
        result.set(FormatUtils.safeDecode(pair), '');
      } else {
        result.set(FormatUtils.safeDecode(pair.slice(0, eq)), FormatUtils.safeDecode(pair.slice(eq + 1)));
      }
    }
    return result;
  }

  static safeDecode(s: string): string {
    try {
      return decodeURIComponent(s.replace(/\+/g, ' '));
    } catch {
      return s;
    }
  }

  static fileExtension(name: string): string {
    const idx = name.lastIndexOf('.');
    if (idx <= 0 || idx === name.length - 1) {
      return '';
    }
    return name.slice(idx + 1).toLowerCase();
  }
}
