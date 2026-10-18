# INFO 我的订阅与收藏新闻（2026-09-24）

> 历史功能与验收记录。文中旧 Shuimuli 后端检查命令已退休；当前 Rust 后端回归及线上只读验收归 TsinghuaKit 管理，见[后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

对照本地 `../thu_reference/thu-info-app/packages/thu-info-lib/src/lib/news.ts` 与 `src/constants/strings.ts`，Shuimuli 新增两类只读能力：读取当前 INFO 账号的新闻订阅规则，以及按服务端 `totalPages` 完整读取收藏新闻。只使用参考仓库中的固定 INFO 映射及相对路径；请求继续经过同一 Rust Runtime 的 `CampusHttpTransport`、Cookie jar 和 INFO CSRF。添加、删除订阅或收藏的端点没有接入本次读取链。

Rust 在读取前后核对 Identity/INFO 会话、同一账号和 Cookie jar。订阅规则的服务端 ID 留在 Rust，Flutter 只收到临时选择器及展示字段。收藏新闻沿用现有归一化文章路径 DTO，并在 Rust 内登记账号绑定的详情链接；Cookie、CSRF 和绝对 WebVPN 目标 URL 不进入 DTO。HTTP 跳转、异常来源/路径、登录 HTML、业务失败、缺失字段、重复规则/文章、分页页数变化或超出上限都返回明确错误，不会变成成功空列表。最多读取 100 页、5000 条收藏；超出上限需先确认服务端分页协议。

App 的“校园公告”页增加“我的收藏”和“我的订阅”入口，分别显示实时列表、空态和错误重试。每条订阅规则还可打开它的新闻列表并逐页读取；该参考端点只返回 `resultList`，未提供可靠总页数，因此每次只证明当前页，非空时才允许请求下一页（最多第 100 页），空页不冒充“全量已读取”。服务器规则 ID 留在同一 Rust Runtime；Flutter 收到随机临时选择器，换账号、刷新规则、INFO 会话失效或超过五分钟后旧选择器均不能再用于发请求。收藏列表可以打开已有文章详情；添加/删除订阅与收藏等写操作没有接入。

新增 Rust 解析及 loopback HTTP fixture 验证固定路由、CSRF、完整收藏分页、页数变化拒绝、订阅新闻页参数与选择器账号/时间绑定；新增 CLI 依赖计划 fixture。订阅与收藏第一批四项新回归通过，订阅新闻后续四项新增回归通过，均未重跑历史通过项。Flutter 的两个窄屏页面定向用例验证收藏失败重试、订阅规则展示和订阅新闻第一页，均通过。桥接文件由 `flutter_rust_bridge_codegen generate` 更新。最终代码的 Rust lib check、定向 Flutter analyze、三个离线依赖计划预览、macOS Debug 构建、严格签名和 `git diff --check` 通过。定向计划 `info_subscriptions` 和 `info_favorites` 各只包含 Identity、WebVPN、INFO 会话及自身业务读取；`info_subscription_feed` 另依赖本轮订阅规则读取。`--plan` 不登录、不发送校园请求。

本次没有运行中的已登录 Shuimuli App，也没有对这三个新端点发起真实账号请求；本地 fixture 与构建不能证明线上端点可用。macOS Debug 同 Runtime 验收目录已加入订阅、订阅新闻和收藏。后续 Rust 后端回归、服务可用性及真实只读请求均由 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md) 管理，不再从 Shuimuli 启动旧后端检查命令。Shuimuli 的 App 页面检查仅用于确认订阅名称、按规则返回的新闻与收藏数量等 App 集成行为，不作为后端线上验收证据。
