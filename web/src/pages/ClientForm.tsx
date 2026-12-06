import { App, Button, Checkbox, Collapse, DatePicker, Flex, Form, Input, InputNumber, Radio, Select, Space } from "antd";
import dayjs, { type Dayjs } from "dayjs";
import { useState } from "react";
import { ApiError } from "../api/client";
import type { Client, ClientInput, Exit, Line } from "../api/schemas";
import { useI18n } from "../i18n/I18nProvider";
import { errorText, fieldErrorText } from "../lib/errors";
import { MAX_QUOTA_GB, bytesToGb, gbToBytes } from "../lib/format";

interface Values {
  name: string;
  quotaGb: number | null;
  expires: Dayjs | null;
  resetDay: number;
  /** 0: the line's exit decides. */
  exitId?: number;
  /** all: every line, the ones added later too; some: only lineIds. */
  lineScope: "all" | "some";
  lineIds: number[];
  /** Empty: a random one on create, the current one on edit. */
  secret?: string;
  /** Empty: none on create, the current one on edit. */
  hy2Secret?: string;
  /** Edit only: drop the visitor's own Hysteria2 password, so its secret is used again. */
  removeHy2?: boolean;
}

const serverFieldToForm: Record<string, keyof Values> = {
  name: "name", quotaBytes: "quotaGb", expiresAt: "expires", quotaResetDay: "resetDay", exitId: "exitId",
  lineIds: "lineIds", secret: "secret", hy2Secret: "hy2Secret",
};

const uuidPattern = /^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$/;

const resetDays = Array.from({ length: 31 }, (_, i) => i + 1);

/** Expiry is stored as the end of the chosen local day, sent as UTC. */
export function toClientInput(v: Values): ClientInput {
  return {
    name: v.name.trim(),
    quotaBytes: gbToBytes(v.quotaGb),
    expiresAt: v.expires ? v.expires.endOf("day").toISOString() : null,
    quotaResetDay: v.resetDay,
    exitId: v.exitId ? v.exitId : null,
    lineIds: v.lineScope === "all" ? null : v.lineIds,
    // Left out, the server keeps what the visitor has (or makes a secret for a new one).
    ...(v.secret?.trim() ? { secret: v.secret.trim().toLowerCase() } : {}),
    ...(v.removeHy2 ? { hy2Secret: "" } : v.hy2Secret ? { hy2Secret: v.hy2Secret } : {}),
  };
}

export function ClientForm({ client, exits = [], lines = [], onSubmit, onCancel }: {
  client: Client | null;
  /** The exits a visitor can be sent through; the choice is hidden while there are none. */
  exits?: Exit[];
  /** The lines a visitor can be kept to; the choice is hidden while there are none. */
  lines?: Line[];
  onSubmit: (c: ClientInput) => Promise<void>;
  onCancel: () => void;
}) {
  const { t } = useI18n();
  const { message } = App.useApp();
  const [form] = Form.useForm<Values>();
  const [busy, setBusy] = useState(false);

  const initial: Values = {
    name: client?.name ?? "",
    // Rounded for display; finish() sends the original bytes when this is left unchanged.
    quotaGb: client ? bytesToGb(client.quotaBytes) : 0,
    expires: client?.expiresAt ? dayjs(client.expiresAt) : null,
    resetDay: client?.quotaResetDay ?? 0,
    exitId: client?.exitId ?? 0,
    // A visitor whose lines were all deleted shows as kept to none, so saving cannot widen it.
    lineScope: client?.lineIds == null ? "all" : "some",
    lineIds: client?.lineIds ?? [],
    secret: "",
    hy2Secret: "",
    removeHy2: false,
  };
  const hasHy2 = client?.hasHy2Secret === true;
  const removeHy2 = Form.useWatch("removeHy2", form) === true;
  const lineScope = Form.useWatch("lineScope", form);
  const linesGone = client?.lineIds?.length === 0;

  const finish = async (v: Values) => {
    setBusy(true);
    try {
      const input = toClientInput(v);
      if (client) {
        if (v.quotaGb === initial.quotaGb) input.quotaBytes = client.quotaBytes;
        if (v.expires?.valueOf() === initial.expires?.valueOf()) input.expiresAt = client.expiresAt;
      }
      await onSubmit(input);
    } catch (e) {
      const name = e instanceof ApiError && e.field ? serverFieldToForm[e.field] : undefined;
      if (e instanceof ApiError && name) form.setFields([{ name, errors: [fieldErrorText(e, t)] }]);
      else void message.error(errorText(e, t));
    } finally {
      setBusy(false);
    }
  };

  const setExpiry = (d: Dayjs | null) => form.setFieldValue("expires", d);

  return (
    <Form<Values> form={form} layout="vertical" initialValues={initial} onFinish={(v) => void finish(v)} requiredMark={false}>
      <Form.Item name="name" label={t("clientForm.name")} extra={t("clientForm.nameHelp")} rules={[{ required: true, whitespace: true, message: t("auth.required") }]}>
        <Input maxLength={64} autoFocus />
      </Form.Item>
      <Form.Item name="quotaGb" label={t("clientForm.quota")} extra={t("clientForm.quotaHelp")}>
        <InputNumber min={0} max={MAX_QUOTA_GB} step={10} style={{ width: "100%" }} suffix="GB" />
      </Form.Item>
      <Form.Item name="resetDay" label={t("clientForm.resetDay")} extra={t("clientForm.resetDayHelp")}>
        <Select
          aria-label={t("clientForm.resetDay")}
          options={[
            { value: 0, label: t("clientForm.resetDayNever") },
            ...resetDays.map((d) => ({ value: d, label: t("clientForm.resetDayOption", { day: d }) })),
          ]}
        />
      </Form.Item>
      {/* Kept in the form while hidden, so a save never drops an exit set earlier. */}
      <Form.Item name="exitId" label={t("clientForm.exit")} extra={t("clientForm.exitHelp")} hidden={exits.length === 0 && !initial.exitId}>
        <Select
          aria-label={t("clientForm.exit")}
          options={[
            { value: 0, label: t("clientForm.exitLine") },
            ...exits.map((e) => ({ value: e.id, label: e.name })),
          ]}
        />
      </Form.Item>
      {/* Kept in the form while hidden too, so a save never widens a visitor kept to some lines. */}
      <Form.Item
        name="lineScope"
        label={t("clientForm.lines")}
        extra={linesGone ? t("clientForm.linesGone") : t("clientForm.linesHelp")}
        hidden={lines.length === 0 && initial.lineScope === "all"}
      >
        <Radio.Group>
          <Radio value="all">{t("clientForm.linesAll")}</Radio>
          <Radio value="some">{t("clientForm.linesSome")}</Radio>
        </Radio.Group>
      </Form.Item>
      {lineScope === "some" && (
        <Form.Item name="lineIds" rules={linesGone ? [] : [{ required: true, type: "array", min: 1, message: t("rules.form.pickLine") }]}>
          <Select
            mode="multiple"
            aria-label={t("clientForm.lines")}
            showSearch={{ optionFilterProp: "label" }}
            options={lines.map((l) => ({ value: l.id, label: l.name }))}
          />
        </Form.Item>
      )}
      <Form.Item label={t("clientForm.expiry")} extra={t("clientForm.expiryHelp")}>
        <Space wrap style={{ marginBottom: 8 }}>
          <Button size="small" onClick={() => setExpiry(dayjs().add(30, "day"))}>{t("clientForm.in30Days")}</Button>
          <Button size="small" onClick={() => setExpiry(dayjs().add(1, "year"))}>{t("clientForm.in1Year")}</Button>
          <Button size="small" onClick={() => setExpiry(null)}>{t("common.never")}</Button>
        </Space>
        <Form.Item name="expires" noStyle>
          <DatePicker
            style={{ width: "100%" }}
            placeholder={t("common.never")}
            aria-label={t("clientForm.expiry")}
            disabledDate={(d) => d.isBefore(dayjs(), "day")}
            inputReadOnly
          />
        </Form.Item>
      </Form.Item>
      {/* Rendered while folded, so its empty fields still reach finish(). */}
      <Collapse
        ghost
        size="small"
        style={{ marginBottom: 16 }}
        defaultActiveKey={hasHy2 ? ["credentials"] : []}
        items={[{
          key: "credentials",
          forceRender: true,
          label: t("clientForm.credentials"),
          children: (
            <>
              <Form.Item
                name="secret"
                label={t("clientForm.secret")}
                extra={t(client ? "clientForm.secretHelpEdit" : "clientForm.secretHelpNew")}
                rules={[{ pattern: uuidPattern, message: t("clientForm.secretInvalid") }]}
              >
                <Input placeholder={client ? t("clientForm.keepCurrent") : t("clientForm.random")} autoComplete="off" spellCheck={false} />
              </Form.Item>
              <Form.Item
                name="hy2Secret"
                label={t("clientForm.hy2Secret")}
                extra={t(hasHy2 ? "clientForm.hy2SecretHelpSet" : "clientForm.hy2SecretHelp")}
                rules={[{ pattern: /^\S{0,128}$/, message: t("clientForm.hy2SecretInvalid") }]}
              >
                <Input.Password autoComplete="new-password" disabled={removeHy2} placeholder={hasHy2 ? t("clientForm.keepCurrent") : undefined} />
              </Form.Item>
              {hasHy2 && (
                <Form.Item name="removeHy2" valuePropName="checked" style={{ marginTop: -8 }}>
                  <Checkbox>{t("clientForm.hy2SecretRemove")}</Checkbox>
                </Form.Item>
              )}
            </>
          ),
        }]}
      />
      <Flex gap={8} justify="flex-end">
        <Button onClick={onCancel}>{t("common.cancel")}</Button>
        <Button type="primary" htmlType="submit" loading={busy}>{client ? t("common.save") : t("common.create")}</Button>
      </Flex>
    </Form>
  );
}
