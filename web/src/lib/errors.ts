import { ApiError } from "../api/client";
import type { Translate } from "../i18n/translate";
import type { MessageKey } from "../i18n/zh";

const conflictKeys: Record<string, MessageKey> = {
  port: "err.portTaken",
  name: "err.nameTaken",
  secret: "err.secretTaken",
  hy2Secret: "err.hy2SecretTaken",
  subToken: "err.subTokenTaken",
  // The only conflict on a line's protocol: a Naive line on a server without Caddy.
  protocol: "err.noCaddy",
};

/** Why the panel could not get a certificate, by the field of a "certificate" error. */
const certificateKeys: Record<string, MessageKey> = {
  no_address: "err.cert.noAddress",
  elsewhere: "err.cert.elsewhere",
  port80_busy: "err.cert.port80Busy",
  unreachable: "err.cert.unreachable",
  wrong_answer: "err.cert.wrongAnswer",
  rate_limited: "err.cert.rateLimited",
  ca_unreachable: "err.cert.caUnreachable",
  ca_refused: "err.cert.caRefused",
};

/** A localized sentence for any thrown value. */
export function errorText(err: unknown, t: Translate): string {
  if (!(err instanceof ApiError)) return err instanceof Error ? err.message : String(err);
  switch (err.code) {
    case "network": return t("err.network");
    case "unauthorized": return t("err.unauthorized");
    // A browser that reached the panel under a name it does not answer to.
    case "forbidden": return err.field === "host" ? t("err.forbiddenHost") : t("err.forbidden");
    case "not_found": return t("err.notFound");
    case "conflict": {
      const key = err.field === undefined ? undefined : conflictKeys[err.field];
      return key ? t(key) : t("err.conflict");
    }
    case "invalid": return err.message ? `${t("err.invalid")}（${err.message}）` : t("err.invalid");
    case "rate_limited": return t("err.rateLimited");
    case "engine": return t("err.engine", { message: err.message });
    case "bad_response": return t("err.badResponse");
    case "internal": return t("err.internal");
    case "certificate": {
      const key = err.field === undefined ? undefined : certificateKeys[err.field];
      return `${t(key ?? "err.cert.caRefused")}（${err.message}）`;
    }
  }
}

/** The message to show under a form field for a field-level error. */
export function fieldErrorText(err: ApiError, t: Translate): string {
  if (err.code === "conflict") return errorText(err, t);
  return err.message || t("err.invalid");
}

export function isEngineError(err: unknown): err is ApiError {
  return err instanceof ApiError && err.code === "engine";
}
