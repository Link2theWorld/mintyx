import 'dart:math' as math;

import 'package:fl_clash/models/models.dart';

/// What a small server behind the desktop's software windows could hold, with
/// addresses reserved for documentation.
abstract final class PanelDeskSamples {
  static final now = DateTime.utc(2026, 12, 23, 16);

  static String _id(int seed) => List.generate(
    64,
    (i) => ((seed * 31 + i * 7) % 16).toRadixString(16),
  ).join();

  static final blogId = _id(1);
  static final photosId = _id(2);
  static final databaseId = _id(3);
  static final backupId = _id(4);

  static PanelDocker docker() => PanelDocker(
    supported: true,
    installed: true,
    running: true,
    version: '26.1.5',
    containers: [
      PanelDockerContainer(
        id: blogId,
        name: '我的博客',
        image: 'wordpress:6',
        state: 'running',
        status: 'Up 3 days',
        health: 'healthy',
        ports: const [
          PanelDockerPort(address: '0.0.0.0', host: 8080, container: 80),
        ],
        project: '博客',
        createdAt: now.subtract(const Duration(days: 40)),
      ),
      PanelDockerContainer(
        id: databaseId,
        name: '博客数据库',
        image: 'mariadb:11',
        state: 'running',
        status: 'Up 3 days',
        project: '博客',
        createdAt: now.subtract(const Duration(days: 40)),
      ),
      PanelDockerContainer(
        id: photosId,
        name: '家庭相册',
        image: 'photoprism/photoprism:latest',
        state: 'running',
        status: 'Up 5 hours (unhealthy)',
        health: 'unhealthy',
        ports: const [
          PanelDockerPort(address: '127.0.0.1', host: 2342, container: 2342),
        ],
        createdAt: now.subtract(const Duration(days: 12)),
      ),
      PanelDockerContainer(
        id: backupId,
        name: '每周备份',
        image: 'restic/restic:0.17.3',
        state: 'exited',
        status: 'Exited (0) 2 days ago',
        createdAt: now.subtract(const Duration(days: 90)),
      ),
    ],
    images: [
      PanelDockerImage(
        id: 'sha256:${_id(11)}',
        name: 'wordpress:6',
        size: 701 << 20,
        createdAt: now.subtract(const Duration(days: 45)),
        containers: 1,
      ),
      PanelDockerImage(
        id: 'sha256:${_id(12)}',
        name: 'mariadb:11',
        size: 407 << 20,
        createdAt: now.subtract(const Duration(days: 50)),
        containers: 1,
      ),
      PanelDockerImage(
        id: 'sha256:${_id(13)}',
        name: 'photoprism/photoprism:latest',
        size: 2100 << 20,
        createdAt: now.subtract(const Duration(days: 15)),
        containers: 1,
      ),
      PanelDockerImage(
        id: 'sha256:${_id(14)}',
        name: 'restic/restic:0.17.3',
        size: 58 << 20,
        createdAt: now.subtract(const Duration(days: 120)),
        containers: 1,
      ),
      PanelDockerImage(
        id: 'sha256:${_id(15)}',
        size: 684 << 20,
        createdAt: now.subtract(const Duration(days: 160)),
      ),
    ],
    usage: const [
      PanelDockerUsage(
        kind: 'images',
        size: 3950 << 20,
        reclaimable: 684 << 20,
      ),
      PanelDockerUsage(
        kind: 'containers',
        size: 36 << 20,
        reclaimable: 2 << 20,
      ),
      PanelDockerUsage(kind: 'volumes', size: 5200 << 20),
      PanelDockerUsage(kind: 'cache', size: 412 << 20, reclaimable: 412 << 20),
    ],
  );

  static List<PanelDockerStats> dockerStats() => [
    PanelDockerStats(
      id: blogId,
      cpuPercent: 3.4,
      memUsed: 182 << 20,
      memLimit: 1967 << 20,
      netRx: 412 << 20,
      netTx: 1830 << 20,
    ),
    PanelDockerStats(
      id: databaseId,
      cpuPercent: 0.8,
      memUsed: 121 << 20,
      memLimit: 1967 << 20,
      netRx: 96 << 20,
      netTx: 388 << 20,
    ),
    PanelDockerStats(
      id: photosId,
      cpuPercent: 46.2,
      memUsed: 640 << 20,
      memLimit: 1967 << 20,
      netRx: 58 << 20,
      netTx: 940 << 20,
    ),
  ];

  static Map<String, List<String>> dockerLogs() => {
    blogId: [
      '[23/Dec/2026:07:58:12 -0800] "GET / HTTP/1.1" 200 18342',
      '[23/Dec/2026:07:58:13 -0800] "GET /wp-content/style.css HTTP/1.1" 200 4120',
      '[23/Dec/2026:07:59:40 -0800] "GET /?p=128 HTTP/1.1" 200 22051',
    ],
    photosId: [
      'index: found 1284 pictures',
      'health check failed: timeout after 5s',
    ],
    backupId: ['snapshot 4f2a9c1e saved', 'done'],
  };

  static Map<String, PanelSites> sites() => {
    'nginx': const PanelSites(
      supported: true,
      installed: true,
      running: true,
      sites: [
        PanelSite(
          id: 'blog.example.com-80',
          domains: ['blog.example.com'],
          ports: [80],
          kind: 'proxy',
          target: 'http://127.0.0.1:8080',
          managed: true,
          file: '/etc/nginx/conf.d/mintyx-blog.example.com-80.conf',
        ),
        PanelSite(
          id: 'docs.example.com-80',
          domains: ['docs.example.com'],
          ports: [80],
          kind: 'static',
          target: '/var/www/使用说明',
          managed: true,
          file: '/etc/nginx/conf.d/mintyx-docs.example.com-80.conf',
        ),
        PanelSite(
          domains: ['_'],
          ports: [80],
          file: '/etc/nginx/sites-enabled/default',
        ),
      ],
    ),
    'caddy': const PanelSites(supported: true),
  };

  static Map<String, List<String>> siteLogs() => {
    'nginx': [
      '198.51.100.24 - - [23/Dec/2026:07:58:12 -0800] "GET / HTTP/1.1" 200 18342',
      '198.51.100.24 - - [23/Dec/2026:07:58:13 -0800] "GET /favicon.ico HTTP/1.1" 404 146',
      '203.0.113.80 - - [23/Dec/2026:08:01:55 -0800] "GET /guide/ HTTP/1.1" 200 5230',
    ],
  };

  static PanelFileEntry _dir(String name, {String owner = 'root'}) =>
      PanelFileEntry(
        name: name,
        kind: 'dir',
        size: 4096,
        mode: '0755',
        owner: owner,
        modifiedAt: now.subtract(Duration(hours: name.length * 7)),
      );

  static PanelFileEntry _file(String name, int size) => PanelFileEntry(
    name: name,
    size: size,
    mode: '0644',
    owner: 'root',
    modifiedAt: now.subtract(Duration(hours: name.length * 5)),
  );

  static Map<String, List<PanelFileEntry>> folders() => {
    '/': [
      for (final name in ['etc', 'home', 'root', 'srv', 'var']) _dir(name),
      const PanelFileEntry(
        name: 'bin',
        kind: 'link',
        size: 7,
        mode: '0777',
        owner: 'root',
        target: 'usr/bin',
        targetKind: 'dir',
      ),
    ],
    '/etc': [_dir('nginx'), _file('hostname', 6), _file('hosts', 221)],
    '/etc/nginx': [_file('nginx.conf', 1446)],
    '/home': const [],
    '/root': [
      _dir('照片备份'),
      _dir('下载'),
      _file('待办事项.txt', 57),
      _file('backup.sh', 318),
      _file('2026年账本.xlsx', 48211),
    ],
    '/root/照片备份': [
      _file('全家福.jpg', 4 << 20),
      _file('春节.jpg', 3 << 20),
      _file('旅行视频.mp4', 812 << 20),
    ],
    '/root/下载': const [],
    '/srv': const [],
    '/var': [_dir('www')],
    '/var/www': [_dir('使用说明', owner: 'www-data')],
    '/var/www/使用说明': [_file('index.html', 5230)],
  };

  static Map<String, String> texts() => {
    '/etc/hostname': 'tokyo\n',
    '/root/待办事项.txt': '1. 给博客换主题\n2. 清理旧照片\n3. 每周看一次备份\n',
    '/root/backup.sh': '#!/bin/sh\nrestic backup /root/照片备份\n',
    '/var/www/使用说明/index.html': '<h1>使用说明</h1>\n',
  };

  static PanelFail2ban fail2ban() => PanelFail2ban(
    supported: true,
    installed: true,
    running: true,
    bannedNow: 3,
    bannedTotal: 214,
    failedNow: 4,
    failedTotal: 1892,
    addresses: [
      PanelBannedAddress(
        ip: '203.0.113.7',
        since: now.subtract(const Duration(minutes: 4)),
        until: now.add(const Duration(minutes: 6)),
      ),
      PanelBannedAddress(
        ip: '198.51.100.61',
        since: now.subtract(const Duration(minutes: 8)),
        until: now.add(const Duration(minutes: 2)),
      ),
      const PanelBannedAddress(ip: '2001:db8::bad:1'),
    ],
    days: [
      for (final (i, bans) in const [
        9, 14, 11, 22, 17, 8, 12, 31, 26, 13, 10, 15, 19, 7, //
      ].indexed)
        PanelBanDay(
          date: now
              .subtract(Duration(days: 13 - i))
              .toIso8601String()
              .substring(0, 10),
          bans: bans,
        ),
    ],
    settings: const PanelFail2banSettings(ignore: ['198.51.100.4'], port: '22'),
  );

  /// Busy in the evening and quiet before dawn, as a family's traffic is.
  static PanelVnstat vnstat({DateTime? until}) {
    final end = until ?? now.subtract(const Duration(hours: 8));
    PanelTrafficSlot slot(DateTime at, int bytes) => PanelTrafficSlot(
      at: at.add(const Duration(hours: 8)),
      serverTime: at,
      rx: bytes,
      tx: (bytes * 1.12).round(),
    );
    return PanelVnstat(
      supported: true,
      installed: true,
      running: true,
      interfaces: [
        PanelTrafficInterface(
          name: 'eth0',
          rx: 1840 << 30,
          tx: 2061 << 30,
          hours: [
            for (var i = 23; i >= 0; i--)
              if (DateTime.utc(end.year, end.month, end.day, end.hour - i)
                  case final at)
                slot(
                  at,
                  ((1.15 + math.cos((at.hour - 21) / 12 * math.pi)) *
                          (900 << 20))
                      .round(),
                ),
          ],
          days: [
            for (var i = 29; i >= 0; i--)
              if (DateTime.utc(end.year, end.month, end.day - i) case final at)
                slot(
                  at,
                  (18 + at.day % 7 * 3 + (at.weekday > 5 ? 14 : 0)) << 30,
                ),
          ],
          months: [
            for (var i = 11; i >= 0; i--)
              if (DateTime.utc(end.year, end.month - i) case final at)
                slot(at, (480 + at.month * 37 % 210) << 30),
          ],
        ),
      ],
    );
  }

  static PanelIperf3Result iperf3Result() => const PanelIperf3Result(
    bitsPerSecond: 742000000,
    retransmits: 18,
    samples: [
      PanelIperf3Sample(second: 1, bitsPerSecond: 512000000),
      PanelIperf3Sample(second: 2, bitsPerSecond: 688000000),
      PanelIperf3Sample(second: 3, bitsPerSecond: 755000000),
      PanelIperf3Sample(second: 4, bitsPerSecond: 781000000),
      PanelIperf3Sample(second: 5, bitsPerSecond: 779000000),
      PanelIperf3Sample(second: 6, bitsPerSecond: 764000000),
      PanelIperf3Sample(second: 7, bitsPerSecond: 790000000),
      PanelIperf3Sample(second: 8, bitsPerSecond: 786000000),
      PanelIperf3Sample(second: 9, bitsPerSecond: 773000000),
      PanelIperf3Sample(second: 10, bitsPerSecond: 792000000),
    ],
  );

  static List<PanelHostProcess> processes() => const [
    PanelHostProcess(
      pid: 1,
      started: 2,
      name: 'systemd',
      command: '/sbin/init',
      user: 'root',
      memory: 12 << 20,
      role: 'system',
    ),
    PanelHostProcess(
      pid: 612,
      started: 1180,
      name: 'sshd',
      command: 'sshd: /usr/sbin/sshd -D',
      user: 'root',
      memory: 9 << 20,
      role: 'ssh',
    ),
    PanelHostProcess(
      pid: 701,
      started: 1422,
      name: 'mintyx',
      command: '/usr/local/bin/mintyx',
      user: 'root',
      cpuPercent: 0.6,
      memory: 46 << 20,
      role: 'panel',
    ),
    PanelHostProcess(
      pid: 733,
      started: 1530,
      name: 'xray',
      command: 'xray run',
      user: 'root',
      cpuPercent: 7.2,
      memory: 88 << 20,
      role: 'xray',
    ),
    PanelHostProcess(
      pid: 2210,
      started: 90211,
      name: 'photoprism',
      command: '/opt/photoprism/bin/photoprism start',
      user: 'root',
      cpuPercent: 46.2,
      memory: 640 << 20,
    ),
    PanelHostProcess(
      pid: 2391,
      started: 90877,
      name: 'mariadbd',
      command: 'mariadbd',
      user: 'mysql',
      cpuPercent: 0.8,
      memory: 121 << 20,
    ),
    PanelHostProcess(
      pid: 3177,
      started: 181204,
      name: 'python3',
      command: 'python3 整理照片.py',
      user: 'admin',
      cpuPercent: 98.7,
      memory: 210 << 20,
    ),
  ];

  static PanelHostNetwork network() => const PanelHostNetwork(
    firewall: PanelFirewall(
      backend: 'ufw',
      ports: [
        PanelFirewallPort(
          from: 22,
          to: 22,
          proto: 'tcp',
          locked: true,
          lockedBy: 'ssh',
        ),
        PanelFirewallPort(from: 80, to: 80, proto: 'tcp'),
        PanelFirewallPort(
          from: 443,
          to: 443,
          proto: 'tcp',
          line: '首尔',
          locked: true,
          lockedBy: 'line',
        ),
        PanelFirewallPort(from: 8443, to: 8443, proto: 'udp', line: '备用'),
        PanelFirewallPort(from: 9000, to: 9010),
      ],
    ),
    boost: PanelNetworkBoost(
      supported: true,
      congestion: 'cubic',
      qdisc: 'fq_codel',
    ),
  );

  static PanelCodingAgents codingAgents() => const PanelCodingAgents(
    supported: true,
    agents: [
      PanelCodingAgent(
        id: 'claude-code',
        installed: true,
        version: '2.1.5',
        signedIn: true,
        account: 'xiaoming@example.com',
        plan: 'max',
        models: ['opus', 'sonnet', 'haiku'],
        commands: PanelCodingAgentCommands(
          open: 'claude',
          signIn: 'claude auth login',
          signOut: 'claude auth logout',
          update: 'claude update',
        ),
      ),
      PanelCodingAgent(
        id: 'codex',
        installed: true,
        version: '0.98.0',
        signedIn: false,
        commands: PanelCodingAgentCommands(
          open: 'codex',
          signIn: 'codex login --device-auth',
          signOut: 'codex logout',
          update: 'codex update',
        ),
      ),
    ],
  );
}
