# CLAUDE.md

Mintyx 是独立编写的 Xray / NaiveProxy 管理面板与部署器；本仓库同时作为 Mintyx 服务端与 Myntra 客户端的主单仓（monorepo）。服务端功能范围见 `SPEC.md`，客户端开发规范见 `client/AGENTS.md`。

## 仓库与目录边界（必须遵守）

- 主仓库是公开的 `Link2theWorld/mintyx`（本机克隆默认在 `$HOME/mintyx`）。
  服务端与统一版本的代码、PR、标签和 Release 在这里进行。
- **根目录（`cmd/`、`internal/`、`web/`、`go.mod`）** 是独立干净实现（clean-room）的 Mintyx 服务端面板、内嵌 React Web 面板（`web/` 内嵌进 `cmd/mintyx`）与独立桌面部署器 `cmd/mintyx-deploy`。
- **`client/`** 存放多平台客户端 **Myntra**（遵循 `client/LICENSE` 的 GPLv3 许可证），包含独立的 `client/pubspec.yaml`、`client/core/go.mod` 与子模块（根 `.gitmodules` 中的 `client/core/Clash.Meta` 与 `client/plugins/prism_ui`）。
  - 从独立客户端工作树导入/更新到 `client/`：`scripts/import-client.sh <myntra-repo> [ref]`
  - 单向同步 `client/` 到独立镜像仓库 `Link2theWorld/Myntra`：`scripts/sync-client-mirror.sh <target> [--dry-run]`（由 `.github/workflows/sync-client.yml` 在 `main` 分支 `client/**` 变更时自动执行）。
- `Link2theWorld/mintyx-next` 是项目最早用的私有仓库，2026-11-22 起不再使用，代码停在那天。
  除非作者明确要求，不要在那里构建、推送、开 PR 或发布，也不要动本机的 `$HOME/mintyx-next`。

## 三种构建与发布方案

1. **统一同版本号发布（`.github/workflows/unified-release.yml`）**：
   推送 `v2.*`（`v[2-9]*` / `v[1-9][0-9]*`）标签或手动触发 `workflow_dispatch` 时，先构建 `web/`、`mintyx-linux-{amd64,arm64}` 与 `mintyx-deploy-*`，计算 `mintyx-linux-{amd64,arm64}` 的精确 SHA-256 并通过 `--dart-define=MINTYX_RELEASE_TAG=...`、`--dart-define=MINTYX_LINUX_AMD64_SHA256=...`、`--dart-define=MINTYX_LINUX_ARM64_SHA256=...` 注入 `client/` 打包流程，在 `Link2theWorld/mintyx` 发布包含服务端、部署器与客户端安装包的统一 Release，并在配置了 `MYNTRA_MIRROR_TOKEN` 时自动将签名后的客户端安装包镜像到 `Link2theWorld/Myntra` 以保持已安装客户端无缝自动更新。
2. **独立服务端与部署器发布（`.github/workflows/build.yml` + `caddy-naive.yml`）**：
   推送 `mintyx-v*`、`server-v*`、`v0.*`、`v1.*` 标签或手动 `workflow_dispatch` 时，测试并发布独立的 Mintyx 服务端二进制（`mintyx-linux-amd64`、`mintyx-linux-arm64`，均内嵌 `web/dist`）、桌面部署器（`mintyx-deploy-*`）与 `SHA256SUMS.txt`。
3. **独立客户端发布与双仓镜像（`.github/workflows/client.yml` + `sync-client.yml`）**：
   `client/**` 变更时运行客户端全套检查；推送 `client-v*` 标签或手动触发时可单独发布客户端；同时完整保留 `client/.github/workflows/build.yaml`，使镜像仓库 `Link2theWorld/Myntra` 仍可原生构建与发布独立 `v*` 客户端版本。

## 服务端代码来源规则（必须遵守）

- 不得打开、搜索、复制 3x-ui、x-ui 或旧的 3x-ui 分叉 `ysuhao/Mintyx` 里的任何文件，
  包括代码、翻译 JSON、数据库结构、测试用例。那个分叉原先克隆在 `$HOME/mintyx`，
  2026-11-21 已删除；现在该路径是本仓库的克隆，不受这条限制。
- 不得从 3x-ui 的 issue 或 PR 里复制代码片段。issue 只能用来了解用户需求。
- 唯一例外（作者 2026-12-04 同意）：`mintyx import-3xui` 的读取代码（`internal/importxui`）
  可以按 3x-ui 数据库文件 x-ui.db 的表名、列名和其中 JSON 的字段名，读取用户自己的数据库；
  测试夹具用自己编的数据按这个结构写成。例外只到数据库结构为止：仍然不得打开、搜索或复制
  3x-ui 的代码、翻译和测试，也不得把这些命名带进 Mintyx 自己的数据模型、接口和数据库。
- 设计依据只有三类：`SPEC.md`、Xray-core 官方文档与公开协议规范、
  各客户端公开的订阅格式文档。界面的视觉设计依据作者自己的 Flover Diary 设计系统
  （claude.ai 上的设计系统 artifact）；其中的 logo 贴纸与人物剪影仅限个人设计稿，不得放进仓库。
- 字体等非代码素材若为 SIL OFL 1.1，作为未修改的素材随附许可证文件即可。
- 数据模型、接口路径、文件结构按本项目的需求自行设计，不沿用 3x-ui 的命名。
- **根目录 Go 模块（`go.mod`、`cmd/`、`internal/`）与前端（`web/`）** 引入第三方依赖前必须确认其许可证与 MIT 兼容（MIT、BSD、Apache-2.0、MPL-2.0 作为未修改依赖均可）；**严禁在根 `go.mod` 或根包中引入任何 GPL 或 AGPL 依赖**，也不得从根包 import `client/` 下的任何代码。

## 许可证

- 根目录 Mintyx 服务端面板、Web 面板（`cmd/`、`internal/`、`web/`）：当前发布为 `LICENSE`（GPLv3），但所有根依赖与代码均保持 clean-room 与 MIT 兼容，以便作者随时将服务端单独改为 MIT 许可证。
- `client/` 目录下的 Myntra 客户端：遵循 `client/LICENSE`（GPLv3）。
