#!/bin/bash
set -e

# 以 root 启动时修正 bind mount 数据目录属主（宿主机 UID 可能不同于容器内
# appuser），随后降权到 appuser 运行。
if [ "$(id -u)" = "0" ]; then
  mkdir -p /data/files
  chown -R appuser:appuser /data 2>/dev/null || true
fi

# 生成前端运行时配置（与 frontend/docker-entrypoint.sh 保持一致），
# 使 MAX_FILE_SIZE_MB 环境变量在前端上传校验中生效。
WEB_DIR="${WEKNORA_WEB_DIR:-/app/web}"
if [ -d "$WEB_DIR" ] && [ -w "$WEB_DIR" ]; then
  FILE_MB="${MAX_FILE_SIZE_MB:-50}"
  case "$FILE_MB" in
    ''|*[!0-9]*) FILE_MB=50 ;;
  esac
  SKILL_MB="${MAX_SKILL_BUNDLE_SIZE_MB:-256}"
  case "$SKILL_MB" in
    ''|*[!0-9]*) SKILL_MB=256 ;;
  esac
  if [ "$SKILL_MB" -lt "$FILE_MB" ]; then
    SKILL_MB="$FILE_MB"
  fi
  cat > "$WEB_DIR/config.js" <<EOF
window.__RUNTIME_CONFIG__ = {
  MAX_FILE_SIZE_MB: ${FILE_MB},
  MAX_SKILL_BUNDLE_SIZE_MB: ${SKILL_MB},
  EMBED_BASE_URL: '',
  MCP_BASE_URL: '',
  DEFAULT_LOCALE: ''
};
EOF
  chmod 644 "$WEB_DIR/config.js"
fi

if [ "$(id -u)" = "0" ]; then
  exec gosu appuser "$@"
fi
exec "$@"
