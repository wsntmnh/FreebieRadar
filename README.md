# 资源雷达 iOS 客户端

`ZichuanLan/freebie-radar`（Resource Radar）的 iOS 外壳客户端：用 WKWebView 承载站点，
默认打开官方演示站 `https://radar.zichuanlan.top`，可在设置页改成自己部署的服务器地址。

## 为什么是外壳

上游是 Node 服务端（Hono + node:sqlite + 116 个采集源）加 React 前端，
采集、AI 定级、推送全在服务端跑，手机端不可能单独离线运行。
所以这个 App 只做「客户端」：站点可以自建（Docker），也可以直接用官方演示站。

## 功能

- 底部工具条：后退 / 前进 / 刷新 / 回到首页 / 设置
- 下拉刷新、顶部加载进度条
- 站外链接自动跳系统浏览器，站内链接在 App 内打开
- 服务器地址可配置并持久化，支持 http 局域网地址（已放行 ATS）
- 加载失败给中文原因和「重试 / 改地址」
- 可一键清除网站数据（换服务器、登录状态卡住时用）

## 构建

推送到 GitHub 后，Actions 里的 `Build IPA (unsigned)` 产出未签名 ipa，
用 Sideloadly / AltStore / ESign 自签安装。
