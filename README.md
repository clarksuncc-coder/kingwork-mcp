# Kingwork Remote MCP Server

面向 Kingwork 客户端对接的最小远程 MCP Server。

## 传输协议

使用 **MCP Streamable HTTP**（官方推荐的远程传输），端点为：

```text
http://<host>:3100/mcp
```

本仓库**不提供** stdio-only 模式，也不依赖本机桌面环境。

| 项 | 值 |
| --- | --- |
| Bind | `0.0.0.0:3100` |
| Path | `/mcp` |
| Auth | `Authorization: Bearer <MCP_AUTH_TOKEN>` |
| 健康检查 | `GET /health`（无需鉴权） |

## 目录结构

```text
.
├── Dockerfile
├── docker-compose.yml
├── requirements.txt
├── server/
│   └── main.py              # Streamable HTTP + Bearer 鉴权 + ping/echo
├── scripts/
│   └── verify.sh            # curl 验证脚本
└── deploy/
    ├── nginx.conf           # Nginx HTTPS 反代示例
    └── Caddyfile            # Caddy HTTPS 反代示例
```

## 工具

| 工具 | 参数 | 说明 |
| --- | --- | --- |
| `ping` | 无 | 返回 `pong` 与 UTC 时间戳 |
| `echo` | `text: string` | 原样返回文本 |

## 快速部署（Docker Compose）

```bash
cp .env.example .env
# 编辑 .env，将 MCP_AUTH_TOKEN 改成你的密钥

docker compose up -d --build
docker compose ps
curl -s http://127.0.0.1:3100/health
```

停止：

```bash
docker compose down
```

### 环境变量

| 变量 | 必填 | 默认 | 说明 |
| --- | --- | --- | --- |
| `MCP_AUTH_TOKEN` | 是 | — | Bearer Token；错误/缺失返回 **401** |
| `MCP_HOST` | 否 | `0.0.0.0` | 监听地址 |
| `MCP_PORT` | 否 | `3100` | 监听端口 |

## HTTPS 反代

生产环境建议在前置代理终止 TLS，后端仍走本机 `127.0.0.1:3100`。

- Nginx 示例：[`deploy/nginx.conf`](deploy/nginx.conf)
- Caddy 示例：[`deploy/Caddyfile`](deploy/Caddyfile)

Kingwork 客户端填写的远程地址形如：

```text
https://mcp.example.com/mcp
```

请求头：

```text
Authorization: Bearer <your-token>
```

## 用 curl / 脚本验证

### 一键脚本

```bash
chmod +x scripts/verify.sh
MCP_AUTH_TOKEN=changeme ./scripts/verify.sh
```

脚本会验证：`/health`、无 token 返回 401、`initialize`、`tools/list`、`tools/call`（`ping` / `echo`）。

### 手动 curl

公共请求头：

```bash
export MCP_URL=http://127.0.0.1:3100/mcp
export TOKEN=changeme
export HDR=(-H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "Authorization: Bearer ${TOKEN}")
```

**1) 无 token → 401**

```bash
curl -sS -o /dev/null -w "%{http_code}\n" -X POST "$MCP_URL" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -d '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"curl","version":"1"}}}'
# 期望: 401
```

**2) initialize**

```bash
curl -sS -D /tmp/mcp-headers.txt -X POST "$MCP_URL" "${HDR[@]}" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"curl","version":"1"}}}'
```

若响应头含 `Mcp-Session-Id`，后续请求带上：

```bash
SID=$(awk -F': ' 'tolower($1)=="mcp-session-id"{print $2}' /tmp/mcp-headers.txt | tr -d '\r' | tail -n1)
# 有 SID 时追加: -H "Mcp-Session-Id: $SID"
```

**3) tools/list**

```bash
curl -sS -X POST "$MCP_URL" "${HDR[@]}" \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
```

**4) tools/call — ping**

```bash
curl -sS -X POST "$MCP_URL" "${HDR[@]}" \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"ping","arguments":{}}}'
```

**5) tools/call — echo**

```bash
curl -sS -X POST "$MCP_URL" "${HDR[@]}" \
  -d '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"echo","arguments":{"text":"hello-kingwork"}}}'
```

## 本地非 Docker 运行（可选）

需要 Python ≥ 3.10：

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
export MCP_AUTH_TOKEN=changeme
python -m server.main
```

## Kingwork 对接提示

1. 服务端用 Docker Compose 或等价方式监听 `0.0.0.0:3100`（或经 HTTPS 反代对外暴露 `/mcp`）。
2. 客户端选择远程 MCP / Streamable HTTP，URL 填 `http(s)://<host>/mcp`。
3. 配置与服务端相同的 Bearer Token（`MCP_AUTH_TOKEN`）。
4. 用 `scripts/verify.sh` 确认 `ping` / `echo` 可用后再在客户端里添加。
