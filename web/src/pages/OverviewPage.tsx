import { ReloadOutlined } from "@ant-design/icons";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { Alert, App, Badge, Button, Card, Flex, Popconfirm, Typography } from "antd";
import dayjs from "dayjs";
import relativeTime from "dayjs/plugin/relativeTime";
import { api } from "../api/client";
import { keys, useEngine, useEngineLogs, useStatus } from "../api/queries";
import type { Engine, NaiveEngine, RttStatus } from "../api/schemas";
import { PageHeader } from "../components/PageHeader";
import { Polaroid, Sticker } from "../components/Paper";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import { errorText } from "../lib/errors";
import { lineRttTrouble } from "../lib/rtt";
import { GuidesCard } from "../components/Guides";
import { formatBytes, formatDateTime } from "../lib/format";
import { SshPasswordWarning } from "./SshPasswordWarning";
import { HostHealthCard } from "./HostHealthCard";
import { ReachCard } from "./ReachCard";

dayjs.extend(relativeTime);

type EngineState = "running" | "stopped" | "noBinary";
function engineState(e: Engine): EngineState {
  if (!e.binaryFound) return "noBinary";
  return e.running ? "running" : "stopped";
}

/** Caddy's part: it runs only while an enabled Naive line needs it, so stopped is the usual state. */
function NaiveStatus({ n }: { n: NaiveEngine }) {
  const { t } = useI18n();
  const state = !n.binaryFound ? "error" : n.running ? "success" : "default";
  const text = !n.binaryFound ? t("overview.naiveMissing") : n.running ? t("overview.running") : t("overview.naiveIdle");
  return (
    <div>
      <Typography.Text type="secondary">{t("overview.naive")}</Typography.Text>
      <Flex vertical gap={4} style={{ marginTop: 4 }}>
        <Badge status={state} text={text} />
        {n.binaryFound && (
          <Typography.Text type="secondary" style={{ fontSize: 13 }}>
            {t("overview.version")} {n.version || "—"}
            {n.running && ` · ${t("overview.pid")} ${n.pid}`}
            {n.restarts > 0 && ` · ${t("overview.restarts")} ${n.restarts}`}
          </Typography.Text>
        )}
        {n.lastExit && !n.running && <Typography.Text code>{n.lastExit}</Typography.Text>}
      </Flex>
    </div>
  );
}

/** What an enabled line asks for with matchRtt: whether the server does it, and for how many connections so far. */
function MatchRtt({ e, r }: { e: Engine; r: RttStatus }) {
  const { t } = useI18n();
  const trouble = lineRttTrouble(e);
  return (
    <div>
      <Typography.Text type="secondary">{t("lineForm.ss.matchRtt")}</Typography.Text>
      <Flex vertical gap={4} style={{ marginTop: 4 }}>
        <Badge status={trouble ? "warning" : "success"} text={trouble ? t(trouble) : t("overview.rttOn")} />
        {r.interfaces.length > 0 && (
          <Typography.Text type="secondary" style={{ fontSize: 13 }}>
            <span className="mono">{r.interfaces.join(" · ")}</span> · {t("overview.rttConnections", { n: r.connections })}
          </Typography.Text>
        )}
        {r.detail && <Typography.Text code style={{ overflowWrap: "anywhere" }}>{r.detail}</Typography.Text>}
      </Flex>
    </div>
  );
}

function EngineCard() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const q = useEngine();
  const restart = useMutation({
    mutationFn: api.restartEngine,
    onSuccess: () => void message.success(t("overview.restarted")),
    onError: (e) => void message.error(errorText(e, t)),
    onSettled: () => qc.invalidateQueries({ queryKey: keys.engine }),
  });

  const e = q.data;
  const state = e ? engineState(e) : null;
  const badge = { running: "success", stopped: "warning", noBinary: "error" } as const;

  return (
    <Card
      title={t("overview.engine")}
      extra={
        <Popconfirm title={t("overview.restartConfirm")} onConfirm={() => restart.mutate()} okText={t("overview.restart")} cancelText={t("common.cancel")}>
          <Button icon={<ReloadOutlined />} loading={restart.isPending} disabled={e?.binaryFound === false}>
            {t("overview.restart")}
          </Button>
        </Popconfirm>
      }
    >
      <QueryState isPending={q.isPending} error={q.error} refetch={q.refetch} />
      {e && state && (
        <Flex vertical gap={16}>
          <Badge status={badge[state]} text={<Typography.Text strong style={{ fontSize: 16 }}>{t(`overview.${state}`)}</Typography.Text>} />
          {state === "noBinary" && <Alert type="error" showIcon title={t("overview.noBinaryHint")} />}
          <dl className="kv">
            <dt><Typography.Text type="secondary">{t("overview.version")}</Typography.Text></dt>
            <dd>{e.version || "—"}</dd>
            {e.running && (
              <>
                <dt><Typography.Text type="secondary">{t("overview.pid")}</Typography.Text></dt>
                <dd>{e.pid}</dd>
              </>
            )}
            {e.running && e.startedAt && (
              <>
                <dt><Typography.Text type="secondary">{t("overview.uptime")}</Typography.Text></dt>
                <dd title={formatDateTime(e.startedAt)}>{dayjs(e.startedAt).fromNow(true)}</dd>
              </>
            )}
            <dt><Typography.Text type="secondary">{t("overview.restarts")}</Typography.Text></dt>
            <dd>{e.restarts}</dd>
            {e.lastExit && (
              <>
                <dt><Typography.Text type="secondary">{t("overview.lastExit")}</Typography.Text></dt>
                <dd><Typography.Text code>{e.lastExit}</Typography.Text></dd>
              </>
            )}
          </dl>
          {e.naive && <NaiveStatus n={e.naive} />}
          {e.rtt?.wanted && <MatchRtt e={e} r={e.rtt} />}
        </Flex>
      )}
    </Card>
  );
}

/** "134 GB" → number and unit, so the number can be written large and the unit small. */
function splitUnit(v: string): [string, string] {
  const i = v.lastIndexOf(" ");
  return i < 0 ? [v, ""] : [v.slice(0, i), v.slice(i + 1)];
}

function StatsRow() {
  const { t } = useI18n();
  const q = useStatus();
  const s = q.data;
  if (!s) return <Card><QueryState isPending={q.isPending} error={q.error} refetch={q.refetch} /></Card>;
  const [total, unit] = splitUnit(formatBytes(s.totalUp + s.totalDown));
  return (
    <>
      <div className="stat-grid">
        <Polaroid index={0} caption={t("overview.lines")} value={s.lineCount} />
        <Polaroid index={1} pink caption={t("overview.clients")} value={s.clientCount}
          meta={t("overview.activeClients", { active: s.activeClientCount })} />
        <Polaroid index={2} caption={t("overview.traffic")} value={total} unit={unit}
          meta={`${t("overview.up")} ${formatBytes(s.totalUp)} · ${t("overview.down")} ${formatBytes(s.totalDown)}`} />
      </div>
      <span className="meta">{t("overview.panelSince", { time: formatDateTime(s.panelStartedAt) })}</span>
    </>
  );
}

/** The engine's state as a sticker beside the page title. */
function EngineSticker() {
  const { t } = useI18n();
  const e = useEngine().data;
  if (!e) return null;
  const state = engineState(e);
  return <Sticker quiet={state !== "running"}>{t(`overview.${state}`)}</Sticker>;
}

function LogsCard() {
  const { t } = useI18n();
  const q = useEngineLogs();
  return (
    <Card title={t("overview.logs")}>
      <QueryState isPending={q.isPending} error={q.error} refetch={q.refetch} />
      {q.data && (q.data.length === 0 ? (
        <Typography.Text type="secondary">{t("overview.logsEmpty")}</Typography.Text>
      ) : (
        <pre className="log-box" tabIndex={0} aria-label={t("overview.logs")} style={{ fontFamily: "var(--ant-font-family-code)" }}>
          {q.data.join("\n")}
        </pre>
      ))}
    </Card>
  );
}

export function OverviewPage() {
  const { t } = useI18n();
  return (
    <>
      <PageHeader title={t("overview.title")} sticker={<EngineSticker />} />
      <SshPasswordWarning />
      <Flex vertical gap={22}>
        <StatsRow />
        <EngineCard />
        <HostHealthCard />
        <ReachCard />
        <LogsCard />
        <GuidesCard />
      </Flex>
    </>
  );
}
