import { useQueryClient } from "@tanstack/react-query";
import { Alert, App, Button, Card, Empty, Flex, Form, Input, Popconfirm, Radio, Tag, Typography } from "antd";
import { useState } from "react";
import { ApiError, api } from "../api/client";
import { keys, useTokens } from "../api/queries";
import type { ApiToken, CreatedToken, TokenScope } from "../api/schemas";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import { errorText } from "../lib/errors";
import { formatDateTime } from "../lib/format";

interface TokenValues { name: string; scope: TokenScope; password: string }

/** API tokens for scripts: made and revoked here, each shown once when it is made. */
export function ApiTokensCard() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const tokens = useTokens();
  const [form] = Form.useForm<TokenValues>();
  const [busy, setBusy] = useState(false);
  const [created, setCreated] = useState<CreatedToken | null>(null);

  const create = async (v: TokenValues) => {
    setBusy(true);
    try {
      setCreated(await api.createToken(v.name.trim(), v.scope, v.password));
      form.resetFields();
      await qc.invalidateQueries({ queryKey: keys.tokens });
    } catch (e) {
      if (e instanceof ApiError && e.code === "invalid" && e.field === "password") {
        form.setFields([{ name: "password", errors: [t("settings.wrongPassword")] }]);
      } else if (e instanceof ApiError && (e.code === "conflict" || e.code === "invalid") && e.field === "name") {
        form.setFields([{ name: "name", errors: [e.code === "conflict" ? t("tokens.nameTaken") : e.message || t("err.invalid")] }]);
      } else {
        void message.error(errorText(e, t));
      }
    } finally {
      setBusy(false);
    }
  };

  const revoke = async (tok: ApiToken) => {
    try {
      await api.deleteToken(tok.id);
      void message.success(t("tokens.revoked", { name: tok.name }));
      if (created?.id === tok.id) setCreated(null);
    } catch (e) {
      void message.error(errorText(e, t));
    } finally {
      await qc.invalidateQueries({ queryKey: keys.tokens });
    }
  };

  return (
    <Card title={t("tokens.title")}>
      <Typography.Paragraph type="secondary">{t("tokens.hint")}</Typography.Paragraph>
      {created && (
        <Alert
          type="success"
          showIcon
          closable={{ onClose: () => setCreated(null), "aria-label": t("common.close") }}
          style={{ marginBottom: 16 }}
          title={t("tokens.createdTitle", { name: created.name })}
          description={
            <Flex vertical gap={4}>
              <Typography.Text>{t("tokens.createdOnce")}</Typography.Text>
              <Typography.Text code copyable={{ text: created.token }} style={{ wordBreak: "break-all" }} aria-label={t("tokens.token")}>
                {created.token}
              </Typography.Text>
            </Flex>
          }
        />
      )}
      <QueryState isPending={tokens.isPending} error={tokens.error} refetch={tokens.refetch} />
      {tokens.data && tokens.data.length === 0 && <Empty image={Empty.PRESENTED_IMAGE_SIMPLE} description={t("tokens.empty")} />}
      {tokens.data && tokens.data.length > 0 && (
        <ul className="token-list" style={{ listStyle: "none", padding: 0, margin: "0 0 16px" }}>
          {tokens.data.map((tok) => (
            <li key={tok.id} style={{ padding: "8px 0" }}>
              <Flex justify="space-between" align="center" gap={8} wrap>
                <div>
                  <Flex align="center" gap={8}>
                    <Typography.Text strong>{tok.name}</Typography.Text>
                    <Tag color={tok.scope === "write" ? "orange" : "blue"}>{t(`tokens.scope.${tok.scope}`)}</Tag>
                  </Flex>
                  <Typography.Text type="secondary" style={{ fontSize: 12 }}>
                    {t("tokens.meta", {
                      created: formatDateTime(tok.createdAt),
                      used: tok.lastUsedAt ? formatDateTime(tok.lastUsedAt) : t("tokens.neverUsed"),
                    })}
                  </Typography.Text>
                </div>
                <Popconfirm
                  title={t("tokens.revokeConfirm", { name: tok.name })}
                  okText={t("tokens.revoke")}
                  okButtonProps={{ danger: true }}
                  cancelText={t("common.cancel")}
                  onConfirm={() => revoke(tok)}
                >
                  <Button danger type="text" aria-label={`${t("tokens.revoke")} ${tok.name}`}>{t("tokens.revoke")}</Button>
                </Popconfirm>
              </Flex>
            </li>
          ))}
        </ul>
      )}
      <Form<TokenValues> form={form} name="api-token" layout="vertical" initialValues={{ name: "", scope: "read", password: "" }} onFinish={(v) => void create(v)} requiredMark={false} style={{ maxWidth: 420 }}>
        <Form.Item name="name" label={t("tokens.name")} extra={t("tokens.nameHelp")} rules={[{ required: true, whitespace: true, message: t("auth.required") }]}>
          <Input maxLength={64} />
        </Form.Item>
        <Form.Item name="scope" label={t("tokens.scope")}>
          <Radio.Group
            options={[
              { value: "read", label: t("tokens.scope.read") },
              { value: "write", label: t("tokens.scope.write") },
            ]}
          />
        </Form.Item>
        <Form.Item name="password" label={t("settings.currentPassword")} extra={t("tokens.passwordHelp")} rules={[{ required: true, message: t("auth.required") }]}>
          <Input.Password autoComplete="current-password" />
        </Form.Item>
        <Button type="primary" htmlType="submit" loading={busy}>{t("tokens.create")}</Button>
      </Form>
    </Card>
  );
}
