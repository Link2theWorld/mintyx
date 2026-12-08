import { useQueryClient } from "@tanstack/react-query";
import { App, Button, Card, Form, Input, Switch, Typography } from "antd";
import { useState } from "react";
import { ApiError, api } from "../api/client";
import { keys, useTrafficPolicy } from "../api/queries";
import type { TrafficPolicy } from "../api/schemas";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import { errorText, fieldErrorText } from "../lib/errors";

interface TrafficValues {
  blockChina: boolean;
  blockBitTorrent: boolean;
  blockIPv6: boolean;
  ipv4Only: boolean;
  /** One DNS server per line. */
  dnsServers: string;
}

const switches = ["blockChina", "blockBitTorrent", "blockIPv6", "ipv4Only"] as const;

const toValues = (p: TrafficPolicy): TrafficValues => ({ ...p, dnsServers: p.dnsServers.join("\n") });

/** The DNS servers a textarea holds, one per line, blanks dropped. */
export function dnsLines(text: string): string[] {
  return text.split("\n").map((s) => s.trim()).filter((s) => s !== "");
}

/** What every line blocks, and whether the server reaches out over IPv4 only. */
export function TrafficSettingsCard() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const q = useTrafficPolicy();
  const [form] = Form.useForm<TrafficValues>();
  const ipv4Only = Form.useWatch("ipv4Only", form);
  const [busy, setBusy] = useState(false);
  const [dnsRejected, setDnsRejected] = useState(false);
  const showDNS = ipv4Only || dnsRejected;

  const save = async (v: TrafficValues) => {
    setBusy(true);
    try {
      const saved = await api.saveTrafficPolicy({
        blockChina: v.blockChina, blockBitTorrent: v.blockBitTorrent, blockIPv6: v.blockIPv6,
        ipv4Only: v.ipv4Only, dnsServers: dnsLines(v.dnsServers),
      });
      qc.setQueryData(keys.trafficPolicy, saved);
      form.setFieldsValue(toValues(saved));
      setDnsRejected(false);
      void message.success(t("common.saved"));
    } catch (e) {
      if (e instanceof ApiError && e.code === "invalid" && e.field === "dnsServers") {
        setDnsRejected(true);
        form.setFields([{ name: "dnsServers", errors: [fieldErrorText(e, t)] }]);
      } else {
        void message.error(errorText(e, t));
      }
    } finally {
      setBusy(false);
    }
  };

  return (
    <Card title={t("settings.traffic.title")}>
      <QueryState isPending={q.isPending} error={q.error} refetch={q.refetch} />
      {q.data && (
        <Form<TrafficValues> form={form} layout="vertical" initialValues={toValues(q.data)} onFinish={(v) => void save(v)}>
          <Typography.Paragraph type="secondary">{t("settings.traffic.intro")}</Typography.Paragraph>
          {switches.map((name) => (
            <Form.Item key={name} name={name} label={t(`settings.traffic.${name}`)} extra={t(`settings.traffic.${name}Help`)} valuePropName="checked">
              <Switch aria-label={t(`settings.traffic.${name}`)} />
            </Form.Item>
          ))}
          <Form.Item
            name="dnsServers"
            label={t("settings.traffic.dnsServers")}
            extra={t("settings.traffic.dnsServersHelp")}
            hidden={!showDNS}
          >
            <Input.TextArea autoSize={{ minRows: 2, maxRows: 8 }} spellCheck={false} style={{ maxWidth: 520, fontFamily: "monospace" }} />
          </Form.Item>
          {showDNS && (
            <Form.Item>
              <Button onClick={() => form.setFieldsValue({ dnsServers: q.data.defaultDnsServers.join("\n") })}>
                {t("settings.traffic.dnsDefault")}
              </Button>
            </Form.Item>
          )}
          <Button type="primary" htmlType="submit" loading={busy}>{t("common.save")}</Button>
        </Form>
      )}
    </Card>
  );
}
