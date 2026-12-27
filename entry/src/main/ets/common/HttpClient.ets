import { http } from '@kit.NetworkKit';

export class HttpResponse {
  statusCode: number = 0;
  body: string = '';
  headers: Map<string, string> = new Map<string, string>();

  getHeader(name: string): string {
    const target = name.toLowerCase();
    let found = '';
    this.headers.forEach((v: string, k: string) => {
      if (k.toLowerCase() === target) {
        found = v;
      }
    });
    return found;
  }

  jsonObject(): Record<string, Object> {
    if (this.body.trim().length === 0) {
      return {};
    }
    return JSON.parse(this.body) as Record<string, Object>;
  }
}

export interface StreamDownloadOptions {
  url: string;
  headers?: Map<string, string>;
  timeoutMs?: number;
  onHeaders?: (statusCode: number, headers: Map<string, string>) => void;
  onData: (chunk: ArrayBuffer) => void;
}

export class HttpClient {
  static readonly DEFAULT_UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  private static toHeaderRecord(headers?: Map<string, string>): Record<string, string> {
    const rec: Record<string, string> = {};
    let hasUa = false;
    if (headers) {
      headers.forEach((v: string, k: string) => {
        rec[k] = v;
        if (k.toLowerCase() === 'user-agent') {
          hasUa = true;
        }
      });
    }
    if (!hasUa) {
      rec['User-Agent'] = HttpClient.DEFAULT_UA;
    }
    return rec;
  }

  private static extractHeaders(rawHeader: Object | undefined): Map<string, string> {
    const map = new Map<string, string>();
    if (!rawHeader) {
      return map;
    }
    const rec = rawHeader as Record<string, Object>;
    const keys = Object.keys(rec);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      const val = rec[k];
      if (val !== undefined && val !== null) {
        map.set(k.toLowerCase(), Array.isArray(val) ? (val as Object[]).join('; ') : String(val));
      }
    }
    return map;
  }

  static async request(
    method: http.RequestMethod,
    url: string,
    headers?: Map<string, string>,
    body?: string,
    timeoutMs: number = 25000
  ): Promise<HttpResponse> {
    const req = http.createHttp();
    try {
      const opts: http.HttpRequestOptions = {
        method: method,
        header: HttpClient.toHeaderRecord(headers),
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs
      };
      const res = await req.request(url, opts);
      const out = new HttpResponse();
      out.statusCode = res.responseCode;
      out.body = typeof res.result === 'string' ? res.result : JSON.stringify(res.result);
      out.headers = HttpClient.extractHeaders(res.header);
      return out;
    } finally {
      req.destroy();
    }
  }

  static async get(url: string, headers?: Map<string, string>, timeoutMs: number = 25000): Promise<HttpResponse> {
    return HttpClient.request(http.RequestMethod.GET, url, headers, undefined, timeoutMs);
  }

  static async head(url: string, headers?: Map<string, string>, timeoutMs: number = 15000): Promise<HttpResponse> {
    return HttpClient.request(http.RequestMethod.HEAD, url, headers, undefined, timeoutMs);
  }

  static async postJson(
    url: string,
    jsonBody: string,
    headers?: Map<string, string>,
    timeoutMs: number = 25000
  ): Promise<HttpResponse> {
    const merged = new Map<string, string>();
    merged.set('Content-Type', 'application/json;charset=UTF-8');
    if (headers) {
      headers.forEach((v: string, k: string) => {
        merged.set(k, v);
      });
    }
    return HttpClient.request(http.RequestMethod.POST, url, merged, jsonBody, timeoutMs);
  }

  static async postForm(
    url: string,
    formBody: string,
    headers?: Map<string, string>,
    timeoutMs: number = 25000
  ): Promise<HttpResponse> {
    const merged = new Map<string, string>();
    merged.set('Content-Type', 'application/x-www-form-urlencoded;charset=UTF-8');
    if (headers) {
      headers.forEach((v: string, k: string) => {
        merged.set(k, v);
      });
    }
    return HttpClient.request(http.RequestMethod.POST, url, merged, formBody, timeoutMs);
  }

  static async streamDownload(options: StreamDownloadOptions): Promise<number> {
    const req = http.createHttp();
    let capturedStatus = 0;
    try {
      req.on('headersReceive', (header: Object) => {
        if (options.onHeaders) {
          options.onHeaders(capturedStatus, HttpClient.extractHeaders(header));
        }
      });
      req.on('dataReceive', (data: ArrayBuffer) => {
        if (data.byteLength > 0) {
          options.onData(data);
        }
      });
      const timeout = options.timeoutMs ?? 60000;
      const opts: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: HttpClient.toHeaderRecord(options.headers),
        connectTimeout: timeout,
        readTimeout: timeout
      };
      capturedStatus = await req.requestInStream(options.url, opts);
      return capturedStatus;
    } finally {
      req.off('headersReceive');
      req.off('dataReceive');
      req.destroy();
    }
  }
}
