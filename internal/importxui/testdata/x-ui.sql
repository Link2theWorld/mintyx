-- A made-up 3x-ui database for the import tests: the tables, columns and JSON fields the import
-- reads, filled with invented values. Addresses are documentation ranges and example domains.
CREATE TABLE inbounds (id integer PRIMARY KEY AUTOINCREMENT, user_id integer, up integer, down integer, total integer, all_time integer, remark text, enable numeric, expiry_time integer, traffic_reset text, last_traffic_reset_time integer, listen text, port integer, protocol text, settings text, stream_settings text, tag text, sniffing text);
CREATE TABLE client_traffics (id integer PRIMARY KEY AUTOINCREMENT, inbound_id integer, enable numeric, email text UNIQUE, up integer, down integer, all_time integer, expiry_time integer, total integer, reset integer, last_online integer);
CREATE TABLE settings (id integer PRIMARY KEY AUTOINCREMENT, key text, value text);
INSERT INTO inbounds (id, user_id, up, down, total, all_time, remark, enable, expiry_time, traffic_reset, last_traffic_reset_time, listen, port, protocol, settings, stream_settings, tag, sniffing) VALUES (1, 1, 0, 0, 0, 0, 'Tokyo REALITY', 1, 0, 'never', 0, '', 443, 'vless', '{
  "clients": [
    {
      "id": "b831381d-6324-4d53-ad4f-8cda48b30811",
      "flow": "xtls-rprx-vision",
      "email": "alice@srv",
      "limitIp": 0,
      "totalGB": 107374182400,
      "expiryTime": 1798761600000,
      "enable": true,
      "tgId": "",
      "subId": "aliceSub0123456789",
      "comment": "",
      "reset": 0
    },
    {
      "id": "2C0D4A2F-7C16-4E41-9A49-8A1B6A0F0B9E",
      "flow": "xtls-rprx-vision",
      "email": "bob@srv",
      "limitIp": 0,
      "totalGB": 0,
      "expiryTime": 0,
      "enable": false,
      "tgId": "",
      "subId": "bobSub0123456789x",
      "comment": "",
      "reset": 0
    },
    {
      "id": "e2b7b8f0-0a37-4f8a-9e5b-1d1d4b3a9f00",
      "flow": "",
      "email": "carol@srv",
      "limitIp": 2,
      "totalGB": 0,
      "expiryTime": 0,
      "enable": true,
      "tgId": "",
      "subId": "c",
      "comment": "",
      "reset": 30
    }
  ],
  "decryption": "none",
  "fallbacks": []
}', '{
  "network": "tcp",
  "security": "reality",
  "externalProxy": [],
  "realitySettings": {
    "show": false,
    "xver": 0,
    "dest": "www.example.com:443",
    "serverNames": [
      "www.example.com",
      "cdn.example.com"
    ],
    "privateKey": "dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo",
    "minClient": "",
    "maxClient": "",
    "maxTimediff": 0,
    "shortIds": [
      "6ba85179e30d4fc2",
      "0a1b",
      ""
    ],
    "settings": {
      "publicKey": "hSDwCYkwp1R0i33ctD73Wg2_Og0mOBr066SpjqqbTmo",
      "fingerprint": "chrome",
      "serverName": "",
      "spiderX": "/"
    }
  },
  "tcpSettings": {
    "acceptProxyProtocol": false,
    "header": {
      "type": "none"
    }
  }
}', 'inbound-443', '{"enabled":true,"destOverride":["http","tls","quic"]}');
INSERT INTO inbounds (id, user_id, up, down, total, all_time, remark, enable, expiry_time, traffic_reset, last_traffic_reset_time, listen, port, protocol, settings, stream_settings, tag, sniffing) VALUES (2, 1, 0, 0, 0, 0, 'Tokyo HY2', 1, 0, 'never', 0, '192.0.2.10', 443, 'hysteria', '{
  "version": 2,
  "clients": [
    {
      "auth": "alice-hy-pass",
      "email": "alice-hy2@srv",
      "limitIp": 0,
      "totalGB": 107374182400,
      "expiryTime": 1798761600000,
      "enable": true,
      "subId": "aliceSub0123456789",
      "reset": 0
    },
    {
      "auth": "2c0d4a2f-7c16-4e41-9a49-8a1b6a0f0b9e",
      "email": "bob-hy2@srv",
      "limitIp": 0,
      "totalGB": 0,
      "expiryTime": 0,
      "enable": false,
      "subId": "bobSub0123456789x",
      "reset": 0
    },
    {
      "auth": "dave-only",
      "email": "dave-hy2@srv",
      "limitIp": 0,
      "totalGB": 53687091200,
      "expiryTime": -604800000,
      "enable": true,
      "subId": "daveSub0123456789",
      "reset": 0
    }
  ]
}', '{
  "network": "hysteria",
  "security": "tls",
  "tlsSettings": {
    "serverName": "hy.example.com",
    "alpn": [
      "h3"
    ],
    "certificates": [
      {
        "certificateFile": "/etc/ssl/hy/fullchain.pem",
        "keyFile": "/etc/ssl/hy/privkey.pem"
      }
    ]
  },
  "hysteriaSettings": {
    "version": 2
  },
  "finalmask": {
    "udp": [
      {
        "type": "salamander",
        "settings": {
          "password": "obfs-secret"
        }
      }
    ]
  }
}', 'inbound-443-udp', '{"enabled":true,"destOverride":["http","tls","quic"]}');
INSERT INTO inbounds (id, user_id, up, down, total, all_time, remark, enable, expiry_time, traffic_reset, last_traffic_reset_time, listen, port, protocol, settings, stream_settings, tag, sniffing) VALUES (3, 1, 0, 0, 0, 0, 'CDN', 1, 0, 'never', 0, '0.0.0.0', 8443, 'vless', '{
  "clients": [
    {
      "id": "b831381d-6324-4d53-ad4f-8cda48b30811",
      "flow": "",
      "email": "alice-x@srv",
      "enable": true,
      "totalGB": 0,
      "expiryTime": 0,
      "subId": "aliceSub0123456789"
    }
  ],
  "decryption": "none"
}', '{
  "network": "xhttp",
  "security": "tls",
  "xhttpSettings": {
    "path": "/x8k2",
    "host": "cdn.example.net",
    "mode": "auto"
  },
  "tlsSettings": {
    "serverName": "cdn.example.net",
    "certificates": [
      {
        "certificateFile": "/etc/ssl/cdn/fullchain.pem",
        "keyFile": "/etc/ssl/cdn/privkey.pem"
      }
    ]
  }
}', 'inbound-8443', '{"enabled":true,"destOverride":["http","tls","quic"]}');
INSERT INTO inbounds (id, user_id, up, down, total, all_time, remark, enable, expiry_time, traffic_reset, last_traffic_reset_time, listen, port, protocol, settings, stream_settings, tag, sniffing) VALUES (4, 1, 0, 0, 0, 0, 'old vmess', 1, 0, 'never', 0, '', 8080, 'vmess', '{
  "clients": [
    {
      "id": "e2b7b8f0-0a37-4f8a-9e5b-1d1d4b3a9f00",
      "email": "erin@srv",
      "enable": true
    }
  ]
}', '{
  "network": "ws"
}', 'inbound-8080', '{"enabled":true,"destOverride":["http","tls","quic"]}');
INSERT INTO inbounds (id, user_id, up, down, total, all_time, remark, enable, expiry_time, traffic_reset, last_traffic_reset_time, listen, port, protocol, settings, stream_settings, tag, sniffing) VALUES (5, 1, 0, 0, 0, 0, 'reality xhttp', 0, 0, 'never', 0, '', 9443, 'vless', '{
  "clients": [],
  "decryption": "none"
}', '{
  "network": "xhttp",
  "security": "reality",
  "realitySettings": {
    "dest": "www.example.com:443",
    "serverNames": [
      "www.example.com"
    ],
    "privateKey": "dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo",
    "shortIds": [
      "ab"
    ]
  },
  "xhttpSettings": {
    "path": "/r"
  }
}', 'inbound-9443', '{"enabled":true,"destOverride":["http","tls","quic"]}');
INSERT INTO inbounds (id, user_id, up, down, total, all_time, remark, enable, expiry_time, traffic_reset, last_traffic_reset_time, listen, port, protocol, settings, stream_settings, tag, sniffing) VALUES (6, 1, 0, 0, 0, 0, 'office rdp', 0, 0, 'never', 0, '', 13389, 'dokodemo-door', '{
  "address": "198.51.100.20",
  "port": 3389,
  "network": "tcp,udp",
  "followRedirect": false
}', '{
  "network": "tcp",
  "security": "none"
}', 'inbound-13389', '{"enabled":false}');
INSERT INTO inbounds (id, user_id, up, down, total, all_time, remark, enable, expiry_time, traffic_reset, last_traffic_reset_time, listen, port, protocol, settings, stream_settings, tag, sniffing) VALUES (7, 1, 0, 0, 0, 0, 'local web', 1, 0, 'never', 0, '', 18080, 'dokodemo-door', '{
  "address": "127.0.0.1",
  "port": 8080,
  "network": "tcp"
}', '{}', 'inbound-18080', '{"enabled":false}');
INSERT INTO client_traffics (inbound_id, enable, email, up, down, all_time, expiry_time, total, reset, last_online) VALUES (1, 1, 'alice@srv', 100, 2000, 2100, 0, 0, 0, 0);
INSERT INTO client_traffics (inbound_id, enable, email, up, down, all_time, expiry_time, total, reset, last_online) VALUES (2, 1, 'alice-hy2@srv', 50, 500, 550, 0, 0, 0, 0);
INSERT INTO client_traffics (inbound_id, enable, email, up, down, all_time, expiry_time, total, reset, last_online) VALUES (3, 1, 'alice-x@srv', 7, 70, 77, 0, 0, 0, 0);
INSERT INTO client_traffics (inbound_id, enable, email, up, down, all_time, expiry_time, total, reset, last_online) VALUES (1, 1, 'bob@srv', 1, 2, 3, 0, 0, 0, 0);
INSERT INTO client_traffics (inbound_id, enable, email, up, down, all_time, expiry_time, total, reset, last_online) VALUES (2, 1, 'bob-hy2@srv', 3, 4, 7, 0, 0, 0, 0);
INSERT INTO client_traffics (inbound_id, enable, email, up, down, all_time, expiry_time, total, reset, last_online) VALUES (1, 1, 'carol@srv', 0, 0, 0, 0, 0, 0, 0);
INSERT INTO client_traffics (inbound_id, enable, email, up, down, all_time, expiry_time, total, reset, last_online) VALUES (2, 1, 'dave-hy2@srv', 10, 20, 30, 0, 0, 0, 0);
INSERT INTO settings (key, value) VALUES ('webPort', '2053');
INSERT INTO settings (key, value) VALUES ('xrayTemplateConfig', '{
  "log": {
    "loglevel": "warning"
  },
  "api": {
    "tag": "api",
    "services": [
      "StatsService"
    ]
  },
  "inbounds": [
    {
      "tag": "api",
      "listen": "127.0.0.1",
      "port": 62789,
      "protocol": "dokodemo-door",
      "settings": {
        "address": "127.0.0.1"
      }
    }
  ],
  "outbounds": [
    {
      "tag": "direct",
      "protocol": "freedom",
      "settings": {
        "domainStrategy": "AsIs"
      }
    },
    {
      "tag": "blocked",
      "protocol": "blackhole",
      "settings": {}
    },
    {
      "tag": "warp",
      "protocol": "wireguard",
      "settings": {
        "secretKey": "+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+/8=",
        "address": [
          "172.16.0.2/32",
          "2606:4700:110:8a36::2/128"
        ],
        "peers": [
          {
            "publicKey": "bmB2L3dCR1ZyU3dzRlE2VmpNeDhVWmJtTlpRV3NTb0Q=",
            "endpoint": "engage.example:2408"
          }
        ],
        "mtu": 1280,
        "reserved": [
          1,
          2,
          3
        ]
      }
    },
    {
      "tag": "jp-relay",
      "protocol": "shadowsocks",
      "settings": {
        "servers": [
          {
            "address": "203.0.113.20",
            "port": 8388,
            "method": "2022-blake3-aes-128-gcm",
            "password": "AAECAwQFBgcICQoLDA0ODw=="
          }
        ]
      },
      "streamSettings": {
        "sockopt": {
          "tcpFastOpen": true,
          "tcpcongestion": "bbr",
          "tcpKeepAliveIdle": 45,
          "tcpKeepAliveInterval": 15
        }
      }
    },
    {
      "tag": "us-land",
      "protocol": "vless",
      "settings": {
        "vnext": [
          {
            "address": "198.51.100.8",
            "port": 443,
            "users": [
              {
                "id": "0b6c1e2a-7f2d-4d3c-9a51-4c2f1e7d8b90",
                "flow": "xtls-rprx-vision",
                "encryption": "none"
              }
            ]
          }
        ]
      },
      "streamSettings": {
        "network": "tcp",
        "security": "reality",
        "realitySettings": {
          "serverName": "www.example.org",
          "fingerprint": "chrome",
          "publicKey": "hSDwCYkwp1R0i33ctD73Wg2_Og0mOBr066SpjqqbTmo",
          "shortId": "ab",
          "spiderX": "/"
        },
        "sockopt": {
          "dialerProxy": "jp-relay",
          "tcpFastOpen": true,
          "tcpcongestion": "hybla"
        }
      }
    },
    {
      "tag": "dnsout",
      "protocol": "dns"
    },
    {
      "tag": "unused-socks",
      "protocol": "socks",
      "settings": {
        "servers": [
          {
            "address": "192.0.2.9",
            "port": 1080
          }
        ]
      }
    }
  ],
  "routing": {
    "domainStrategy": "AsIs",
    "rules": [
      {
        "type": "field",
        "inboundTag": [
          "api"
        ],
        "outboundTag": "api"
      },
      {
        "type": "field",
        "outboundTag": "blocked",
        "ip": [
          "geoip:private"
        ]
      },
      {
        "type": "field",
        "outboundTag": "blocked",
        "protocol": [
          "bittorrent"
        ]
      },
      {
        "type": "field",
        "outboundTag": "warp",
        "domain": [
          "geosite:openai",
          "keyword:claude",
          "chatgpt.com"
        ]
      },
      {
        "type": "field",
        "outboundTag": "us-land",
        "user": [
          "alice@srv",
          "alice-hy2@srv"
        ]
      },
      {
        "type": "field",
        "inboundTag": [
          "inbound-8443"
        ],
        "outboundTag": "jp-relay"
      },
      {
        "type": "field",
        "outboundTag": "blocked",
        "port": "25"
      },
      {
        "type": "field",
        "outboundTag": "dnsout",
        "network": "udp"
      },
      {
        "type": "field",
        "inboundTag": [
          "inbound-8080"
        ],
        "outboundTag": "blocked"
      }
    ]
  }
}');
