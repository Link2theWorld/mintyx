import { DeleteOutlined, EditOutlined, PlusOutlined } from "@ant-design/icons";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Alert, App, Button, Card, Drawer, Empty, Flex, Popconfirm, Space, Table, Tag, Typography } from "antd";
import { useState } from "react";
import { api } from "../api/client";
import { keys, useLines } from "../api/queries";
import { lineDraftSchema, lineNetworks, regionSchema, type Line, type LineDraft, type Protocol, type Region } from "../api/schemas";
import { PageHeader } from "../components/PageHeader";
import { Ticket } from "../components/Paper";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import type { MessageKey } from "../i18n/zh";
import { errorText, isEngineError } from "../lib/errors";
import { formatDate } from "../lib/format";
import { lineRttTrouble } from "../lib/rtt";
import { readPref, writePref } from "../lib/storage";
import { useIsMobile } from "../lib/useIsMobile";
import { LineForm, type NaiveTarget } from "./LineForm";
import { hostPort } from "./graph/exitForm";

type Editing = { mode: "create"; protocol: Protocol } | { mode: "edit"; line: Line } | null;

/** Drops id/createdAt (zod strips unknown keys) to get the update payload shape. */
function toDraft(line: Line): LineDraft {
  return lineDraftSchema.parse(line);
}

export const REGION_KEY = "mintyx.region";

function savedRegion(): Region | "" {
  const saved = regionSchema.safeParse(readPref(REGION_KEY));
  return saved.success ? saved.data : "";
}

function CreateLine({ protocol, naiveLines, rttTrouble, onProtocolChange, onSetCover, onSubmit, onCancel }: {
  protocol: Protocol;
  naiveLines: NaiveTarget[];
  rttTrouble: MessageKey | null;
  onProtocolChange: (p: Protocol) => void;
  onSetCover: (id: number, cover: string) => Promise<void>;
  onSubmit: (l: LineDraft) => Promise<void>;
  onCancel: () => void;
}) {
  const { t } = useI18n();
  const [region, setRegion] = useState(savedRegion);
  // Only REALITY has a cover site to pick, so the other drafts are not asked per region.
  const asked = protocol === "vless-reality" && region !== "" ? region : undefined;
  const draft = useQuery({
    queryKey: ["lineDraft", protocol, asked],
    queryFn: () => api.lineDraft(protocol, asked),
    gcTime: 0,
    staleTime: Infinity,
    // The form stays up with the last draft while another region's loads, so typed fields are not lost.
    placeholderData: (prev, prevQuery) => (prevQuery?.queryKey[1] === protocol ? prev : undefined),
  });
  // Only a Naive line needs Caddy, so the engine is asked only while one is being drafted.
  const engine = useQuery({ queryKey: keys.engine, queryFn: api.engine, enabled: protocol === "naive" });
  const naive = engine.data?.naive;
  const naiveMissing = engine.data !== undefined && (naive === null || naive?.binaryFound === false);
  const changeRegion = (r: Region | "") => {
    setRegion(r);
    writePref(REGION_KEY, r);
  };
  if (!draft.data) {
    return (
      <>
        {protocol === "vless-reality" && draft.isPending && <Typography.Paragraph type="secondary">{t("lines.pickingCover")}</Typography.Paragraph>}
        <QueryState isPending={draft.isPending} error={draft.error} refetch={draft.refetch} />
      </>
    );
  }
  return (
    <LineForm
      key={protocol}
      mode="create"
      initial={draft.data}
      naiveLines={naiveLines}
      onProtocolChange={onProtocolChange}
      region={region}
      onRegionChange={changeRegion}
      regionLoading={draft.isPlaceholderData}
      naiveMissing={naiveMissing}
      rttTrouble={rttTrouble}
      onSetCover={onSetCover}
      onSubmit={onSubmit}
      onCancel={onCancel}
    />
  );
}

/** The port, with the address in front when the line listens on one only. */
function boundTo(l: Line): string {
  // A Naive line a REALITY line fronts listens on loopback unless it was given an address.
  const listen = l.listen || (l.protocol === "naive" && l.naive.frontLineId ? "127.0.0.1" : "");
  return listen ? hostPort(listen, l.port) : String(l.port);
}

/** The REALITY line a Naive line is reached through, for its tag in the list. */
function FrontTag({ l, lines }: { l: Line; lines: Line[] }) {
  const { t } = useI18n();
  if (l.protocol !== "naive" || !l.naive.frontLineId) return null;
  const front = lines.find((x) => x.id === l.naive.frontLineId);
  if (!front) return null;
  return front.enabled
    ? <Tag color="processing" style={{ marginTop: 4, whiteSpace: "normal" }}>{t("lines.naive.front", { name: front.name, port: front.port })}</Tag>
    : <Tag color="warning" style={{ marginTop: 4, whiteSpace: "normal" }}>{t("lines.naive.frontOff", { name: front.name })}</Tag>;
}

/** For a line whose certificate the panel keeps: when it expires, or why renewing it failed. */
function CertTag({ l }: { l: Line }) {
  const { t } = useI18n();
  const cert = l.protocol === "naive" ? l.naive : l.protocol === "hysteria2" ? l.hysteria2 : null;
  if (!cert?.autoCert) return null;
  if (cert.certProblem) {
    return <Tag color="warning" style={{ marginTop: 4, whiteSpace: "normal" }}>{t("lines.cert.problem", { problem: cert.certProblem })}</Tag>;
  }
  if (!cert.certExpiresAt) return null;
  return <Tag style={{ marginTop: 4, whiteSpace: "normal" }}>{t("lines.cert.auto", { date: formatDate(cert.certExpiresAt) })}</Tag>;
}

/** "8443/udp": the port as a firewall rule names it; "8388/tcp、8388/udp" for a line on both. */
export function portRule(l: Line): string {
  return lineNetworks(l).map((n) => `${String(l.port)}/${n}`).join("、");
}

/** Where a forward line sends its traffic, "→ 192.0.2.20:3389/tcp"; "" for other lines. */
export function forwardTarget(l: Line): string {
  return l.protocol === "forward" ? `→ ${hostPort(l.forward.host, l.forward.port)}/${l.forward.network}` : "";
}

/** A forward line's target, and how many sources it is kept to. */
function ForwardTarget({ l }: { l: Extract<Line, { protocol: "forward" }> }) {
  const { t } = useI18n();
  const n = l.forward.sources.length;
  return (
    <div>
      <Typography.Text type="secondary" style={{ overflowWrap: "anywhere" }}>{forwardTarget(l)}</Typography.Text>
      {n > 0 && <Tag style={{ marginInlineStart: 6 }}>{t("lines.forward.sources", { n })}</Tag>}
    </div>
  );
}

/** An enabled line whose port the server's firewall may not let in. */
const needsFirewall = (l: Line) => l.enabled && (l.firewall === "closed" || l.firewall === "unknown");

export function LinesPage() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const mobile = useIsMobile();
  const lines = useLines();
  const [editing, setEditing] = useState<Editing>(null);
  const matchesRtt = lines.data?.some((l) => l.protocol === "shadowsocks" && l.enabled && l.shadowsocks.matchRtt) ?? false;
  const editingSS = (editing?.mode === "create" ? editing.protocol : editing?.line.protocol) === "shadowsocks";
  const engine = useQuery({ queryKey: keys.engine, queryFn: api.engine, enabled: matchesRtt || editingSS });
  const rttTrouble = lineRttTrouble(engine.data);

  const refresh = () => Promise.all([
    qc.invalidateQueries({ queryKey: keys.lines }),
    qc.invalidateQueries({ queryKey: keys.status }),
    qc.invalidateQueries({ queryKey: keys.engine }),
  ]);

  // An "engine" error means the line was saved but Xray rejected it: close and warn.
  const save = async (line: LineDraft) => {
    const current = editing;
    if (!current) return;
    try {
      const saved = current.mode === "create" ? await api.createLine(line) : await api.updateLine(current.line.id, line);
      void message.success(current.mode === "create" ? t("lines.created") : t("common.saved"));
      if (saved.coverCdn !== undefined) {
        void message.info(saved.coverCdn ? t("lines.coverCdnNamed", { cdn: saved.coverCdn }) : t("lines.coverCdn"), 8);
      }
    } catch (e) {
      if (!isEngineError(e)) throw e;
      void message.warning(errorText(e, t), 8);
    }
    // Close this save's editor, and one reopened on the same line meanwhile: it holds the values
    // from before this save, and saving it would quietly put them back.
    const sameLine = (open: Editing) =>
      open?.mode === "edit" && current.mode === "edit" && open.line.id === current.line.id;
    setEditing((open) => open === current || sameLine(open) ? null : open);
    await refresh();
  };

  // Gives a Naive line a cover site from the REALITY line form, saving the Naive line as it is listed.
  const setCover = async (id: number, cover: string) => {
    const l = lines.data?.find((x) => x.id === id);
    const draft = l && toDraft(l);
    if (draft?.protocol !== "naive") return;
    try {
      await api.updateLine(id, { ...draft, naive: { ...draft.naive, cover } });
    } catch (e) {
      if (!isEngineError(e)) throw e;
      void message.warning(errorText(e, t), 8);
    }
    await refresh();
  };

  const remove = useMutation({
    mutationFn: (id: number) => api.deleteLine(id),
    onSuccess: () => void message.success(t("lines.deleted")),
    onError: (e) => (isEngineError(e) ? void message.warning(errorText(e, t), 8) : void message.error(errorText(e, t))),
    onSettled: refresh,
  });

  const actions = (l: Line) => (
    <Space size={4}>
      <Button type="text" icon={<EditOutlined />} onClick={() => setEditing({ mode: "edit", line: l })} aria-label={`${t("common.edit")} ${l.name}`}>
        {mobile ? t("common.edit") : null}
      </Button>
      <Popconfirm
        title={t("lines.deleteConfirm", { name: l.name })}
        okText={t("common.delete")}
        okButtonProps={{ danger: true }}
        cancelText={t("common.cancel")}
        onConfirm={() => remove.mutate(l.id)}
      >
        <Button type="text" danger icon={<DeleteOutlined />} aria-label={`${t("common.delete")} ${l.name}`}>
          {mobile ? t("common.delete") : null}
        </Button>
      </Popconfirm>
    </Space>
  );

  const statusTag = (l: Line) => (l.enabled ? <Tag color="success">{t("common.enabled")}</Tag> : <Tag>{t("common.disabled")}</Tag>);
  const data = lines.data ?? [];
  const naiveLines: NaiveTarget[] = data.flatMap((l) => (l.protocol === "naive" ? [{ id: l.id, name: l.name, domain: l.naive.domain, cover: l.naive.cover }] : []));
  const firewallTag = (l: Line) =>
    needsFirewall(l) ? <Tag color="warning" style={{ marginTop: 4 }}>{t("lines.firewall.openIt", { rule: portRule(l) })}</Tag> : null;
  const unopened = data.filter(needsFirewall);

  return (
    <>
      <PageHeader
        title={t("lines.title")}
        subtitle={t("lines.subtitle")}
        extra={
          <Button type="primary" icon={<PlusOutlined />} onClick={() => setEditing({ mode: "create", protocol: "vless-reality" })}>
            {t("lines.new")}
          </Button>
        }
      />
      <QueryState isPending={lines.isPending} error={lines.error} refetch={lines.refetch} />
      {data.length > 0 && (
        <div style={{ marginBottom: 18 }}>
          <Ticket items={[
            { label: t("lines.summary.total"), value: data.length },
            { label: t("lines.summary.enabled"), value: data.filter((l) => l.enabled).length },
            { label: t("lines.summary.chained"), value: data.filter((l) => l.exitId != null).length },
          ]} />
        </div>
      )}
      {unopened.length > 0 && (
        <Alert
          type="warning"
          showIcon
          style={{ marginBottom: 16 }}
          title={t(unopened.some((l) => l.firewall === "unknown") ? "lines.firewall.unknown" : "lines.firewall.closed", {
            rules: unopened.map(portRule).join("、"),
          })}
        />
      )}
      {matchesRtt && rttTrouble && (
        <Alert type="warning" showIcon style={{ marginBottom: 16 }} title={t("lines.rttTrouble", { why: t(rttTrouble) })} />
      )}
      {lines.data && data.length === 0 && <Card><Empty description={t("lines.empty")} /></Card>}
      {data.length > 0 && (mobile ? (
        <div className="card-list">
          {data.map((l) => (
            <Card key={l.id} size="small">
              <Flex justify="space-between" align="flex-start" gap={8}>
                <div style={{ minWidth: 0 }}>
                  <Typography.Text strong style={{ fontSize: 16 }}>{l.name}</Typography.Text>
                  <div>
                    <Typography.Text type="secondary">{t(`protocol.${l.protocol}`)} · {t("lines.col.port")} {boundTo(l)}</Typography.Text>
                  </div>
                  {l.protocol === "forward" && <ForwardTarget l={l} />}
                  <FrontTag l={l} lines={data} />
                  <CertTag l={l} />
                  {firewallTag(l)}
                </div>
                {statusTag(l)}
              </Flex>
              <Flex justify="flex-end" style={{ marginTop: 8 }}>{actions(l)}</Flex>
            </Card>
          ))}
        </div>
      ) : (
        <Card styles={{ body: { padding: 0 } }}>
          <Table<Line>
            rowKey="id"
            dataSource={data}
            pagination={false}
            columns={[
              { title: t("lines.col.name"), dataIndex: "name", render: (v: string) => <Typography.Text strong>{v}</Typography.Text> },
              { title: t("lines.col.protocol"), dataIndex: "protocol", render: (p: Protocol, l) => (
                <>
                  {t(`protocol.${p}`)}
                  {l.protocol === "forward" && <ForwardTarget l={l} />}
                </>
              ) },
              { title: t("lines.col.port"), dataIndex: "port", width: 160, render: (_, l) => (
                <>
                  <span style={{ overflowWrap: "anywhere" }}>{boundTo(l)}</span>
                  <div><FrontTag l={l} lines={data} /></div>
                  <div><CertTag l={l} /></div>
                  {firewallTag(l) && <div>{firewallTag(l)}</div>}
                </>
              ) },
              { title: t("lines.col.status"), key: "status", width: 100, render: (_, l) => statusTag(l) },
              { title: t("lines.col.actions"), key: "actions", width: 120, align: "right", render: (_, l) => actions(l) },
            ]}
          />
        </Card>
      ))}

      <Drawer
        open={editing !== null}
        onClose={() => setEditing(null)}
        title={editing?.mode === "edit" ? t("lines.editTitle") : t("lines.newTitle")}
        size={mobile ? "100%" : 520}
        destroyOnHidden
      >
        {editing?.mode === "create" && (
          <CreateLine
            protocol={editing.protocol}
            naiveLines={naiveLines}
            rttTrouble={rttTrouble}
            onProtocolChange={(p) => setEditing({ mode: "create", protocol: p })}
            onSetCover={setCover}
            onSubmit={save}
            onCancel={() => setEditing(null)}
          />
        )}
        {editing?.mode === "edit" && (
          <LineForm
            key={editing.line.id}
            mode="edit"
            initial={toDraft(editing.line)}
            naiveLines={naiveLines}
            rttTrouble={rttTrouble}
            onSetCover={setCover}
            onSubmit={save}
            onCancel={() => setEditing(null)}
          />
        )}
      </Drawer>
    </>
  );
}
