import { Alert, Card, Flex, Typography } from "antd";
import { Fragment } from "react";
import { useHostHealth } from "../api/queries";
import type { HostLevel } from "../api/schemas";
import { QueryState } from "../components/QueryState";
import { useI18n } from "../i18n/I18nProvider";
import { hostRows } from "../lib/hostHealth";

const textType: Record<HostLevel, "warning" | "danger" | undefined> = { ok: undefined, warn: "warning", danger: "danger" };

/** Overview card: how the server itself is doing, and what to do when a disk or the memory runs short. */
export function HostHealthCard() {
  const { t } = useI18n();
  const q = useHostHealth();
  const h = q.data;
  return (
    <Card title={t("host.title")}>
      <QueryState isPending={q.isPending} error={q.error} refetch={q.refetch} />
      {h && (
        <Flex vertical gap={12}>
          {h.alertError && <Alert type="warning" showIcon title={t("host.alertError", { error: h.alertError })} />}
          <dl className="kv">
            {hostRows(h, t).map((row) => (
              <Fragment key={row.key}>
                <dt><Typography.Text type="secondary">{row.label}</Typography.Text></dt>
                <dd>
                  {row.value === null
                    ? <Typography.Text type="secondary">{t("host.unknown")}</Typography.Text>
                    : <Typography.Text type={textType[row.level]}>{row.value}</Typography.Text>}
                  {row.advice && <div><Typography.Text>{t(row.advice)}</Typography.Text></div>}
                </dd>
              </Fragment>
            ))}
          </dl>
        </Flex>
      )}
    </Card>
  );
}
