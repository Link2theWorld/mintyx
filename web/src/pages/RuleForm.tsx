import { Alert, App, Button, Checkbox, Flex, Form, Input, Radio, Select, Switch } from "antd";
import { useState } from "react";
import { ApiError } from "../api/client";
import { ruleProtocols, type Client, type Exit, type Line, type Rule, type RuleAction, type RuleInput } from "../api/schemas";
import { useI18n } from "../i18n/I18nProvider";
import { errorText, fieldErrorText } from "../lib/errors";

type Scope = "all" | "some";

export interface RuleValues {
  name: string;
  enabled: boolean;
  clientScope: Scope;
  clientIds: number[];
  lineScope: Scope;
  lineIds: number[];
  /** One entry per line, in the three lists below. */
  domains: string;
  ips: string;
  sources: string;
  network: string;
  protocols: string[];
  action: RuleAction;
  exitId: number | null;
}

const serverFieldToForm: Record<string, keyof RuleValues> = {
  name: "name", clientIds: "clientIds", lineIds: "lineIds", domains: "domains", ips: "ips",
  sources: "sources", network: "network", protocols: "protocols", action: "action", exitId: "exitId",
};

/** Entries of a one-per-line textarea, blanks dropped. A regexp may hold commas and spaces. */
export function listLines(text: string): string[] {
  return text.split("\n").map((s) => s.trim()).filter((s) => s !== "");
}

export function ruleValues(rule: Rule | null): RuleValues {
  return {
    name: rule?.name ?? "",
    enabled: rule?.enabled ?? true,
    clientScope: rule?.clientIds == null ? "all" : "some",
    clientIds: rule?.clientIds ?? [],
    lineScope: rule?.lineIds == null ? "all" : "some",
    lineIds: rule?.lineIds ?? [],
    domains: rule?.domains.join("\n") ?? "",
    ips: rule?.ips.join("\n") ?? "",
    sources: rule?.sources.join("\n") ?? "",
    network: rule?.network ?? "",
    protocols: rule?.protocols ?? [],
    action: rule?.action ?? "exit",
    exitId: rule?.exitId ?? null,
  };
}

export function toRuleInput(v: RuleValues): RuleInput {
  return {
    name: v.name.trim(),
    enabled: v.enabled,
    clientIds: v.clientScope === "all" ? null : v.clientIds,
    lineIds: v.lineScope === "all" ? null : v.lineIds,
    domains: listLines(v.domains),
    ips: listLines(v.ips),
    network: v.network,
    protocols: v.protocols,
    sources: listLines(v.sources),
    action: v.action,
    exitId: v.action === "exit" ? v.exitId : null,
  };
}

/** True when the rule would match on nothing but its target. */
export function hasNoCondition(r: RuleInput): boolean {
  return r.clientIds === null && r.lineIds === null && r.domains.length === 0 && r.ips.length === 0 &&
    r.network === "" && r.protocols.length === 0 && r.sources.length === 0;
}

const protocolLabels: Record<string, string> = { http: "HTTP", tls: "TLS (HTTPS)", quic: "QUIC", bittorrent: "BitTorrent" };

export function RuleForm({ rule, clients, lines, exits, onSubmit, onCancel }: {
  rule: Rule | null;
  clients: Client[];
  lines: Line[];
  exits: Exit[];
  onSubmit: (r: RuleInput) => Promise<void>;
  onCancel: () => void;
}) {
  const { t } = useI18n();
  const { message } = App.useApp();
  const [form] = Form.useForm<RuleValues>();
  const clientScope = Form.useWatch("clientScope", form);
  const lineScope = Form.useWatch("lineScope", form);
  const action = Form.useWatch("action", form);
  const [busy, setBusy] = useState(false);
  const [formError, setFormError] = useState("");

  const finish = async (v: RuleValues) => {
    const input = toRuleInput(v);
    if (hasNoCondition(input)) {
      setFormError(t("rules.form.needCondition"));
      return;
    }
    setFormError("");
    setBusy(true);
    try {
      await onSubmit(input);
    } catch (e) {
      const name = e instanceof ApiError && e.field ? serverFieldToForm[e.field] : undefined;
      if (e instanceof ApiError && name) form.setFields([{ name, errors: [fieldErrorText(e, t)] }]);
      else if (e instanceof ApiError && e.code === "invalid") setFormError(errorText(e, t));
      else void message.error(errorText(e, t));
    } finally {
      setBusy(false);
    }
  };

  const listArea = (rows = 3) => (
    <Input.TextArea autoSize={{ minRows: rows, maxRows: 10 }} spellCheck={false} style={{ fontFamily: "monospace" }} />
  );

  return (
    <Form<RuleValues> form={form} layout="vertical" initialValues={ruleValues(rule)} onFinish={(v) => void finish(v)} requiredMark={false}>
      <Form.Item name="name" label={t("rules.form.name")} extra={t("rules.form.nameHelp")}>
        <Input maxLength={64} placeholder={t("common.optional")} />
      </Form.Item>

      <Form.Item name="clientScope" label={t("rules.form.visitors")}>
        <Radio.Group>
          <Radio value="all">{t("rules.anyVisitor")}</Radio>
          <Radio value="some">{t("rules.form.chosen")}</Radio>
        </Radio.Group>
      </Form.Item>
      {clientScope === "some" && (
        <Form.Item name="clientIds" rules={rule?.clientIds?.length === 0 ? [] : [{ required: true, type: "array", min: 1, message: t("rules.form.pickVisitor") }]}>
          <Select
            mode="multiple"
            aria-label={t("rules.form.visitors")}
            showSearch={{ optionFilterProp: "label" }}
            options={clients.map((c) => ({ value: c.id, label: c.name }))}
          />
        </Form.Item>
      )}

      <Form.Item name="lineScope" label={t("rules.form.lines")}>
        <Radio.Group>
          <Radio value="all">{t("rules.anyLine")}</Radio>
          <Radio value="some">{t("rules.form.chosen")}</Radio>
        </Radio.Group>
      </Form.Item>
      {lineScope === "some" && (
        <Form.Item name="lineIds" rules={rule?.lineIds?.length === 0 ? [] : [{ required: true, type: "array", min: 1, message: t("rules.form.pickLine") }]}>
          <Select
            mode="multiple"
            aria-label={t("rules.form.lines")}
            showSearch={{ optionFilterProp: "label" }}
            options={lines.map((l) => ({ value: l.id, label: l.name }))}
          />
        </Form.Item>
      )}

      <Form.Item name="domains" label={t("rules.form.domains")} extra={t("rules.form.domainsHelp")}>{listArea()}</Form.Item>
      <Form.Item name="ips" label={t("rules.form.ips")} extra={t("rules.form.ipsHelp")}>{listArea(2)}</Form.Item>
      <Form.Item name="network" label={t("rules.form.network")}>
        <Select
          aria-label={t("rules.form.network")}
          options={[
            { value: "", label: t("rules.form.networkAny") },
            { value: "tcp", label: "TCP" },
            { value: "udp", label: "UDP" },
            { value: "tcp,udp", label: t("rules.form.networkBoth") },
          ]}
        />
      </Form.Item>
      <Form.Item name="protocols" label={t("rules.form.protocols")} extra={t("rules.form.protocolsHelp")}>
        <Checkbox.Group options={ruleProtocols.map((p) => ({ value: p, label: protocolLabels[p] }))} />
      </Form.Item>
      <Form.Item name="sources" label={t("rules.form.sources")} extra={t("rules.form.sourcesHelp")}>{listArea(1)}</Form.Item>

      <Form.Item name="action" label={t("rules.form.action")}>
        <Radio.Group>
          <Radio value="exit">{t("rules.form.actionExit")}</Radio>
          <Radio value="direct">{t("rules.target.direct")}</Radio>
          <Radio value="block">{t("rules.target.block")}</Radio>
        </Radio.Group>
      </Form.Item>
      {action === "exit" && (
        <Form.Item name="exitId" rules={[{ required: true, message: t("rules.form.pickExit") }]} extra={exits.length === 0 ? t("rules.form.noExits") : undefined}>
          <Select
            aria-label={t("rules.form.exit")}
            placeholder={t("rules.form.exit")}
            options={exits.map((e) => ({ value: e.id, label: e.name }))}
          />
        </Form.Item>
      )}
      <Form.Item name="enabled" label={t("rules.form.enabled")} valuePropName="checked">
        <Switch aria-label={t("rules.form.enabled")} />
      </Form.Item>

      {formError && <Alert type="error" showIcon title={formError} style={{ marginBottom: 16 }} />}
      <Flex gap={8} justify="space-between" align="center" wrap>
        <span className="ant-form-item-extra">{t("rules.form.checked")}</span>
        <Flex gap={8}>
          <Button onClick={onCancel}>{t("common.cancel")}</Button>
          <Button type="primary" htmlType="submit" loading={busy}>{rule ? t("common.save") : t("common.create")}</Button>
        </Flex>
      </Flex>
    </Form>
  );
}
