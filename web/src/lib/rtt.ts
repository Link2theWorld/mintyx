import type { Engine, ExitSummary } from "../api/schemas";
import type { MessageKey } from "../i18n/zh";

/** Whether an exit has a place in its requests for how far away visitors are. */
export function takesRtt(s: ExitSummary | undefined): boolean {
  return s?.protocol === "shadowsocks" && s.method.startsWith("2022-");
}

/** Why a line's matchRtt does nothing on this server, or not for every website; null when nothing is known to be wrong. */
export function lineRttTrouble(e: Engine | undefined): MessageKey | null {
  if (!e?.rtt) return null;
  if (!e.rtt.xray) return "rtt.noXray";
  return e.rtt.problem === "" ? null : `rtt.problem.${e.rtt.problem}`;
}

/** Why an exit's sendRtt does nothing on this server, or not for every visitor. */
export function exitRttTrouble(e: Engine | undefined): MessageKey | null {
  if (!e?.rtt) return null;
  if (!e.rtt.xray) return "rtt.noXray";
  return e.naive?.binaryFound && !e.rtt.caddy ? "rtt.noCaddy" : null;
}
