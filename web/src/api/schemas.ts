import { z } from "zod";

export const protocols = ["vless-reality", "vless-xhttp", "hysteria2", "naive", "shadowsocks", "socks", "forward"] as const;
export const protocolSchema = z.enum(protocols);
export type Protocol = z.infer<typeof protocolSchema>;

/** Where the server is, for picking a REALITY cover site near it. */
export const regions = ["jp", "kr", "hk", "tw", "sg", "us", "eu", "other"] as const;
export const regionSchema = z.enum(regions);
export type Region = z.infer<typeof regionSchema>;

export const sessionSchema = z.object({
  needsSetup: z.boolean(),
  username: z.string().nullable(),
});
export type Session = z.infer<typeof sessionSchema>;

/**
 * shortIds and serverNames are every value clients may use; shortId and serverName repeat the first
 * of each, the ones share links carry. On write a list, when sent, wins. privateKey is write-only:
 * a key pair made elsewhere, such as on the panel a line moves from; the public key is worked out from it.
 */
export const realitySchema = z.object({
  publicKey: z.string(),
  shortId: z.string(),
  serverName: z.string(),
  shortIds: z.array(z.string()).optional(),
  serverNames: z.array(z.string()).optional(),
  privateKey: z.string().optional(),
  target: z.string(),
  /**
   * A Naive line of this server that takes what REALITY does not recognise, in place of target; the
   * server fills target in with where that line listens. Absent or 0 for target as typed.
   */
  targetLineId: z.number().int().optional(),
});

export const xhttpSchema = z.object({
  path: z.string(),
  domain: z.string(),
  security: z.enum(["tls", "none"]),
  certFile: z.string(),
  keyFile: z.string(),
});

/** autoCert has the panel get and renew the certificate for domain; certFile and keyFile then say where it keeps it. */
export const hysteria2Schema = z.object({
  domain: z.string(),
  certFile: z.string(),
  keyFile: z.string(),
  autoCert: z.boolean().optional(),
  obfsPassword: z.string(),
});

/** A Naive line's cover that stands for the website the panel makes itself. */
export const BUILTIN_COVER = "builtin";

/** Naive lines are served by Caddy, which hands each visitor's traffic to Xray. cover is "", BUILTIN_COVER or an address. */
export const naiveSchema = z.object({
  domain: z.string(),
  certFile: z.string(),
  keyFile: z.string(),
  autoCert: z.boolean().optional(),
  cover: z.string(),
});

/** In the line list only, for a line whose certificate the panel keeps: when it expires and why its last renewal failed. */
const certStatus = { certExpiresAt: z.string().optional(), certProblem: z.string().optional() };

/**
 * A forward line passes what reaches its port on to host:port, over one network. sources, when not
 * empty, are the only addresses or ranges let in. It has no visitors.
 */
export const forwardNetworks = ["tcp", "udp"] as const;
export const forwardSchema = z.object({
  host: z.string(),
  port: z.number().int(),
  network: z.enum(forwardNetworks),
  sources: z.array(z.string()),
});

/**
 * Shadowsocks 2022 and SOCKS5 lines are for other servers, a relay say, to use as an exit: each
 * visitor's link goes into that server's exit, and they are left out of subscriptions. key, the server's key in standard base64, is write-only: left out, a
 * new line gets one made and a saved line keeps its own unless the method changes.
 */
export const ssMethods = ["2022-blake3-aes-128-gcm", "2022-blake3-aes-256-gcm"] as const;
export const shadowsocksSchema = z.object({
  method: z.enum(ssMethods),
  key: z.string().optional(),
  /** Websites time this line's visitors at how far away they are; it needs the relay's exit to say so. */
  matchRtt: z.boolean().default(false),
});
export const socksSchema = z.object({});

const lineCommon = {
  name: z.string(),
  port: z.number().int(),
  enabled: z.boolean(),
  host: z.string(),
  /** The one address of this server the line binds; "" or absent for all of them. */
  listen: z.string().optional(),
};

const lineVariants = [
  z.object({ ...lineCommon, protocol: z.literal("vless-reality"), reality: realitySchema }),
  z.object({ ...lineCommon, protocol: z.literal("vless-xhttp"), xhttp: xhttpSchema }),
  z.object({ ...lineCommon, protocol: z.literal("hysteria2"), hysteria2: hysteria2Schema }),
  z.object({ ...lineCommon, protocol: z.literal("naive"), naive: naiveSchema }),
  z.object({ ...lineCommon, protocol: z.literal("forward"), forward: forwardSchema }),
  z.object({ ...lineCommon, protocol: z.literal("shadowsocks"), shadowsocks: shadowsocksSchema }),
  z.object({ ...lineCommon, protocol: z.literal("socks"), socks: socksSchema }),
] as const;

/** A line as sent to the server on create/update, and as returned by the draft endpoint. */
export const lineDraftSchema = z.discriminatedUnion("protocol", [...lineVariants]);
export type LineDraft = z.infer<typeof lineDraftSchema>;

export const lineFirewallStates = ["open", "closed", "unknown"] as const;
/**
 * exitId is read-only on lines: the first exit the line leaves through, null for straight out.
 * firewall, in the line list only, is whether the server's ufw or firewalld lets the port in;
 * "unknown" when the panel recognises no firewall.
 */
const saved = {
  id: z.number().int(), createdAt: z.string(), exitId: z.number().int().nullable().default(null),
  firewall: z.enum(lineFirewallStates).optional(),
};
export const lineSchema = z.discriminatedUnion("protocol", [
  lineVariants[0].extend(saved),
  lineVariants[1].extend(saved),
  lineVariants[2].extend({ ...saved, hysteria2: hysteria2Schema.extend(certStatus) }),
  lineVariants[3].extend({
    ...saved,
    /** frontLineId, in the line list only, is the REALITY line that hands this line connections, whose port visitors dial. */
    naive: naiveSchema.extend({ frontLineId: z.number().int().optional(), ...certStatus }),
  }),
  lineVariants[4].extend(saved),
  lineVariants[5].extend(saved),
  lineVariants[6].extend(saved),
]);
export type Line = z.infer<typeof lineSchema>;

/**
 * The networks a line's port is on: Hysteria2 is UDP, a forward line says which, Shadowsocks 2022
 * takes both, the rest are TCP. SOCKS5's UDP goes over a port Xray picks for each association.
 */
export function lineNetworks(l: LineDraft): ("tcp" | "udp")[] {
  switch (l.protocol) {
    case "forward": return [l.forward.network];
    case "hysteria2": return ["udp"];
    case "shadowsocks": return ["tcp", "udp"];
    default: return ["tcp"];
  }
}

/** Lines other servers use as an exit, left out of subscriptions. */
export function forServers(p: Protocol): boolean {
  return p === "shadowsocks" || p === "socks";
}

/** Lines visitors connect to: all but forward lines, which have no visitors, links or exits. */
export function visitorLines(lines: Line[]): Line[] {
  return lines.filter((l) => l.protocol !== "forward");
}

export const linesResponseSchema = z.object({ lines: z.array(lineSchema) });

/**
 * What a line save answers with, as far as the page reads it. coverCdn is there when the save gave a
 * Naive line a new cover site that is behind a CDN: its name, or "" for one not named.
 */
export const lineSavedSchema = z.object({ coverCdn: z.string().optional() });
export type LineSaved = z.infer<typeof lineSavedSchema>;

export const disabledReasons = ["", "manual", "quota", "expired"] as const;
export const clientSchema = z.object({
  id: z.number().int(),
  name: z.string(),
  disabled: z.enum(disabledReasons),
  quotaBytes: z.number().int().nonnegative(),
  expiresAt: z.string().nullable(),
  usedUp: z.number().int().nonnegative(),
  usedDown: z.number().int().nonnegative(),
  createdAt: z.string(),
  /** 0: the quota never resets; 1–31: usage goes back to zero on that day each month. */
  quotaResetDay: z.number().int().min(0).max(31),
  nextResetAt: z.string().nullable(),
  /** The exit this visitor's traffic leaves through on every line, ahead of the line's own; null: the line decides. */
  exitId: z.number().int().nullable().default(null),
  /** Hysteria2 lines take a password of the visitor's own rather than its secret. */
  hasHy2Secret: z.boolean().optional(),
  /** The lines this visitor may use; null or absent: every line. [] when they were all deleted. */
  lineIds: z.array(z.number().int()).nullable().optional(),
  /** When a traffic collection last found this visitor carrying traffic; null: none seen yet, shown as never. Read-only. */
  lastActiveAt: z.string().nullable().optional(),
});
export type Client = z.infer<typeof clientSchema>;
export const clientsResponseSchema = z.object({ clients: z.array(clientSchema) });

/**
 * PUT replaces the visitor: exitId null hands its traffic back to each line's exit, lineIds null
 * puts it on every line. secret (a UUID) left out makes one on create and keeps it on update;
 * hy2Secret left out keeps it, "" drops it.
 */
export type ClientInput = {
  name: string; quotaBytes: number; expiresAt: string | null; quotaResetDay: number; exitId: number | null;
  lineIds: number[] | null;
  secret?: string; hy2Secret?: string;
};

export const omittedLineSchema = z.object({
  lineId: z.number().int(),
  lineName: z.string(),
  reason: z.string(),
});
export const shareSchema = z.object({
  subscriptions: z.array(
    z.object({ format: z.string(), url: z.string(), omitted: z.array(omittedLineSchema) }),
  ),
  links: z.array(z.object({ lineId: z.number().int(), lineName: z.string(), uri: z.string() })),
});
export type Share = z.infer<typeof shareSchema>;

const processSchema = {
  running: z.boolean(),
  pid: z.number().int(),
  startedAt: z.string().nullable(),
  lastExit: z.string(),
  restarts: z.number().int(),
  version: z.string(),
  binaryFound: z.boolean(),
};
/** Caddy for Naive lines: runs only while an enabled Naive line needs it. */
export const naiveEngineSchema = z.object(processSchema);
export type NaiveEngine = z.infer<typeof naiveEngineSchema>;
/**
 * What showing websites visitors' real latency takes: xray and caddy say whether this server's are
 * the builds that take part, the rest is the kernel's part, wanted while an enabled line has
 * matchRtt on.
 */
export const rttStatusSchema = z.object({
  xray: z.boolean(),
  caddy: z.boolean(),
  wanted: z.boolean(),
  interfaces: z.array(z.string()),
  /** Why the kernel's part does not work, or not for every website; "" when it does. */
  problem: z.enum(["", "unsupported", "interface", "conflict", "refused"]).catch("refused"),
  detail: z.string(),
  connections: z.number().int(),
});
export type RttStatus = z.infer<typeof rttStatusSchema>;
export const engineSchema = z.object({
  ...processSchema,
  // null when the panel runs without a Caddy for Naive lines; absent from older servers.
  naive: naiveEngineSchema.nullable().default(null),
  rtt: rttStatusSchema.nullable().default(null),
});
export type Engine = z.infer<typeof engineSchema>;

export const engineLogsSchema = z.object({ lines: z.array(z.string()) });

export const statusSchema = z.object({
  panelStartedAt: z.string(),
  lineCount: z.number().int(),
  clientCount: z.number().int(),
  activeClientCount: z.number().int(),
  totalUp: z.number().int(),
  totalDown: z.number().int(),
});
export type Status = z.infer<typeof statusSchema>;

export const auditEntrySchema = z.object({
  id: z.number().int(),
  at: z.string(),
  action: z.string(),
  target: z.string(),
  detail: z.string(),
  remoteIp: z.string(),
  /**
   * "" for a session opened with the password, "key:NAME" for one login key NAME opened,
   * "token:NAME" for a call made with that API token.
   */
  actor: z.string(),
  /** How many times in a row the entry happened, from `at` to `lastAt`. */
  count: z.number().int().default(1),
  lastAt: z.string().optional(),
});
export type AuditEntry = z.infer<typeof auditEntrySchema>;

/** POST /api/login answers 204 (null here) or, with two-step sign-in on, asks for the code. */
export const loginResultSchema = z.object({ totpRequired: z.literal(true), challenge: z.string() }).nullable();
export const totpStatusSchema = z.object({ enabled: z.boolean() });
export const totpSetupSchema = z.object({ secret: z.string(), uri: z.string() });
export type TotpSetup = z.infer<typeof totpSetupSchema>;

export const tokenScopes = ["read", "write"] as const;
export type TokenScope = (typeof tokenScopes)[number];
export const apiTokenSchema = z.object({
  id: z.number().int(),
  name: z.string(),
  scope: z.enum(tokenScopes),
  /** Whether it pairs a device: such a token can be exchanged for login keys. */
  pairing: z.boolean(),
  createdAt: z.string(),
  lastUsedAt: z.string().nullable(),
});
export type ApiToken = z.infer<typeof apiTokenSchema>;
export const apiTokensSchema = z.array(apiTokenSchema);
/** The token itself comes back once, when it is made. */
export const createdTokenSchema = apiTokenSchema.extend({ token: z.string() });
export type CreatedToken = z.infer<typeof createdTokenSchema>;
export const auditResponseSchema = z.object({ entries: z.array(auditEntrySchema) });

export const settingsSchema = z.object({
  publicHost: z.string(),
  subscriptionBaseUrl: z.string(),
  /** IANA zone monthly quota days are read in. */
  timeZone: z.string(),
  /** Where this server is: "" or a region code. Shown on the route graph. */
  serverRegion: z.union([z.literal(""), regionSchema]),
});
export type Settings = z.infer<typeof settingsSchema>;

/** What every line blocks and how the server reaches out. defaultDnsServers is only answered, never sent. */
export const trafficPolicySchema = z.object({
  blockChina: z.boolean(),
  blockBitTorrent: z.boolean(),
  blockIPv6: z.boolean(),
  ipv4Only: z.boolean(),
  dnsServers: z.array(z.string()),
  defaultDnsServers: z.array(z.string()),
});
export type TrafficPolicy = z.infer<typeof trafficPolicySchema>;
export type TrafficPolicyInput = Omit<TrafficPolicy, "defaultDnsServers">;

/** How long Xray keeps connections. 0 means the default beside it; the defaults are only answered. */
export const connectionSchema = z.object({
  connIdle: z.number().int(),
  handshake: z.number().int(),
  defaultConnIdle: z.number().int(),
  defaultHandshake: z.number().int(),
});
export type Connection = z.infer<typeof connectionSchema>;
export type ConnectionInput = Pick<Connection, "connIdle" | "handshake">;

export const hostSshSchema = z.object({ passwordLogin: z.enum(["on", "off", "unknown"]) });
export type HostSsh = z.infer<typeof hostSshSchema>;

export const hostLevels = ["ok", "warn", "danger"] as const;
export type HostLevel = (typeof hostLevels)[number];
/** How the server is doing. A reading the server could not take is left out, so every one is optional. */
export const hostHealthSchema = z.object({
  uptimeSec: z.number().optional(),
  // The 1, 5 and 15 minute load averages.
  load: z.array(z.number()).optional(),
  cpus: z.number().int().optional(),
  memTotal: z.number().optional(),
  memAvailable: z.number().optional(),
  swapTotal: z.number().optional(),
  swapFree: z.number().optional(),
  disks: z.array(z.object({ mount: z.string(), total: z.number(), free: z.number() })).optional(),
  level: z.enum(hostLevels).optional(),
  // kind is "disk", "memory" or "load"; target is a disk's mount point.
  issues: z.array(z.object({ kind: z.string(), level: z.enum(hostLevels), target: z.string().optional() })).default([]),
  // Why the last host alert email failed, while host alerts are on.
  alertError: z.string().optional(),
});
export type HostHealth = z.infer<typeof hostHealthSchema>;

/** SHA-256 of the panel's own TLS certificate as a client reaching it like this browser sees it; null without one. */
export const panelTlsSchema = z.object({ fingerprint: z.string().regex(/^[0-9a-f]{64}$/).nullable() });

export const appActions = ["install", "remove", "start", "stop", "restart"] as const;
export type AppAction = (typeof appActions)[number];
export const hostAppSchema = z.object({
  id: z.string(),
  category: z.string(),
  ports: z.array(z.number().int()),
  service: z.boolean(),
  installed: z.boolean(),
  version: z.string(),
  // "" for a plain tool or an app that is not installed.
  status: z.enum(["", "running", "stopped", "failed"]),
  // Copies of an AI agent other accounts installed for themselves; the panel does not remove them.
  others: z.array(z.object({ account: z.string(), version: z.string() })).default([]),
});
export type HostApp = z.infer<typeof hostAppSchema>;
export const appJobSchema = z.object({
  app: z.string(),
  action: z.enum(appActions),
  state: z.enum(["running", "done", "failed"]),
  startedAt: z.string(),
  endedAt: z.string().nullable(),
  error: z.string(),
  log: z.array(z.string()),
});
export type AppJob = z.infer<typeof appJobSchema>;
export const appsSchema = z.object({
  supported: z.boolean(),
  // Why not, when unsupported: "os" | "root" | "systemd" | "apt".
  reason: z.string(),
  apps: z.array(hostAppSchema),
  job: appJobSchema.nullable(),
});
export type Apps = z.infer<typeof appsSchema>;

export const reachSecurities = ["starttls", "tls", "none"] as const;
export const reachSmtpSchema = z.object({
  host: z.string(),
  port: z.number().int(),
  security: z.enum(reachSecurities),
  username: z.string(),
  passwordSet: z.boolean(),
  from: z.string(),
  to: z.string(),
});
export const reachConfigSchema = z.object({
  enabled: z.boolean(),
  intervalMinutes: z.number().int(),
  confirmRounds: z.number().int(),
  smtp: reachSmtpSchema,
  // Mail when the server's disk or memory runs out; independent of the line check above.
  hostAlerts: z.boolean().default(false),
});
export type ReachConfig = z.infer<typeof reachConfigSchema>;
/** What the server accepts: the password is write-only, and empty means "keep the stored one". */
export type ReachSmtpInput = Omit<ReachConfig["smtp"], "passwordSet"> & { password: string };
export type ReachConfigInput = Omit<ReachConfig, "smtp"> & { smtp: ReachSmtpInput };

export const reachVerdicts = ["ok", "port_blocked", "ip_blocked", "down", "unknown"] as const;
export const reachVerdictSchema = z.enum(reachVerdicts);
export type ReachVerdict = z.infer<typeof reachVerdictSchema>;
export const reachTargetSchema = z.object({
  lineId: z.number().int(),
  lineName: z.string(),
  protocol: z.string(),
  host: z.string(),
  port: z.number().int(),
  ipOnly: z.boolean(),
  verdict: reachVerdictSchema,
  since: z.string().nullable(),
  // "" until the line has been through a round.
  lastResult: z.union([reachVerdictSchema, z.literal("")]),
  chinaReached: z.number().int(),
  chinaAnswered: z.number().int(),
  controlReached: z.number().int(),
  controlAnswered: z.number().int(),
});
export type ReachTarget = z.infer<typeof reachTargetSchema>;
export const reachStatusSchema = z.object({
  enabled: z.boolean(),
  configured: z.boolean(),
  running: z.boolean(),
  lastCheckAt: z.string().nullable(),
  nextCheckAt: z.string().nullable(),
  lastError: z.string(),
  lastErrorDetail: z.string(),
  alertError: z.string(),
  targets: z.array(reachTargetSchema),
});
export type ReachStatus = z.infer<typeof reachStatusSchema>;
export const reachTestEmailSchema = z.object({ sent: z.boolean(), error: z.string() });

export const attackKinds = ["ssh_login", "ssh_invalid_user", "ssh_scan", "line_probe", "line_bad_auth"] as const;
export type AttackKind = (typeof attackKinds)[number];
const count = z.number().int().nonnegative();
export const attackSummarySchema = z.object({
  sources: count,
  hits: count,
  retentionDays: z.number().int(),
  // Kinds are plain strings so a newer server's extra kind does not break the page.
  kinds: z.array(z.object({ kind: z.string(), hits: count, sources: count })),
  countries: z.array(z.object({ country: z.string(), sources: count, hits: count })),
  networks: z.array(z.object({ network: z.string(), country: z.string(), abuseEmail: z.string(), sources: count, hits: count })),
  daily: z.array(z.object({ day: z.string(), hits: z.record(z.string(), count) })),
  lookup: z.object({ enabled: z.boolean(), lookedUp: count, pending: count, error: z.string(), pausedUntil: z.string().nullable() }),
  sshLog: z.string(),
});
export type AttackSummary = z.infer<typeof attackSummarySchema>;
export const attackerSchema = z.object({
  ip: z.string(),
  firstAt: z.string(),
  lastAt: z.string(),
  hits: count,
  kinds: z.array(z.object({ kind: z.string(), hits: count, firstAt: z.string(), lastAt: z.string() })),
  lookedUp: z.boolean(),
  lookupError: z.string(),
  country: z.string(),
  network: z.string(),
  netRange: z.string(),
  abuseEmail: z.string(),
  registry: z.string(),
});
export type Attacker = z.infer<typeof attackerSchema>;
export const attacksResponseSchema = z.object({ attackers: z.array(attackerSchema), total: count });
export const attackReportSchema = z.object({ ip: z.string(), to: z.string(), network: z.string(), subject: z.string(), body: z.string() });
export type AttackReport = z.infer<typeof attackReportSchema>;
export const attackConfigSchema = z.object({ lookup: z.boolean() });
export type AttackConfig = z.infer<typeof attackConfigSchema>;

export const errorEnvelopeSchema = z.object({
  error: z.object({
    code: z.string(),
    message: z.string(),
    field: z.string().optional(),
  }),
});

/** The values Xray's freedom outbound takes for domainStrategy. */
export const freedomDomainStrategies = [
  "AsIs", "UseIP", "UseIPv4", "UseIPv6", "UseIPv4v6", "UseIPv6v4", "ForceIP", "ForceIPv4", "ForceIPv6", "ForceIPv4v6", "ForceIPv6v4",
] as const;

export const exitSummarySchema = z.object({
  protocol: z.enum(["vless", "trojan", "shadowsocks", "socks", "hysteria2", "wireguard", "freedom"]),
  host: z.string(),
  port: z.number().int(),
  network: z.string(),
  security: z.string(),
  serverName: z.string(),
  flow: z.string(),
  method: z.string(),
  auth: z.boolean(),
  obfs: z.boolean(),
  pinned: z.boolean(),
  plaintext: z.boolean(),
  udp: z.boolean(),
  /** Only on WireGuard exits; the keys stay on the server. */
  wireguard: z.object({
    addresses: z.array(z.string()),
    peerPublicKey: z.string(),
    preSharedKey: z.boolean(),
    reserved: z.array(z.number().int()),
    mtu: z.number().int(),
    keepAlive: z.number().int(),
    /** The name the endpoint was given as; host is the address it resolved to. */
    endpointName: z.string(),
  }).optional(),
  /** Only on freedom exits, which leave this server another way. */
  freedom: z.object({ sendThrough: z.string(), interface: z.string(), domainStrategy: z.string() }).optional(),
});
export type ExitSummary = z.infer<typeof exitSummarySchema>;

/** The TCP congestion controls an exit may ask for. */
export const tcpCongestions = ["bbr", "cubic", "reno"] as const;

/** TCP options for this server's connections to an exit; 0, false and "" leave the system's. */
export const exitSockoptSchema = z.object({
  tcpFastOpen: z.boolean(),
  keepAliveIdle: z.number().int(),
  keepAliveInterval: z.number().int(),
  congestion: z.string(),
  /** Tells the exit how far away visitors are, for its line's matchRtt; Shadowsocks 2022 only. */
  sendRtt: z.boolean().default(false),
});
export type ExitSockopt = z.infer<typeof exitSockoptSchema>;
export const noSockopt: ExitSockopt = { tcpFastOpen: false, keepAliveIdle: 0, keepAliveInterval: 0, congestion: "", sendRtt: false };

/** Another proxy server lines can leave through. Its credentials never reach the browser. */
export const exitSchema = z.object({
  id: z.number().int(),
  name: z.string(),
  region: z.union([z.literal(""), regionSchema]),
  nextId: z.number().int().nullable(),
  createdAt: z.string(),
  summary: exitSummarySchema,
  sockopt: exitSockoptSchema,
});
export type Exit = z.infer<typeof exitSchema>;
export const exitsResponseSchema = z.object({ exits: z.array(exitSchema) });
export const exitParseSchema = z.object({ name: z.string(), summary: exitSummarySchema });
/** A WireGuard peer filled in by hand. privateKey "" keeps the stored key; preSharedKey left out keeps it, "" removes it. */
export type WireGuardInput = {
  privateKey: string;
  preSharedKey?: string;
  addresses: string[];
  peerPublicKey: string;
  endpoint: string;
  reserved: number[];
  mtu: number;
  keepAlive: number;
};
export type FreedomInput = { sendThrough: string; interface: string; domainStrategy: string };
/** At most one of link, wireguard and freedom; on update, none keeps the exit's parameters. sockopt left out keeps the stored options. */
export type ExitInput = { name: string; region: string; link?: string; wireguard?: WireGuardInput; freedom?: FreedomInput; sockopt?: ExitSockopt };

/** A visitor's line on another server, merged into its subscription. The credential stays on the server. */
export const remoteLineSchema = z.object({
  id: z.number().int(),
  name: z.string(),
  createdAt: z.string(),
  summary: exitSummarySchema,
});
export type RemoteLine = z.infer<typeof remoteLineSchema>;
export const remoteLinesResponseSchema = z.object({ remoteLines: z.array(remoteLineSchema) });
/** link "" on update keeps the stored link. */
export type RemoteLineInput = { name: string; link: string };

export const routingSchema = z.object({
  lines: z.array(z.object({ id: z.number().int(), exitId: z.number().int().nullable() })),
  exits: z.array(z.object({ id: z.number().int(), nextId: z.number().int().nullable() })),
});
export type Routing = z.infer<typeof routingSchema>;

export const exitLatencySchema = z.object({
  refreshing: z.boolean(),
  exits: z.array(z.object({
    id: z.number().int(),
    rttMs: z.number().nullable(),
    measuredAt: z.string().nullable(),
    unmeasured: z.enum(["udp", "inner", "local"]).optional(),
    error: z.string().optional(),
  })),
});
export type ExitLatency = z.infer<typeof exitLatencySchema>;

export const graphLayoutSchema = z.object({ positions: z.record(z.string(), z.object({ x: z.number(), y: z.number() })) });
export type GraphPositions = z.infer<typeof graphLayoutSchema>["positions"];

export const ruleActions = ["direct", "block", "exit"] as const;
export type RuleAction = (typeof ruleActions)[number];
/** Protocols Xray's sniffing recognizes, in the order the rule form lists them. */
export const ruleProtocols = ["http", "tls", "quic", "bittorrent"] as const;

/**
 * One row of the rules table. clientIds/lineIds null: every visitor (line); an empty list: the
 * visitors (lines) it was limited to were all deleted, so it matches no one until edited.
 */
export const ruleSchema = z.object({
  id: z.number().int(),
  name: z.string(),
  enabled: z.boolean(),
  clientIds: z.array(z.number().int()).nullable(),
  lineIds: z.array(z.number().int()).nullable(),
  domains: z.array(z.string()),
  ips: z.array(z.string()),
  network: z.string(),
  protocols: z.array(z.string()),
  sources: z.array(z.string()),
  action: z.enum(ruleActions),
  exitId: z.number().int().nullable(),
  createdAt: z.string(),
});
export type Rule = z.infer<typeof ruleSchema>;
/** The rules in the order they apply, and where traffic nothing claims goes (null: straight out). */
export const rulesSchema = z.object({ rules: z.array(ruleSchema), fallbackExitId: z.number().int().nullable() });
export type Rules = z.infer<typeof rulesSchema>;
export type RuleInput = Omit<Rule, "id" | "createdAt">;
