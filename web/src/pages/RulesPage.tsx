import { ArrowDownOutlined, ArrowUpOutlined, DeleteOutlined, EditOutlined, HolderOutlined, PlusOutlined } from "@ant-design/icons";
import { useQueryClient } from "@tanstack/react-query";
import { App, Button, Card, Drawer, Empty, Flex, Select, Space, Switch, Tag, Typography, theme } from "antd";
import { useRef, useState, type DragEvent } from "react";
import { api } from "../api/client";
import { keys, useClients, useExits, useRules, useVisitorLines } from "../api/queries";
import type { Rule, RuleInput, Rules } from "../api/schemas";
import { PageHeader } from "../components/PageHeader";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import type { Translate } from "../i18n/translate";
import { errorText, isEngineError } from "../lib/errors";
import { useIsMobile } from "../lib/useIsMobile";
import { RuleForm } from "./RuleForm";

/** ids with the entry at from moved to index to. */
export function moveId(ids: number[], from: number, to: number): number[] {
  const out = ids.slice();
  const [moved] = out.splice(from, 1);
  if (moved === undefined) return ids;
  out.splice(Math.max(0, Math.min(to, out.length)), 0, moved);
  return out;
}

/** The rule as the form and the API take it back, for switching it on or off. */
export function ruleInput(r: Rule): RuleInput {
  return {
    name: r.name, enabled: r.enabled, clientIds: r.clientIds, lineIds: r.lineIds, domains: r.domains, ips: r.ips,
    network: r.network, protocols: r.protocols, sources: r.sources, action: r.action, exitId: r.exitId,
  };
}

type Names = Map<number, string>;

/** At most a few entries, then how many more. */
function few(list: string[], n = 3): string {
  return list.length > n ? `${list.slice(0, n).join(" ")} +${String(list.length - n)}` : list.join(" ");
}

/** "Who / what → where" for one rule. */
export function RuleSummary({ rule, clients, lines, exits }: { rule: Rule; clients: Names; lines: Names; exits: Names }) {
  const { t } = useI18n();
  const named = (ids: number[], names: Names) => ids.map((id) => names.get(id) ?? `#${String(id)}`).join("、");
  const who = rule.clientIds === null
    ? <span>{t("rules.anyVisitor")}</span>
    : rule.clientIds.length === 0
      ? <Typography.Text type="danger">{t("rules.visitorsGone")}</Typography.Text>
      : <span>{named(rule.clientIds, clients)}</span>;
  const conditions: string[] = [];
  if (rule.domains.length > 0) conditions.push(few(rule.domains));
  if (rule.ips.length > 0) conditions.push(few(rule.ips));
  if (rule.network) conditions.push(rule.network.toUpperCase().replace(",", "+"));
  if (rule.protocols.length > 0) conditions.push(rule.protocols.join(" "));
  if (rule.sources.length > 0) conditions.push(t("rules.from", { list: few(rule.sources, 2) }));
  return (
    <Flex gap={6} wrap align="baseline" style={{ minWidth: 0 }}>
      {who}
      {rule.lineIds !== null && (rule.lineIds.length === 0
        ? <Typography.Text type="danger">{t("rules.linesGone")}</Typography.Text>
        : <Typography.Text type="secondary">{t("rules.viaLines", { names: named(rule.lineIds, lines) })}</Typography.Text>)}
      {conditions.map((c) => <Tag key={c} style={{ fontFamily: "monospace", marginInlineEnd: 0 }}>{c}</Tag>)}
      <span aria-hidden>→</span>
      <Target rule={rule} exits={exits} t={t} />
    </Flex>
  );
}

function Target({ rule, exits, t }: { rule: Rule; exits: Names; t: Translate }) {
  if (rule.action === "block") return <Tag color="error">{t("rules.target.block")}</Tag>;
  if (rule.action === "direct") return <Tag color="default">{t("rules.target.direct")}</Tag>;
  const name = rule.exitId === null ? "?" : exits.get(rule.exitId) ?? `#${String(rule.exitId)}`;
  return <Tag color="processing">{t("rules.target.exit", { name })}</Tag>;
}

export function RulesPage() {
  const { t } = useI18n();
  const { message, modal } = App.useApp();
  const qc = useQueryClient();
  const mobile = useIsMobile();
  const { token } = theme.useToken();
  const rules = useRules();
  const clients = useClients();
  const lines = useVisitorLines();
  const exits = useExits();
  const [editing, setEditing] = useState<{ rule: Rule | null } | null>(null);
  const [dragging, setDragging] = useState<number | null>(null);
  const [over, setOver] = useState<number | null>(null);

  const names = {
    clients: new Map((clients.data ?? []).map((c) => [c.id, c.name])),
    lines: new Map((lines.data ?? []).map((l) => [l.id, l.name])),
    exits: new Map((exits.data ?? []).map((e) => [e.id, e.name])),
  };
  const list = rules.data?.rules ?? [];
  const pendingOrder = useRef<number[] | null>(null);
  const reordering = useRef(false);

  const refresh = () => qc.invalidateQueries({ queryKey: keys.rules });

  /** Engine failures mean the change was saved but not applied yet: say so and reload. */
  const failed = (e: unknown) => {
    if (isEngineError(e)) void message.warning(errorText(e, t), 8);
    else void message.error(errorText(e, t));
    void refresh();
  };

  const reorder = async (ids: number[]) => {
    void qc.cancelQueries({ queryKey: keys.rules, exact: true });
    const prev = qc.getQueryData<Rules>(keys.rules);
    if (prev) {
      const byId = new Map(prev.rules.map((r) => [r.id, r]));
      qc.setQueryData<Rules>(keys.rules, { ...prev, rules: ids.flatMap((id) => byId.get(id) ?? []) });
    }
    pendingOrder.current = ids;
    if (reordering.current) return;
    reordering.current = true;
    // Read through a call: a newer order may have been queued while the request was out.
    const superseded = () => pendingOrder.current !== null;
    try {
      while (pendingOrder.current !== null) {
        const next = pendingOrder.current;
        pendingOrder.current = null;
        try {
          const saved = await api.orderRules(next);
          if (!superseded()) qc.setQueryData(keys.rules, saved);
        } catch (e) {
          if (!superseded()) failed(e);
        }
      }
    } finally {
      reordering.current = false;
    }
  };

  const move = (index: number, to: number) => {
    if (to < 0 || to >= list.length || to === index) return;
    void reorder(moveId(list.map((r) => r.id), index, to));
  };

  const drop = (e: DragEvent, index: number) => {
    e.preventDefault();
    const from = list.findIndex((r) => r.id === dragging);
    setDragging(null);
    setOver(null);
    if (from >= 0) move(from, index);
  };

  const toggle = async (r: Rule, enabled: boolean) => {
    try {
      await api.updateRule(r.id, { ...ruleInput(r), enabled });
      await refresh();
    } catch (e) {
      failed(e);
    }
  };

  const remove = (r: Rule) => {
    modal.confirm({
      title: t("rules.deleteConfirm", { name: r.name || `#${String(r.id)}` }),
      okText: t("common.delete"),
      okButtonProps: { danger: true },
      cancelText: t("common.cancel"),
      onOk: async () => {
        try {
          await api.deleteRule(r.id);
          await refresh();
        } catch (e) {
          failed(e);
        }
      },
    });
  };

  const save = async (input: RuleInput) => {
    const current = editing;
    if (!current) return;
    try {
      if (current.rule) await api.updateRule(current.rule.id, input);
      else await api.createRule(input);
      void message.success(t("common.saved"));
    } catch (e) {
      if (!isEngineError(e)) throw e;
      void message.warning(errorText(e, t), 8);
    }
    setEditing((open) => open === current || (current.rule !== null && open?.rule?.id === current.rule.id) ? null : open);
    await refresh();
  };

  const setFallback = async (exitId: number) => {
    try {
      qc.setQueryData(keys.rules, await api.saveFallback(exitId === 0 ? null : exitId));
      void message.success(t("common.saved"));
    } catch (e) {
      failed(e);
    }
  };

  return (
    <>
      <PageHeader
        title={t("rules.title")}
        subtitle={t("rules.subtitle")}
        extra={<Button type="primary" icon={<PlusOutlined />} onClick={() => setEditing({ rule: null })}>{t("rules.add")}</Button>}
      />
      <QueryState isPending={rules.isPending} error={rules.error} refetch={rules.refetch} />
      {rules.data && (
        <Space orientation="vertical" size={16} style={{ width: "100%" }}>
          <Typography.Text type="secondary">{t("rules.policyFirst")}</Typography.Text>
          {list.length === 0 ? (
            <Card><Empty description={t("rules.empty")} /></Card>
          ) : (
            <Card styles={{ body: { padding: 0 } }}>
              <ol className="rule-list" aria-label={t("rules.title")}>
                {list.map((r, i) => (
                  <li
                    key={r.id}
                    draggable={!mobile}
                    onDragStart={(e) => { setDragging(r.id); e.dataTransfer.effectAllowed = "move"; }}
                    onDragOver={(e) => { if (dragging !== null) { e.preventDefault(); setOver(r.id); } }}
                    onDragLeave={() => setOver((o) => (o === r.id ? null : o))}
                    onDrop={(e) => drop(e, i)}
                    onDragEnd={() => { setDragging(null); setOver(null); }}
                    style={{
                      borderBottom: i < list.length - 1 ? `1px solid ${token.colorBorderSecondary}` : undefined,
                      background: over === r.id && dragging !== r.id ? token.colorPrimaryBg : undefined,
                      opacity: dragging === r.id ? 0.5 : r.enabled ? 1 : 0.6,
                    }}
                  >
                    <Flex gap={12} align="center" wrap={mobile}>
                      {!mobile && <HolderOutlined style={{ cursor: "grab", color: token.colorTextTertiary }} aria-hidden />}
                      <Typography.Text type="secondary" style={{ minWidth: 20 }}>{i + 1}</Typography.Text>
                      <div style={{ flex: 1, minWidth: 0 }}>
                        {r.name && <Typography.Text strong style={{ display: "block" }}>{r.name}</Typography.Text>}
                        <RuleSummary rule={r} clients={names.clients} lines={names.lines} exits={names.exits} />
                      </div>
                      <Space size={4}>
                        <Switch
                          size="small"
                          checked={r.enabled}
                          onChange={(on) => void toggle(r, on)}
                          aria-label={`${t("rules.form.enabled")} ${r.name || String(i + 1)}`}
                        />
                        <Button type="text" size="small" icon={<ArrowUpOutlined />} disabled={i === 0} onClick={() => move(i, i - 1)} aria-label={`${t("rules.moveUp")} ${String(i + 1)}`} />
                        <Button type="text" size="small" icon={<ArrowDownOutlined />} disabled={i === list.length - 1} onClick={() => move(i, i + 1)} aria-label={`${t("rules.moveDown")} ${String(i + 1)}`} />
                        <Button type="text" size="small" icon={<EditOutlined />} onClick={() => setEditing({ rule: r })} aria-label={`${t("common.edit")} ${String(i + 1)}`} />
                        <Button type="text" size="small" danger icon={<DeleteOutlined />} onClick={() => remove(r)} aria-label={`${t("common.delete")} ${String(i + 1)}`} />
                      </Space>
                    </Flex>
                  </li>
                ))}
              </ol>
            </Card>
          )}
          <Card size="small" title={t("rules.after.title")}>
            <ol className="rule-after">
              <li>{t("rules.after.visitor")}</li>
              <li>{t("rules.after.line")}</li>
              <li>
                <Flex gap={8} align="center" wrap>
                  <span>{t("rules.after.fallback")}</span>
                  <Select
                    aria-label={t("rules.after.fallback")}
                    value={rules.data.fallbackExitId ?? 0}
                    onChange={(v) => void setFallback(v)}
                    style={{ minWidth: 200 }}
                    options={[
                      { value: 0, label: t("rules.fallbackDirect") },
                      ...(exits.data ?? []).map((e) => ({ value: e.id, label: t("rules.target.exit", { name: e.name }) })),
                    ]}
                  />
                </Flex>
              </li>
            </ol>
          </Card>
        </Space>
      )}
      <Drawer
        open={editing !== null}
        onClose={() => setEditing(null)}
        title={editing?.rule ? t("rules.editTitle") : t("rules.newTitle")}
        size={mobile ? "100%" : 520}
        destroyOnHidden
      >
        {editing && (
          <RuleForm
            rule={editing.rule}
            clients={clients.data ?? []}
            lines={lines.data ?? []}
            exits={exits.data ?? []}
            onSubmit={save}
            onCancel={() => setEditing(null)}
          />
        )}
      </Drawer>
    </>
  );
}
