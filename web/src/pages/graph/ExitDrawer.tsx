import { CopyOutlined, DeleteOutlined } from "@ant-design/icons";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { Alert, App, Button, Checkbox, Collapse, Descriptions, Drawer, Flex, Form, Input, InputNumber, Segmented, Select, Switch, Typography } from "antd";
import { useEffect, useState } from "react";
import { ApiError, api } from "../../api/client";
import { keys } from "../../api/queries";
import { freedomDomainStrategies, regions, tcpCongestions, type Exit, type ExitLatency, type ExitSummary } from "../../api/schemas";
import { useI18n } from "../../i18n/I18nProvider";
import { errorText, fieldErrorText, isEngineError } from "../../lib/errors";
import { exitRttTrouble, takesRtt } from "../../lib/rtt";
import { useIsMobile } from "../../lib/useIsMobile";
import { exitKind, exitValues, formFieldOf, hostPort, parseReserved, tcpTunable, toExitInput, type ExitKind, type ExitValues } from "./exitForm";

function Summary({ s }: { s: ExitSummary }) {
  const { t } = useI18n();
  if (s.protocol === "freedom") {
    const f = s.freedom;
    return (
      <Descriptions size="small" column={1} items={[
        { key: "p", label: t("exitForm.protocol"), children: t("exitForm.kind.freedom") },
        { key: "i", label: t("exitForm.fr.interface"), children: f?.interface ? <span className="mono">{f.interface}</span> : t("exitForm.fr.anyInterface") },
        ...(f?.sendThrough ? [{ key: "s", label: t("exitForm.fr.sendThrough"), children: <span className="mono">{f.sendThrough}</span> }] : []),
        ...(f?.domainStrategy ? [{ key: "d", label: t("exitForm.fr.domainStrategy"), children: f.domainStrategy }] : []),
      ]} />
    );
  }
  if (s.protocol === "wireguard") {
    const w = s.wireguard;
    return (
      <>
        <Descriptions size="small" column={1} items={[
          { key: "p", label: t("exitForm.protocol"), children: "WireGuard" + (w?.preSharedKey ? ` · ${t("exitForm.wg.withPsk")}` : "") },
          { key: "a", label: t("exitForm.wg.endpoint"), children: <span className="mono">{w?.endpointName ? `${hostPort(w.endpointName, s.port)} → ${s.host}` : hostPort(s.host, s.port)}</span> },
          ...(w ? [{ key: "l", label: t("exitForm.wg.addresses"), children: <span className="mono">{w.addresses.join("  ")}</span> }] : []),
          ...(w && w.reserved.length > 0 ? [{ key: "r", label: t("exitForm.wg.reserved"), children: <span className="mono">{w.reserved.join(",")}</span> }] : []),
        ]} />
        <Alert type="info" showIcon title={t("exitForm.udp")} style={{ marginTop: 8 }} />
      </>
    );
  }
  const cipher = s.protocol === "shadowsocks" ? s.method : "";
  const security = s.security === "none" ? cipher || t("exitForm.securityNone") : s.security.toUpperCase();
  return (
    <>
      <Descriptions size="small" column={1} items={[
        { key: "p", label: t("exitForm.protocol"), children: s.protocol.toUpperCase() + (s.method ? ` · ${s.method}` : "") + (s.flow ? ` · ${s.flow}` : "") },
        { key: "a", label: t("exitForm.address"), children: <span className="mono">{hostPort(s.host, s.port)}</span> },
        { key: "s", label: t("exitForm.security"), children: security + (s.serverName ? ` · ${s.serverName}` : "") + (s.pinned ? ` · ${t("exitForm.pinned")}` : "") },
        ...(s.network ? [{ key: "n", label: t("exitForm.transport"), children: s.network }] : []),
      ]} />
      {s.plaintext && <Alert type="warning" showIcon title={t("exitForm.plaintext")} style={{ marginTop: 8 }} />}
      {s.udp && <Alert type="info" showIcon title={t("exitForm.udp")} style={{ marginTop: 8 }} />}
    </>
  );
}

/** Adding an exit (exit null) or looking at and changing one. */
export function ExitDrawer({ open, exit, latency, onClose }: {
  open: boolean;
  exit: Exit | null;
  latency?: ExitLatency["exits"][number];
  onClose: () => void;
}) {
  const { t } = useI18n();
  const { message, modal } = App.useApp();
  const qc = useQueryClient();
  const mobile = useIsMobile();
  const [form] = Form.useForm<ExitValues>();
  const [busy, setBusy] = useState(false);
  const [kind, setKind] = useState<ExitKind>(exitKind(exit?.summary));
  const [formError, setFormError] = useState("");
  // The preview belongs to the link it was read from, so an edited link never shows a stale one.
  const [read, setRead] = useState<{ link: string; name: string; summary: ExitSummary } | null>(null);
  const typed = (Form.useWatch<string | undefined>("link", form) ?? "").trim();
  const link = kind === "link" ? typed : "";
  const preview = read && read.link === link ? read : null;
  // The link the exit will have: the one just pasted, else the one it keeps.
  const linkSummary = preview?.summary ?? (exit && exitKind(exit.summary) === "link" ? exit.summary : undefined);
  const tcp = tcpTunable(kind, linkSummary);
  const rtt = kind === "link" && takesRtt(linkSummary);
  const sendRtt = Form.useWatch("soSendRtt", form) as boolean | undefined;
  const engine = useQuery({ queryKey: keys.engine, queryFn: api.engine, enabled: open && rtt });
  const rttTrouble = exitRttTrouble(engine.data);

  // Shows what the panel reads from a pasted link before anything is saved.
  useEffect(() => {
    if (!link) {
      form.setFields([{ name: "link", errors: [] }]);
      return;
    }
    // An answer for a link the admin has since changed is dropped, whenever it arrives.
    let current = true;
    const timer = setTimeout(() => {
      api.parseExit(link).then(
        (p) => { if (current) { setRead({ link, ...p }); form.setFields([{ name: "link", errors: [] }]); } },
        (e: unknown) => { if (current) form.setFields([{ name: "link", errors: [errorText(e, t)] }]); },
      );
    }, 350);
    return () => { current = false; clearTimeout(timer); };
  }, [link, form, t]);

  const refresh = () => Promise.all([qc.invalidateQueries({ queryKey: keys.exits }), qc.invalidateQueries({ queryKey: keys.lines })]);

  const save = async (v: ExitValues) => {
    setBusy(true);
    setFormError("");
    try {
      // Saved before the preview came, a link has yet to say what kind of exit it makes.
      const made = link && !preview ? (await api.parseExit(link)).summary : linkSummary;
      const input = toExitInput(v, kind, exit, (fields) => form.isFieldsTouched([...fields]), tcpTunable(kind, made), kind === "link" && takesRtt(made));
      if (exit) await api.updateExit(exit.id, input);
      else await api.createExit(input);
      void message.success(exit ? t("common.saved") : t("exitForm.created"));
      await refresh();
      onClose();
    } catch (e) {
      if (isEngineError(e)) {
        // Saved, but Xray did not take it: show where things stand and say why.
        void message.warning(errorText(e, t), 8);
        await refresh();
        onClose();
        return;
      }
      const field = e instanceof ApiError ? formFieldOf(e.field) : undefined;
      if (e instanceof ApiError && field) form.setFields([{ name: field, errors: [fieldErrorText(e, t)] }]);
      else if (e instanceof ApiError && e.code === "invalid") setFormError(errorText(e, t));
      else void message.error(errorText(e, t));
    } finally {
      setBusy(false);
    }
  };

  const copy = async () => {
    if (!exit) return;
    try {
      const c = await api.copyExit(exit.id);
      void message.success(t("exitForm.copied", { name: c.name }));
      await refresh();
      onClose();
    } catch (e) {
      void message.error(errorText(e, t));
    }
  };

  const remove = async (unlink: boolean) => {
    if (!exit) return;
    try {
      await api.deleteExit(exit.id, unlink);
      void message.success(t("exitForm.deleted"));
      await refresh();
      onClose();
    } catch (e) {
      if (isEngineError(e)) {
        void message.warning(errorText(e, t), 8);
        await refresh();
        onClose();
        return;
      }
      if (!unlink && e instanceof ApiError && e.code === "conflict") {
        modal.confirm({
          title: t("exitForm.deleteInUse"),
          content: e.message,
          okText: t("exitForm.deleteAnyway"),
          okButtonProps: { danger: true },
          cancelText: t("common.cancel"),
          onOk: () => remove(true),
        });
      } else void message.error(errorText(e, t));
    }
  };

  // A link is needed unless the exit already is one and keeps it.
  const linkNeeded = !exit || exitKind(exit.summary) !== "link";
  const editingWG = exit?.summary.protocol === "wireguard";
  const hasPsk = editingWG && exit.summary.wireguard?.preSharedKey === true;
  const strategyOptions = [{ value: "", label: t("exitForm.fr.strategyDefault") }, ...freedomDomainStrategies.map((d) => ({ value: d, label: d }))];
  const congestionOptions = [{ value: "", label: t("exitForm.tcp.congestionDefault") }, ...tcpCongestions.map((c) => ({ value: c, label: c }))];
  const so = exit?.sockopt;
  const tuned = so !== undefined && (so.tcpFastOpen || so.keepAliveIdle > 0 || so.keepAliveInterval > 0 || so.congestion !== "");
  const regionOptions = [{ value: "", label: t("exitForm.regionUnknown") }, ...regions.map((r) => ({ value: r, label: t(`lines.region.${r}`) }))];

  return (
    <Drawer
      open={open}
      onClose={onClose}
      title={exit ? t("exitForm.titleEdit", { name: exit.name }) : t("exitForm.titleNew")}
      size={mobile ? "100%" : 460}
      placement={mobile ? "bottom" : "right"}
      destroyOnHidden
    >
      <Flex vertical gap={18}>
        {exit && (
          <div>
            <Summary s={exit.summary} />
            {latency && (
              <Typography.Paragraph type="secondary" style={{ margin: "8px 0 0" }}>
                {latency.unmeasured === "udp" ? t("graph.latencyUdp")
                  : latency.unmeasured === "local" ? t("graph.latencyLocalHelp")
                  : latency.unmeasured === "inner" ? t("graph.latencyInnerHelp")
                    : latency.error ? `${t("graph.latencyFail")}：${latency.error}`
                      : latency.rttMs !== null ? t("exitForm.latency", { ms: latency.rttMs }) : t("graph.latencyPending")}
              </Typography.Paragraph>
            )}
          </div>
        )}
        <Form<ExitValues>
          form={form}
          layout="vertical"
          initialValues={exitValues(exit)}
          onFinish={(v) => void save(v)}
          requiredMark={false}
        >
          <Form.Item label={t("exitForm.kind")}>
            <Segmented<ExitKind>
              block
              aria-label={t("exitForm.kind")}
              value={kind}
              onChange={(k) => { setKind(k); setFormError(""); }}
              options={[
                { value: "link", label: t("exitForm.kind.link") },
                { value: "wireguard", label: "WireGuard" },
                { value: "freedom", label: t("exitForm.kind.freedom") },
              ]}
            />
          </Form.Item>
          {kind === "link" && (
            <Form.Item name="link" label={t("exitForm.link")} extra={linkNeeded ? t("exitForm.linkHelp") : t("exitForm.linkKeep")}
              rules={linkNeeded ? [{ required: true, whitespace: true, message: t("exitForm.linkRequired") }] : []}>
              <Input.TextArea autoSize={{ minRows: 3, maxRows: 12 }} placeholder={"vless://… / hysteria2://… / wireguard://…\n[Interface] …"} spellCheck={false} autoComplete="off" style={{ fontFamily: "monospace" }} />
            </Form.Item>
          )}
          {kind === "wireguard" && (
            <>
              <Alert type="info" showIcon title={t("exitForm.wg.pasteHint")} style={{ marginBottom: 16 }} />
              <Form.Item name="wgEndpoint" label={t("exitForm.wg.endpoint")} extra={t("exitForm.wg.endpointHelp")}
                rules={[{ required: true, whitespace: true, message: t("exitForm.wg.endpointRequired") }]}>
                <Input placeholder="162.159.192.1:2408" spellCheck={false} autoComplete="off" className="mono" />
              </Form.Item>
              <Form.Item name="wgPeerPublicKey" label={t("exitForm.wg.peerPublicKey")}
                rules={[{ required: true, whitespace: true, message: t("exitForm.wg.keyRequired") }]}>
                <Input spellCheck={false} autoComplete="off" className="mono" />
              </Form.Item>
              <Form.Item name="wgPrivateKey" label={t("exitForm.wg.privateKey")} extra={editingWG ? t("exitForm.wg.privateKeyKeep") : t("exitForm.wg.privateKeyHelp")}
                rules={editingWG ? [] : [{ required: true, whitespace: true, message: t("exitForm.wg.keyRequired") }]}>
                <Input.Password autoComplete="new-password" spellCheck={false} className="mono" />
              </Form.Item>
              <Form.Item name="wgAddresses" label={t("exitForm.wg.addresses")} extra={t("exitForm.wg.addressesHelp")}
                rules={[{ required: true, whitespace: true, message: t("exitForm.wg.addressesRequired") }]}>
                <Input.TextArea autoSize={{ minRows: 1, maxRows: 4 }} placeholder="172.16.0.2/32" spellCheck={false} className="mono" />
              </Form.Item>
              <Form.Item name="wgReserved" label={t("exitForm.wg.reserved")} extra={t("exitForm.wg.reservedHelp")}
                rules={[{ validator: (_, v: string | undefined) => (parseReserved(v ?? "") === null ? Promise.reject(new Error(t("exitForm.wg.reservedBad"))) : Promise.resolve()) }]}>
                <Input placeholder="12,34,56" spellCheck={false} className="mono" />
              </Form.Item>
              <Flex gap={12}>
                <Form.Item name="wgMtu" label="MTU" extra={t("exitForm.wg.mtuHelp")} style={{ flex: 1 }}>
                  <InputNumber min={576} max={9000} placeholder="1420" style={{ width: "100%" }} />
                </Form.Item>
                <Form.Item name="wgKeepAlive" label={t("exitForm.wg.keepAlive")} extra={t("exitForm.wg.keepAliveHelp")} style={{ flex: 1 }}>
                  <InputNumber min={0} max={65535} placeholder="0" style={{ width: "100%" }} />
                </Form.Item>
              </Flex>
              <Form.Item name="wgPreSharedKey" label={t("exitForm.wg.preSharedKey")} extra={hasPsk ? t("exitForm.wg.pskKeep") : t("common.optional")}>
                <Input.Password autoComplete="new-password" spellCheck={false} className="mono" />
              </Form.Item>
              {hasPsk && (
                <Form.Item name="wgRemovePsk" valuePropName="checked" style={{ marginTop: -12 }}>
                  <Checkbox>{t("exitForm.wg.removePsk")}</Checkbox>
                </Form.Item>
              )}
            </>
          )}
          {kind === "freedom" && (
            <>
              <Typography.Paragraph type="secondary">{t("exitForm.fr.help")}</Typography.Paragraph>
              <Form.Item name="frInterface" label={t("exitForm.fr.interface")} extra={t("exitForm.fr.interfaceHelp")}>
                <Input placeholder="warp0" spellCheck={false} autoComplete="off" className="mono" maxLength={15} />
              </Form.Item>
              <Form.Item name="frSendThrough" label={t("exitForm.fr.sendThrough")} extra={t("exitForm.fr.sendThroughHelp")}>
                <Input placeholder={t("common.optional")} spellCheck={false} autoComplete="off" className="mono" />
              </Form.Item>
              <Form.Item name="frDomainStrategy" label={t("exitForm.fr.domainStrategy")} extra={t("exitForm.fr.domainStrategyHelp")}>
                <Select aria-label={t("exitForm.fr.domainStrategy")} options={strategyOptions} />
              </Form.Item>
            </>
          )}
          {preview && (
            <div className="paper" style={{ marginBottom: 18 }}>
              <div className="hand" style={{ fontSize: 20, color: "var(--sky-deep)", marginBottom: 6 }}>{t("exitForm.preview")}</div>
              <Summary s={preview.summary} />
            </div>
          )}
          {/* Kept while hidden: a link that is being replaced has no preview for a moment. */}
          <Form.Item name="soSendRtt" label={t("exitForm.sendRtt")} extra={t("exitForm.sendRttHelp")} valuePropName="checked" hidden={!rtt}>
            <Switch aria-label={t("exitForm.sendRtt")} />
          </Form.Item>
          {rtt && sendRtt && rttTrouble && <Alert type="warning" showIcon title={t(rttTrouble)} style={{ marginTop: -8, marginBottom: 18 }} />}
          {tcp && (
            <Collapse
              size="small"
              style={{ marginBottom: 18 }}
              defaultActiveKey={tuned ? ["tcp"] : []}
              items={[{
                key: "tcp",
                label: t("exitForm.tcp.title"),
                // Rendered while folded, so the form keeps the stored values.
                forceRender: true,
                children: (
                  <>
                    <Typography.Paragraph type="secondary">{t("exitForm.tcp.help")}</Typography.Paragraph>
                    <Form.Item name="soFastOpen" label={t("exitForm.tcp.fastOpen")} extra={t("exitForm.tcp.fastOpenHelp")} valuePropName="checked">
                      <Switch aria-label={t("exitForm.tcp.fastOpen")} />
                    </Form.Item>
                    <Flex gap={12}>
                      <Form.Item name="soKeepAliveIdle" label={t("exitForm.tcp.keepAliveIdle")} style={{ flex: 1 }}>
                        <InputNumber aria-label={t("exitForm.tcp.keepAliveIdle")} min={1} max={32767} precision={0} placeholder={t("exitForm.tcp.system")} style={{ width: "100%" }} />
                      </Form.Item>
                      <Form.Item name="soKeepAliveInterval" label={t("exitForm.tcp.keepAliveInterval")} style={{ flex: 1 }}>
                        <InputNumber aria-label={t("exitForm.tcp.keepAliveInterval")} min={1} max={32767} precision={0} placeholder={t("exitForm.tcp.system")} style={{ width: "100%" }} />
                      </Form.Item>
                    </Flex>
                    <Typography.Paragraph type="secondary" style={{ marginTop: -12 }}>{t("exitForm.tcp.keepAliveHelp")}</Typography.Paragraph>
                    <Form.Item name="soCongestion" label={t("exitForm.tcp.congestion")} extra={t("exitForm.tcp.congestionHelp")} style={{ marginBottom: 0 }}>
                      <Select aria-label={t("exitForm.tcp.congestion")} options={congestionOptions} />
                    </Form.Item>
                  </>
                ),
              }]}
            />
          )}
          <Form.Item name="name" label={t("exitForm.name")} extra={t("exitForm.nameHelp")}>
            <Input maxLength={64} placeholder={preview?.name || undefined} />
          </Form.Item>
          <Form.Item name="region" label={t("exitForm.region")}>
            <Select aria-label={t("exitForm.region")} options={regionOptions} />
          </Form.Item>
          {formError && <Alert type="error" showIcon title={formError} style={{ marginBottom: 16 }} />}
          <Flex gap={8} justify="flex-end" wrap>
            <Button onClick={onClose}>{t("common.cancel")}</Button>
            <Button type="primary" htmlType="submit" loading={busy}>{exit ? t("common.save") : t("common.create")}</Button>
          </Flex>
        </Form>
        {exit && (
          <Flex vertical gap={8}>
            <Typography.Text type="secondary">{t("exitForm.copyHelp")}</Typography.Text>
            <Flex gap={8} wrap>
              <Button icon={<CopyOutlined />} onClick={() => void copy()}>{t("exitForm.copy")}</Button>
              <Button danger icon={<DeleteOutlined />} onClick={() => modal.confirm({
                title: t("exitForm.deleteConfirm", { name: exit.name }),
                okText: t("common.delete"), okButtonProps: { danger: true }, cancelText: t("common.cancel"),
                onOk: () => remove(false),
              })}>{t("exitForm.delete")}</Button>
            </Flex>
          </Flex>
        )}
      </Flex>
    </Drawer>
  );
}
