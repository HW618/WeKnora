# 个人私有化部署（极简 Compose）

面向个人 / 单机 / 低依赖场景的部署方式，只包含 **2 个容器、零外部服务**：

| 容器 | 作用 | 依赖 |
|---|---|---|
| `app` | WeKnora Lite 单进程：SQLite（FTS5 + sqlite-vec）数据库与检索引擎、内存队列/流、本地文件存储，并内置前端静态资源 | 无 |
| `docreader` | 文档解析（PDF / 扫描件 OCR / 音视频 / 复杂 Office） | 无（仅容器内网访问） |

对比标准 `docker-compose.yml`，不再需要 PostgreSQL、Redis、MinIO、Neo4j、Qdrant/Milvus/Weaviate、SearXNG、Langfuse、Dex 等组件。

## 快速开始

前置条件：Docker Engine + Docker Compose v2（建议至少 4GB 内存；首次构建需要联网下载 npm / Go / Rust 依赖）。

```bash
./scripts/start-personal.sh
```

脚本会自动：
1. 从 `.env.personal.example` 生成 `.env.personal`（权限 600）；
2. 为空密钥填入随机值：`JWT_SECRET`、`SYSTEM_AES_KEY`、`GRPC_AUTH_TOKEN`；
3. 构建自定义 Lite 镜像 `weknora-personal-app:local`（包含前端 + Go 二进制，`Edition=lite`、`sqlite_fts5`、`anydoc`）；
4. 拉取 `wechatopenai/weknora-docreader` 并启动 `app`、`docreader`。

启动后访问 `http://localhost:8080`：

1. 注册第一个账号（默认允许注册）；
2. 在「设置 → 模型」中配置对话模型与 Embedding 模型（OpenAI 兼容 API / DeepSeek / Ollama 等）；
3. 扫描件或图片文档 OCR 需再配置支持视觉的 VLM 模型（或使用 docreader 的本地 OCR 预处理）；
4. 创建知识库并上传文档，支持 PDF、docx/xlsx/pptx 等 Office 文档、Markdown 等。

注册完成后，建议把 `.env.personal` 中的 `DISABLE_REGISTRATION=true` 并执行
`./scripts/start-personal.sh restart` 关闭注册。

## 配置

所有可调项集中在 `.env.personal`，常用项：

| 变量 | 默认值 | 说明 |
|---|---|---|
| `APP_PORT` | `8080` | 浏览器访问端口 |
| `DATA_DIR` | `./data` | SQLite 数据库 + 上传文件目录；备份该目录即可 |
| `DISABLE_REGISTRATION` | `false` | 是否关闭注册 |
| `MAX_FILE_SIZE_MB` | `50` | 单文件上传上限（app 与 docreader 同步） |
| `OLLAMA_BASE_URL` | `http://host.docker.internal:11434` | 宿主机 Ollama 地址 |
| `SSRF_WHITELIST_EXTRA` | `host.docker.internal` | 访问局域网模型服务时追加主机/IP/CIDR |
| `NPM_REGISTRY` / `GOPROXY_ARG` / `APT_MIRROR_ARG` | 空 | 国内网络构建加速，按需填写 |

固定写死在 compose 中的 Lite 配置：
- `DB_DRIVER=sqlite`、`DB_PATH=/data/weknora.db`
- `RETRIEVE_DRIVER=sqlite`
- `STORAGE_TYPE=local`、`LOCAL_STORAGE_BASE_DIR=/data/files`
- `STREAM_MANAGER_TYPE=memory`（不配置 Redis）
- `NEO4J_ENABLE=false`

## 常用命令

```bash
./scripts/start-personal.sh            # 构建并启动
./scripts/start-personal.sh logs       # 查看日志
./scripts/start-personal.sh ps         # 查看状态
./scripts/start-personal.sh restart    # 重启
./scripts/start-personal.sh build      # 仅重新构建镜像
./scripts/start-personal.sh down       # 停止并移除容器（数据保留）
```

也可手动执行：

```bash
docker compose --env-file .env.personal -f docker-compose.personal.yml up -d --build
```

## 数据与备份

- 数据全部位于 `DATA_DIR`（默认 `./data`）：
  - `weknora.db`（SQLite，WAL 模式，可能伴随 `-wal` / `-shm` 文件）
  - `files/`（上传的原始文件与解析产物）
- 备份：先 `./scripts/start-personal.sh down`（或 `sqlite3 data/weknora.db ".backup ..."`），再整体复制 `DATA_DIR`。
- 数据库迁移在 `app` 启动时自动执行（`AUTO_MIGRATE=true`），无需 init 容器。

## 注意事项与限制

- **仅支持单副本**：内存队列/流不跨进程，不要对 `app` 做多副本扩容。
- **重启会中断进行中的对话流与后台任务**，已完成的会话/知识库数据已持久化。
- `.env.personal` 含密钥，请勿提交到版本库（已在 `.dockerignore` 中排除）。
- 默认端口只绑定本机所有网卡；如需限制局域网访问，可将 compose 中端口改为 `"127.0.0.1:${APP_PORT:-8080}:8080"`。
- 若宿主机数据目录权限异常，`app` 容器入口脚本会尝试 `chown` `/data` 到容器内 `appuser`。
