import type { Exit, ExitInput, ExitSockopt, ExitSummary } from "../../api/schemas";

/** How an exit is given: a share link (or WireGuard config file), WireGuard by hand, or this server's own interface. */
export type ExitKind = "link" | "wireguard" | "freedom";

export interface ExitValues {
  name: string;
  region: string;
  link: string;
  wgPrivateKey: string;
  wgPreSharedKey: string;
  /** Editing only: take the stored pre-shared key away. */
  wgRemovePsk: boolean;
  /** One address per line (commas and spaces work too). */
  wgAddresses: string;
  wgPeerPublicKey: string;
  wgEndpoint: string;
  wgReserved: string;
  wgMtu: number | null;
  wgKeepAlive: number | null;
  frInterface: string;
  frSendThrough: string;
  frDomainStrategy: string;
  soFastOpen: boolean;
  /** Seconds; null for the system's value. */
  soKeepAliveIdle: number | null;
  soKeepAliveInterval: number | null;
  /** "" for the system's congestion control. */
  soCongestion: string;
  soSendRtt: boolean;
}

export const wireGuardFields = ["wgPrivateKey", "wgPreSharedKey", "wgRemovePsk", "wgAddresses", "wgPeerPublicKey", "wgEndpoint", "wgReserved", "wgMtu", "wgKeepAlive"] as const;
export const freedomFields = ["frInterface", "frSendThrough", "frDomainStrategy"] as const;
export const sockoptFields = ["soFastOpen", "soKeepAliveIdle", "soKeepAliveInterval", "soCongestion", "soSendRtt"] as const;

/** Server error fields (API.md) to the form's. */
export const serverFieldToForm: Record<string, keyof ExitValues> = {
  name: "name", region: "region", link: "link",
  "wireguard.privateKey": "wgPrivateKey", "wireguard.preSharedKey": "wgPreSharedKey", "wireguard.addresses": "wgAddresses",
  "wireguard.peerPublicKey": "wgPeerPublicKey", "wireguard.endpoint": "wgEndpoint", "wireguard.reserved": "wgReserved",
  "wireguard.mtu": "wgMtu", "wireguard.keepAlive": "wgKeepAlive", wireguard: "wgPrivateKey",
  "freedom.interface": "frInterface", "freedom.sendThrough": "frSendThrough", "freedom.domainStrategy": "frDomainStrategy", freedom: "frInterface",
  "sockopt.keepAliveIdle": "soKeepAliveIdle", "sockopt.keepAliveInterval": "soKeepAliveInterval", "sockopt.congestion": "soCongestion",
  "sockopt.sendRtt": "soSendRtt",
};

/** The form field a server error belongs on, or undefined for a form-wide one. */
export function formFieldOf(field: string | undefined): keyof ExitValues | undefined {
  if (!field) return undefined;
  if (field.startsWith("link")) return "link";
  return serverFieldToForm[field];
}

export function exitKind(s: ExitSummary | undefined): ExitKind {
  if (s?.protocol === "wireguard") return "wireguard";
  if (s?.protocol === "freedom") return "freedom";
  return "link";
}

/** host:port, with an IPv6 host in brackets. */
export function hostPort(host: string, port: number): string {
  return `${host.includes(":") ? `[${host}]` : host}:${String(port)}`;
}

export function exitValues(exit: Exit | null): ExitValues {
  const wg = exit?.summary.wireguard;
  const fr = exit?.summary.freedom;
  const so = exit?.sockopt;
  return {
    name: exit?.name ?? "",
    region: exit?.region ?? "",
    link: "",
    wgPrivateKey: "",
    wgPreSharedKey: "",
    wgRemovePsk: false,
    wgAddresses: wg?.addresses.join("\n") ?? "",
    wgPeerPublicKey: wg?.peerPublicKey ?? "",
    wgEndpoint: wg ? hostPort(wg.endpointName || exit.summary.host, exit.summary.port) : "",
    wgReserved: wg?.reserved.join(",") ?? "",
    wgMtu: wg?.mtu ? wg.mtu : null,
    wgKeepAlive: wg?.keepAlive ? wg.keepAlive : null,
    frInterface: fr?.interface ?? "",
    frSendThrough: fr?.sendThrough ?? "",
    frDomainStrategy: fr?.domainStrategy ?? "",
    soFastOpen: so?.tcpFastOpen ?? false,
    soKeepAliveIdle: so?.keepAliveIdle ? so.keepAliveIdle : null,
    soKeepAliveInterval: so?.keepAliveInterval ? so.keepAliveInterval : null,
    soCongestion: so?.congestion ?? "",
    soSendRtt: so?.sendRtt ?? false,
  };
}

/** Whether TCP options apply to an exit: not to WireGuard or Hysteria2, which run over UDP. */
export function tcpTunable(kind: ExitKind, linkSummary: ExitSummary | undefined): boolean {
  if (kind === "wireguard") return false;
  return kind === "freedom" || linkSummary?.udp !== true;
}

function sockoptOf(v: ExitValues, rtt: boolean): ExitSockopt {
  return {
    tcpFastOpen: v.soFastOpen, keepAliveIdle: v.soKeepAliveIdle ?? 0, keepAliveInterval: v.soKeepAliveInterval ?? 0, congestion: v.soCongestion,
    sendRtt: rtt && v.soSendRtt,
  };
}

/** Entries split on new lines, commas and spaces, blanks dropped. */
export function splitList(text: string): string[] {
  return text.split(/[\s,]+/).filter((s) => s !== "");
}

/**
 * The three reserved bytes WARP needs: "1,2,3", "[1, 2, 3]" or the four-character base64 client_id.
 * [] for empty, null when it is none of these.
 */
export function parseReserved(text: string): number[] | null {
  const s = text.trim();
  if (s === "") return [];
  if (/^[A-Za-z0-9+/]{4}$/.test(s)) {
    try {
      const b = atob(s);
      if (b.length === 3) return [b.charCodeAt(0), b.charCodeAt(1), b.charCodeAt(2)];
    } catch { /* not base64: try numbers */ }
  }
  const parts = s.replace(/^\[|\]$/g, "").split(/[\s,]+/).filter((p) => p !== "");
  if (parts.length !== 3) return null;
  const out = parts.map((p) => (/^\d{1,3}$/.test(p) ? Number(p) : NaN));
  return out.every((n) => n >= 0 && n <= 255) ? out : null;
}

/**
 * What to send. A link, WireGuard, freedom or TCP options block goes only when the admin changed
 * that part (or the kind): sending it unchanged would rebuild the exit and restart Xray for nothing.
 * tcp says whether TCP options apply to the exit as it will be (see tcpTunable), rtt whether it can
 * be told how far away visitors are (see takesRtt).
 */
export function toExitInput(v: ExitValues, kind: ExitKind, exit: Exit | null, touched: (fields: readonly (keyof ExitValues)[]) => boolean, tcp = kind !== "wireguard", rtt = false): ExitInput {
  const base: ExitInput = { name: v.name.trim(), region: v.region };
  if (tcp && touched(sockoptFields)) base.sockopt = sockoptOf(v, rtt);
  const sameKind = exit !== null && exitKind(exit.summary) === kind;
  if (kind === "link") {
    const link = v.link.trim();
    return link ? { ...base, link } : base;
  }
  if (kind === "wireguard") {
    if (sameKind && !touched(wireGuardFields)) return base;
    const psk = v.wgPreSharedKey.trim();
    return {
      ...base,
      wireguard: {
        privateKey: v.wgPrivateKey.trim(),
        // Left out keeps the stored key; "" takes it away.
        ...(psk ? { preSharedKey: psk } : v.wgRemovePsk || !sameKind ? { preSharedKey: "" } : {}),
        addresses: splitList(v.wgAddresses),
        peerPublicKey: v.wgPeerPublicKey.trim(),
        endpoint: v.wgEndpoint.trim(),
        reserved: parseReserved(v.wgReserved) ?? [],
        mtu: v.wgMtu ?? 0,
        keepAlive: v.wgKeepAlive ?? 0,
      },
    };
  }
  if (sameKind && !touched(freedomFields)) return base;
  return { ...base, freedom: { interface: v.frInterface.trim(), sendThrough: v.frSendThrough.trim(), domainStrategy: v.frDomainStrategy } };
}
