# 网络学堂课程讨论列表（2026-09-24）

对照 `../thu_reference/thu-learn-lib/src/urls.ts` 的 `LEARN_DISCUSSION_LIST` 和 `src/index.ts` 的 `getDiscussionList`，Shuimuli 增加了课程卡片中的只读讨论列表。Rust 复用当前账号已证明的 Learn 会话和 CSRF，按学生/教师身份选择固定路径，以当前真实课程列表约束课程 ID；讨论与版块的原始 ID 留在 Rust，仅将不透明选择器和展示字段交给 Flutter。请求经过共享 `CampusHttpTransport`。登录页、跨课程记录、重定向、缺字段和异常空结果均不能变成成功列表；达到单次 200 条上限则标记部分结果。

本地定向回归覆盖固定路由/CSRF、跨课程与会话拒绝、Runtime 账号绑定、CLI 课程依赖和门户二次验证边界。讨论页面的 5 条 Flutter 定向测试覆盖非空展示、刷新、错误重试、已证明的空列表和会话恢复。`cargo check --offline --locked --manifest-path rust/Cargo.toml --lib`、`git diff --check`、macOS Debug 构建与严格签名验证均通过。

真实只读报告 `.local/backend-check/run-20260924T003346Z-39fc4566d178427e9d3ef192cf3a321c/report.json` 中，Identity、WebVPN、Learn 会话、当前学期课程和 `learn_discussions` 共 5 项全部 `passed/verified`，退出码 0。讨论列表仅对**首门课程**发出 1 次读取并得到 **0 条**；这验证了该课程当次完整空列表，不能证明有讨论时的字段映射、列表展示或详情。报告的 Rust 构建摘要 `fb777993a0932caeba14e7fe4203e6a47bda88fb994b2e6a63d5ebf62dbe07f2` 与验收后的源码一致。进程退出后内存会话不可复用。

当前 App 曾在本次 Debug 构建前启动，无法把新的构建/签名结果当作已运行页面验证；本机屏幕捕获返回 `could not create image from display`，没有取得登录后的页面证据，也未中断现有 App 进程。后续取得含非空讨论的课程时，需在同一已登录 Runtime 中核对列表字段和页面；详情路由仍未接入，不应将列表通过称为完整讨论功能。
