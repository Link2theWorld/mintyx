import { useQueryClient } from "@tanstack/react-query";
import { App, Button, Card, Flex, Form, Input, QRCode, Space, Tag, Typography } from "antd";
import { useState } from "react";
import { ApiError, api } from "../api/client";
import { keys, useTotp } from "../api/queries";
import type { TotpSetup } from "../api/schemas";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import { errorText } from "../lib/errors";

const sixDigits = /^\s*(\d\s*){6}$/;
const digitsOnly = (v: string) => v.replace(/\s/g, "");

/** Two-step sign-in: a key shown as a QR code, confirmed with one code before it is in force. */
export function TwoStepCard() {
  const { t } = useI18n();
  const totp = useTotp();
  return (
    <Card
      title={
        <Flex align="center" gap={8}>
          {t("totp.title")}
          {totp.data && (totp.data.enabled ? <Tag color="success">{t("totp.on")}</Tag> : <Tag>{t("totp.off")}</Tag>)}
        </Flex>
      }
    >
      <QueryState isPending={totp.isPending} error={totp.error} refetch={totp.refetch} />
      {totp.data && (totp.data.enabled ? <TurnOff /> : <TurnOn />)}
    </Card>
  );
}

function TurnOn() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const [form] = Form.useForm<{ password: string; code: string }>();
  const [setup, setSetup] = useState<TotpSetup | null>(null);
  const [busy, setBusy] = useState(false);

  // The form outlives the setup it was filled in for: drop the password with the setup, or the
  // next person at this browser could show it again.
  const close = () => {
    form.resetFields();
    setSetup(null);
  };

  const start = async () => {
    setBusy(true);
    try {
      setSetup(await api.totpSetup());
    } catch (e) {
      void message.error(errorText(e, t));
      if (e instanceof ApiError && e.code === "conflict") await qc.invalidateQueries({ queryKey: keys.totp });
    } finally {
      setBusy(false);
    }
  };

  const confirm = async (v: { password: string; code: string }) => {
    setBusy(true);
    try {
      await api.totpEnable(v.password, digitsOnly(v.code));
      void message.success(t("totp.enabled"));
      close();
      await qc.invalidateQueries({ queryKey: keys.totp });
    } catch (e) {
      if (e instanceof ApiError && e.code === "invalid" && e.field === "password") {
        form.setFields([{ name: "password", errors: [t("settings.wrongPassword")] }]);
      } else if (e instanceof ApiError && e.code === "invalid" && e.field === "code") {
        form.setFields([{ name: "code", errors: [t("totp.wrongCode")] }]);
      } else if (e instanceof ApiError && e.code === "conflict") {
        // The key expired before it was confirmed, or another tab turned it on.
        void message.error(t("totp.setupExpired"));
        close();
        await qc.invalidateQueries({ queryKey: keys.totp });
      } else {
        void message.error(errorText(e, t));
      }
    } finally {
      setBusy(false);
    }
  };

  if (!setup) {
    return (
      <>
        <Typography.Paragraph type="secondary">{t("totp.offHint")}</Typography.Paragraph>
        <Button type="primary" onClick={() => void start()} loading={busy}>{t("totp.start")}</Button>
      </>
    );
  }
  return (
    <Flex vertical gap={12} style={{ maxWidth: 420 }}>
      <Typography.Paragraph style={{ margin: 0 }}>{t("totp.scan")}</Typography.Paragraph>
      <Flex justify="center">
        <QRCode value={setup.uri} size={200} color="#000000" bgColor="#ffffff" errorLevel="M" type="svg" role="img" aria-label={t("totp.qr")} />
      </Flex>
      <div>
        <Typography.Text type="secondary">{t("totp.manual")}</Typography.Text>
        <div>
          <Typography.Text code copyable={{ text: setup.secret }} style={{ wordBreak: "break-all" }}>{setup.secret}</Typography.Text>
        </div>
      </div>
      <Form<{ password: string; code: string }> form={form} layout="vertical" onFinish={(v) => void confirm(v)} requiredMark={false}>
        <Form.Item name="password" label={t("settings.currentPassword")} rules={[{ required: true, message: t("auth.required") }]}>
          <Input.Password autoComplete="current-password" />
        </Form.Item>
        <Form.Item
          name="code"
          label={t("totp.code")}
          extra={t("totp.codeHelp")}
          rules={[{ required: true, message: t("auth.required") }, { pattern: sixDigits, message: t("auth.totpSixDigits") }]}
        >
          <Input autoComplete="one-time-code" inputMode="numeric" maxLength={7} style={{ maxWidth: 200 }} />
        </Form.Item>
        <Space>
          <Button type="primary" htmlType="submit" loading={busy}>{t("totp.confirm")}</Button>
          <Button onClick={close}>{t("common.cancel")}</Button>
        </Space>
      </Form>
    </Flex>
  );
}

function TurnOff() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const [form] = Form.useForm<{ password: string; code: string }>();
  const [busy, setBusy] = useState(false);

  const turnOff = async (v: { password: string; code: string }) => {
    setBusy(true);
    try {
      await api.totpDisable(v.password, digitsOnly(v.code));
      void message.success(t("totp.disabled"));
      form.resetFields();
      await qc.invalidateQueries({ queryKey: keys.totp });
    } catch (e) {
      if (e instanceof ApiError && e.code === "invalid" && e.field === "password") {
        form.setFields([{ name: "password", errors: [t("settings.wrongPassword")] }]);
      } else if (e instanceof ApiError && e.code === "invalid" && e.field === "code") {
        form.setFields([{ name: "code", errors: [t("totp.wrongCode")] }]);
      } else {
        void message.error(errorText(e, t));
        if (e instanceof ApiError && e.code === "conflict") await qc.invalidateQueries({ queryKey: keys.totp });
      }
    } finally {
      setBusy(false);
    }
  };

  const required = { required: true, message: t("auth.required") };
  return (
    <>
      <Typography.Paragraph type="secondary">{t("totp.onHint")}</Typography.Paragraph>
      <Form<{ password: string; code: string }> form={form} layout="vertical" onFinish={(v) => void turnOff(v)} requiredMark={false} style={{ maxWidth: 420 }}>
        <input type="text" name="username" autoComplete="username" hidden readOnly />
        <Form.Item name="password" label={t("settings.currentPassword")} rules={[required]}>
          <Input.Password autoComplete="current-password" />
        </Form.Item>
        <Form.Item name="code" label={t("totp.code")} rules={[required, { pattern: sixDigits, message: t("auth.totpSixDigits") }]}>
          <Input autoComplete="one-time-code" inputMode="numeric" maxLength={7} style={{ maxWidth: 200 }} />
        </Form.Item>
        <Button danger htmlType="submit" loading={busy}>{t("totp.turnOff")}</Button>
      </Form>
    </>
  );
}
