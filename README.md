# GitPocket — 纯 Swift 轻量 GitHub + Codespaces 原生终端 iOS App

专为 iPhone 打造的轻量级第三方 GitHub 客户端，内置基于 [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) 的全屏原生终端，彻底告别手机浏览器里网页版 VS Code 屏幕显示不全、点击卡顿的问题。

## 核心功能
- **仓库管理**：浏览公开/私有仓库、关键词搜索、新建仓库、切换分支、浏览目录与代码、手机端直接编辑并 Commit 文件，以及查看 GitHub Actions 构建状态。
- **Codespaces 控制面板**：通过 [GitHub Codespaces REST API](https://docs.github.com/zh/rest/codespaces/codespaces) 一键新建、启动、停止、删除 Codespace，实时查看运行状态和机型配置。
- **全屏原生终端**：基于 Apple 原生 `URLSessionWebSocketTask` 实现 [ttyd](https://github.com/tsl0922/ttyd) 二进制终端协议 + `SwiftTerm` 渲染引擎，支持 TrueColor、自适应行列 Resize、5 秒心跳保活、字体缩放、防息屏，以及键盘上方手机专用快捷栏（`ESC`、`TAB`、粘滞 `CTRL`、方向键、`|`、`/`、`~`、一键粘贴）。
- **安全登录**：GitHub Personal Access Token 加密存储在 iOS Keychain 中。

## 快速打包安装（GitHub Actions）
1. 将本目录所有文件上传/推送到你的 GitHub 仓库（如 `liaojinxuan666-eng/Codespace-liao`）的 `main` 分支。
2. 打开仓库的 **Actions** 页面，运行 **Build Unsigned iOS IPA**（推送到 `main` 时也会自动触发）。
3. 等待构建完成后，在 Actions 的 **Artifacts**（或 **Releases**）中下载 `GitPocket.ipa`，使用 TrollStore 或自签工具安装到 iPhone。

## 使用步骤
1. **生成 GitHub Token**：前往 [GitHub Tokens (Classic)](https://github.com/settings/tokens) 生成一个 Classic PAT，勾选 `repo`、`codespace`、`workflow` 权限。
2. **登录 App**：打开 GitPocket → **设置**，粘贴 Token 保存。
3. **连接 Codespaces 原生终端**：
   - 仓库内已自带 `.devcontainer/devcontainer.json` 和 `.devcontainer/start-terminal.sh`，Codespace 启动后会自动在后台拉起带密码保护的 `ttyd` + Cloudflare Quick Tunnel。
   - 首次连接时查看 `/tmp/gitpocket-tunnel.log`（或执行 `bash .devcontainer/start-terminal.sh info`）获取隧道地址与随机密码，填进 GitPocket **终端** 页新建配置即可原生全屏秒连（同样支持连接任意自建 VPS / Tailscale 上的 `ttyd`）。
