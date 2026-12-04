import { useQueryClient } from "@tanstack/react-query";
import { App, Button, Card, Flex, Form, InputNumber, Typography } from "antd";
import { useState } from "react";
import { ApiError, api } from "../api/client";
import { keys, useConnection } from "../api/queries";
import type { Connection } from "../api/schemas";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import { errorText, fieldErrorText } from "../lib/errors";

interface ConnectionValues {
  /** Seconds; null for the default. */
  connIdle: number | null;
  handshake: number | null;
}

const toValues = (c: Connection): ConnectionValues => ({ connIdle: c.connIdle || null, handshake: c.handshake || null });

/** How long Xray keeps idle connections and waits for handshakes, on every line. */
export function ConnectionSettingsCard() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const q = useConnection();
  const [form] = Form.useForm<ConnectionValues>();
  const [busy, setBusy] = useState(false);

  const save = async (v: ConnectionValues) => {
    setBusy(true);
    try {
      const saved = await api.saveConnection({ connIdle: v.connIdle ?? 0, handshake: v.handshake ?? 0 });
      qc.setQueryData(keys.connection, saved);
      form.setFieldsValue(toValues(saved));
      void message.success(t("common.saved"));
    } catch (e) {
      if (e instanceof ApiError && e.code === "invalid" && (e.field === "connIdle" || e.field === "handshake")) {
        form.setFields([{ name: e.field, errors: [fieldErrorText(e, t)] }]);
      } else {
        void message.error(errorText(e, t));
      }
    } finally {
      setBusy(false);
    }
  };

  return (
    <Card title={t("settings.connection.title")}>
      <QueryState isPending={q.isPending} error={q.error} refetch={q.refetch} />
      {q.data && (
        <Form<ConnectionValues> form={form} layout="vertical" initialValues={toValues(q.data)} onFinish={(v) => void save(v)}>
          <Typography.Paragraph type="secondary">{t("settings.connection.intro")}</Typography.Paragraph>
          <Flex gap={16} wrap>
            <Form.Item
              name="connIdle"
              label={t("settings.connection.connIdle")}
              extra={t("settings.connection.connIdleHelp", { n: q.data.defaultConnIdle })}
              style={{ flex: "1 1 240px", maxWidth: 360 }}
            >
              <InputNumber aria-label={t("settings.connection.connIdle")} min={10} max={86400} precision={0} placeholder={String(q.data.defaultConnIdle)} style={{ width: "100%" }} />
            </Form.Item>
            <Form.Item
              name="handshake"
              label={t("settings.connection.handshake")}
              extra={t("settings.connection.handshakeHelp", { n: q.data.defaultHandshake })}
              style={{ flex: "1 1 240px", maxWidth: 360 }}
            >
              <InputNumber aria-label={t("settings.connection.handshake")} min={1} max={60} precision={0} placeholder={String(q.data.defaultHandshake)} style={{ width: "100%" }} />
            </Form.Item>
          </Flex>
          <Button type="primary" htmlType="submit" loading={busy}>{t("common.save")}</Button>
        </Form>
      )}
    </Card>
  );
}
