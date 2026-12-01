#!/usr/bin/env bash
# Verify remote MCP Streamable HTTP: auth, initialize, tools/list, tools/call.
set -euo pipefail

BASE_URL="${BASE_URL:-http://127.0.0.1:3100}"
MCP_URL="${MCP_URL:-${BASE_URL}/mcp}"
TOKEN="${MCP_AUTH_TOKEN:-changeme}"
PROTOCOL_VERSION="${PROTOCOL_VERSION:-2025-06-18}"

HDR_CT="Content-Type: application/json"
HDR_ACCEPT="Accept: application/json, text/event-stream"
HDR_AUTH="Authorization: Bearer ${TOKEN}"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

echo "==> Health check (no auth)"
curl -fsS "${BASE_URL}/health"
echo

echo "==> Expect 401 without token"
code="$(curl -sS -o /dev/null -w '%{http_code}' -X POST "${MCP_URL}" \
  -H "${HDR_CT}" -H "${HDR_ACCEPT}" \
  -d '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"'"${PROTOCOL_VERSION}"'","capabilities":{},"clientInfo":{"name":"verify","version":"1"}}}')"
if [[ "${code}" != "401" ]]; then
  echo "Expected HTTP 401, got ${code}" >&2
  exit 1
fi
echo "OK (${code})"

echo "==> initialize"
curl -sS -D "${tmpdir}/headers.txt" -o "${tmpdir}/initialize.json" -X POST "${MCP_URL}" \
  -H "${HDR_CT}" -H "${HDR_ACCEPT}" -H "${HDR_AUTH}" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"'"${PROTOCOL_VERSION}"'","capabilities":{},"clientInfo":{"name":"verify","version":"1"}}}'
echo
cat "${tmpdir}/initialize.json"
echo

SESSION_ID="$(awk -F': ' 'tolower($1)=="mcp-session-id"{print $2}' "${tmpdir}/headers.txt" | tr -d '\r' | tail -n1 || true)"
SESSION_ARGS=()
if [[ -n "${SESSION_ID}" ]]; then
  echo "Session id: ${SESSION_ID}"
  SESSION_ARGS+=(-H "Mcp-Session-Id: ${SESSION_ID}")
fi

echo "==> notifications/initialized"
curl -sS -o /dev/null -w "HTTP %{http_code}\n" -X POST "${MCP_URL}" \
  -H "${HDR_CT}" -H "${HDR_ACCEPT}" -H "${HDR_AUTH}" \
  -H "MCP-Protocol-Version: ${PROTOCOL_VERSION}" \
  ${SESSION_ARGS[@]+"${SESSION_ARGS[@]}"} \
  -d '{"jsonrpc":"2.0","method":"notifications/initialized"}'

echo "==> tools/list"
curl -sS -X POST "${MCP_URL}" \
  -H "${HDR_CT}" -H "${HDR_ACCEPT}" -H "${HDR_AUTH}" \
  -H "MCP-Protocol-Version: ${PROTOCOL_VERSION}" \
  ${SESSION_ARGS[@]+"${SESSION_ARGS[@]}"} \
  -d '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
echo

echo "==> tools/call ping"
curl -sS -X POST "${MCP_URL}" \
  -H "${HDR_CT}" -H "${HDR_ACCEPT}" -H "${HDR_AUTH}" \
  -H "MCP-Protocol-Version: ${PROTOCOL_VERSION}" \
  ${SESSION_ARGS[@]+"${SESSION_ARGS[@]}"} \
  -d '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"ping","arguments":{}}}'
echo

echo "==> tools/call echo"
curl -sS -X POST "${MCP_URL}" \
  -H "${HDR_CT}" -H "${HDR_ACCEPT}" -H "${HDR_AUTH}" \
  -H "MCP-Protocol-Version: ${PROTOCOL_VERSION}" \
  ${SESSION_ARGS[@]+"${SESSION_ARGS[@]}"} \
  -d '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"echo","arguments":{"text":"hello-kingwork"}}}'
echo

echo "All checks finished."
