import { useQueryClient } from "@tanstack/react-query";
import { Alert, Button, Card, Flex, Form, Input, Typography } from "antd";
import { useState } from "react";
import { useNavigate } from "react-router";
import { ApiError, api } from "../api/client";
import { keys } from "../api/queries";
import { useI18n } from "../i18n/I18nProvider";
import { Logo } from "../layout/Logo";
import { LangPicker, ThemePicker } from "../layout/Preferences";
import { errorText } from "../lib/errors";

export const MIN_PASSWORD = 10;

interface Credentials {
  username: string;
  password: string;
  confirm?: string;
}

interface SetupForm extends Credentials {
  setupKey: string;
}

function AuthCard({ title, hint, children }: { title: string; hint?: string; children: React.ReactNode }) {
  const { t } = useI18n();
  return (
    <div className="auth-wrap">
      <Card className="tilt-3" style={{ width: "100%", maxWidth: 400 }} styles={{ body: { padding: 28 } }}>
        <span className="tape" aria-hidden="true" />
        <Flex vertical gap={20}>
          <Flex align="center" gap={10}>
            <Logo size={32} />
            <span className="mobile-brand">{t("app.name")}</span>
          </Flex>
          <div>
            <h1 className="hand" style={{ fontSize: 34, lineHeight: "36px", margin: 0 }}>{title}</h1>
            {hint && <Typography.Paragraph type="secondary" style={{ margin: "6px 0 0" }}>{hint}</Typography.Paragraph>}
          </div>
          {children}
          <Flex justify="space-between" align="center" gap={8} wrap>
            <ThemePicker />
            <LangPicker />
          </Flex>
        </Flex>
      </Card>
    </div>
  );
}

export function LoginPage() {
  const { t } = useI18n();
  const qc = useQueryClient();
  const navigate = useNavigate();
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  // Set once the password was right and the two-step code is still due.
  const [challenge, setChallenge] = useState<string | null>(null);

  const signedIn = async () => {
    await qc.invalidateQueries({ queryKey: keys.session });
    void navigate("/", { replace: true });
  };

  const submit = async (v: Credentials) => {
    setBusy(true);
    setError(null);
    try {
      const res = await api.login(v.username, v.password);
      if (res) setChallenge(res.challenge);
      else await signedIn();
    } catch (e) {
      setError(e instanceof ApiError && e.code === "unauthorized" ? t("auth.loginFailed") : errorText(e, t));
    } finally {
      setBusy(false);
    }
  };

  const submitCode = async (v: { code: string }) => {
    if (!challenge) return;
    setBusy(true);
    setError(null);
    try {
      await api.loginTotp(challenge, v.code.replace(/\s/g, ""));
      await signedIn();
    } catch (e) {
      if (e instanceof ApiError && e.code === "unauthorized" && e.field === "challenge") {
        // Too many wrong codes, or too slow: the password has to be entered again.
        setChallenge(null);
        setError(t("auth.totpExpired"));
      } else {
        setError(e instanceof ApiError && e.code === "unauthorized" ? t("auth.totpWrong") : errorText(e, t));
      }
    } finally {
      setBusy(false);
    }
  };

  if (challenge) {
    return (
      <AuthCard title={t("auth.totpTitle")} hint={t("auth.totpHint")}>
        <Form<{ code: string }> layout="vertical" onFinish={(v) => void submitCode(v)} requiredMark={false}>
          <Form.Item
            name="code"
            label={t("auth.totpCode")}
            rules={[{ required: true, message: t("auth.required") }, { pattern: /^\s*(\d\s*){6}$/, message: t("auth.totpSixDigits") }]}
          >
            <Input autoComplete="one-time-code" inputMode="numeric" autoFocus size="large" maxLength={7} />
          </Form.Item>
          {error && <Alert type="error" showIcon title={error} style={{ marginBottom: 16 }} role="alert" />}
          <Flex vertical gap={8}>
            <Button type="primary" htmlType="submit" block size="large" loading={busy}>{t("auth.login")}</Button>
            <Button type="link" onClick={() => { setChallenge(null); setError(null); }}>{t("auth.totpBack")}</Button>
          </Flex>
        </Form>
      </AuthCard>
    );
  }

  return (
    <AuthCard title={t("auth.loginTitle")}>
      <Form<Credentials> layout="vertical" onFinish={(v) => void submit(v)} requiredMark={false}>
        <Form.Item name="username" label={t("auth.username")} rules={[{ required: true, message: t("auth.required") }]}>
          <Input autoComplete="username" autoFocus size="large" />
        </Form.Item>
        <Form.Item name="password" label={t("auth.password")} rules={[{ required: true, message: t("auth.required") }]}>
          <Input.Password autoComplete="current-password" size="large" />
        </Form.Item>
        {error && <Alert type="error" showIcon title={error} style={{ marginBottom: 16 }} role="alert" />}
        <Button type="primary" htmlType="submit" block size="large" loading={busy}>{t("auth.login")}</Button>
      </Form>
    </AuthCard>
  );
}

export function SetupPage() {
  const { t } = useI18n();
  const qc = useQueryClient();
  const navigate = useNavigate();
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const submit = async (v: SetupForm) => {
    setBusy(true);
    setError(null);
    try {
      // Copied from a terminal, the key may come with spaces or a line break around or inside it.
      await api.setup(v.username, v.password, v.setupKey.replace(/\s/g, ""));
      await qc.invalidateQueries({ queryKey: keys.session });
      void navigate("/", { replace: true });
    } catch (e) {
      if (e instanceof ApiError && e.code === "conflict") {
        await qc.invalidateQueries({ queryKey: keys.session });
        setError(t("auth.setupTaken"));
      } else if (e instanceof ApiError && e.code === "invalid" && e.field === "setupKey") {
        setError(t("auth.setupKeyWrong"));
      } else {
        setError(errorText(e, t));
      }
    } finally {
      setBusy(false);
    }
  };

  return (
    <AuthCard title={t("auth.setupTitle")} hint={t("auth.setupHint")}>
      <Form<SetupForm> layout="vertical" onFinish={(v) => void submit(v)} requiredMark={false}>
        <Form.Item
          name="setupKey"
          label={t("auth.setupKey")}
          extra={t("auth.setupKeyHint")}
          rules={[{ required: true, whitespace: true, message: t("auth.required") }]}
        >
          <Input autoComplete="off" spellCheck={false} autoFocus size="large" />
        </Form.Item>
        <Form.Item name="username" label={t("auth.username")} rules={[{ required: true, whitespace: true, message: t("auth.required") }]}>
          <Input autoComplete="username" size="large" />
        </Form.Item>
        <Form.Item
          name="password"
          label={t("auth.password")}
          extra={t("auth.passwordTooShort")}
          rules={[{ required: true, message: t("auth.required") }, { min: MIN_PASSWORD, message: t("auth.passwordTooShort") }]}
        >
          <Input.Password autoComplete="new-password" size="large" />
        </Form.Item>
        <Form.Item
          name="confirm"
          label={t("auth.passwordConfirm")}
          dependencies={["password"]}
          rules={[
            { required: true, message: t("auth.required") },
            ({ getFieldValue }) => ({
              validator: (_, value: unknown) =>
                value === getFieldValue("password") ? Promise.resolve() : Promise.reject(new Error(t("auth.passwordMismatch"))),
            }),
          ]}
        >
          <Input.Password autoComplete="new-password" size="large" />
        </Form.Item>
        {error && <Alert type="error" showIcon title={error} style={{ marginBottom: 16 }} role="alert" />}
        <Button type="primary" htmlType="submit" block size="large" loading={busy}>{t("auth.setupSubmit")}</Button>
      </Form>
    </AuthCard>
  );
}
