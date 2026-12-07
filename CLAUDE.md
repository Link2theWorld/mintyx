# CLAUDE.md

Mintyx Next 是独立编写的 Xray 管理面板。功能范围见 `SPEC.md`。

## 仓库（必须遵守）

- 主仓库是公开的 `Link2theWorld/mintyx`，本机克隆在 `/Users/mint/mintyx`。
  代码、PR、标签和 Release 全部只在这里做。
- `Link2theWorld/mintyx-next` 是项目最早用的私有仓库，2026-11-22 起不再使用，代码停在那天。
  除非作者明确要求，不要在那里构建、推送、开 PR 或发布，也不要动本机的 `/Users/mint/mintyx-next`。
- 发布：在 main 上推一个 `v*` 标签，GitHub Actions 会测试、构建并发布 Release
  （`.github/workflows/build.yml`）。

## 代码来源规则（必须遵守）

- 不得打开、搜索、复制 3x-ui、x-ui 或旧的 3x-ui 分叉 `ysuhao/Mintyx` 里的任何文件，
  包括代码、翻译 JSON、数据库结构、测试用例。那个分叉原先克隆在 `/Users/mint/mintyx`，
  2026-11-21 已删除；现在这个路径是本仓库的克隆，不受这条限制。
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
- 引入第三方依赖前确认其许可证与 MIT 兼容（MIT、BSD、Apache-2.0、MPL-2.0
  作为未修改依赖均可）；不得引入 GPL 或 AGPL 依赖。

## 许可证

暂为 GPLv3。上面的规则是为了让作者日后能自行改为 MIT。
