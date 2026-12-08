import { useQueryClient } from "@tanstack/react-query";
import { Alert, App, Button, Card, Flex, Typography } from "antd";
import { useState } from "react";
import { ApiError, api } from "../api/client";
import { keys, useTokens } from "../api/queries";
import type { ApiToken, CreatedToken } from "../api/schemas";
import { CopyLine } from "../components/CopyLine";
import { useI18n } from "../i18n/I18nProvider";
import { errorText } from "../lib/errors";
import { MYNTRA_TOKEN_NAME, connectionCode, isLoopbackHost, panelUrl, serverName, uniqueTokenName } from "../lib/myntra";

/**
 * A read-write pairing token under the first free Myntra name, so the device can trade it for
 * login keys; another tab taking the name in between is retried.
 */
async function makeToken(): Promise<CreatedToken> {
  for (let attempt = 1; ; attempt++) {
    const taken = (await api.tokens()).map((tok) => tok.name);
    try {
      return await api.createToken(uniqueTokenName(MYNTRA_TOKEN_NAME, taken), "write", true);
    } catch (e) {
      if (attempt >= 3 || !(e instanceof ApiError && e.code === "conflict" && e.field === "name")) throw e;
    }
  }
}

interface Made { tokenId: number; tokenName: string; code: string; pinned: boolean }

/** Connects the Myntra client: one click makes a token and shows the code carrying it, once. */
export function MyntraClientCard() {
  const { t } = useI18n();
  const { message } = App.useApp();
  const qc = useQueryClient();
  const tokens = useTokens();
  const [busy, setBusy] = useState(false);
  const [made, setMade] = useState<Made | null>(null);
  const { origin, hostname } = window.location;
  const loopback = isLoopbackHost(hostname);

  const create = async () => {
    setBusy(true);
    try {
      // Everything else first, so a failure leaves no token behind.
      const [settings, fingerprint] = await Promise.all([api.settings(), api.panelTls()]);
      const { token, ...tok } = await makeToken();
      await qc.cancelQueries({ queryKey: keys.tokens });
      // Only onto a list that loaded: a list that never did already shows the code, and must not
      // read as just this token on the API tokens card.
      qc.setQueryData<ApiToken[]>(keys.tokens, (current) =>
        current && !current.some((item) => item.id === tok.id) ? [...current, tok] : current,
      );
      const url = panelUrl(origin, import.meta.env.BASE_URL);
      setMade({
        tokenId: tok.id,
        tokenName: tok.name,
        code: connectionCode({ url, token, name: serverName(settings.publicHost, hostname), fingerprint }),
        pinned: Boolean(fingerprint),
      });
    } catch (e) {
      void message.error(errorText(e, t));
    } finally {
      setBusy(false);
      await qc.invalidateQueries({ queryKey: keys.tokens });
    }
  };

  // Revoked under API tokens: the code no longer works, so it goes too.
  const shown = made && (!tokens.data || tokens.data.some((tok) => tok.id === made.tokenId)) ? made : null;

  return (
    <Card title={t("myntra.title")}>
      <Typography.Paragraph type="secondary">{t("myntra.hint")}</Typography.Paragraph>
      {shown && (
        <Alert
          type="success"
          showIcon
          closable={{ onClose: () => setMade(null), "aria-label": t("common.close") }}
          style={{ marginBottom: 16 }}
          title={t("myntra.createdTitle", { name: shown.tokenName })}
          description={
            <Flex vertical gap={12}>
              <Typography.Text>{t("myntra.createdOnce")}</Typography.Text>
              {shown.pinned && <Typography.Text type="secondary">{t("myntra.pinned")}</Typography.Text>}
              <CopyLine label={t("myntra.code")} value={shown.code} />
            </Flex>
          }
        />
      )}
      {loopback && <Alert type="warning" showIcon style={{ marginBottom: 16 }} title={t("myntra.loopback", { host: hostname })} />}
      <Button type="primary" loading={busy} onClick={() => void create()}>{t("myntra.create")}</Button>
    </Card>
  );
}
