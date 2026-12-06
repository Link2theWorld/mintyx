/** What the Myntra client's connection code carries; see "Myntra 客户端连接码" in API.md. */
export interface ConnectionCode {
  /** The panel's address, path prefix included, no trailing slash. */
  url: string;
  /** A read-write API token, mtx_... */
  token: string;
  /** What Myntra lists the server as. */
  name: string;
  /** SHA-256 of the panel's leaf certificate, lowercase hex; null when the panel does not serve TLS itself. */
  fingerprint: string | null;
}

/** API tokens made for Myntra are named this, numbered when the name is taken: "Myntra 2". */
export const MYNTRA_TOKEN_NAME = "Myntra";

/**
 * myntra://panel?url=...&token=...&name=...[&fp=...], each value percent-encoded the way
 * encodeURIComponent does: a space becomes %20, never "+", which some parsers would keep as is.
 */
export function connectionCode(c: ConnectionCode): string {
  const params: [string, string][] = [["url", c.url], ["token", c.token], ["name", c.name]];
  if (c.fingerprint) params.push(["fp", c.fingerprint]);
  return `myntra://panel?${params.map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join("&")}`;
}

/** The panel as the browser reaches it: origin and the path the app is served under, without the trailing slash. */
export function panelUrl(origin: string, basePath: string): string {
  const u = new URL(basePath, `${origin}/`);
  return `${u.origin}${u.pathname}`.replace(/\/+$/, "");
}

/** The address clients connect to names the server best; without one, the host the panel was opened at. */
export function serverName(publicHost: string, hostname: string): string {
  return publicHost.trim() || hostname;
}

export function uniqueTokenName(base: string, taken: readonly string[]): string {
  if (!taken.includes(base)) return base;
  let n = 2;
  while (taken.includes(`${base} ${String(n)}`)) n++;
  return `${base} ${String(n)}`;
}

/** Whether the browser opened the panel at this machine's own address, as through an SSH tunnel. */
export function isLoopbackHost(hostname: string): boolean {
  const h = hostname.toLowerCase().replace(/^\[|\]$/g, "");
  return h === "localhost" || h.endsWith(".localhost") || h === "::1" || /^127\.\d+\.\d+\.\d+$/.test(h);
}
