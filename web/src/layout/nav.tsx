import { ApartmentOutlined, AppstoreAddOutlined, AppstoreOutlined, DashboardOutlined, ForkOutlined, HistoryOutlined, SafetyOutlined, SettingOutlined, TeamOutlined } from "@ant-design/icons";
import type { ReactNode } from "react";
import type { MessageKey } from "../i18n/zh";

export interface NavItem {
  path: string;
  label: MessageKey;
  icon: ReactNode;
}

export const navItems: NavItem[] = [
  { path: "/", label: "nav.overview", icon: <DashboardOutlined /> },
  { path: "/lines", label: "nav.lines", icon: <AppstoreOutlined /> },
  { path: "/visitors", label: "nav.clients", icon: <TeamOutlined /> },
  { path: "/graph", label: "nav.graph", icon: <ApartmentOutlined /> },
  { path: "/rules", label: "nav.rules", icon: <ForkOutlined /> },
  { path: "/apps", label: "nav.apps", icon: <AppstoreAddOutlined /> },
  { path: "/attacks", label: "nav.attacks", icon: <SafetyOutlined /> },
  { path: "/audit", label: "nav.audit", icon: <HistoryOutlined /> },
  { path: "/settings", label: "nav.settings", icon: <SettingOutlined /> },
];

export function activeNavPath(pathname: string): string {
  const match = navItems.filter((i) => i.path !== "/" && pathname.startsWith(i.path))[0];
  return match ? match.path : "/";
}
