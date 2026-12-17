#!/usr/bin/env bash
# WeKnora 个人私有化部署启动脚本
#
# 用法：
#   ./scripts/start-personal.sh            # 首次自动生成 .env.personal，构建镜像并启动
#   ./scripts/start-personal.sh logs       # 查看日志（app + docreader）
#   ./scripts/start-personal.sh restart    # 重启
#   ./scripts/start-personal.sh build      # 仅重新构建镜像
#   ./scripts/start-personal.sh down       # 停止并移除容器（数据保留在 DATA_DIR）
#
# 说明：
# - 首次运行会从 .env.personal.example 生成 .env.personal，
#   并自动填入 JWT_SECRET / SYSTEM_AES_KEY / GRPC_AUTH_TOKEN 三个随机密钥。
# - 其他配置直接编辑 .env.personal 即可。
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE_FILE="$ROOT_DIR/docker-compose.personal.yml"
ENV_EXAMPLE="$ROOT_DIR/.env.personal.example"
ENV_FILE="${ENV_FILE:-$ROOT_DIR/.env.personal}"

die() { echo "错误: $*" >&2; exit 1; }

usage() {
  sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

rand_hex() {
  local bytes="$1"
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex "$bytes"
  else
    od -An -N"$bytes" -tx1 /dev/urandom | tr -d ' \n'
  fi
}

get_env() {
  local key="$1"
  grep -E "^${key}=" "$ENV_FILE" 2>/dev/null | tail -n 1 | cut -d= -f2- || true
}

set_env() {
  local key="$1" value="$2" tmp
  tmp="$(mktemp)"
  if grep -qE "^${key}=" "$ENV_FILE"; then
    awk -v k="$key" -v v="$value" '$0 ~ "^" k "=" { print k "=" v; next } { print }' \
      "$ENV_FILE" > "$tmp"
  else
    cat "$ENV_FILE" > "$tmp"
    printf '\n%s=%s\n' "$key" "$value" >> "$tmp"
  fi
  cat "$tmp" > "$ENV_FILE"
  rm -f "$tmp"
}

is_unset() {
  case "${1:-}" in
    ""|CHANGE_ME|change-me|change_me) return 0 ;;
    *) return 1 ;;
  esac
}

ensure_env_file() {
  if [ ! -f "$ENV_FILE" ]; then
    [ -f "$ENV_EXAMPLE" ] || die "缺少配置模板: $ENV_EXAMPLE"
    cp "$ENV_EXAMPLE" "$ENV_FILE"
    chmod 600 "$ENV_FILE"
    echo "已生成配置文件: $ENV_FILE"
  fi

  local spec key bytes value
  for spec in "JWT_SECRET:32" "SYSTEM_AES_KEY:16" "GRPC_AUTH_TOKEN:32"; do
    key="${spec%%:*}"
    bytes="${spec##*:}"
    value="$(get_env "$key")"
    if is_unset "$value"; then
      set_env "$key" "$(rand_hex "$bytes")"
      echo "已生成随机密钥: $key"
    fi
  done
}

compose() {
  (cd "$ROOT_DIR" && docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" "$@")
}

main() {
  local action="${1:-up}"
  if [ "$#" -gt 0 ]; then shift; fi

  case "$action" in
    -h|--help|help)
      usage
      exit 0
      ;;
  esac

  command -v docker >/dev/null 2>&1 || die "未找到 docker，请先安装 Docker"
  docker compose version >/dev/null 2>&1 || die "需要 Docker Compose v2（docker compose）"

  ensure_env_file

  case "$action" in
    up)
      local data_dir app_port
      data_dir="$(get_env DATA_DIR)"
      data_dir="${data_dir:-./data}"
      if [ "${data_dir#/}" = "$data_dir" ]; then
        data_dir="$ROOT_DIR/${data_dir#./}"
      fi
      mkdir -p "$data_dir"

      echo "开始构建并启动 WeKnora 个人版（首次构建含前端 + Go + Rust，耗时较长）..."
      compose up -d --build "$@"

      app_port="$(get_env APP_PORT)"
      app_port="${app_port:-8080}"
      echo ""
      echo "WeKnora 已启动: http://localhost:${app_port}"
      echo "数据目录: ${data_dir}"
      echo "首次访问请注册账号，然后在「设置 -> 模型」中配置对话模型与 Embedding 模型"
      echo "（扫描件/图片 OCR 还需配置支持视觉的 VLM 模型）。"
      echo "查看日志: ./scripts/start-personal.sh logs"
      ;;
    down)
      compose down "$@"
      ;;
    logs)
      compose logs -f --tail=200 "$@"
      ;;
    ps|status)
      compose ps "$@"
      ;;
    restart)
      compose restart "$@"
      ;;
    build)
      compose build "$@"
      ;;
    *)
      usage
      exit 1
      ;;
  esac
}

main "$@"
