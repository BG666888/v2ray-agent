# v2ray-agent (修改版)

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL%20v3-blue.svg)](https://www.gnu.org/licenses/agpl-3.0)

基于 Bash 的 **Xray-core / sing-box** 多协议一体化管理脚本（基于 `mack-a/v2ray-agent` 深度定制）。

## 🚀 快速开始

```bash
wget -P /root -N "https://raw.githubusercontent.com/BG666888/v2ray-agent/master/install.sh" && chmod 700 /root/install.sh && /root/install.sh
```

安装后输入 `vasma` 即可唤出控制台。

## ⚡ 核心特性

- **双核多协议一键部署**：支持 Xray / sing-box 及 Reality、Hysteria2（含端口跳跃与纯 BBR 模式）、TUIC、VLESS+TLS 等协议组合。
- **现代订阅与统一分流**：
  - 全面采用 `appshubcc/bett-rules` 二进制规则集（`.mrs` / `.srs`），Clash / Mihomo 与 **sing-box 1.15** 规则顺序严格对齐。
  - 精简保留 `YouTube`、`Google`、`TikTok`（无直连）、`Apple`（默认直连可切换）、`国内直连`、`漏网之鱼`（Clash 额外提供可切换 `AdBlock` 开关）。
  - 全链路防泄露：`Fake-IP` + 代理 DoH（国内 DoH 显式 `#DIRECT` 防自冲突）+ 拦截 IPv6 / STUN / HTTPDNS / DoT / 非国内 QUIC（UDP 443）+ 本机回环监听收紧。
  - **XHTTP+TLS+CDN 优化**：`packet-up` 节点自动启用 XMUX / `reuse-settings`（mihomo 需 `>= v1.19.23`）；可通过 `vasma` → `站点与证书管理` → `ECH 开关管理` 一键开关 ECH（对应 `/etc/v2ray-agent/ech`，默认关闭，推荐 `cloudflare-ech.com+https://dns.alidns.com/dns-query` 或标准 base64 `ECHConfigList`；mihomo 自动查询走 `proxy-server-nameserver` 且忽略 `+` 后解析器 URL）。
- **运维与安全管理**：内置节点健康自检、全协议端口/SNI/带宽管理、WARP/IPv6/SOCKS5 分流落地、SSL 证书自动续期与域名黑名单。

## 📄 许可证

本项目基于 [AGPL-3.0 许可证](LICENSE) 授权。
