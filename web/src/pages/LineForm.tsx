import { Alert, App, Button, Checkbox, Collapse, Flex, Form, Input, InputNumber, Radio, Select, Switch, Typography } from "antd";
import { useEffect, useState } from "react";
import { ApiError } from "../api/client";
import { BUILTIN_COVER, forServers, lineDraftSchema, protocols, regions, ssMethods, type LineDraft, type Protocol, type Region } from "../api/schemas";
import { useI18n } from "../i18n/I18nProvider";
import type { MessageKey } from "../i18n/zh";
import { errorText, fieldErrorText } from "../lib/errors";

type Block = "reality" | "xhttp" | "hysteria2" | "naive" | "forward" | "shadowsocks" | "socks";
const blockOf: Record<Protocol, Block> = {
  "vless-reality": "reality",
  "vless-xhttp": "xhttp",
  hysteria2: "hysteria2",
  naive: "naive",
  forward: "forward",
  shadowsocks: "shadowsocks",
  socks: "socks",
};

const commonFields = ["name", "port", "enabled", "host", "listen"] as const;
const blockFields: Record<Block, readonly string[]> = {
  reality: ["serverNames", "target", "targetLineId", "shortIds", "publicKey", "privateKey"],
  xhttp: ["domain", "path", "security", "certFile", "keyFile"],
  hysteria2: ["domain", "autoCert", "certFile", "keyFile", "obfsPassword"],
  naive: ["domain", "autoCert", "certFile", "keyFile", "cover"],
  forward: ["host", "port", "network", "sources"],
  shadowsocks: ["method", "key", "matchRtt"],
  socks: [],
};

type CommonField = (typeof commonFields)[number];
export type LineFieldPath = CommonField | ["reality", string] | ["xhttp", string] | ["hysteria2", string] | ["naive", string] | ["forward", string]
  | ["shadowsocks", string] | ["socks", string];

function blockPath(block: Block, leaf: string): LineFieldPath {
  switch (block) {
    case "reality": return ["reality", leaf];
    case "xhttp": return ["xhttp", leaf];
    case "hysteria2": return ["hysteria2", leaf];
    case "naive": return ["naive", leaf];
    case "forward": return ["forward", leaf];
    case "shadowsocks": return ["shadowsocks", leaf];
    case "socks": return ["socks", leaf];
  }
}

function isCommon(field: string): field is CommonField {
  return (commonFields as readonly string[]).includes(field);
}

/** The server may name a REALITY list by its singular field; the form has the list. */
const realityAliases: Record<string, string> = { serverName: "serverNames", shortId: "shortIds" };

/**
 * Maps a server error `field` onto a form path. API.md does not say whether
 * nested fields arrive as "reality.serverName" or "serverName", so both work.
 */
export function formPathFor(field: string, protocol: Protocol): LineFieldPath | null {
  const block = blockOf[protocol];
  const parts = field.split(".").map((p, i, all) => (block === "reality" && i === all.length - 1 ? realityAliases[p] ?? p : p));
  field = parts.join(".");
  if (parts.length === 1) {
    if (isCommon(field)) return field;
    return blockFields[block].includes(field) ? blockPath(block, field) : null;
  }
  const [head, leaf] = parts;
  if (parts.length === 2 && head === block && leaf !== undefined && blockFields[block].includes(leaf)) return blockPath(block, leaf);
  return null;
}

interface RealityValues {
  /** Server errors are put on fields by name (formPathFor). */
  [field: string]: string | string[] | number | boolean | undefined;
  serverNames?: string[];
  shortIds?: string[];
  /** Also take clients that send no short ID; only asked while there are short IDs. */
  allowNoShortId?: boolean;
  target?: string;
  /** 0 for target as typed, else the Naive line that takes what REALITY does not recognise. */
  targetLineId?: number;
  privateKey?: string;
}

interface ForwardValues {
  /** Server errors are put on fields by name (formPathFor). */
  [field: string]: string | string[] | number | null | undefined;
  host?: string;
  /** null while the box is empty: a new forward line has no target yet. */
  port?: number | null;
  network?: "tcp" | "udp";
  sources?: string[];
}

interface ShadowsocksValues {
  /** Server errors are put on fields by name (formPathFor). */
  [field: string]: string | boolean | undefined;
  method?: string;
  /** Empty for the key the line has, or one made on create. */
  key?: string;
  matchRtt?: boolean;
}

interface FormValues {
  name?: string;
  port?: number | null;
  enabled?: boolean;
  host?: string;
  listen?: string;
  reality?: RealityValues;
  xhttp?: Record<string, string | undefined>;
  hysteria2?: Record<string, string | boolean | undefined>;
  naive?: Record<string, string | boolean | undefined>;
  forward?: ForwardValues;
  shadowsocks?: ShadowsocksValues;
  /** A SOCKS5 line has nothing of its own to set. */
  socks?: Record<string, string | undefined>;
}

type Reality = Extract<LineDraft, { protocol: "vless-reality" }>["reality"];

/** A REALITY line's lists, read from the singular fields when the server sent none. */
export function realityLists(r: Reality): { serverNames: string[]; shortIds: string[] } {
  return { serverNames: r.serverNames ?? (r.serverName ? [r.serverName] : []), shortIds: r.shortIds ?? [r.shortId] };
}

/** Trimmed, blanks and repeats dropped; short IDs are hex, compared lower-case. */
export function cleanList(list: readonly string[], lower = false): string[] {
  const out: string[] = [];
  for (const raw of list) {
    const v = lower ? raw.trim().toLowerCase() : raw.trim();
    if (v !== "" && !out.includes(v)) out.push(v);
  }
  return out;
}

function realityValues(r: Reality): RealityValues {
  const { serverNames, shortIds } = realityLists(r);
  const ids = shortIds.filter((s) => s !== "");
  // With a Naive line as the target, r.target is that line's loopback address, worked out by the
  // server; it is no site to fall back on, so going back to a site asks for one.
  return {
    serverNames, shortIds: ids, allowNoShortId: ids.length > 0 && shortIds.includes(""), target: r.targetLineId ? "" : r.target,
    targetLineId: r.targetLineId ?? 0, privateKey: "",
  };
}

/**
 * The REALITY block to send. The first server name and short ID are the ones share links carry; an
 * empty short ID stays first when it was, so untouched links do not change.
 */
function buildReality(start: Reality, v: RealityValues): Reality {
  const lists = realityLists(start);
  const serverNames = cleanList(v.serverNames ?? lists.serverNames);
  const ids = cleanList(v.shortIds ?? lists.shortIds, true);
  const allowNone = v.allowNoShortId ?? lists.shortIds.includes("");
  const shortIds = ids.length === 0 ? [""] : !allowNone ? ids : lists.shortIds[0] === "" ? ["", ...ids] : [...ids, ""];
  const privateKey = v.privateKey?.trim() ?? "";
  const targetLineId = v.targetLineId ?? start.targetLineId ?? 0;
  return {
    publicKey: start.publicKey,
    serverName: serverNames[0] ?? "",
    shortId: shortIds[0] ?? "",
    serverNames,
    shortIds,
    // The server works the target out from the Naive line.
    target: targetLineId ? "" : (v.target ?? (start.targetLineId ? "" : start.target)).trim(),
    ...(targetLineId ? { targetLineId } : {}),
    ...(privateKey ? { privateKey } : {}),
  };
}

type Forward = Extract<LineDraft, { protocol: "forward" }>["forward"];

function buildForward(start: Forward, v: ForwardValues): Forward {
  return {
    host: (v.host ?? start.host).trim(),
    port: v.port ?? start.port,
    network: v.network ?? start.network,
    sources: cleanList(v.sources ?? start.sources),
  };
}

type Shadowsocks = Extract<LineDraft, { protocol: "shadowsocks" }>["shadowsocks"];

/** The key is sent only when one was typed; the server keeps or makes one otherwise. */
function buildShadowsocks(start: Shadowsocks, v: ShadowsocksValues): Shadowsocks {
  const key = v.key?.trim() ?? "";
  return { method: (v.method ?? start.method) as Shadowsocks["method"], matchRtt: v.matchRtt ?? start.matchRtt, ...(key ? { key } : {}) };
}

function startBlockOf(l: Exclude<LineDraft, { protocol: "vless-reality" | "forward" | "shadowsocks" | "socks" }>): Record<string, unknown> {
  switch (l.protocol) {
    case "vless-xhttp": return l.xhttp;
    case "hysteria2": return l.hysteria2;
    case "naive": return l.naive;
  }
}

/** Merges edited values over the starting line so unrendered fields (e.g. publicKey) survive. */
export function buildLine(initial: LineDraft, v: FormValues): LineDraft {
  const block = blockOf[initial.protocol];
  let merged: Record<string, unknown>;
  if (initial.protocol === "vless-reality") {
    merged = buildReality(initial.reality, v.reality ?? {});
  } else if (initial.protocol === "forward") {
    merged = buildForward(initial.forward, v.forward ?? {});
  } else if (initial.protocol === "shadowsocks") {
    merged = buildShadowsocks(initial.shadowsocks, v.shadowsocks ?? {});
  } else if (initial.protocol === "socks") {
    merged = {};
  } else {
    const edited = (block === "xhttp" || block === "hysteria2" || block === "naive" ? v[block] : undefined) ?? {};
    const m: Record<string, unknown> = { ...startBlockOf(initial) };
    for (const [k, val] of Object.entries(edited)) if (val !== undefined) m[k] = typeof val === "string" ? val.trim() : val;
    merged = m;
  }
  return lineDraftSchema.parse({
    protocol: initial.protocol,
    name: (v.name ?? initial.name).trim(),
    port: v.port ?? initial.port,
    enabled: v.enabled ?? initial.enabled,
    // Naive lines are dialled by their domain; forward lines have no visitors to give an address to.
    host: initial.protocol === "naive" || initial.protocol === "forward" ? "" : (v.host ?? initial.host).trim(),
    listen: (v.listen ?? initial.listen ?? "").trim(),
    [block]: merged,
  });
}

function Optional({ k }: { k: MessageKey }) {
  const { t } = useI18n();
  return <>{t(k)} <Typography.Text type="secondary">({t("common.optional")})</Typography.Text></>;
}

function Help({ k }: { k: MessageKey }) {
  const { t } = useI18n();
  return <span className="field-help">{t(k)}</span>;
}

/**
 * Where a Naive or Hysteria2 line's certificate comes from: the panel gets and renews one from
 * Let's Encrypt, or the line names files already on the server.
 */
function CertFields({ block, auto, required }: { block: "naive" | "hysteria2"; auto: boolean; required: { required: boolean; whitespace: boolean; message: string }[] }) {
  const { t } = useI18n();
  return (
    <>
      <Form.Item name={[block, "autoCert"]} label={t("lineForm.cert.source")}>
        <Radio.Group options={[{ value: true, label: t("lineForm.cert.auto") }, { value: false, label: t("lineForm.cert.files") }]} />
      </Form.Item>
      {auto ? (
        <Alert type="info" showIcon style={{ marginBottom: 16 }} title={t("lineForm.cert.autoHelp")} />
      ) : (
        <>
          <Form.Item name={[block, "certFile"]} label={t("lineForm.certFile")} extra={<Help k="lineForm.certFileHelp" />} rules={required}>
            <Input placeholder="/etc/ssl/example.com/fullchain.pem" />
          </Form.Item>
          <Form.Item name={[block, "keyFile"]} label={t("lineForm.keyFile")} extra={<Help k="lineForm.keyFileHelp" />} rules={required}>
            <Input placeholder="/etc/ssl/example.com/privkey.pem" />
          </Form.Item>
        </>
      )}
    </>
  );
}

/** What the cover address starts with, and all it holds until a website is typed. */
const COVER_START = "https://";

/** A Naive line's cover site: the panel's own website, one at an address, or an empty page. */
function CoverField({ id, value = "", onChange }: { id?: string; value?: string; onChange?: (cover: string) => void }) {
  const { t } = useI18n();
  const kind = value === BUILTIN_COVER ? "builtin" : value === "" ? "empty" : "site";
  return (
    <Flex vertical gap={8}>
      <Radio.Group
        id={id}
        aria-label={t("lineForm.naive.cover")}
        value={kind}
        onChange={(e) => onChange?.({ builtin: BUILTIN_COVER, site: COVER_START, empty: "" }[e.target.value as typeof kind])}
      >
        <Radio value="builtin">{t("lineForm.naive.coverBuiltin")}</Radio>
        <Radio value="site">{t("lineForm.naive.coverSite")}</Radio>
        <Radio value="empty">{t("lineForm.naive.coverEmpty")}</Radio>
      </Radio.Group>
      {kind === "site" && (
        // Emptied, it goes back to its start: "" would stand for the empty page.
        <Input
          aria-label={t("lineForm.naive.coverAddress")}
          placeholder="https://www.example.com"
          value={value}
          onChange={(e) => onChange?.(e.target.value || COVER_START)}
        />
      )}
    </Flex>
  );
}

/** A Naive line of this server, which a REALITY line may hand what it does not recognise to. */
export interface NaiveTarget {
  id: number;
  name: string;
  domain: string;
  /** Its cover site; absent or "" for none, BUILTIN_COVER for the panel's own. */
  cover?: string;
}

/**
 * The cover site address for a REALITY target that is a website on this server, such as
 * "https://127.0.0.1:9443" for "127.0.0.1:9443"; null for a target elsewhere. REALITY hands such a
 * site the TLS connection as it came, so the site speaks https.
 */
export function localSiteCover(target: string): string | null {
  const m = /^(?:\[([^\]]+)\]|([^:]+)):(\d{1,5})$/.exec(target.trim());
  if (!m) return null;
  const host = (m[1] ?? m[2] ?? "").toLowerCase();
  const port = Number(m[3]);
  if (port < 1 || port > 65535) return null;
  if (host === "::1") return `https://[::1]:${port}`;
  if (host === "localhost") return `https://127.0.0.1:${port}`;
  const octets = host.split(".");
  if (octets.length === 4 && octets[0] === "127" && octets.every((o) => /^(0|[1-9]\d{0,2})$/.test(o) && Number(o) <= 255)) {
    return `https://${host}:${port}`;
  }
  return null;
}

export interface LineFormProps {
  mode: "create" | "edit";
  initial: LineDraft;
  /** This server's Naive lines, offered as a REALITY line's target. */
  naiveLines?: NaiveTarget[];
  /** Create mode only: the user picked another protocol, so the parent fetches a new draft. */
  onProtocolChange?: (p: Protocol) => void;
  /** Create mode only: where the server is, "" for not sure. A change makes the parent fetch a draft for it. */
  region?: Region | "";
  onRegionChange?: (r: Region | "") => void;
  /** Create mode only: a draft for the region just picked is on its way. */
  regionLoading?: boolean;
  /** This server has no Caddy to serve Naive lines, so a new one would be refused. */
  naiveMissing?: boolean;
  /** Why showing websites visitors' real latency has no effect on this server, or not a full one. */
  rttTrouble?: MessageKey | null;
  /** Saves Naive line id with cover as its cover site, at once; without it the form never offers to. */
  onSetCover?: (id: number, cover: string) => Promise<void>;
  onSubmit: (line: LineDraft) => Promise<void>;
  onCancel: () => void;
}

export function LineForm({ mode, initial, naiveLines = [], onProtocolChange, region = "", onRegionChange, regionLoading = false, naiveMissing = false, rttTrouble = null, onSetCover, onSubmit, onCancel }: LineFormProps) {
  const { t } = useI18n();
  const { message } = App.useApp();
  const [form] = Form.useForm<FormValues>();
  const [busy, setBusy] = useState(false);
  const protocol = initial.protocol;
  const xhttpSecurity = Form.useWatch(["xhttp", "security"], form) as string | undefined;
  const autoCert = Form.useWatch([protocol === "naive" ? "naive" : "hysteria2", "autoCert"], form) as boolean | undefined;
  const matchRtt = Form.useWatch(["shadowsocks", "matchRtt"], form) as boolean | undefined;
  const required = [{ required: true, whitespace: true, message: t("auth.required") }];

  // A draft for another region arrives as a new `initial`; only its cover site may overwrite the form.
  // With a Naive line picked as the target the server names are its domain's, so they stay.
  useEffect(() => {
    if (mode !== "create" || initial.protocol !== "vless-reality") return;
    const naivePicked = !!form.getFieldValue(["reality", "targetLineId"]);
    form.setFieldsValue({
      reality: naivePicked ? { target: initial.reality.target }
        : { serverNames: realityLists(initial.reality).serverNames, target: initial.reality.target },
    });
  }, [form, mode, initial]);

  const finish = async (values: FormValues) => {
    setBusy(true);
    try {
      await onSubmit(buildLine(initial, values));
    } catch (e) {
      const path = e instanceof ApiError && e.field ? formPathFor(e.field, protocol) : null;
      if (e instanceof ApiError && path) {
        form.setFields([{ name: path, errors: [fieldErrorText(e, t)] }]);
        form.scrollToField(path, { block: "center" });
      } else {
        void message.error(errorText(e, t));
      }
    } finally {
      setBusy(false);
    }
  };

  const publicKey = initial.protocol === "vless-reality" ? initial.reality.publicKey : "";
  const shortIds = Form.useWatch(["reality", "shortIds"], form) as string[] | undefined;
  const targetLineId = Form.useWatch(["reality", "targetLineId"], form) as number | undefined;
  const startTargetLine = initial.protocol === "vless-reality" ? initial.reality.targetLineId ?? 0 : 0;
  const targetNaive = naiveLines.find((n) => n.id === targetLineId);
  // A website on this server the line hands probes to leaves the port once a Naive line takes them
  // instead. When that line has no cover site of the admin's yet, the form offers the website as its cover.
  const [lostSite, setLostSite] = useState<{ target: string; cover: string; naive: NaiveTarget } | null>(null);
  const [settingCover, setSettingCover] = useState(false);
  const setCover = async () => {
    if (!lostSite || !onSetCover) return;
    setSettingCover(true);
    try {
      await onSetCover(lostSite.naive.id, lostSite.cover);
      void message.success(t("lineForm.reality.lostSiteDone", { cover: lostSite.cover, name: lostSite.naive.name }));
      setLostSite(null);
    } catch (e) {
      void message.error(errorText(e, t));
    } finally {
      setSettingCover(false);
    }
  };
  // Probes are shown the Naive line's certificate, so its domain leads the server names. A new line's
  // drafted cover site would not match that certificate and is dropped.
  const pickTarget = (id: number) => {
    const n = naiveLines.find((x) => x.id === id);
    const target = ((form.getFieldValue(["reality", "target"]) as string | undefined) ?? "").trim();
    const cover = localSiteCover(target);
    setLostSite(n && cover && (!n.cover || n.cover === BUILTIN_COVER) && onSetCover ? { target, cover, naive: n } : null);
    if (!n) return;
    const names = (form.getFieldValue(["reality", "serverNames"]) as string[] | undefined) ?? [];
    const others = mode === "create" ? [] : names.filter((s) => s.toLowerCase() !== n.domain.toLowerCase());
    form.setFieldValue(["reality", "serverNames"], [n.domain, ...others]);
  };
  const port = Form.useWatch("port", form);
  const reality = protocol === "vless-reality";
  // REALITY's port sits under Advanced: 443 is what it should use. Open when it does not, or when
  // the line listens on one address, so nothing set there is out of sight.
  const advancedOpen = (reality && initial.port !== 443) || !!initial.listen;
  const portItem = (
    <Form.Item
      name="port"
      label={t("lineForm.port")}
      extra={<Help k={reality ? "lineForm.portHelpReality" : protocol === "naive" ? "lineForm.portHelpNaive" : protocol === "forward" ? "lineForm.portHelpForward"
        : protocol === "shadowsocks" ? "lineForm.portHelpServer" : "lineForm.portHelp"} />}
      rules={[{ required: true, message: t("auth.required") }]}
    >
      <InputNumber min={1} max={65535} precision={0} style={{ width: "100%" }} />
    </Form.Item>
  );
  const initialValues: FormValues = initial.protocol === "vless-reality" ? { ...initial, reality: realityValues(initial.reality) }
    : initial.protocol === "forward" ? { ...initial, forward: { ...initial.forward, port: initial.forward.port || null } }
    : initial.protocol === "shadowsocks" ? { ...initial, shadowsocks: { method: initial.shadowsocks.method, key: "", matchRtt: initial.shadowsocks.matchRtt } }
    : initial;

  return (
    <Form<FormValues>
      form={form}
      layout="vertical"
      initialValues={initialValues}
      onFinish={(v) => void finish(v)}
      requiredMark={false}
      scrollToFirstError
    >
      <Form.Item label={t("lineForm.protocol")} extra={mode === "edit" ? t("lineForm.protocolLocked") : undefined}>
        <Radio.Group
          value={protocol}
          disabled={mode === "edit"}
          onChange={(e) => onProtocolChange?.(e.target.value as Protocol)}
          style={{ width: "100%" }}
        >
          <Flex vertical gap={8}>
            {protocols.map((p) => (
              <Radio key={p} value={p}>
                <Typography.Text strong>{t(`protocol.${p}`)}</Typography.Text>
                <br />
                <Typography.Text type="secondary" style={{ fontSize: 13 }}>{t(`protocol.${p}.desc`)}</Typography.Text>
              </Radio>
            ))}
          </Flex>
        </Radio.Group>
      </Form.Item>

      {forServers(protocol) && (
        <Alert type="info" showIcon style={{ marginBottom: 16 }} title={t("lineForm.serverLine.note")} />
      )}
      {protocol === "socks" && (
        <Alert type="warning" showIcon style={{ marginBottom: 16 }} title={t("lineForm.socks.plaintext")} />
      )}

      {protocol === "naive" && naiveMissing && mode === "create" && (
        <Alert type="warning" showIcon style={{ marginBottom: 16 }} title={t("lineForm.naive.noCaddy")} />
      )}

      <Form.Item name="name" label={t("lineForm.name")} extra={<Help k="lineForm.nameHelp" />} rules={required}>
        <Input maxLength={64} />
      </Form.Item>
      {!reality && portItem}
      {protocol !== "naive" && protocol !== "forward" && (
        <Form.Item name="host" label={<Optional k="lineForm.host" />} extra={<Help k="lineForm.hostHelp" />}>
          <Input placeholder="example.com" />
        </Form.Item>
      )}

      {protocol === "vless-reality" && (
        <>
          {/* The region only picks a cover site, which a Naive line as the target replaces. */}
          {mode === "create" && onRegionChange && !targetLineId && (
            <Form.Item label={t("lines.region")} htmlFor="line-region" extra={<Help k="lines.regionHelp" />}>
              <Select<Region | "">
                id="line-region"
                value={region}
                loading={regionLoading}
                onChange={(r) => onRegionChange(r)}
                options={[
                  { value: "", label: t("lines.region.auto") },
                  ...regions.map((r) => ({ value: r, label: t(`lines.region.${r}`) })),
                ]}
              />
            </Form.Item>
          )}
          <Form.Item
            name={["reality", "serverNames"]}
            label={t("lineForm.reality.serverName")}
            extra={<Help k="lineForm.reality.serverNameHelp" />}
            rules={[{ type: "array", min: 1, message: t("auth.required") }]}
          >
            <Select mode="tags" open={false} suffix={null} tokenSeparators={[",", " "]} placeholder="www.example.com" />
          </Form.Item>
          {(naiveLines.length > 0 || startTargetLine !== 0) && (
            <Form.Item
              name={["reality", "targetLineId"]}
              label={t("lineForm.reality.targetKind")}
              extra={targetNaive ? <Help k="lineForm.reality.targetNaiveHelp" /> : undefined}
            >
              <Select<number>
                onChange={pickTarget}
                options={[
                  { value: 0, label: t("lineForm.reality.targetSite") },
                  ...naiveLines.map((n) => ({ value: n.id, label: t("lineForm.reality.targetNaive", { name: n.name, domain: n.domain }) })),
                ]}
              />
            </Form.Item>
          )}
          {lostSite && lostSite.naive.id === targetLineId && (
            <Alert
              type="warning"
              showIcon
              style={{ marginTop: -8, marginBottom: 16 }}
              title={t("lineForm.reality.lostSite", { target: lostSite.target, port: port ?? initial.port, name: lostSite.naive.name })}
              action={
                <Button size="small" loading={settingCover} onClick={() => void setCover()}>
                  {t("lineForm.reality.lostSiteSet")}
                </Button>
              }
            />
          )}
          {!targetLineId && (
            <Form.Item name={["reality", "target"]} label={t("lineForm.reality.target")} extra={<Help k="lineForm.reality.targetHelp" />} rules={required}>
              <Input placeholder="www.example.com:443" />
            </Form.Item>
          )}
          <Form.Item
            name={["reality", "shortIds"]}
            label={<Optional k="lineForm.reality.shortId" />}
            extra={<Help k="lineForm.reality.shortIdHelp" />}
            rules={[{ validator: (_, v: string[] | undefined) => (v ?? []).every((id) => /^([0-9a-fA-F]{2}){0,8}$/.test(id.trim())) ? Promise.resolve() : Promise.reject(new Error(t("lineForm.reality.shortIdInvalid"))) }]}
          >
            <Select mode="tags" open={false} suffix={null} tokenSeparators={[",", " "]} />
          </Form.Item>
          <Form.Item name={["reality", "allowNoShortId"]} valuePropName="checked" hidden={(shortIds ?? []).length === 0} style={{ marginTop: -8 }}>
            <Checkbox>{t("lineForm.reality.allowNoShortId")}</Checkbox>
          </Form.Item>
          <Form.Item name={["reality", "privateKey"]} label={<Optional k="lineForm.reality.privateKey" />} extra={<Help k={mode === "edit" ? "lineForm.reality.privateKeyHelpEdit" : "lineForm.reality.privateKeyHelp"} />}>
            <Input.Password autoComplete="off" spellCheck={false} />
          </Form.Item>
          <Form.Item label={t("lineForm.reality.publicKey")}>
            <Typography.Text code={publicKey !== ""} type={publicKey ? undefined : "secondary"} copyable={publicKey ? { text: publicKey } : false} style={{ overflowWrap: "anywhere" }}>
              {publicKey || t("lineForm.reality.publicKeyPending")}
            </Typography.Text>
          </Form.Item>
        </>
      )}

      {protocol === "vless-xhttp" && (
        <>
          <Form.Item name={["xhttp", "domain"]} label={t("lineForm.xhttp.domain")} extra={<Help k="lineForm.xhttp.domainHelp" />} rules={required}>
            <Input placeholder="example.com" />
          </Form.Item>
          <Form.Item name={["xhttp", "security"]} label={t("lineForm.xhttp.security")} extra={<Help k="lineForm.xhttp.securityHelp" />}>
            <Radio.Group>
              <Flex vertical gap={6}>
                <Radio value="tls">{t("lineForm.xhttp.tls")}</Radio>
                <Radio value="none">{t("lineForm.xhttp.none")}</Radio>
              </Flex>
            </Radio.Group>
          </Form.Item>
          {xhttpSecurity !== "none" && (
            <>
              <Form.Item name={["xhttp", "certFile"]} label={t("lineForm.certFile")} extra={<Help k="lineForm.certFileHelp" />} rules={required}>
                <Input placeholder="/etc/ssl/example.com/fullchain.pem" />
              </Form.Item>
              <Form.Item name={["xhttp", "keyFile"]} label={t("lineForm.keyFile")} extra={<Help k="lineForm.keyFileHelp" />} rules={required}>
                <Input placeholder="/etc/ssl/example.com/privkey.pem" />
              </Form.Item>
            </>
          )}
          <Form.Item name={["xhttp", "path"]} label={t("lineForm.xhttp.path")} extra={<Help k="lineForm.xhttp.pathHelp" />} rules={required}>
            <Input />
          </Form.Item>
        </>
      )}

      {protocol === "hysteria2" && (
        <>
          <Form.Item name={["hysteria2", "domain"]} label={t("lineForm.hy2.domain")} extra={<Help k="lineForm.hy2.domainHelp" />} rules={required}>
            <Input placeholder="example.com" />
          </Form.Item>
          <CertFields block="hysteria2" auto={autoCert ?? false} required={required} />
          <Form.Item name={["hysteria2", "obfsPassword"]} label={<Optional k="lineForm.hy2.obfs" />} extra={<Help k="lineForm.hy2.obfsHelp" />}>
            <Input.Password autoComplete="off" visibilityToggle />
          </Form.Item>
        </>
      )}

      {protocol === "naive" && (
        <>
          <Form.Item name={["naive", "domain"]} label={t("lineForm.naive.domain")} extra={<Help k="lineForm.naive.domainHelp" />} rules={required}>
            <Input placeholder="example.com" />
          </Form.Item>
          <CertFields block="naive" auto={autoCert ?? false} required={required} />
          <Form.Item
            name={["naive", "cover"]}
            label={t("lineForm.naive.cover")}
            extra={<Help k="lineForm.naive.coverHelp" />}
            validateTrigger="onSubmit"
            rules={[{ validator: (_, v) => (v === COVER_START ? Promise.reject(new Error(t("lineForm.naive.coverMissing"))) : Promise.resolve()) }]}
          >
            <CoverField />
          </Form.Item>
        </>
      )}

      {protocol === "shadowsocks" && (
        <>
          <Form.Item name={["shadowsocks", "method"]} label={t("lineForm.ss.method")} extra={<Help k="lineForm.ss.methodHelp" />}>
            <Select options={ssMethods.map((m) => ({ value: m, label: m }))} />
          </Form.Item>
          <Form.Item name={["shadowsocks", "key"]} label={<Optional k="lineForm.ss.key" />} extra={<Help k={mode === "edit" ? "lineForm.ss.keyHelpEdit" : "lineForm.ss.keyHelp"} />}>
            <Input.Password autoComplete="off" spellCheck={false} />
          </Form.Item>
          <Form.Item name={["shadowsocks", "matchRtt"]} label={t("lineForm.ss.matchRtt")} valuePropName="checked" extra={<Help k="lineForm.ss.matchRttHelp" />}>
            <Switch aria-label={t("lineForm.ss.matchRtt")} />
          </Form.Item>
          {matchRtt && rttTrouble && <Alert type="warning" showIcon style={{ marginTop: -8, marginBottom: 16 }} title={t(rttTrouble)} />}
        </>
      )}

      {protocol === "forward" && (
        <>
          <Form.Item name={["forward", "host"]} label={t("lineForm.forward.host")} extra={<Help k="lineForm.forward.hostHelp" />} rules={required}>
            <Input placeholder="192.0.2.20" autoComplete="off" spellCheck={false} />
          </Form.Item>
          <Form.Item name={["forward", "port"]} label={t("lineForm.forward.port")} rules={[{ required: true, message: t("auth.required") }]}>
            <InputNumber min={1} max={65535} precision={0} placeholder="3389" style={{ width: "100%" }} />
          </Form.Item>
          <Form.Item name={["forward", "network"]} label={t("lineForm.forward.network")} extra={<Help k="lineForm.forward.networkHelp" />}>
            <Radio.Group optionType="button" options={[{ value: "tcp", label: "TCP" }, { value: "udp", label: "UDP" }]} />
          </Form.Item>
          <Form.Item name={["forward", "sources"]} label={<Optional k="lineForm.forward.sources" />} extra={<Help k="lineForm.forward.sourcesHelp" />}>
            <Select mode="tags" open={false} suffix={null} tokenSeparators={[",", " "]} placeholder="203.0.113.0/24" />
          </Form.Item>
        </>
      )}

      {/* Rendered while folded, so the port and address in it still reach finish(). */}
      <Collapse
        ghost
        size="small"
        style={{ marginBottom: 16 }}
        defaultActiveKey={advancedOpen ? ["advanced"] : []}
        items={[{
          key: "advanced",
          forceRender: true,
          label: t("lineForm.advanced"),
          children: (
            <>
              {reality && portItem}
              {reality && port != null && port !== 443 && (
                <Alert type="warning" showIcon style={{ marginTop: -8, marginBottom: 16 }} title={t("lineForm.realityPortRisk")} />
              )}
              <Form.Item name="listen" label={<Optional k="lineForm.listen" />} extra={<Help k="lineForm.listenHelp" />}>
                <Input placeholder="203.0.113.7" autoComplete="off" spellCheck={false} />
              </Form.Item>
            </>
          ),
        }]}
      />

      <Form.Item name="enabled" label={t("lineForm.enabled")} valuePropName="checked">
        <Switch />
      </Form.Item>

      <Flex gap={8} justify="flex-end">
        <Button onClick={onCancel}>{t("common.cancel")}</Button>
        <Button type="primary" htmlType="submit" loading={busy}>
          {mode === "create" ? t("common.create") : t("common.save")}
        </Button>
      </Flex>
    </Form>
  );
}
